extends RefCounted
class_name WorldGenerator
## Bootstraps ChunkWorld from master seed; stamps hub features as sparse changes.

## Milliseconds per phase of the last generate() (tools/profile_worldgen.gd reads it).
static var timings: Dictionary = {}
static var _t0: int = 0


static func mark_phase(phase: String) -> void:
	var now := Time.get_ticks_usec()
	timings[phase] = float(timings.get(phase, 0.0)) + float(now - _t0) / 1000.0
	_t0 = now


static func fill(grid: WorldGrid, state: GameStateStore) -> Dictionary:
	var gen: WorldGenerator = (load("res://scripts/world/world_generator.gd") as GDScript).new()
	return gen.generate(grid, state)


func generate(grid: WorldGrid, state: GameStateStore) -> Dictionary:
	timings = {}
	_t0 = Time.get_ticks_usec()
	var w: int = state.world_width_tiles
	var h: int = state.world_height_tiles
	var surface_base: int = state.surface_y_tiles
	var map_seed: int = state.world_seed
	if map_seed == 0:
		map_seed = int(Time.get_unix_time_from_system()) ^ randi()
		state.world_seed = map_seed

	## Align to chunk size.
	var cs: int = ChunkWorld.CHUNK_SIZE
	w = maxi(cs, (w / cs) * cs)
	h = maxi(cs, (h / cs) * cs)
	state.world_width_tiles = w
	state.world_height_tiles = h

	## Drop stale disk cache when seed / gen version / unlocks no longer match.
	if not WorldCache.is_valid_for(state, w, h) and not WorldCache.read_manifest().is_empty():
		WorldCache.clear_generation_and_chunks()

	grid.chunks.setup(map_seed, w, h, surface_base)
	grid.chunks.disk_cache_enabled = true
	grid.bind_chunks(grid.chunks)

	var pool: Array = state.surface_biome_pool()
	SurfaceBiomeMap.clear_cache()
	var cache_hit := WorldCache.is_valid_for(state, w, h)
	var strata: Dictionary = {}
	var spawn_x: int = w / 2
	if cache_hit:
		strata = WorldCache.load_strata()
		if not strata.is_empty():
			spawn_x = int(strata.get("spawn_x", spawn_x))
			state.crash_biome_id = SurfaceBiomeCatalog.normalize_id(
				str(strata.get("crash_biome_id", state.crash_biome_id))
			)
			state.home_biome_id = SurfaceBiomeCatalog.normalize_id(
				str(strata.get("home_biome_id", state.crash_biome_id))
			)
		else:
			cache_hit = false
	if not cache_hit or state.crash_biome_id == "":
		state.roll_crash_biome(map_seed)
		spawn_x = SurfaceBiomeMap.pick_crash_x(
			map_seed, w, state.crash_biome_id, pool, state.world_level
		)
	mark_phase("setup")
	var spawn_sy: int = ChunkGenerator.surface_at(map_seed, spawn_x, surface_base, h)
	if cache_hit and not strata.is_empty():
		spawn_sy = int(strata.get("spawn_y", spawn_sy))
	state.current_surface_biome = state.crash_biome_id
	state.active_threats = PackedStringArray()

	## Guaranteed topsoil tutorial ores near spawn (always — bible Topsoil Always).
	grid.set_atlas(posmod(spawn_x - 6, w), spawn_sy + 2, WorldTiles.MINERAL)
	grid.set_atlas(posmod(spawn_x + 6, w), spawn_sy + 3, WorldTiles.MINERAL)
	## Extra buried relics when Buried Relics unlock densifies artifacts.
	if state.has_unlock(WorldUnlockCatalog.ARTIFACT):
		grid.set_atlas(posmod(spawn_x - 8, w), spawn_sy + 2, WorldTiles.ARTIFACT)
		grid.set_atlas(posmod(spawn_x + 8, w), spawn_sy + 3, WorldTiles.ARTIFACT)

	var crater := _carve_crash_crater(grid, spawn_x, spawn_sy, w, h, map_seed, surface_base)
	if cache_hit and not strata.is_empty():
		crater.floor_y = int(strata.get("crater_floor_y", crater.floor_y))
		crater.radius = int(strata.get("crater_radius", crater.radius))

	## Re-seal crater pad (cave gen must not leave diggable holes in magma floor).
	for dx in range(-1, 2):
		grid.set_atlas(posmod(spawn_x + dx, w), crater.floor_y, WorldTiles.MAGMA_ROCK)
		grid.set_atlas(posmod(spawn_x + dx, w), crater.floor_y + 1, WorldTiles.MAGMA_ROCK)

	mark_phase("crater")
	var cave_plan: CavePlan = null
	if cache_hit:
		var caves_data := WorldCache.load_caves()
		if not caves_data.is_empty():
			cave_plan = WorldCache.cave_plan_from_dict(caves_data)
			CaveDecorator.apply_to_grid(cave_plan, grid)
			print(
				"World cache hit: loaded caves+strata seed=%s carved=%s (skipped CaveGenerator)"
				% [map_seed, cave_plan.carved_count]
			)
		else:
			cache_hit = false
	if cave_plan == null:
		## Structured cave systems (graph → carve → smooth → validate → decorate).
		cave_plan = CaveGenerator.run(grid, state, spawn_x, int(crater.floor_y))

	mark_phase("caves")
	## Re-assert magma pad after cave apply (never ship diggable crater floor).
	## Cave entrance: dig beside the undiggable pad (no forced shaft hole).
	for dx in range(-1, 2):
		grid.set_atlas(posmod(spawn_x + dx, w), crater.floor_y, WorldTiles.MAGMA_ROCK)
		grid.set_atlas(posmod(spawn_x + dx, w), crater.floor_y + 1, WorldTiles.MAGMA_ROCK)

	## Guarantees when unlocks allow and decorator RNG misses.
	var has_crystal := false
	var has_lake := false
	if cave_plan != null:
		for f in cave_plan.get_meta("features", []) if cave_plan.has_meta("features") else []:
			var fa: int = int(f.get("atlas", -1))
			if fa == WorldTiles.CRYSTAL:
				has_crystal = true
			elif fa == WorldTiles.LAKE:
				has_lake = true
		for s in cave_plan.get_meta("secrets", []) if cave_plan.has_meta("secrets") else []:
			if int(s.get("atlas", -1)) == WorldTiles.CRYSTAL:
				has_crystal = true
	if state.has_unlock(WorldUnlockCatalog.CRYSTAL_STRATA) and not has_crystal:
		grid.set_atlas(posmod(spawn_x + 10, w), maxi(spawn_sy + 8, h - 8), WorldTiles.CRYSTAL)
	if state.has_unlock(WorldUnlockCatalog.LAKES) and not has_lake:
		var ly: int = mini(h - 4, spawn_sy + WorldTiles.BAND_DEEP_END + 12)
		var lx: int = posmod(spawn_x + 14, w)
		var crash_biome := str(state.crash_biome_id) if "crash_biome_id" in state else ""
		var half := SurfaceBiomeCatalog.lake_guarantee_half_width(crash_biome)
		for dx in range(-half, half + 1):
			grid.set_atlas(posmod(lx + dx, w), ly, WorldTiles.LAKE)
			grid.erase(posmod(lx + dx, w), ly - 1)
		if state.has_unlock(WorldUnlockCatalog.CRYSTAL_STRATA):
			grid.set_atlas(lx, ly - 2, WorldTiles.CRYSTAL)

	## Magma Mantle accents + lava pockets (away from crash hub).
	mark_phase("guarantees")
	if not cache_hit:
		_place_magma_mantle(grid, map_seed, w, h, surface_base, spawn_x, state)
		_place_void_stratum(grid, map_seed, w, h, surface_base, spawn_x, state)
	mark_phase("strata")

	## Ruins, vaults, fossils, landmarks (stamped as changes, so saves keep them).
	state.discovery_sites = DiscoveryPlanner.stamp(grid, state, spawn_x, spawn_sy)
	mark_phase("discoveries")
	## Starter ore veins at the surface (never regrow).
	VeinPlanner.stamp(grid, state, spawn_x)
	mark_phase("veins")

	## Persist generation cache after a full cave run (or refresh strata if hit).
	_write_world_cache(state, map_seed, w, h, surface_base, spawn_x, spawn_sy, crater, cave_plan, not cache_hit)
	mark_phase("cache_write")

	## Prefetch spawn neighborhood so harness / first frame have solids.
	var spawn_ch := grid.chunks.cell_to_chunk(Vector2i(spawn_x, spawn_sy))
	for dy in range(-2, 4):
		for dx in range(-3, 4):
			var ch := Vector2i(posmod(spawn_ch.x + dx, grid.chunks.chunks_x()), spawn_ch.y + dy)
			if ch.y >= 0 and ch.y < grid.chunks.chunks_y():
				grid.chunks.prefetch_chunk(ch)
	mark_phase("prefetch")
	## Log estimate from the chunks already loaded (sampling the whole world generated
	## ~50 far chunks and was the slowest single step of a build).
	var solids := grid.count_solid(true)
	mark_phase("count_solid")

	return {
		"seed": map_seed,
		"width": w,
		"height": h,
		"spawn_x": spawn_x,
		"spawn_y": spawn_sy,
		"crater_floor_y": crater.floor_y,
		"crater_radius": crater.radius,
		"used_cells": solids,
		"chunk_size": cs,
		"chunks_x": grid.chunks.chunks_x(),
		"chunks_y": grid.chunks.chunks_y(),
		"cave_valid": cave_plan.valid if cave_plan != null else false,
		"cave_carved": cave_plan.carved_count if cave_plan != null else 0,
		"cave_nodes": cave_plan.nodes.size() if cave_plan != null else 0,
		"cave_fallback": cave_plan.used_fallback if cave_plan != null else false,
		"cave_entrance": cave_plan.entrance_cell if cave_plan != null else Vector2i(-1, -1),
		"cave_deepest": cave_plan.deepest_cell if cave_plan != null else Vector2i(-1, -1),
		"world_cache_hit": cache_hit,
		"crash_biome_id": state.crash_biome_id,
		"home_biome_id": state.home_biome_id,
	}


