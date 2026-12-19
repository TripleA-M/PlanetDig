extends RefCounted
class_name CaveGenerator
## Orchestrates staged cave generation and applies the plan to WorldGrid.


const DEFAULT_SETTINGS_PATH := "res://resources/world/cave_generation_settings.tres"

## Last successful plan (for debug overlay / harness).
static var last_plan: CavePlan


static func run(
	grid: WorldGrid,
	state: GameStateStore,
	spawn_x: int,
	crater_floor_y: int,
	settings: CaveGenerationSettings = null,
) -> CavePlan:
	if settings == null:
		settings = _load_settings()
	var w: int = state.world_width_tiles
	var h: int = state.world_height_tiles
	var map_seed: int = state.world_seed
	var surface_base: int = state.surface_y_tiles

	var plan := CavePlan.new()
	plan.allocate(w, h)
	plan.map_seed = map_seed
	plan.surface_base = surface_base

	var attempt := 0
	var ok := false
	while attempt <= settings.max_retries and not ok:
		attempt += 1
		plan.attempts = attempt
		plan.allocate(w, h)
		plan.map_seed = map_seed
		plan.surface_base = surface_base

		var rng := RandomNumberGenerator.new()
		rng.seed = map_seed ^ settings.seed_salt ^ (attempt * 7919)

		## Widen tunnels slightly on retries.
		var tun_max: int = settings.tunnel_width_max + (attempt - 1) * settings.widen_on_retry

		## Stage 1 — graph
		CaveGraphBuilder.build(
			plan, settings, rng, map_seed, surface_base, spawn_x, crater_floor_y
		)
		WorldGenerator.mark_phase("cave.graph")
		## Stage 2 — carve (temporarily bump width via local copy of settings values)
		var saved_max: int = settings.tunnel_width_max
		settings.tunnel_width_max = tun_max
		CaveCarver.carve(plan, settings, rng)
		settings.tunnel_width_max = saved_max
		WorldGenerator.mark_phase("cave.carve")
		## Stage 3 — smooth
		CaveSmoother.smooth(plan, settings, map_seed)
		plan.strip_outside_cave_bands()
		WorldGenerator.mark_phase("cave.smooth")
		## Stage 4 — validate / repair
		ok = CaveValidator.validate_and_repair(plan, settings, rng)
		plan.strip_outside_cave_bands()
		WorldGenerator.mark_phase("cave.validate")

	if not ok:
		CaveValidator.apply_fallback_starter(plan, settings, spawn_x, crater_floor_y)

	## Stage 5 — content rules
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = map_seed ^ settings.seed_salt ^ 0xDEC0
	CaveDecorator.decorate(plan, settings, rng2, map_seed, surface_base)
	WorldGenerator.mark_phase("cave.decorate")

	## Apply to world sparse changes.
	var applied := CaveDecorator.apply_to_grid(plan, grid)
	WorldGenerator.mark_phase("cave.apply")
	plan.carved_count = int(applied.get("carved", plan.count_open()))
	plan.valid = true
	last_plan = plan
	return plan


static func _load_settings() -> CaveGenerationSettings:
	if ResourceLoader.exists(DEFAULT_SETTINGS_PATH):
		var res := load(DEFAULT_SETTINGS_PATH)
		if res is CaveGenerationSettings:
			return res
	return CaveGenerationSettings.make_default()
