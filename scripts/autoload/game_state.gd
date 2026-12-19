extends Node
class_name GameStateStore
## Run + meta state: inventory, crafting flags, rebirth, resource-tiered worlds.
## Autoloaded as GameState.

signal ore_changed(amount: int)
signal dig_level_changed(level: int)
signal scrap_changed(amount: int)
signal rations_changed(amount: int)
signal flares_changed(amount: int)
signal inventory_changed
## Dug materials ride in the rig's cargo until the depot takes them.
signal cargo_changed
signal cargo_overflow(lost: int)
## Loot the full hold could not take: DigSystem drops it on the ground (DroppedLoot).
signal cargo_spilled(id: String, amount: int, credits: float)
signal cargo_deposited(total: int, credits: int)
signal depot_changed
signal shop_changed
signal shop_toggle_requested
## Positive bag gains during play (not save loads) — loot flyers / pickup popups / SFX.
signal item_gained(item_id: String, amount: int)
## First time an item id enters the bag in this save (unlocks recipes that use it).
signal item_discovered(item_id: String)
signal crafted(recipe_id: String)
signal skill_learned
signal flare_lit
signal unlocks_changed
signal rebirth_completed(info: Dictionary)
signal world_seed_changed(seed: int)
signal world_regenerated(info: Dictionary)
signal autosaved(reason: String)
signal prestige_unlock_gained(info: Dictionary)
signal world_level_changed(level: int)
signal skill_changed
signal skill_points_changed(points: int)
signal season_changed(season_id: String)
signal hotbar_changed
signal day_phase_changed(phase: float)
## Vitals (0.6.67): HP lives here for saves; damage rules live in HealthSystem + HealthCatalog.
signal hp_changed(hp: float, max_hp: float)
signal player_hurt(amount: float, source: String)
signal player_healed(amount: float)
signal player_died(source: String)

const RATION_DIG_MULT := 1.35
const RATION_BUFF_SECONDS := 12.0
const FLARE_SECONDS := 10.0
const AUTOSAVE_INTERVAL_SEC := 45.0
const SKILL_ORE_PER_POINT := 25

const WORLD_WIDTH_TILES := 512
const WORLD_HEIGHT_TILES := 384
const TILE_SIZE := 16
const SURFACE_Y_TILES := 16
const MAP_SIZE_PRESETS: Array[int] = [256, 512, 768, 1024]
## World size picked per new save. base = starting circumference in tiles (grows with unlocks);
## biome = noise frequency multiplier for surface biomes (lower = wider biomes).
## Saves without `world_size_index` (-1) keep the legacy 256 base and biome scale 1.0.
const WORLD_SIZES: Array[Dictionary] = [
	{"id": "small", "name": "Small", "base": 384, "biome": 0.8},
	{"id": "medium", "name": "Medium", "base": 576, "biome": 0.65},
	{"id": "large", "name": "Large", "base": 768, "biome": 0.56},
	{"id": "huge", "name": "Huge", "base": 960, "biome": 0.5},
]
const WORLD_SIZE_DEFAULT := 1

## Permanent ids offered on rebirth screen.
const PERM_START_PICKAXE := "start_pickaxe"
const PERM_MINIMAP := "minimap_start"
const PERM_DRONE := "drone_start"
const PERM_RESOURCES := "resource_tier_up"
const PERM_SPEED := "dig_speed"
const PERM_HEAT_MASTER := "heat_master"
const PERM_ORE_SENSE := "ore_sense"
const PERM_VOID_AFFINITY := "void_affinity"
const META_SAVE_PATH := "user://meta_save.json"
const SAVES_DIR := "user://saves"
const ACTIVE_PATH := "user://saves/active.json"
const SLOT_COUNT := 3
## Slot JSON schema marker. Missing field on load = legacy 0 (pre-0.6.44).
const SAVE_VERSION := 3 ## 3: discovered_items (recipe discovery); 2: strata_layers stack

static var _instance: GameStateStore

var world_width_tiles: int = WORLD_WIDTH_TILES
var world_height_tiles: int = WORLD_HEIGHT_TILES
var surface_y_tiles: int = SURFACE_Y_TILES
var map_size_preset_index: int = 1
## Saved per slot; -1 = legacy save. Set from pending_world_size on a new game.
var world_size_index: int = -1
## Chosen in the main menu before begin_new_game.
var pending_world_size: int = WORLD_SIZE_DEFAULT
var world_seed: int = 0:
	set(value):
		world_seed = value
		world_seed_changed.emit(world_seed)

## Legacy HUD mirrors — always write through to inventory stacks.
var ore: int = 0:
	set(value):
		ore = maxi(value, 0)
		_inv[ItemCatalog.ORE] = ore
		ore_changed.emit(ore)

var dig_level: int = 0:
	set(value):
		dig_level = maxi(value, 0)
		dig_level_changed.emit(dig_level)

var scrap: int = 0:
	set(value):
		scrap = maxi(value, 0)
		_inv[ItemCatalog.SCRAP] = scrap
		scrap_changed.emit(scrap)

var rations: int = 0:
	set(value):
		rations = maxi(value, 0)
		_inv[ItemCatalog.RATION] = rations
		rations_changed.emit(rations)

var flares: int = 0:
	set(value):
		flares = maxi(value, 0)
		_inv[ItemCatalog.FLARE] = flares
		flares_changed.emit(flares)

var ration_buff_left: float = 0.0
var flare_left: float = 0.0

## Surface day/night phase in [0,1). Advanced in _process while a run is active.
var day_phase: float = 0.28
## Hotbar: up to 4 quick-item ids + selected index (-1 = none).
var hotbar_slots: PackedStringArray = PackedStringArray()
var hotbar_selected: int = -1

## Inventory stacks (item id -> count).
var _inv: Dictionary = {}
## Cargo hold (item id -> count): what the drill dug since the last deposit. Only the depot
## moves it into `_inv`, and recipes spend `_inv`. Run state.
var _cargo: Dictionary = {}
## Fodder in the hold: blocks carried and the credits they will fetch once incinerated.
var _cargo_ground: int = 0
var _cargo_credits: float = 0.0
## HowToDig shop levels bought this run (ShopCatalog id -> level). Run state.
var shop_levels: Dictionary = {}
## Canonical x of the built depot (-1 = none). Run state; cleared when the world regenerates.
var depot_x: int = -1
## True while the rig stands on the surface. DepotSystem keeps it current; crafting needs it.
var at_surface: bool = true
## Credits the last incineration paid.
var last_deposit_credits: int = 0
## Item ids ever held in this save (id -> true). Survives rebirth; gates recipes.
var discovered: Dictionary = {}
## Timed consumable buffs (RigModCatalog.BUFFS id -> seconds left). Run state.
var buffs: Dictionary = {}

## Run unlocks.
var has_minimap: bool = false
var has_drone: bool = false

## Meta (persist across rebirth in-session).
var rebirth_count: int = 0
var resource_tier: int = 0
var meta_start_tool: int = 0
var meta_minimap: bool = false
var meta_drone: bool = false
var meta_dig_speed_bonus: float = 0.0
var meta_heat_master: bool = false
var meta_ore_bonus: float = 0.0
var meta_void_affinity: bool = false
## Shard-bought one-time permanents (stackables still apply_permanent without listing).
var meta_purchased: PackedStringArray = PackedStringArray()
## Perks taken from the rebirth offer; never offered again in this save.
var rebirth_picks: PackedStringArray = PackedStringArray()
## Random perks offered per rebirth (from those not yet taken).
const REBIRTH_OFFER_SIZE := 3
## Field bench tier (0–2); cheaper machine crafts / better smelt fuel.
var bench_level: int = 0
## Size driven by unlocks (Esc map menu becomes override only when debug_force_map_size).
var debug_force_map_size: bool = false

## Prestige / world content unlocks (per save slot).
var world_level: int = 0:
	set(value):
		world_level = maxi(value, 0)
		world_level_changed.emit(world_level)
var unlocked_features: PackedStringArray = PackedStringArray()
## Ordered dig strata (dirt→stone→…→newest). Core is always below; never reshuffled.
var strata_layers: PackedStringArray = StrataLayerCatalog.default_layers()
var last_unlock_id: String = ""
var last_strata_layer_id: String = ""
var active_slot: int = 0

## Main-menu continue / intro handoff.
var last_world_seed: int = 0
var continue_ready: bool = false
var skip_crash_intro: bool = false
## Sparse dig/cave overrides keyed "x,y" → atlas (EMPTY=-1). Loaded instead of regenerating caves.
var world_changes: Dictionary = {}
var world_spawn_x: int = 0
var world_spawn_y: int = 0
var world_crater_floor_y: int = 0
## Ruins, vaults and landmarks of this world (DiscoveryPlanner); kept until the next world.
var discovery_sites: Array = []
## Site keys the rig has logged in this world ("landmark:forest", "effigy:12,80").
var logged_sites: PackedStringArray = PackedStringArray()
## Rig logs recovered on this save (DiscoveryCatalog.LOGS indices, as strings). Kept on rebirth.
var found_logs: PackedStringArray = PackedStringArray()

## Run skills (RunSkillCatalog) — reset on rebirth / new game.
var skill_points: int = 0:
	set(value):
		skill_points = maxi(value, 0)
		skill_points_changed.emit(skill_points)