func _write_world_cache(
	state: GameStateStore,
	map_seed: int,
	w: int,
	h: int,
	surface_base: int,
	spawn_x: int,
	spawn_sy: int,
	crater: Dictionary,
	cave_plan: CavePlan,
	write_caves: bool,
) -> void:
	if cave_plan == null:
		return
	var fp := WorldCache.unlock_fingerprint(state)
	var strata := {
		"seed": map_seed,
		"width": w,
		"height": h,
		"surface_y": surface_base,
		"spawn_x": spawn_x,
		"spawn_y": spawn_sy,
		"crater_floor_y": int(crater.floor_y),
		"crater_radius": int(crater.radius),
		"unlock_fingerprint": fp,
		"crash_biome_id": state.crash_biome_id,
		"home_biome_id": state.home_biome_id,
	}
	if not WorldCache.save_strata(strata):
		return
	if write_caves:
		if not WorldCache.save_caves(WorldCache.cave_plan_to_dict(cave_plan)):
			return
	WorldCache.write_manifest({
		"seed": map_seed,
		"width": w,
		"height": h,
		"surface_y": surface_base,
		"unlock_fingerprint": fp,
	})
	if write_caves:
		print("World cache write: caves+strata seed=%s under user://worlds/world_0/" % map_seed)


func _carve_crash_crater(
	grid: WorldGrid,
	spawn_x: int,
	spawn_sy: int,
	w: int,
	h: int,
	map_seed: int,
	surface_base: int,
) -> Dictionary:
	## Wide shallow bowl sunk into each column's local surface (not floating / not buried).
	## Depth ≤ jump (~2 tiles) so bare hands can exit (magma is undiggable).
	var radius: int = 7
	var max_depth: int = 2
	var floor_y: int = clampi(spawn_sy + max_depth, 2, h - 4)
	var rock: int = WorldTiles.MAGMA_ROCK
	var r2: float = float(radius * radius)
	for dx in range(-radius - 1, radius + 2):
		var x: int = posmod(spawn_x + dx, w)
		var adx: int = absi(dx)
		var local_sy: int = ChunkGenerator.surface_at(map_seed, x, surface_base, h)
		if adx <= radius:
			var nest: float = 1.0 - float(adx * adx) / r2
			var depth: int = maxi(1, int(round(sqrt(nest) * float(max_depth))))
			var local_floor: int = clampi(local_sy + depth, 1, h - 3)
			## Dig from this column's ground down into the bowl.
			for y in range(local_sy, local_floor):
				grid.erase(x, y)
			grid.set_atlas(x, local_floor, rock)
			grid.set_atlas(x, local_floor + 1, rock)
			## Low rim flush with the local surface — no tall undiggable walls.
			if adx >= radius - 1:
				grid.set_atlas(x, local_sy, rock)
				if local_floor > local_sy:
					grid.set_atlas(x, local_sy + 1, rock)
		else:
			## Outer scatter ring sits on the dirt, not in the air / buried.
			grid.set_atlas(x, local_sy, rock)
			grid.set_atlas(x, local_sy + 1, rock)
	## Flat pad for the player (spawn column surface).
	for dx in range(-1, 2):
		var x: int = posmod(spawn_x + dx, w)
		for y in range(spawn_sy, floor_y):
			grid.erase(x, y)
		grid.set_atlas(x, floor_y, rock)
		grid.set_atlas(x, floor_y + 1, rock)
	return {"floor_y": floor_y, "radius": radius, "max_depth": max_depth}