var skill_ore_progress: int = 0
var skill_allocated: PackedStringArray = PackedStringArray()
var skill_dig_range_bonus: float = 0.0
var skill_ore_mult: float = 1.0
var skill_flare_bonus: float = 0.0
## Summed stats of owned run upgrades (RunSkillCatalog.apply); read via RigModCatalog.stat.
var skill_stats: Dictionary = {}
var skill_heat_stub: bool = false
## Heat resist for deep magma (Track 3); set by skill_heat_stub / tree_heat.
var heat_resist: float = 0.0

## Horizontal surface biomes (m1 + m2 climate meters).
var home_biome_id: String = SurfaceBiomeCatalog.FOREST
var crash_biome_id: String = SurfaceBiomeCatalog.FOREST
var current_surface_biome: String = SurfaceBiomeCatalog.FOREST
## Surface biomes this slot has entered (kept across rebirths).
var seen_biomes: PackedStringArray = PackedStringArray()
## Hazards hurting the rig right now ("heat", "cold", "toxic"); set by the layer threat owner.
var active_threats: PackedStringArray = PackedStringArray()
## Weather at the rig right now (WeatherSystem writes it; clear underground). Not saved.
var current_weather: String = WeatherCatalog.CLEAR
## True during an event storm (WeatherSystem.start_storm): weather drops are more common.
var weather_storm: bool = false
## Robot hull points (run state, saved under run.hp). Max from HealthCatalog + Hull Plating stacks.
var hp: float = 100.0
## Core Heart phase-2 stabilizer timer (seconds).
var resonance_stable_left: float = 0.0
## Prestige currencies (persist across rebirth).
var core_shards: int = 0
var world_essence: int = 0
var last_essence_world_level: int = -1
## Planetary season (persists; advances on rebirth and mid-run clock).
var season_id: String = SeasonCatalog.BLOOM
## Seconds into current season (saved; mid-run advance when >= SeasonCatalog.DURATION_SEC).
var season_elapsed_sec: float = 0.0

## Auto-save / run resume.
var _save_dirty: bool = false
## Set by DataReset so nothing writes the erased data back while the game closes.
var saving_blocked: bool = false
var _autosave_accum: float = 0.0
var _loading_save: bool = false
var _resume_player_pos: Vector2 = Vector2.ZERO
var _resume_player_pos_valid: bool = false


func _enter_tree() -> void:
	_instance = self
	_ensure_inv_defaults()


func _ready() -> void:
	_ensure_saves_dir()
	_migrate_legacy_meta_if_needed()
	load_active_slot_index()
	load_slot(active_slot)
	apply_world_size_from_tier()
	if not crafted.is_connected(_on_crafted_autosave):
		crafted.connect(_on_crafted_autosave)
	if not inventory_changed.is_connected(_on_inventory_dirty):
		inventory_changed.connect(_on_inventory_dirty)
	if not dig_level_changed.is_connected(_on_dig_level_dirty):
		dig_level_changed.connect(_on_dig_level_dirty)
	if not unlocks_changed.is_connected(_on_unlocks_autosave):
		unlocks_changed.connect(_on_unlocks_autosave)
	if BuildMode.enabled():
		call_deferred("_debug_print_save_paths")


func _debug_print_save_paths() -> void:
	var meta_global := ProjectSettings.globalize_path(META_SAVE_PATH)
	print("GameState save diagnostics:")
	print("  user_data_dir: %s" % OS.get_user_data_dir())
	print("  meta_save path: %s" % meta_global)
	print("  meta_save exists: %s" % FileAccess.file_exists(META_SAVE_PATH))


func _process(delta: float) -> void:
	if not _loading_save and not _tests_running():
		if continue_ready or last_world_seed != 0:
			_advance_day_phase(delta)
			_advance_season_clock(delta)
	if not _save_dirty or _loading_save or _tests_running():
		return
	if not continue_ready and last_world_seed == 0:
		return
	_autosave_accum += delta
	if _autosave_accum >= AUTOSAVE_INTERVAL_SEC:
		flush_save("timer")


func _advance_day_phase(delta: float) -> void:
	var next := fposmod(day_phase + delta / VisionCatalog.DAY_CYCLE_SECONDS, 1.0)
	if not is_equal_approx(next, day_phase):
		day_phase = next
		day_phase_changed.emit(day_phase)


func _advance_season_clock(delta: float) -> void:
	## Paused trees freeze GameState process when pause_mode stops; otherwise tick mid-run seasons.
	if get_tree() != null and get_tree().paused:
		return
	season_elapsed_sec += delta
	var dur := SeasonCatalog.DURATION_SEC
	if dur <= 0.0:
		return
	while season_elapsed_sec >= dur:
		season_elapsed_sec -= dur
		advance_season()
		request_save("season", false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		flush_save("quit")


func _tests_running() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	## Headless `--script res://tests/...` runs: a scripted SceneTree never writes the player's saves.
	if tree.get_script() != null:
		return true
	var h := tree.root.find_child("MechanicHarness", true, false)
	return h != null and bool(h.get("tests_running"))


func _on_crafted_autosave(_recipe_id: String) -> void:
	request_save("craft", true)


func _on_inventory_dirty() -> void:
	if not _loading_save:
		request_save("inventory", false)


func _on_dig_level_dirty(_level: int) -> void:
	if not _loading_save:
		request_save("upgrade", true)


func _on_unlocks_autosave() -> void:
	if not _loading_save:
		request_save("unlock", true)


func request_save(reason: String = "dirty", immediate: bool = false) -> void:
	if _loading_save or _tests_running():
		return
	_save_dirty = true
	if immediate:
		flush_save(reason)


func flush_save(reason: String = "manual") -> void:
	if saving_blocked or _loading_save or _tests_running():
		return
	_capture_player_position()
	_pull_world_changes_from_scene()
	save_meta()
	_save_dirty = false
	_autosave_accum = 0.0
	autosaved.emit(reason)


func _pull_world_changes_from_scene() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var world := tree.get_first_node_in_group("tile_world")
	if world != null and world.has_method("export_changes_to_state"):
		world.call("export_changes_to_state")


func can_resume_world_without_regen() -> bool:
	## Prefer loading seed + sparse changes from disk over CaveGenerator.
	var seed_v: int = world_seed if world_seed != 0 else last_world_seed
	return seed_v != 0 and not world_changes.is_empty()


func clear_world_terrain_save() -> void:
	world_changes.clear()
	world_spawn_x = 0
	world_spawn_y = 0
	world_crater_floor_y = 0
	discovery_sites = []
	logged_sites = PackedStringArray()


func scrub_legacy_access_shaft_holes() -> int:
	## Pre-0.6.14 forced a diggable 2-wide shaft at spawn_x+3/+4 from crater floor.
	var sx: int = world_spawn_x
	var fy: int = world_crater_floor_y
	var w: int = world_width_tiles
	var h: int = world_height_tiles
	if sx <= 0 or fy <= 0 or w <= 0:
		return 0
	var removed := 0
	for dx in [3, 4]:
		var x: int = posmod(sx + dx, w)
		for y in range(fy, mini(fy + 48, maxi(fy + 1, h))):
			var key := "%d,%d" % [x, y]
			if not world_changes.has(key):
				continue
			if int(world_changes[key]) != -1:
				continue
			world_changes.erase(key)
			removed += 1
	return removed


func capture_world_changes_from(chunks: ChunkWorld) -> void:
	world_changes.clear()
	if chunks == null:
		return
	for key in chunks.changes.keys():
		var c: Vector2i = key as Vector2i
		world_changes["%d,%d" % [c.x, c.y]] = int(chunks.changes[key])


func apply_world_changes_to(chunks: ChunkWorld) -> void:
	if chunks == null:
		return
	chunks.changes.clear()
	for key in world_changes.keys():
		var parts: PackedStringArray = str(key).split(",")
		if parts.size() != 2:
			continue
		chunks.changes[Vector2i(int(parts[0]), int(parts[1]))] = int(world_changes[key])


func store_world_spawn(info: Dictionary) -> void:
	world_spawn_x = int(info.get("spawn_x", world_width_tiles / 2))
	world_spawn_y = int(info.get("spawn_y", surface_y_tiles))
	world_crater_floor_y = int(info.get("crater_floor_y", world_spawn_y + 2))


func _capture_player_position() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var player := tree.get_first_node_in_group("player") as Node2D
	if player == null:
		return
	_resume_player_pos = player.global_position
	_resume_player_pos_valid = true


func take_resume_player_position(player: Node2D) -> bool:
	if player == null or not _resume_player_pos_valid:
		return false
	player.global_position = _resume_player_pos
	_resume_player_pos_valid = false
	return true


func clear_resume_player_position() -> void:
	_resume_player_pos_valid = false
	_resume_player_pos = Vector2.ZERO


static func get_state() -> GameStateStore:
	if _instance != null:
		return _instance
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		return tree.root.get_node_or_null("GameState") as GameStateStore
	return null


func _ensure_inv_defaults() -> void:
	for id in ItemCatalog.ALL:
		if not _inv.has(id):
			_inv[id] = 0


func item_count(id: String) -> int:
	return int(_inv.get(id, 0))


func add_item(id: String, amount: int = 1) -> void:
	if amount == 0 or id == "":
		return
	_ensure_inv_defaults()
	_inv[id] = maxi(0, item_count(id) + amount)
	_mirror_legacy(id)
	if amount > 0:
		discover_item(id)
	inventory_changed.emit()
	if amount > 0 and not _loading_save:
		item_gained.emit(id, amount)


func is_discovered(id: String) -> bool:
	return discovered.has(id)


func discover_item(id: String) -> void:
	if id == "" or discovered.has(id) or not ItemCatalog.DEFS.has(id):
		return
	discovered[id] = true
	if not _loading_save:
		item_discovered.emit(id)


func can_afford(costs: Dictionary) -> bool:
	for k in costs.keys():
		if item_count(str(k)) < int(costs[k]):
			return false
	return true


func spend_items(costs: Dictionary) -> bool:
	if not can_afford(costs):
		return false
	for k in costs.keys():
		add_item(str(k), -int(costs[k]))
	return true


func inventory_snapshot() -> Dictionary:
	_ensure_inv_defaults()
	return _inv.duplicate()


func shop_level(id: String) -> int:
	return int(shop_levels.get(id, 0))


func cargo_capacity() -> int:
	return CargoCatalog.capacity(shop_level(ShopCatalog.CARGO_RACK))


func cargo_ground() -> int:
	return _cargo_ground


## Credits the hold's ground will pay at the incinerator (sell price upgrades included).
func cargo_credits_pending() -> int:
	return int(round(_cargo_credits * ShopCatalog.sell_mult(self)))


func cargo_total() -> int:
	var n := CargoCatalog.ground_units(_cargo_ground)
	for k in _cargo.keys():
		n += int(_cargo[k])
	return n


func cargo_free() -> int:
	return maxi(cargo_capacity() - cargo_total(), 0)


func cargo_count(id: String) -> int:
	return int(_cargo.get(id, 0))


func cargo_snapshot() -> Dictionary:
	return _cargo.duplicate()


## Load dug material into the hold. Returns how much fit; the rest spills onto the ground
## (cargo_spilled) unless `spill` is false (a pickup being refused).
func add_cargo(id: String, amount: int = 1, spill: bool = true) -> int:
	if amount <= 0 or id == "":
		return 0
	var take := mini(amount, cargo_free())
	if take > 0:
		_cargo[id] = cargo_count(id) + take
		discover_item(id)
		cargo_changed.emit()
		if not _loading_save:
			item_gained.emit(id, take)
	if take < amount and spill and not _loading_save:
		cargo_overflow.emit(amount - take)
		cargo_spilled.emit(id, amount - take, 0.0)
	return take


## The depot burns the hold down into stock. Returns the units moved.
func deposit_cargo() -> int:
	var moved := _cargo_ground
	var credits := cargo_credits_pending()
	last_deposit_credits = credits
	_cargo_ground = 0
	_cargo_credits = 0.0
	if credits > 0:
		add_item(ItemCatalog.CREDITS, credits)
	for k in _cargo.keys():
		var n := int(_cargo[k])
		if n > 0:
			add_item(str(k), n)
			moved += n
	if moved <= 0:
		return 0
	_cargo.clear()
	cargo_changed.emit()
	cargo_deposited.emit(moved, credits)
	request_save("deposit", false)
	return moved


func clear_cargo() -> void:
	_cargo.clear()
	_cargo_ground = 0
	_cargo_credits = 0.0
	cargo_changed.emit()


func set_depot_x(x: int) -> void:
	depot_x = x
	depot_changed.emit()


func has_depot() -> bool:
	return depot_x >= 0


## Fodder blocks (dirt, stone, snow...) ride in the hold as ground; the incinerator turns them
## into credits, more the deeper their layer. CargoCatalog.GROUND_PER_UNIT blocks share one
## unit of hold; a full hold spills the block onto the ground.
func load_fodder(atlas_x: int, cell: Vector2i) -> float:
	var n := MoneyCatalog.block_value(self, atlas_x, cell)
	if n <= 0.0:
		return 0.0
	if not add_ground(1, n):
		if not _loading_save:
			cargo_overflow.emit(1)
			cargo_spilled.emit("ground", 1, n)
		return 0.0
	return n


## Whether `blocks` more fodder blocks fit.
func ground_fits(blocks: int = 1) -> bool:
	return CargoCatalog.ground_units(_cargo_ground + blocks) - CargoCatalog.ground_units(_cargo_ground) <= cargo_free()


func add_ground(blocks: int, credits: float) -> bool:
	if blocks <= 0 or not ground_fits(blocks):
		return false
	_cargo_ground += blocks
	_cargo_credits += credits
	cargo_changed.emit()
	return true


func _mirror_legacy(id: String) -> void:
	match id:
		ItemCatalog.ORE:
			ore = item_count(id)
		ItemCatalog.SCRAP:
			scrap = item_count(id)
		ItemCatalog.RATION:
			rations = item_count(id)
		ItemCatalog.FLARE:
			flares = item_count(id)


func world_size_px() -> Vector2:
	return Vector2(world_width_tiles * TILE_SIZE, world_height_tiles * TILE_SIZE)


func map_circumference_tiles() -> int:
	if map_size_preset_index >= 0 and map_size_preset_index < MAP_SIZE_PRESETS.size():
		return MAP_SIZE_PRESETS[map_size_preset_index]
	return WORLD_WIDTH_TILES


func apply_map_size_preset(preset_index: int = -1) -> int:
	if preset_index >= 0:
		map_size_preset_index = clampi(preset_index, 0, MAP_SIZE_PRESETS.size() - 1)
	debug_force_map_size = true
	world_width_tiles = map_circumference_tiles()
	return world_width_tiles


func set_map_circumference(tiles: int) -> int:
	var cs: int = 16
	world_width_tiles = maxi(cs, (maxi(tiles, cs) / cs) * cs)
	var matched: int = MAP_SIZE_PRESETS.find(world_width_tiles)
	if matched >= 0:
		map_size_preset_index = matched
	debug_force_map_size = true
	return world_width_tiles


func apply_world_size_from_tier() -> void:
	## Depth grows with unlock count; width grows mildly. world_0 stays demo-compact.
	SurfaceBiomeMap.biome_scale = world_biome_scale()
	if debug_force_map_size:
		return
	var n: int = unlocked_features.size()
	var tier_bonus: int = resource_tier * 16
	world_height_tiles = 256 + n * 48 + tier_bonus
	var base_w: int = world_size_base()
	world_width_tiles = base_w + mini(n, 8) * 64 + resource_tier * 64
	world_height_tiles = clampi(world_height_tiles, 256, 640)
	world_width_tiles = clampi(world_width_tiles, 256, maxi(1024, base_w + 512))
	var cs := 16
	world_width_tiles = maxi(cs, (world_width_tiles / cs) * cs)
	world_height_tiles = maxi(cs, (world_height_tiles / cs) * cs)


func world_size_base() -> int:
	if world_size_index < 0 or world_size_index >= WORLD_SIZES.size():
		return 256
	return int(WORLD_SIZES[world_size_index]["base"])


func world_biome_scale() -> float:
	if world_size_index < 0 or world_size_index >= WORLD_SIZES.size():
		return 1.0
	return float(WORLD_SIZES[world_size_index]["biome"])


func world_size_name() -> String:
	if world_size_index < 0 or world_size_index >= WORLD_SIZES.size():
		return "Classic"
	return str(WORLD_SIZES[world_size_index]["name"])


func has_unlock(id: String) -> bool:
	return WorldUnlockCatalog.owns(unlocked_features, id)


## Append a feature unlock if missing. Returns true when newly granted.
func grant_unlock(id: String) -> bool:
	if id.is_empty() or has_unlock(id):
		return false
	var arr: Array = Array(unlocked_features)
	arr.append(id)
	unlocked_features = PackedStringArray(arr)
	unlocks_changed.emit()
	return true


func unlocked_biome_ids() -> Array[String]:
	var out: Array[String] = []
	for id in unlocked_features:
		if WorldUnlockCatalog.is_biome(id):
			out.append(id)
	return out


func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVES_DIR, clampi(slot, 0, SLOT_COUNT - 1)]


func _ensure_saves_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVES_DIR))


func load_active_slot_index() -> void:
	if not FileAccess.file_exists(ACTIVE_PATH):
		active_slot = 0
		return
	var f := FileAccess.open(ACTIVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		active_slot = clampi(int((parsed as Dictionary).get("active_slot", 0)), 0, SLOT_COUNT - 1)


func set_active_slot(slot: int) -> void:
	active_slot = clampi(slot, 0, SLOT_COUNT - 1)
	_ensure_saves_dir()
	var f := FileAccess.open(ACTIVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"active_slot": active_slot}))