static func _place_magma_mantle(
	grid: WorldGrid,
	map_seed: int,
	w: int,
	h: int,
	surface_base: int,
	spawn_x: int,
	state: GameStateStore,
) -> void:
	var heat_y: int = clampi(int(float(h) * 0.78), surface_base + 16, h - 4)
	var dense := (
		state != null
		and (
			state.has_unlock(WorldUnlockCatalog.MAGMA)
			or StrataLayerCatalog.owns(state.strata_layers, StrataLayerCatalog.MAGMA)
		)
	)
	var magma_rng := RandomNumberGenerator.new()
	magma_rng.seed = map_seed ^ 0x4A6A
	var accents: int = 40 if dense else 14
	for _i in accents:
		var mx: int = posmod(magma_rng.randi_range(0, w - 1), w)
		if absi(mx - spawn_x) < 28 or absi(mx - spawn_x) > w - 28:
			continue
		var my: int = magma_rng.randi_range(heat_y, h - 3)
		var atlas: int = grid.get_atlas(mx, my)
		if atlas == WorldTiles.AIR or WorldTiles.is_lake(atlas):
			continue
		grid.set_atlas(mx, my, WorldTiles.MAGMA_ROCK)
	## Lava pockets: small air chambers ringed by magma rock.
	var pockets: int = 8 if dense else 3
	for _p in pockets:
		var cx: int = posmod(magma_rng.randi_range(0, w - 1), w)
		if absi(cx - spawn_x) < 36:
			continue
		var cy: int = magma_rng.randi_range(heat_y + 2, h - 5)
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var x: int = posmod(cx + dx, w)
				var y: int = clampi(cy + dy, heat_y, h - 2)
				var adx: int = absi(dx)
				var ady: int = absi(dy)
				if adx <= 1 and ady <= 1:
					grid.erase(x, y)
				else:
					var a2: int = grid.get_atlas(x, y)
					if a2 != WorldTiles.AIR and not WorldTiles.is_lake(a2):
						grid.set_atlas(x, y, WorldTiles.MAGMA_ROCK)