func slot_exists(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func slot_summary(slot: int) -> Dictionary:
	## Presentation-only metadata for menus; does not mutate saves.
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {"empty": true, "slot": slot, "label": "Empty", "detail": ""}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"empty": true, "slot": slot, "label": "Empty", "detail": ""}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"empty": true, "slot": slot, "label": "Empty", "detail": ""}
	var d: Dictionary = parsed
	var wl: int = int(d.get("world_level", 0))
	var seed_v: int = int(d.get("last_world_seed", 0))
	var rebirths: int = int(d.get("rebirth_count", 0))
	var dig_lv: int = 0
	var run_v: Variant = d.get("run", {})
	if typeof(run_v) == TYPE_DICTIONARY:
		dig_lv = int((run_v as Dictionary).get("dig_level", 0))
	var season := str(d.get("season_id", "")).strip_edges()
	var home := str(d.get("home_biome_id", "")).strip_edges()
	var detail_parts: PackedStringArray = []
	## Menus stay terse: home biome, plus cycle once reborn. No levels or weather.
	if not home.is_empty():
		detail_parts.append(home.capitalize())
	if rebirths > 0:
		detail_parts.append("Cycle %d" % (rebirths + 1))
	return {
		"empty": false,
		"slot": slot,
		"world_level": wl,
		"seed": seed_v,
		"rebirth_count": rebirths,
		"dig_level": dig_lv,
		"season_id": season,
		"home_biome_id": home,
		"saved_at": int(d.get("saved_at", 0)),
		"label": "Logged",
		"detail": " · ".join(detail_parts),
	}


func wrap_position(pos: Vector2) -> Vector2:
	var width := float(world_width_tiles * TILE_SIZE)
	return Vector2(fposmod(pos.x, width), pos.y)


func wrap_cell(cell: Vector2i) -> Vector2i:
	return Vector2i(posmod(cell.x, world_width_tiles), cell.y)


func nearest_virtual_cell(ref_virtual: Vector2i, canonical: Vector2i) -> Vector2i:
	var w: int = world_width_tiles
	var cx: int = posmod(canonical.x, w)
	var best_x: int = cx
	var best_d: int = absi(ref_virtual.x - cx)
	for k in range(-3, 4):
		var vx: int = cx + k * w
		var d: int = absi(ref_virtual.x - vx)
		if d < best_d:
			best_d = d
			best_x = vx
	return Vector2i(best_x, canonical.y)


func add_ore(amount: int) -> void:
	if amount == 0:
		return
	add_item(ItemCatalog.ORE, amount)
	if amount > 0 and not _loading_save:
		_credit_skill_ore(amount)


func _credit_skill_ore(amount: int) -> void:
	skill_ore_progress += amount
	var gained := 0
	while skill_ore_progress >= SKILL_ORE_PER_POINT:
		skill_ore_progress -= SKILL_ORE_PER_POINT
		gained += 1
	if gained > 0:
		skill_points += gained
		request_save("skill_point", false)


func try_spend_skill_point() -> bool:
	return try_spend_skill_points(1)


func try_spend_skill_points(n: int) -> bool:
	if n <= 0 or skill_points < n:
		return false
	skill_points -= n
	request_save("skill_spend", false)
	return true


func set_skill_allocated(ids: PackedStringArray) -> void:
	var learned := ids.size() > skill_allocated.size()
	skill_allocated = ids.duplicate()
	RunSkillCatalog.apply(self, skill_allocated)
	if hp > max_hp():
		hp = max_hp()
	if learned:
		skill_learned.emit()
	request_save("skill_alloc", true)


func clear_run_skills() -> void:
	skill_points = 0
	skill_ore_progress = 0
	skill_allocated = PackedStringArray()
	RunSkillCatalog.clear_bonuses(self)
	refresh_heat_resist()
	skill_changed.emit()


func effective_flare_seconds() -> float:
	return FLARE_SECONDS + skill_flare_bonus


func add_scrap(amount: int = 1, ore_bonus: int = 2) -> void:
	add_item(ItemCatalog.SCRAP, amount)
	if ore_bonus != 0:
		add_ore(ore_bonus)


func add_ration(amount: int = 1) -> void:
	## Stock only — activate via hotbar / use_ration.
	add_item(ItemCatalog.RATION, amount)


func add_flare(amount: int = 1) -> void:
	## Stock only — activate via hotbar / use_flare (Lamp skills still extend duration).
	add_item(ItemCatalog.FLARE, amount)


func use_flare() -> bool:
	if item_count(ItemCatalog.FLARE) < 1:
		return false
	if not spend_items({ItemCatalog.FLARE: 1}):
		return false
	flare_left = maxf(flare_left, effective_flare_seconds())
	request_save("flare", false)
	flare_lit.emit()
	return true


func max_hp() -> float:
	return maxf(HealthCatalog.MIN_MAX_HP,
		HealthCatalog.max_hp(item_count(ItemCatalog.HULL_PLATING)) + RigModCatalog.stat(self, RigModCatalog.MAX_HP))


func is_dead() -> bool:
	return hp <= 0.0


## Apply damage (already reduced by HealthSystem rules). Emits hurt / died.
func damage_player(amount: float, source: String) -> void:
	if amount <= 0.0 or hp <= 0.0:
		return
	hp = maxf(0.0, hp - amount)
	hp_changed.emit(hp, max_hp())
	player_hurt.emit(amount, source)
	if hp <= 0.0:
		player_died.emit(source)


func heal_player(amount: float) -> void:
	if amount <= 0.0 or hp <= 0.0:
		return
	var before := hp
	hp = minf(max_hp(), hp + amount)
	if hp > before:
		hp_changed.emit(hp, max_hp())
		if hp - before >= 5.0:
			player_healed.emit(hp - before)


func restore_full_hp() -> void:
	hp = max_hp()
	hp_changed.emit(hp, max_hp())


func use_ration() -> bool:
	if item_count(ItemCatalog.RATION) < 1:
		return false
	if not spend_items({ItemCatalog.RATION: 1}):
		return false
	ration_buff_left = maxf(ration_buff_left, RATION_BUFF_SECONDS)
	heal_player(HealthCatalog.RATION_HEAL)
	request_save("ration", false)
	return true


## Hotbar consumable (ConsumableCatalog): spend one, repair hull and/or start its buff.
func use_consumable(id: String) -> bool:
	if not ConsumableCatalog.has(id) or not spend_items({id: 1}):
		return false
	var heal := ConsumableCatalog.heal(id)
	if heal > 0.0:
		heal_player(heal)
	var b := ConsumableCatalog.buff(id)
	if b != "":
		buffs[b] = maxf(float(buffs.get(b, 0.0)), ConsumableCatalog.seconds(id))
	request_save("consumable", false)
	return true


func has_buff(buff_id: String) -> bool:
	return float(buffs.get(buff_id, 0.0)) > 0.0


func tick_buffs(delta: float) -> void:
	if buffs.is_empty():
		return
	for b in buffs.keys():
		var left := float(buffs[b]) - delta
		if left <= 0.0:
			buffs.erase(b)
		else:
			buffs[b] = left


func set_hotbar_slot(index: int, id: String) -> bool:
	ensure_hotbar_defaults()
	if index < 0 or index >= HotbarCatalog.SLOT_COUNT:
		return false
	var sid := HotbarCatalog.normalize_slot_id(id)
	if sid == "":
		return false
	## One slot per item: swap the old holder out.
	for i in hotbar_slots.size():
		if hotbar_slots[i] == sid:
			hotbar_slots[i] = hotbar_slots[index]
	hotbar_slots[index] = sid
	hotbar_changed.emit()
	request_save("hotbar", false)
	return true


func ensure_hotbar_defaults() -> void:
	if hotbar_slots.size() != HotbarCatalog.SLOT_COUNT:
		hotbar_slots = HotbarCatalog.default_slots()
		hotbar_changed.emit()


func hotbar_slot_id(index: int) -> String:
	ensure_hotbar_defaults()
	if index < 0 or index >= hotbar_slots.size():
		return ""
	return str(hotbar_slots[index])


func selected_hotbar_item() -> String:
	if hotbar_selected < 0:
		return ""
	return hotbar_slot_id(hotbar_selected)


func select_hotbar_slot(index: int) -> void:
	ensure_hotbar_defaults()
	if index < -1 or index >= HotbarCatalog.SLOT_COUNT:
		return
	if hotbar_selected == index:
		return
	hotbar_selected = index
	hotbar_changed.emit()


func clear_hotbar_selection() -> void:
	if hotbar_selected == -1:
		return
	hotbar_selected = -1
	hotbar_changed.emit()


func clear_survival_inventory() -> void:
	_inv[ItemCatalog.SCRAP] = 0
	_inv[ItemCatalog.RATION] = 0
	_inv[ItemCatalog.FLARE] = 0
	scrap = 0
	rations = 0
	flares = 0
	ration_buff_left = 0.0
	flare_left = 0.0
	inventory_changed.emit()


func clear_run_inventory() -> void:
	for id in ItemCatalog.ALL:
		_inv[id] = 0
	ore = 0
	scrap = 0
	rations = 0
	flares = 0
	ration_buff_left = 0.0
	flare_left = 0.0
	buffs.clear()
	_cargo.clear()
	_cargo_ground = 0
	_cargo_credits = 0.0
	shop_levels = {}
	depot_x = -1
	shop_changed.emit()
	hotbar_slots = HotbarCatalog.default_slots()
	hotbar_selected = -1
	hotbar_changed.emit()
	cargo_changed.emit()
	depot_changed.emit()
	inventory_changed.emit()


func dig_speed_multiplier() -> float:
	var m: float = 1.0 + float(dig_level) * 0.35 + meta_dig_speed_bonus
	m *= ShopCatalog.dig_speed_mult(self)
	m *= maxf(0.3, 1.0 + RigModCatalog.stat(self, RigModCatalog.DIG_SPEED))
	if ration_buff_left > 0.0:
		m *= RATION_DIG_MULT
	m *= LayerThreatCatalog.dig_factor(active_threats)
	if meta_void_affinity and current_surface_biome == SurfaceBiomeCatalog.VOIDSCAR:
		m *= 1.12
	return m


func move_speed_multiplier() -> float:
	var m: float = maxf(0.4, 1.0 + RigModCatalog.stat(self, RigModCatalog.MOVE_SPEED))
	m *= ShopCatalog.move_speed_mult(self)
	m *= LayerThreatCatalog.move_factor(active_threats)
	if meta_void_affinity and current_surface_biome == SurfaceBiomeCatalog.VOIDSCAR:
		m *= 1.08
	return m


func set_season(id: String) -> void:
	var next := SeasonCatalog.normalize(id)
	if next == season_id:
		return
	season_id = next
	season_elapsed_sec = 0.0
	season_changed.emit(season_id)


func advance_season() -> String:
	season_id = SeasonCatalog.next_after(season_id)
	season_elapsed_sec = 0.0
	season_changed.emit(season_id)
	return season_id


static func _string_list(v: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if typeof(v) == TYPE_ARRAY:
		for x in v as Array:
			out.append(str(x))
	return out


## True only the first time this world logs this site.
func mark_site_logged(key: String) -> bool:
	if key == "" or logged_sites.has(key):
		return false
	logged_sites.append(key)
	request_save("discovery", false)
	return true


## Next unread rig log index, or -1 when all are found. Marks it found.
func take_next_log() -> int:
	for i in DiscoveryCatalog.LOGS.size():
		if not found_logs.has(str(i)):
			found_logs.append(str(i))
			request_save("log", false)
			return i
	return -1


## True only the first time this slot enters the biome.
func mark_biome_seen(biome_id: String) -> bool:
	if biome_id == "" or seen_biomes.has(biome_id):
		return false
	seen_biomes.append(biome_id)
	request_save("biome", false)
	return true


func surface_biome_pool() -> Array[String]:
	return SurfaceBiomeCatalog.unlocked_pool(self)


func surface_biome_at_x(x: int) -> String:
	var seed_v: int = world_seed if world_seed != 0 else last_world_seed
	return SurfaceBiomeMap.biome_at_x(
		seed_v, x, world_width_tiles, surface_biome_pool(), world_level
	)


## Column dig-line Y (noise + biome amp). Use for Terraria-style BG / weather depth gates —
## global `surface_y_tiles` alone mis-classifies hills as underground.
func local_surface_y_at(x: int) -> int:
	var seed_v: int = world_seed if world_seed != 0 else last_world_seed
	return ChunkGenerator.surface_at(seed_v, x, surface_y_tiles, world_height_tiles)


## Local 1D climate samples for weather / FX (sibling art pass may scale precip by cold).
func surface_moisture_at_x(x: int) -> float:
	var seed_v: int = world_seed if world_seed != 0 else last_world_seed
	return SurfaceBiomeMap.moisture_at_x(
		seed_v, x, world_width_tiles, surface_biome_pool(), world_level
	)


func surface_heat_at_x(x: int) -> float:
	var seed_v: int = world_seed if world_seed != 0 else last_world_seed
	return SurfaceBiomeMap.heat_at_x(
		seed_v, x, world_width_tiles, surface_biome_pool(), world_level
	)


func surface_cold_factor_at_x(x: int) -> float:
	var seed_v: int = world_seed if world_seed != 0 else last_world_seed
	return SurfaceBiomeMap.cold_factor_at_x(
		seed_v, x, world_width_tiles, surface_biome_pool(), world_level
	)


func roll_crash_biome(seed_v: int) -> void:
	var pool := surface_biome_pool()
	crash_biome_id = SurfaceBiomeCatalog.normalize_id(
		SurfaceBiomeMap.pick_crash_biome(seed_v, pool, world_width_tiles, world_level)
	)
	home_biome_id = crash_biome_id
	SurfaceBiomeMap.clear_cache()


func refresh_heat_resist() -> void:
	heat_resist = 0.0
	if skill_heat_stub:
		heat_resist = maxf(heat_resist, 1.0)
	if has_unlock(WorldUnlockCatalog.TREE_HEAT):
		heat_resist = maxf(heat_resist, 1.0)
	if meta_heat_master:
		heat_resist = maxf(heat_resist, 1.0)


func clear_resonance_stable() -> void:
	resonance_stable_left = 0.0


func grant_core_break_rewards() -> void:
	## Called when Core Heart finishes phase 3.
	core_shards += 2
	add_item(ItemCatalog.CORE_SHARD, 2)
	if last_essence_world_level < world_level:
		world_essence += 1
		last_essence_world_level = world_level
	request_save("core_break", false)


func dig_power() -> int:
	return dig_level


func dig_tool_name() -> String:
	return WorldTiles.tool_tier_name(dig_level)


## Bench craft discount level — prestige MACHINES_2 counts as tier 2 floor.
func effective_bench_level() -> int:
	var b := MachineCatalog.clamp_bench(bench_level)
	if has_unlock(WorldUnlockCatalog.MACHINES_2):
		return maxi(b, 2)
	return b


func has_meta_permanent(perm_id: String) -> bool:
	match perm_id:
		PERM_START_PICKAXE:
			return meta_start_tool >= 1
		PERM_MINIMAP:
			return meta_minimap
		PERM_DRONE:
			return meta_drone
		PERM_HEAT_MASTER:
			return meta_heat_master
		PERM_VOID_AFFINITY:
			return meta_void_affinity
		_:
			return meta_purchased.has(perm_id)


func try_buy_meta_permanent(perm_id: String) -> Dictionary:
	var e := MetaSpendCatalog.entry_by_id(perm_id)
	if e.is_empty():
		return {"ok": false, "detail": "unknown"}
	var once := bool(e.get("once", false))
	if once and has_meta_permanent(perm_id):
		return {"ok": false, "detail": "owned"}
	if perm_id == PERM_RESOURCES and resource_tier >= 3:
		return {"ok": false, "detail": "max tier"}
	var shard_cost := int(e.get("shard_cost", 0))
	var essence_cost := int(e.get("essence_cost", 0))
	if core_shards < shard_cost or world_essence < essence_cost:
		return {"ok": false, "detail": "cannot afford"}
	core_shards -= shard_cost
	world_essence -= essence_cost
	apply_permanent(perm_id)
	if once and not meta_purchased.has(perm_id):
		meta_purchased.append(perm_id)
	request_save("meta_spend", true)
	return {"ok": true, "detail": perm_id}


func unlock_minimap() -> void:
	has_minimap = true
	unlocks_changed.emit()


func unlock_drone() -> void:
	has_drone = true
	unlocks_changed.emit()


func rebirth_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"id": PERM_START_PICKAXE, "name": "Start with Drill Mk I", "desc": "Begin runs at drill tier 1"},
		{"id": PERM_MINIMAP, "name": "Cartographer", "desc": "Minimap unlocked every run"},
		{"id": PERM_DRONE, "name": "Drone Bay", "desc": "Dig drone every run"},
		{"id": PERM_RESOURCES, "name": "Deeper Veins", "desc": "+1 resource tier (bigger map, rarer loot)"},
		{"id": PERM_SPEED, "name": "Servo Tuning", "desc": "+15% dig speed permanently"},
		{"id": PERM_HEAT_MASTER, "name": "Heat Mastery", "desc": "Immune to Magma and Core heat every run"},
		{"id": PERM_ORE_SENSE, "name": "Ore Sense", "desc": "+20% ore from digs permanently"},
		{"id": PERM_VOID_AFFINITY, "name": "Void Affinity", "desc": "Faster dig/move in Voidscar"},
	]
	out.append_array(CorePerkCatalog.options())
	return out


## True once a perk is taken (rebirth pick, shard buy, or legacy stack) for this save.
func is_rebirth_perk_taken(perm_id: String) -> bool:
	if rebirth_picks.has(perm_id) or has_meta_permanent(perm_id):
		return true
	match perm_id:
		PERM_RESOURCES:
			return resource_tier > 0
		PERM_SPEED:
			return meta_dig_speed_bonus > 0.01
		PERM_ORE_SENSE:
			return meta_ore_bonus > 0.01
		_:
			return false


## This rebirth's offer: up to REBIRTH_OFFER_SIZE random untaken perks.
## Seeded per world + rebirth so reopening the panel shows the same choices.
func rebirth_offer() -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for opt in rebirth_options():
		if not is_rebirth_perk_taken(str(opt.get("id", ""))):
			pool.append(opt)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([last_world_seed, rebirth_count, "rebirth_offer"])
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool.slice(0, REBIRTH_OFFER_SIZE)