static func _place_void_stratum(
	grid: WorldGrid,
	map_seed: int,
	w: int,
	h: int,
	surface_base: int,
	spawn_x: int,
	state: GameStateStore,
) -> void:
	if state == null or not state.has_unlock(WorldUnlockCatalog.VOID_STRATUM):
		return
	var void_y0: int = clampi(int(float(h) * 0.90), surface_base + 40, h - 5)
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed ^ 0x501D
	var pockets: int = 10
	for _p in pockets:
		var cx: int = posmod(rng.randi_range(0, w - 1), w)
		if absi(cx - spawn_x) < 40:
			continue
		var cy: int = rng.randi_range(void_y0, h - 3)
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if absi(dx) + absi(dy) > 3:
					continue
				var x: int = posmod(cx + dx, w)
				var y: int = clampi(cy + dy, void_y0, h - 2)
				var a: int = grid.get_atlas(x, y)
				if a == WorldTiles.AIR or WorldTiles.is_lake(a) or WorldTiles.is_magma_rock(a):
					continue
				grid.set_atlas(x, y, WorldTiles.VOID)


static func _carve_disk(grid: WorldGrid, cx: int, cy: int, radius: int, width: int) -> void:
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			if dx * dx + dy * dy <= radius * radius:
				grid.erase(posmod(cx + dx, width), cy + dy)