func apply_permanent(perm_id: String) -> void:
	match perm_id:
		PERM_START_PICKAXE:
			meta_start_tool = maxi(meta_start_tool, 1)
		PERM_MINIMAP:
			meta_minimap = true
		PERM_DRONE:
			meta_drone = true
		PERM_RESOURCES:
			resource_tier = mini(resource_tier + 1, 3)
		PERM_SPEED:
			meta_dig_speed_bonus += 0.15
		PERM_HEAT_MASTER:
			meta_heat_master = true
			refresh_heat_resist()
		PERM_ORE_SENSE:
			meta_ore_bonus += 0.20
		PERM_VOID_AFFINITY:
			meta_void_affinity = true


func reset_run_from_meta() -> void:
	var prev_loading := _loading_save
	_loading_save = true
	clear_run_inventory()
	clear_run_skills()
	dig_level = meta_start_tool
	hp = max_hp()
	has_minimap = meta_minimap
	has_drone = meta_drone
	active_threats = PackedStringArray()
	clear_resonance_stable()
	refresh_heat_resist()
	SurfaceBiomeMap.clear_cache()
	clear_resume_player_position()
	unlocks_changed.emit()
	_loading_save = prev_loading
	_save_dirty = false
	_autosave_accum = 0.0
	## Prestige clears the bag — re-seed unlock bootstraps so new content stays usable.
	regrant_unlock_bootstraps()
	CorePerkCatalog.grant_run_start(self)


## Biome mats / void fragments granted on unlock survive rebirth (bag wipe otherwise softlocks T5).
func regrant_unlock_bootstraps() -> void:
	if has_unlock(WorldUnlockCatalog.MACHINES_2):
		bench_level = maxi(MachineCatalog.clamp_bench(bench_level), 2)
	## Crystal layer blocks the Core until Plasma; Plasma needs crystals, and crystal
	## tiles need Plasma. Seed enough for the Plasma craft so the run can progress.
	if has_unlock(WorldUnlockCatalog.CRYSTAL_STRATA) and dig_level < 3:
		var plasma_cost := int((Crafting.recipe_by_id("plasma").get("costs", {}) as Dictionary).get(ItemCatalog.CRYSTAL, 4))
		var need_crystal: int = plasma_cost - item_count(ItemCatalog.CRYSTAL)
		if need_crystal > 0:
			add_item(ItemCatalog.CRYSTAL, need_crystal)
	if has_unlock(WorldUnlockCatalog.VOID_STRATUM) and dig_level < 5:
		var need: int = 3 - item_count(ItemCatalog.VOID_FRAGMENT)
		if need > 0:
			add_item(ItemCatalog.VOID_FRAGMENT, need)
	if has_unlock(WorldUnlockCatalog.BIOME_CANYON) and item_count(ItemCatalog.WIND_GLASS) <= 0:
		add_item(ItemCatalog.WIND_GLASS, 1)
	if has_unlock(WorldUnlockCatalog.BIOME_ASHLAND) and item_count(ItemCatalog.EMBER_CRYSTAL) <= 0:
		add_item(ItemCatalog.EMBER_CRYSTAL, 1)
	if has_unlock(WorldUnlockCatalog.BIOME_CRYSTAL_WASTE) and item_count(ItemCatalog.RESONANCE_ORE) <= 0:
		add_item(ItemCatalog.RESONANCE_ORE, 1)
	if has_unlock(WorldUnlockCatalog.BIOME_VOIDSCAR) and item_count(ItemCatalog.VOID_FRAGMENT) <= 0:
		add_item(ItemCatalog.VOID_FRAGMENT, 1)


func roll_prestige_unlock() -> Dictionary:
	## Called after core-break eject; before prestige menu. Same save slot.
	## 1) Append one unused strata pool id immediately before Core (keep prior order).
	## 2) Separately roll a biome/machine/feature unlock from the catalog.
	world_level += 1
	var roll_seed: int = last_world_seed ^ (rebirth_count + 1) * 7919 ^ Time.get_ticks_msec()
	strata_layers = StrataLayerCatalog.sanitize(strata_layers)
	var strata_id := StrataLayerCatalog.roll_new(strata_layers, roll_seed ^ 0x51A7A)
	last_strata_layer_id = strata_id
	if strata_id != "":
		strata_layers = StrataLayerCatalog.append_layer(strata_layers, strata_id)
		var linked := StrataLayerCatalog.linked_unlock(strata_id)
		if linked != "" and not has_unlock(linked):
			var link_arr: Array = Array(unlocked_features)
			link_arr.append(linked)
			unlocked_features = PackedStringArray(link_arr)
			if linked == WorldUnlockCatalog.TREE_HEAT:
				refresh_heat_resist()
	var id := WorldUnlockCatalog.roll_new(unlocked_features, roll_seed)
	last_unlock_id = id
	if id != "":
		var arr: Array = Array(unlocked_features)
		arr.append(id)
		unlocked_features = PackedStringArray(arr)
		## Soft-map catalog stubs onto existing systems when rolled.
		if id == WorldUnlockCatalog.INVENTION_DRONE:
			meta_drone = true
		elif id == WorldUnlockCatalog.PERM_CARTOGRAPHER:
			meta_minimap = true
		elif id == WorldUnlockCatalog.TREE_HEAT:
			refresh_heat_resist()
		## Run items: applied after rebirth bag wipe via regrant_unlock_bootstraps().
	regrant_unlock_bootstraps()
	var entry := WorldUnlockCatalog.entry_by_id(id)
	if entry.is_empty() and id == "":
		entry = {"id": "", "name": "No new unlocks", "desc": "Every feature is already unlocked."}
	var strata_name := StrataLayerCatalog.display_name(strata_id) if strata_id != "" else ""
	var strata_desc := StrataLayerCatalog.description(strata_id) if strata_id != "" else ""
	## Prefer strata blurb when catalog exhausted; otherwise keep catalog as primary id.
	var info := {
		"id": id if id != "" else strata_id,
		"name": str(entry.get("name", id)) if id != "" else strata_name,
		"desc": str(entry.get("desc", "")) if id != "" else strata_desc,
		"strata_layer": strata_id,
		"strata_name": strata_name,
		"strata_desc": strata_desc,
		"strata_layers": Array(strata_layers),
		"world_level": world_level,
		"core_shards": core_shards,
		"world_essence": world_essence,
	}
	prestige_unlock_gained.emit(info)
	flush_save("prestige_unlock")
	return info


func perform_rebirth(perm_id: String) -> Dictionary:
	if perm_id != "" and not is_rebirth_perk_taken(perm_id):
		apply_permanent(perm_id)
		rebirth_picks.append(perm_id)
	rebirth_count += 1
	debug_force_map_size = false
	reset_run_from_meta()
	apply_world_size_from_tier()
	world_seed = 0
	clear_world_terrain_save()
	var new_season := advance_season()
	flush_save("rebirth")
	var info := {
		"rebirth_count": rebirth_count,
		"resource_tier": resource_tier,
		"world_level": world_level,
		"permanent": perm_id,
		"last_unlock": last_unlock_id,
		"season": new_season,
		"width": world_width_tiles,
		"height": world_height_tiles,
	}
	rebirth_completed.emit(info)
	return info


func _build_save_dict() -> Dictionary:
	_ensure_inv_defaults()
	var inv_out: Dictionary = {}
	for id in ItemCatalog.ALL:
		inv_out[id] = item_count(id)
	var data := {
		"save_version": SAVE_VERSION,
		"world_level": world_level,
		"unlocked_features": Array(unlocked_features),
		"strata_layers": Array(StrataLayerCatalog.sanitize(strata_layers)),
		"last_unlock_id": last_unlock_id,
		"last_strata_layer_id": last_strata_layer_id,
		"rebirth_count": rebirth_count,
		"resource_tier": resource_tier,
		"meta_start_tool": meta_start_tool,
		"meta_minimap": meta_minimap,
		"meta_drone": meta_drone,
		"meta_dig_speed_bonus": meta_dig_speed_bonus,
		"meta_heat_master": meta_heat_master,
		"meta_ore_bonus": meta_ore_bonus,
		"meta_void_affinity": meta_void_affinity,
		"meta_purchased": Array(meta_purchased),
		"rebirth_picks": Array(rebirth_picks),
		"bench_level": MachineCatalog.clamp_bench(bench_level),
		"last_world_seed": last_world_seed,
		"world_size_index": world_size_index,
		"continue_ready": continue_ready,
		"world_changes": world_changes.duplicate(),
		"world_spawn_x": world_spawn_x,
		"world_spawn_y": world_spawn_y,
		"world_crater_floor_y": world_crater_floor_y,
		"discovery_sites": discovery_sites.duplicate(true),
		"logged_sites": Array(logged_sites),
		"found_logs": Array(found_logs),
		"home_biome_id": SurfaceBiomeCatalog.normalize_id(home_biome_id),
		"crash_biome_id": SurfaceBiomeCatalog.normalize_id(crash_biome_id),
		"core_shards": core_shards,
		"world_essence": world_essence,
		"last_essence_world_level": last_essence_world_level,
		"season_id": SeasonCatalog.normalize(season_id),
		"season_elapsed_sec": season_elapsed_sec,
		"discovered_items": _sorted_discovered(),
		"seen_biomes": Array(seen_biomes),
		"saved_at": Time.get_unix_time_from_system(),
		"run": {
			"dig_level": dig_level,
			"hp": hp,
			"has_minimap": has_minimap,
			"has_drone": has_drone,
			"inventory": inv_out,
			"skill_points": skill_points,
			"skill_ore_progress": skill_ore_progress,
			"skill_allocated": Array(skill_allocated),
			"flare_left": flare_left,
			"ration_buff_left": ration_buff_left,
			"buffs": buffs.duplicate(),
			"day_phase": day_phase,
			"hotbar_slots": Array(hotbar_slots),
			"hotbar_selected": hotbar_selected,
			"cargo": _cargo.duplicate(),
			"cargo_ground": _cargo_ground,
			"cargo_credits": _cargo_credits,
			"shop_levels": shop_levels.duplicate(),
			"depot_x": depot_x,
		},
	}
	if _resume_player_pos_valid:
		(data["run"] as Dictionary)["player_x"] = _resume_player_pos.x
		(data["run"] as Dictionary)["player_y"] = _resume_player_pos.y
	return data


func _sorted_discovered() -> Array:
	var out: Array = discovered.keys()
	out.sort()
	return out


func save_meta() -> void:
	## Writes the active slot (manual save and autosave share this path).
	save_slot(active_slot)


func save_slot(slot: int) -> void:
	_ensure_saves_dir()
	var path := slot_path(slot)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error(
			"GameState: could not write save '%s' (error %d)"
			% [ProjectSettings.globalize_path(path), FileAccess.get_open_error()]
		)
		return
	f.store_string(JSON.stringify(_build_save_dict()))
	if slot == active_slot:
		set_active_slot(slot)


func load_slot(slot: int) -> bool:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	_apply_save_dict(parsed as Dictionary)
	active_slot = clampi(slot, 0, SLOT_COUNT - 1)
	return true


func _migrate_save_dict(data: Dictionary) -> Dictionary:
	## Ladder for slot JSON. Preserves compatibility when `save_version` is absent.
	var v: int = int(data.get("save_version", 0))
	if v < 1:
		## Pre-schema slots (0.6.43 and earlier): no field renames required.
		v = 1
	if v < 2:
		## 0.6.57: persist ordered dig strata; migrate from unlocks / world_level.
		var feats_raw: Variant = data.get("unlocked_features", [])
		var feats := PackedStringArray()
		if typeof(feats_raw) == TYPE_ARRAY:
			for x in feats_raw as Array:
				feats.append(WorldUnlockCatalog.normalize_id(str(x)))
		data["strata_layers"] = Array(
			StrataLayerCatalog.migrate_from_save(
				data.get("strata_layers", null), feats, int(data.get("world_level", 0))
			)
		)
		if not data.has("last_strata_layer_id"):
			data["last_strata_layer_id"] = ""
		v = 2
	if v < 3:
		## 0.7.14: recipe discovery. Older saves discover what the bag already holds on load.
		if not data.has("discovered_items"):
			data["discovered_items"] = []
		v = 3
	data["save_version"] = v
	return data


func _apply_save_dict(data: Dictionary) -> void:
	_loading_save = true
	data = _migrate_save_dict(data)
	world_level = int(data.get("world_level", 0))
	var feats: Variant = data.get("unlocked_features", [])
	unlocked_features = PackedStringArray()
	if typeof(feats) == TYPE_ARRAY:
		var seen: Dictionary = {}
		for x in feats as Array:
			var id := WorldUnlockCatalog.normalize_id(str(x))
			if id == "" or seen.has(id):
				continue
			seen[id] = true
			unlocked_features.append(id)
	strata_layers = StrataLayerCatalog.migrate_from_save(
		data.get("strata_layers", null), unlocked_features, world_level
	)
	## Ensure craft bridges for layers already in the stack.
	for layer_id in strata_layers:
		var linked := StrataLayerCatalog.linked_unlock(str(layer_id))
		if linked != "" and not has_unlock(linked):
			var link_arr: Array = Array(unlocked_features)
			link_arr.append(linked)
			unlocked_features = PackedStringArray(link_arr)
	last_unlock_id = WorldUnlockCatalog.normalize_id(str(data.get("last_unlock_id", "")))
	last_strata_layer_id = StrataLayerCatalog.normalize_id(str(data.get("last_strata_layer_id", "")))
	rebirth_count = int(data.get("rebirth_count", 0))
	resource_tier = clampi(int(data.get("resource_tier", 0)), 0, 3)
	meta_start_tool = int(data.get("meta_start_tool", 0))
	meta_minimap = bool(data.get("meta_minimap", false))
	meta_drone = bool(data.get("meta_drone", false))
	meta_dig_speed_bonus = float(data.get("meta_dig_speed_bonus", 0.0))
	meta_heat_master = bool(data.get("meta_heat_master", false))
	meta_ore_bonus = float(data.get("meta_ore_bonus", 0.0))
	meta_void_affinity = bool(data.get("meta_void_affinity", false))
	meta_purchased = PackedStringArray()
	var mp: Variant = data.get("meta_purchased", [])
	if typeof(mp) == TYPE_ARRAY:
		for x in mp as Array:
			var pid := str(x).strip_edges()
			if pid != "" and not meta_purchased.has(pid):
				meta_purchased.append(pid)
	rebirth_picks = PackedStringArray()
	var rp: Variant = data.get("rebirth_picks", [])
	if typeof(rp) == TYPE_ARRAY:
		for x in rp as Array:
			var rid := str(x).strip_edges()
			if rid != "" and not rebirth_picks.has(rid):
				rebirth_picks.append(rid)
	bench_level = MachineCatalog.clamp_bench(int(data.get("bench_level", 0)))
	last_world_seed = int(data.get("last_world_seed", 0))
	world_size_index = clampi(int(data.get("world_size_index", -1)), -1, WORLD_SIZES.size() - 1)
	continue_ready = bool(data.get("continue_ready", last_world_seed != 0 or rebirth_count > 0))
	world_changes = {}
	var wc: Variant = data.get("world_changes", {})
	if typeof(wc) == TYPE_DICTIONARY:
		for k in (wc as Dictionary).keys():
			world_changes[str(k)] = int((wc as Dictionary)[k])
	world_spawn_x = int(data.get("world_spawn_x", 0))
	world_spawn_y = int(data.get("world_spawn_y", 0))
	home_biome_id = SurfaceBiomeCatalog.normalize_id(
		str(data.get("home_biome_id", SurfaceBiomeCatalog.FOREST))
	)
	crash_biome_id = SurfaceBiomeCatalog.normalize_id(
		str(data.get("crash_biome_id", home_biome_id))
	)
	if home_biome_id == "":
		home_biome_id = SurfaceBiomeCatalog.FOREST
	if crash_biome_id == "":
		crash_biome_id = home_biome_id
	current_surface_biome = home_biome_id
	SurfaceBiomeMap.clear_cache()
	world_crater_floor_y = int(data.get("world_crater_floor_y", 0))
	var ds: Variant = data.get("discovery_sites", [])
	discovery_sites = (ds as Array).duplicate(true) if typeof(ds) == TYPE_ARRAY else []
	logged_sites = _string_list(data.get("logged_sites", []))
	found_logs = _string_list(data.get("found_logs", []))
	core_shards = int(data.get("core_shards", 0))
	world_essence = int(data.get("world_essence", 0))
	last_essence_world_level = int(data.get("last_essence_world_level", -1))
	season_id = SeasonCatalog.normalize(str(data.get("season_id", SeasonCatalog.BLOOM)))
	season_elapsed_sec = maxf(0.0, float(data.get("season_elapsed_sec", 0.0)))
	discovered = {}
	var disc: Variant = data.get("discovered_items", [])
	if typeof(disc) == TYPE_ARRAY:
		for x in disc as Array:
			discover_item(str(x))
	seen_biomes = PackedStringArray()
	var sb: Variant = data.get("seen_biomes", [])
	if typeof(sb) == TYPE_ARRAY:
		for x in sb as Array:
			seen_biomes.append(str(x))
	_apply_run_save(data.get("run", {}))
	var scrubbed_shaft := scrub_legacy_access_shaft_holes()
	_loading_save = false
	_autosave_accum = 0.0
	_save_dirty = false
	if scrubbed_shaft > 0:
		flush_save("scrub_access_shaft")


func load_meta() -> void:
	## Compatibility: load active slot (or legacy file via migrate).
	load_slot(active_slot)


func _migrate_legacy_meta_if_needed() -> void:
	_ensure_saves_dir()
	if FileAccess.file_exists(slot_path(0)):
		return
	if not FileAccess.file_exists(META_SAVE_PATH):
		return
	var f := FileAccess.open(META_SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	if not data.has("world_level"):
		data["world_level"] = 0
	if not data.has("unlocked_features"):
		data["unlocked_features"] = []
	var out := FileAccess.open(slot_path(0), FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(data))
	set_active_slot(0)


func _apply_run_save(run: Variant) -> void:
	if typeof(run) != TYPE_DICTIONARY or (run as Dictionary).is_empty():
		## Legacy save: meta only — start run from permanents.
		clear_run_inventory()
		clear_run_skills()
		dig_level = meta_start_tool
		has_minimap = meta_minimap
		has_drone = meta_drone
		clear_resume_player_position()
		unlocks_changed.emit()
		return
	var r: Dictionary = run
	clear_run_inventory()
	var inv: Variant = r.get("inventory", {})
	if typeof(inv) == TYPE_DICTIONARY:
		for k in (inv as Dictionary).keys():
			var n: int = int((inv as Dictionary)[k])
			## Cut items (fish, kits, repair/smelter kits…) load as nothing.
			if n != 0 and ItemCatalog.ALL.has(str(k)):
				add_item(str(k), n)
	var cg: Variant = r.get("cargo", {})
	if typeof(cg) == TYPE_DICTIONARY:
		for k in (cg as Dictionary).keys():
			var cn: int = int((cg as Dictionary)[k])
			if cn > 0 and ItemCatalog.ALL.has(str(k)):
				_cargo[str(k)] = cn
	_cargo_ground = maxi(int(r.get("cargo_ground", 0)), 0)
	_cargo_credits = maxf(float(r.get("cargo_credits", 0.0)), 0.0)
	shop_levels = {}
	var sl: Variant = r.get("shop_levels", {})
	if typeof(sl) == TYPE_DICTIONARY:
		for k in (sl as Dictionary).keys():
			if ShopCatalog.has_level_item(str(k)):
				shop_levels[str(k)] = clampi(int((sl as Dictionary)[k]), 0, ShopCatalog.max_level(str(k)))
	shop_changed.emit()
	depot_x = int(r.get("depot_x", -1))
	cargo_changed.emit()
	depot_changed.emit()
	dig_level = int(r.get("dig_level", meta_start_tool))
	has_minimap = bool(r.get("has_minimap", meta_minimap))
	has_drone = bool(r.get("has_drone", meta_drone))
	hp = clampf(float(r.get("hp", max_hp())), 1.0, max_hp())
	skill_points = int(r.get("skill_points", 0))
	skill_ore_progress = int(r.get("skill_ore_progress", 0))
	skill_allocated = PackedStringArray()
	var sk: Variant = r.get("skill_allocated", [])
	if typeof(sk) == TYPE_ARRAY:
		for x in sk as Array:
			var sid := str(x)
			if sid != "" and not skill_allocated.has(sid):
				skill_allocated.append(sid)
	RunSkillCatalog.apply(self, skill_allocated)
	refresh_heat_resist()
	flare_left = float(r.get("flare_left", 0.0))
	ration_buff_left = float(r.get("ration_buff_left", ration_buff_left))
	buffs = {}
	var bf: Variant = r.get("buffs", {})
	if typeof(bf) == TYPE_DICTIONARY:
		for k in (bf as Dictionary).keys():
			if RigModCatalog.BUFFS.has(str(k)) and float((bf as Dictionary)[k]) > 0.0:
				buffs[str(k)] = float((bf as Dictionary)[k])
	day_phase = fposmod(float(r.get("day_phase", 0.28)), 1.0)
	hotbar_slots = PackedStringArray()
	var hb: Variant = r.get("hotbar_slots", [])
	if typeof(hb) == TYPE_ARRAY:
		for x in hb as Array:
			hotbar_slots.append(HotbarCatalog.normalize_slot_id(str(x)))
	while hotbar_slots.size() < HotbarCatalog.SLOT_COUNT:
		var defaults := HotbarCatalog.default_slots()
		hotbar_slots.append(defaults[hotbar_slots.size()])
	if hotbar_slots.size() > HotbarCatalog.SLOT_COUNT:
		hotbar_slots.resize(HotbarCatalog.SLOT_COUNT)
	hotbar_selected = clampi(int(r.get("hotbar_selected", -1)), -1, HotbarCatalog.SLOT_COUNT - 1)
	hotbar_changed.emit()
	if r.has("player_x") and r.has("player_y"):
		_resume_player_pos = Vector2(float(r["player_x"]), float(r["player_y"]))
		_resume_player_pos_valid = true
	else:
		clear_resume_player_position()
	unlocks_changed.emit()


func can_continue() -> bool:
	return slot_exists(active_slot) and continue_ready and last_world_seed != 0


func begin_new_game(slot: int = -1) -> void:
	## Fresh world_0 in a slot (overwrites). Crash intro plays.
	if slot < 0:
		slot = active_slot
	set_active_slot(slot)
	_loading_save = true
	world_size_index = clampi(pending_world_size, 0, WORLD_SIZES.size() - 1)
	world_level = 0
	unlocked_features = PackedStringArray()
	strata_layers = StrataLayerCatalog.default_layers()
	last_unlock_id = ""
	last_strata_layer_id = ""
	rebirth_count = 0
	resource_tier = 0
	meta_start_tool = 0
	meta_minimap = false
	meta_drone = false
	meta_dig_speed_bonus = 0.0
	meta_heat_master = false
	meta_ore_bonus = 0.0
	meta_void_affinity = false
	meta_purchased = PackedStringArray()
	rebirth_picks = PackedStringArray()
	bench_level = 0
	found_logs = PackedStringArray()
	discovered = {}
	seen_biomes = PackedStringArray()
	core_shards = 0
	world_essence = 0
	last_essence_world_level = -1
	last_world_seed = 0
	continue_ready = false
	debug_force_map_size = false
	clear_world_terrain_save()
	WorldCache.clear_generation_and_chunks()
	_loading_save = false
	skip_crash_intro = false
	world_seed = 0
	reset_run_from_meta()
	apply_world_size_from_tier()
	flush_save("new_game")


func continue_game() -> void:
	## Resume active slot; skip crash intro.
	skip_crash_intro = true
	load_active_slot_index()
	load_slot(active_slot)
	if last_world_seed != 0:
		world_seed = last_world_seed
	apply_world_size_from_tier()


func load_game_slot(slot: int) -> bool:
	if not load_slot(slot):
		return false
	set_active_slot(slot)
	skip_crash_intro = true
	if last_world_seed != 0:
		world_seed = last_world_seed
	apply_world_size_from_tier()
	return true


func notify_world_regenerated(info: Dictionary) -> void:
	var s: int = int(info.get("seed", world_seed))
	if s != 0:
		last_world_seed = s
		world_seed = s
	store_world_spawn(info)
	continue_ready = true
	flush_save("world")
	world_regenerated.emit(info)


func notify_world_resumed(info: Dictionary) -> void:
	## Same listeners as regen, but terrain came from disk (no CaveGenerator).
	var s: int = int(info.get("seed", world_seed))
	if s != 0:
		last_world_seed = s
		world_seed = s
	store_world_spawn(info)
	continue_ready = true
	world_regenerated.emit(info)


## cell_y: row of the dug cell (layer-specific drops); -1 = unknown.
func grant_dig_loot(atlas_x: int, ore_gained: int, cell_y: int = -1) -> void:
	if ore_gained > 0:
		var ore_m := maxf(skill_ore_mult, 0.01) * (
			1.0 + meta_ore_bonus + RigModCatalog.stat(self, RigModCatalog.ORE_YIELD)
		)
		## Deeper = richer (HazardCatalog: danger and reward both scale with depth).
		if cell_y >= 0:
			ore_m *= HazardCatalog.ore_mult(HazardCatalog.depth_frac(cell_y, surface_y_tiles, world_height_tiles))
		var scaled: int = maxi(1, int(round(float(ore_gained) * ore_m)))
		_dig_gain(ItemCatalog.ORE, scaled)
		if not _loading_save:
			_credit_skill_ore(scaled)
	if atlas_x == WorldTiles.SCAFFOLD:
		add_item(ItemCatalog.SCAFFOLD, 1)
		return ## Placed block: refund only, no biome drops
	var tile_item := DigLootCatalog.tile_item(atlas_x)
	if tile_item != "":
		_dig_gain(tile_item, 1)
	if atlas_x == WorldTiles.VOID and meta_void_affinity and randf() < 0.25:
		_dig_gain(ItemCatalog.VOID_FRAGMENT, 1)
	for drop in DigLootCatalog.roll_bonus_drops(atlas_x):
		_dig_gain(str(drop.get("id", "")), int(drop.get("amount", 0)))
	## Soft/stone digs: unique + secondary mats from BiomeResourceCatalog.
	var luck := RigModCatalog.stat(self, RigModCatalog.LOOT_LUCK)
	## Starter surface veins: the biome's material.
	for drop in SurfaceVeinCatalog.roll(atlas_x, current_surface_biome, luck):
		_dig_gain(str(drop.get("id", "")), int(drop.get("amount", 0)))
	for drop in DigLootCatalog.roll_biome_drops(current_surface_biome, atlas_x, luck):
		_dig_gain(str(drop.get("id", "")), int(drop.get("amount", 0)))
	## Block / layer / weather materials (MaterialDropCatalog).
	var layer_id := WorldTiles.layer_id_for_cell_y(cell_y, surface_y_tiles) if cell_y >= 0 else ""
	for drop in MaterialDropCatalog.roll(atlas_x, current_surface_biome, layer_id, current_weather, luck):
		_dig_gain(str(drop.get("id", "")), int(drop.get("amount", 0)))


## Dug material goes to the cargo hold, not the stock. Credits and refunds skip it.
func _dig_gain(id: String, amount: int) -> void:
	if id == "" or amount <= 0:
		return
	add_cargo(id, amount)
