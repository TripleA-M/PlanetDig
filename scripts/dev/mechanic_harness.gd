extends Node
class_name MechanicHarness
## Agent + human test hooks for every Phase-1 mechanic.
## From Godot AI: editor_manage game_eval → get_node("/Main/MechanicHarness").run_all()

signal checks_finished(report: Dictionary)

@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var player_path: NodePath = NodePath("../Player")
@export var ground_path: NodePath = NodePath("../World/Ground")
@export var background_path: NodePath = NodePath("../DepthBackground")
@export var world_path: NodePath = NodePath("../World")
@export var enable_cheat_keys: bool = true

var _dig: DigSystem
var _player: CharacterBody2D
var _ground: TileMapLayer
var _bg: Node
var _world: Node
var _panel: CanvasLayer
var _log_label: Label
var _visible_debug: bool = false
var _last_report: Dictionary = {}
var tests_running: bool = false


func _ready() -> void:
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_player = get_node_or_null(player_path) as CharacterBody2D
	_ground = get_node_or_null(ground_path) as TileMapLayer
	_bg = get_node_or_null(background_path)
	_world = get_node_or_null(world_path)
	add_to_group("mechanic_harness")


## Build mode cheat keys (BuildMode.enabled(), toggled live from Pause → Settings).
## Shift + key = the second cheat on that key.
func _unhandled_input(event: InputEvent) -> void:
	if not enable_cheat_keys or not BuildMode.enabled():
		return
	if _panel == null:
		_build_debug_ui()
	if event is InputEventKey and event.pressed and not event.echo:
		if (event.shift_pressed or Input.is_key_pressed(KEY_SHIFT)) and _shift_cheat(event.keycode):
			get_viewport().set_input_as_handled()
			return
		if (event.ctrl_pressed or Input.is_key_pressed(KEY_CTRL)) and _ctrl_cheat(event.keycode):
			get_viewport().set_input_as_handled()
			return
		match event.keycode:
			KEY_F1:
				_toggle_debug()
				get_viewport().set_input_as_handled()
			KEY_F2:
				cheat_add_ore(10)
				_flash("Cheat: +10 ore")
				get_viewport().set_input_as_handled()
			KEY_F3:
				cheat_set_dig_level(GameStateStore.get_state().dig_level + 1)
				_flash("Cheat: dig lv %d" % GameStateStore.get_state().dig_level)
				get_viewport().set_input_as_handled()
			KEY_F4:
				cheat_teleport_band(int(WorldTiles.DepthBand.CRYSTAL))
				_flash("Cheat: teleport Crystal")
				get_viewport().set_input_as_handled()
			KEY_F5:
				cheat_rig_kit()
				_flash("Cheat: rig kit (scaffold, beacon, jets, plating)")
				get_viewport().set_input_as_handled()
			KEY_F6:
				var report := run_all()
				_flash("Checks: %d pass / %d fail" % [report.get("passed", 0), report.get("failed", 0)])
				get_viewport().set_input_as_handled()
			KEY_F7:
				cheat_teleport_home()
				_flash("Cheat: teleport to crash site")
				get_viewport().set_input_as_handled()
			KEY_F8:
				cheat_teleport_band(int(WorldTiles.DepthBand.STONE))
				_flash("Cheat: teleport Stone")
				get_viewport().set_input_as_handled()
			KEY_F12:
				cheat_teleport_core_zone()
				_flash("Cheat: teleport Core heat zone")
				get_viewport().set_input_as_handled()
			KEY_F9:
				var info := cheat_new_world()
				_flash("New map seed=%s" % str(info.get("seed", "?")))
				get_viewport().set_input_as_handled()
			KEY_QUOTELEFT: # `
				_toggle_debug()
				get_viewport().set_input_as_handled()


## --- Public API for agents (game_eval) ---------------------------------

func snapshot() -> Dictionary:
	var state := GameStateStore.get_state()
	var pos := _player.global_position if _player else Vector2.ZERO
	var band := WorldTiles.depth_band_for_world_y(pos.y)
	var style := ""
	if _bg != null and _bg.get("_theme_a") != null:
		var theme: Dictionary = _bg.get("_theme_a")
		style = str(theme.get("style", ""))
	return {
		"ore": state.ore,
		"scrap": state.scrap,
		"rations": state.rations,
		"flares": state.flares,
		"dig_level": state.dig_level,
		"dig_power": state.dig_power(),
		"dig_speed": state.dig_speed_multiplier(),
		"cargo": state.cargo_total(),
		"player": {"x": pos.x, "y": pos.y},
		"on_floor": _player.is_on_floor() if _player else false,
		"band": int(band),
		"bg_style": style,
		"world_w": state.world_width_tiles,
		"world_h": state.world_height_tiles,
		"seed": state.world_seed,
		"tile": GameStateStore.TILE_SIZE,
	}


func last_report() -> Dictionary:
	return _last_report


func _shift_cheat(key: Key) -> bool:
	var state := GameStateStore.get_state()
	match key:
		KEY_F2:
			cheat_all_resources(50)
			_flash("Cheat: +50 of every resource")
		KEY_F3:
			state.skill_points += 5
			state.skill_points_changed.emit(state.skill_points)
			_flash("Cheat: +5 SP")
		KEY_F5:
			state.bench_level = MachineCatalog.clamp_bench(state.bench_level + 1)
			state.crafted.emit("bench_upgrade")
			_flash("Cheat: %s" % MachineCatalog.display_bench(state.bench_level))
		KEY_F7:
			var id := cheat_next_unlock()
			_flash("Cheat: unlock %s" % (id if id != "" else "(all owned)"))
		KEY_F9:
			state.rebirth_count += 1
			state.inventory_changed.emit()
			_flash("Cheat: rebirths = %d (no world change)" % state.rebirth_count)
		KEY_F4:
			HealthSystem.god_mode = not HealthSystem.god_mode
			_flash("Cheat: god mode %s" % ("ON" if HealthSystem.god_mode else "OFF"))
		KEY_F6:
			var was_god := HealthSystem.god_mode
			HealthSystem.god_mode = false
			state.damage_player(25.0, "test")
			HealthSystem.god_mode = was_god
			_flash("Cheat: hull -25")
		KEY_F12:
			state.hp = state.max_hp()
			state.active_threats = PackedStringArray()
			_flash("Cheat: hull full, threats cleared")
		_:
			return false
	return true


var _ruin_cycle: int = 0
var _landmark_cycle: int = 0


## Ctrl+R/V/J/L: drop a ruin or vault beside the rig, make a mother lode, visit landmarks.
func _discovery_cheat(key: Key, pc: Vector2i) -> void:
	var g: WorldGrid = get_node("../World").call("get_grid")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var st := GameStateStore.get_state()
	match key:
		KEY_R:
			var kind: String = DiscoveryCatalog.RUIN_KINDS[_ruin_cycle % DiscoveryCatalog.RUIN_KINDS.size()]
			_ruin_cycle += 1
			var size := DiscoveryPlanner._ruin_size(kind, rng)
			DiscoveryPlanner.build_ruin(g, rng, kind, pc.x + 2, pc.y - size.y + 1, size.x, size.y, 0.05)
			if kind == DiscoveryCatalog.RUIN_EFFIGY:
				st.discovery_sites.append(DiscoveryPlanner._site("ruin", kind, pc.x + 2, pc.y - size.y + 1, size.x, size.y, st.world_width_tiles))
			_flash("Cheat: ruin %s" % kind)
		KEY_V:
			var x0 := pc.x + 2
			var y0 := pc.y - DiscoveryCatalog.VAULT_H + 1
			DiscoveryPlanner.build_vault(g, rng, x0, y0)
			st.discovery_sites.append(DiscoveryPlanner._site("vault", "vault", x0, y0, DiscoveryCatalog.VAULT_W, DiscoveryCatalog.VAULT_H, st.world_width_tiles))
			st.add_item(ItemCatalog.VAULT_KEY, 1)
			_flash("Cheat: vault + 1 Vault Key")
		KEY_J:
			var c := pc + Vector2i(1, 0)
			g.set_atlas(c.x, c.y, WorldTiles.MINERAL)
			var ds := get_tree().get_first_node_in_group("discovery_system") as DiscoverySystem
			if ds != null:
				ds.forced_jackpots[st.wrap_cell(c)] = true
			_flash("Cheat: mother lode right of the rig")
		KEY_L:
			var marks: Array = []
			for s in st.discovery_sites:
				if str(s.get("kind", "")) == "landmark":
					marks.append(s)
			if marks.is_empty():
				_flash("Cheat: no landmarks in this world")
				return
			var m: Dictionary = marks[_landmark_cycle % marks.size()]
			_landmark_cycle += 1
			var x := int(m.get("x", 0))
			var top := mini(int(m.get("y", 0)) - 8, st.local_surface_y_at(x) - 10)
			_player.global_position = _dig.cell_world_center(Vector2i(x + 3, top))
			_flash("Cheat: landmark %s" % DiscoveryCatalog.landmark_name(str(m.get("id", ""))))


## Ctrl + key: hazard / event triggers for testing new features.
func _ctrl_cheat(key: Key) -> bool:
	var hz := get_tree().get_first_node_in_group("hazard_system") as HazardSystem
	if hz == null or _dig == null or _player == null:
		return false
	var pc := _dig.cell_at_world(_player.global_position)
	match key:
		KEY_F2:
			hz.spawn_gas(_player.global_position + Vector2(24, 0))
			_flash("Cheat: gas cloud")
		KEY_F3:
			var c := pc + Vector2i(3, -2)
			var g := _grid()
			if g != null:
				g.dig_out(c)
				_ground.erase_cell(c)
			hz.release_lava(c, 10)
			_flash("Cheat: lava pocket")
		KEY_F4:
			hz.start_crumble(pc + Vector2i(0, 1))
			_flash("Cheat: crumble ground")
		KEY_B, KEY_M, KEY_N:
			var cs := get_tree().get_first_node_in_group("creature_system") as CreatureSystem
			if cs != null:
				var kind: String = {KEY_B: CreatureCatalog.BORER, KEY_M: CreatureCatalog.MITE, KEY_N: CreatureCatalog.FLITTER}[key]
				var at := _player.global_position + Vector2(40, -8 if kind == CreatureCatalog.FLITTER else 0)
				cs.spawn(kind, at)
				_flash("Cheat: spawn %s" % kind)
		KEY_R, KEY_V, KEY_J, KEY_L:
			_discovery_cheat(key, pc)
		KEY_E, KEY_T, KEY_Y:
			var es := get_tree().get_first_node_in_group("event_system") as EventSystem
			var kind := {KEY_E: EventCatalog.METEOR, KEY_T: EventCatalog.STORM, KEY_Y: EventCatalog.TRADER}[key] as String
			if es != null and es.trigger(kind):
				_flash("Cheat: event %s" % kind)
			else:
				_flash("Cheat: %s already running" % kind)
		KEY_U:
			GameStateStore.get_state().skill_points += 10
			_flash("Cheat: +10 SP")
		KEY_I:
			var st2 := GameStateStore.get_state()
			var offer := st2.rebirth_offer()
			if offer.is_empty():
				_flash("Cheat: every Core perk taken")
			else:
				var pid := str(offer[0]["id"])
				st2.apply_permanent(pid)
				st2.rebirth_picks.append(pid)
				st2.skill_changed.emit()
				_flash("Cheat: Core perk %s" % str(offer[0]["name"]))
		KEY_K:
			var cs2 := get_tree().get_first_node_in_group("creature_system") as CreatureSystem
			if cs2 != null:
				cs2.clear_all()
				cs2.spawning_enabled = not cs2.spawning_enabled
				_flash("Cheat: creatures cleared, natural spawns %s" % ("ON" if cs2.spawning_enabled else "OFF"))
		KEY_F5:
			var fall = get_tree().get_first_node_in_group("falling_blocks")
			var g2 := _grid()
			if fall != null and g2 != null:
				for dx in [-1, 0, 1]:
					var top := pc + Vector2i(dx, -4)
					g2.set_atlas_cell(top, WorldTiles.SAND)
					_ground.set_cell(top, WorldTiles.paint_source_id(WorldTiles.SAND), WorldTiles.paint_coords(WorldTiles.SAND, g2.canonical_cell(top)))
					for dy in range(-3, 0):
						var open := pc + Vector2i(dx, dy)
						g2.dig_out(open)
						_ground.erase_cell(open)
					fall.call("wake_around", top + Vector2i(0, 1))
			_flash("Cheat: cave-in overhead")
		_:
			return false
	return true


func cheat_all_resources(amount: int) -> Dictionary:
	var state := GameStateStore.get_state()
	for id in ItemCatalog.ALL:
		if ItemCatalog.category(id) == ItemCatalog.CAT_RESOURCES:
			state.add_item(id, amount)
	return snapshot()


## Grant the first world unlock the run does not have yet ("" when all owned).
func cheat_next_unlock() -> String:
	var state := GameStateStore.get_state()
	for id in WorldUnlockCatalog.ALL:
		if not state.has_unlock(id):
			state.grant_unlock(id)
			return id
	return ""


## Back to the crash-site pad.
func cheat_teleport_home() -> Dictionary:
	var tw := get_tree().get_first_node_in_group("tile_world")
	if tw != null and tw.has_method("respawn_player_at_crater"):
		tw.call("respawn_player_at_crater")
	return snapshot()


func cheat_add_ore(amount: int = 10) -> Dictionary:
	var state := GameStateStore.get_state()
	state.add_ore(amount)
	return snapshot()


func cheat_rig_kit() -> Dictionary:
	var state := GameStateStore.get_state()
	state.add_item(ItemCatalog.SCAFFOLD, 12)
	state.add_item(ItemCatalog.RECALL_BEACON, 2)
	for gear in [ItemCatalog.JUMP_JETS, ItemCatalog.THERMAL_LINER, ItemCatalog.FILTER_MASK, ItemCatalog.HEADLAMP]:
		if state.item_count(gear) < 1:
			state.add_item(gear, 1)
	return snapshot()


func cheat_set_ore(amount: int) -> Dictionary:
	var state := GameStateStore.get_state()
	state.ore = amount
	return snapshot()


func cheat_set_dig_level(level: int) -> Dictionary:
	var state := GameStateStore.get_state()
	state.dig_level = level
	return snapshot()


func cheat_teleport_band(band: int) -> Dictionary:
	if _player == null:
		return {"ok": false, "error": "no player"}
	var y := _band_world_y(band)
	_player.global_position = Vector2(_player.global_position.x, y)
	_player.velocity = Vector2.ZERO
	return snapshot()


## Drop the rig into the Core heat zone (layer threat testing).
func cheat_teleport_core_zone() -> Dictionary:
	var state := GameStateStore.get_state()
	if _player == null or state == null:
		return {"ok": false, "error": "no player"}
	var y := int(float(state.world_height_tiles) * LayerThreatCatalog.CORE_HEAT_FRACTION) + 2
	var cell := _dig.cell_at_world(_player.global_position)
	_player.global_position = _dig.cell_world_center(Vector2i(cell.x, y))
	_player.velocity = Vector2.ZERO
	return snapshot()


func cheat_dig_cell(cell_x: int, cell_y: int) -> Dictionary:
	if _dig == null:
		return {"ok": false, "error": "no dig"}
	_dig._cooldown_left = 0.0
	var ok := _dig.try_dig_cell(Vector2i(cell_x, cell_y))
	return {"ok": ok, "snapshot": snapshot()}


func cheat_new_world(map_seed: int = -1) -> Dictionary:
	if _world == null or not _world.has_method("regenerate"):
		return {"ok": false, "error": "no world"}
	if map_seed < 0:
		map_seed = randi()
	return _world.call("regenerate", map_seed)


func run_all() -> Dictionary:
	tests_running = true
	var results: Array = []
	results.append(_run("world_tiles_hardness", check_world_tiles_hardness))
	results.append(_run("dig_dirt", check_dig_dirt))
	results.append(_run("dig_stone_gated", check_dig_stone_gated))
	results.append(_run("dig_crystal_gated", check_dig_crystal_gated))
	results.append(_run("dirt_ores_baseline", check_dirt_ores_baseline))
	results.append(_run("artifact_yield", check_artifact_yield))
	results.append(_run("upgrade_spend", check_upgrade_spend))
	results.append(_run("horizontal_wrap", check_horizontal_wrap))
	results.append(_run("mouse_dig_target", check_mouse_dig_target))
	results.append(_run("depth_background", check_depth_background))
	results.append(_run("lake_undiggable", check_lake_undiggable))
	results.append(_run("world_generation", check_world_generation))
	results.append(_run("crystal_strata_gate", check_crystal_strata_gate))
	results.append(_run("survival_pickups", check_survival_pickups))
	results.append(_run("survival_scrap", check_survival_scrap))
	results.append(_run("cave_connectivity", check_cave_connectivity))
	results.append(_run("cave_no_magma_carve", check_cave_no_magma_carve))
	results.append(_run("cave_seed_determinism", check_cave_seed_determinism))
	results.append(_run("inventory_craft", check_inventory_craft))
	results.append(_run("flare_hotbar_vision", check_flare_hotbar_vision))
	results.append(_run("rebirth_meta", check_rebirth_meta))
	results.append(_run("surface_biome_climate", check_surface_biome_climate))
	results.append(_run("map_size_presets", check_map_size_presets))
	results.append(_run("core_hp_gate", check_core_hp_gate))
	results.append(_run("blast_dig", check_blast_dig))
	results.append(_run("weather_fx", check_weather_fx))
	results.append(_run("void_meta", check_void_meta))
	results.append(_run("canyon_ashland", check_canyon_ashland))
	results.append(_run("crystal_waste", check_crystal_waste))
	results.append(_run("biome_resources", check_biome_resources))
	results.append(_run("meta_shard_spend", check_meta_shard_spend))
	results.append(_run("line_dig_mode", check_line_dig_mode))
	results.append(_run("hull_health", check_hull_health))
	results.append(_run("layer_threats", check_layer_threats))
	results.append(_run("rig_items_craft", check_rig_items_craft))
	results.append(_run("falling_blocks", check_falling_blocks))

	var passed := 0
	var failed := 0
	for r in results:
		if r.get("ok", false):
			passed += 1
		else:
			failed += 1
	_last_report = {
		"passed": passed,
		"failed": failed,
		"total": results.size(),
		"ok": failed == 0,
		"results": results,
		"snapshot": snapshot(),
	}
	checks_finished.emit(_last_report)
	_refresh_debug_log()
	tests_running = false
	return _last_report

## --- Individual checks -------------------------------------------------

func check_world_tiles_hardness() -> Dictionary:
	var ok := (
		WorldTiles.dig_hardness(WorldTiles.DIRT) == 0
		and WorldTiles.dig_hardness(WorldTiles.MINERAL) == 0
		and WorldTiles.dig_hardness(WorldTiles.STONE) == 1
		and WorldTiles.dig_hardness(WorldTiles.DEEP_STONE) == 2
		and WorldTiles.dig_hardness(WorldTiles.CRYSTAL) == 3
		and WorldTiles.dig_hp(WorldTiles.DIRT) == 4
		and WorldTiles.dig_hp(WorldTiles.MINERAL) == 8
		and WorldTiles.dig_hp(WorldTiles.STONE) == 6
		and WorldTiles.ore_yield(WorldTiles.MINERAL) == 2
		and WorldTiles.ore_yield(WorldTiles.ARTIFACT) == 3
		and not WorldTiles.is_solid(WorldTiles.LAKE)
		and WorldTiles.is_hull(WorldTiles.HULL)
		and WorldTiles.dig_hardness(WorldTiles.HULL) >= 99
	)
	return {"ok": ok, "detail": "hardness/hp/yields/tags"}


func check_dig_dirt() -> Dictionary:
	var cell := _find_soft_tile()
	if cell.x < 0:
		return {"ok": false, "detail": "no dirt cell"}
	var state := GameStateStore.get_state()
	var prev := state.dig_level
	state.dig_level = 0 ## Stub drill
	var ok := _dig.dig_until_destroyed(cell)
	state.dig_level = prev
	return {"ok": ok, "detail": "dirt at %s" % str(cell)}


func check_dig_stone_gated() -> Dictionary:
	var cell := _find_tile(WorldTiles.STONE)
	if cell.x < 0:
		return {"ok": false, "detail": "no stone cell"}
	var state := GameStateStore.get_state()
	var prev := state.dig_level
	state.dig_level = 0 ## Stub drill cannot break rock
	_dig._cooldown_left = 0.0
	var blocked := not _dig.try_dig_cell(cell)
	state.dig_level = 1 ## Drill Mk I
	var dug := _dig.dig_until_destroyed(cell)
	state.dig_level = prev
	return {"ok": blocked and dug, "detail": "blocked=%s dug=%s" % [blocked, dug]}


func check_dig_crystal_gated() -> Dictionary:
	var state := GameStateStore.get_state()
	var prev_feats := state.unlocked_features.duplicate()
	var prev_strata := state.strata_layers.duplicate()
	var prev_seed := state.world_seed
	var prev_lv := state.dig_level
	if not state.has_unlock(WorldUnlockCatalog.CRYSTAL_STRATA):
		var arr: Array = Array(state.unlocked_features)
		arr.append(WorldUnlockCatalog.CRYSTAL_STRATA)
		state.unlocked_features = PackedStringArray(arr)
	## Crystal band only appears when crystal is in the prestige stack.
	if not StrataLayerCatalog.owns(state.strata_layers, StrataLayerCatalog.CRYSTAL):
		state.strata_layers = StrataLayerCatalog.append_layer(
			state.strata_layers, StrataLayerCatalog.CRYSTAL
		)
	var seed_use: int = prev_seed if prev_seed != 0 else 424242
	cheat_new_world(seed_use)
	var cell := _find_tile(WorldTiles.CRYSTAL)
	if cell.x < 0:
		state.unlocked_features = prev_feats
		state.strata_layers = prev_strata
		state.dig_level = prev_lv
		if prev_seed != 0:
			cheat_new_world(prev_seed)
		return {"ok": false, "detail": "no crystal cell with crystal strata layer"}
	state.dig_level = 0
	_dig._cooldown_left = 0.0
	var blocked := not _dig.try_dig_cell(cell)
	state.dig_level = 3 ## Plasma
	var dug := _dig.dig_until_destroyed(cell)
	state.dig_level = prev_lv
	state.unlocked_features = prev_feats
	state.strata_layers = prev_strata
	if prev_seed != 0:
		cheat_new_world(prev_seed)
	return {"ok": blocked and dug, "detail": "blocked=%s dug=%s" % [blocked, dug]}


func check_dirt_ores_baseline() -> Dictionary:
	## Sample chunk gen with no mineral/artifact unlocks: scarce dirt ores present.
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "no state"}
	var prev := state.unlocked_features.duplicate()
	state.unlocked_features = PackedStringArray()
	var counts: Dictionary = _count_dirt_ores_sample(0xD17, 256, 128, 16)
	state.unlocked_features = prev
	var mineral_n: int = int(counts.get("mineral", 0))
	var artifact_n: int = int(counts.get("artifact", 0))
	var stone_n: int = int(counts.get("stone_mineral", 0))
	var ok: bool = mineral_n > 0 and artifact_n > 0 and artifact_n < mineral_n
	return {
		"ok": ok,
		"detail": "mineral=%d artifact=%d stone_min=%d" % [mineral_n, artifact_n, stone_n],
	}


func check_artifact_yield() -> Dictionary:
	var cell := _find_tile(WorldTiles.ARTIFACT)
	if cell.x < 0:
		## Prefer mineral tutorial stamp if no artifact in view.
		cell = _find_tile(WorldTiles.MINERAL)
		if cell.x < 0:
			return {"ok": true, "detail": "no ore left in view"}
		var state_m := GameStateStore.get_state()
		var prev_lv_m := state_m.dig_level
		var before_m := state_m.cargo_count(ItemCatalog.ORE)
		state_m.dig_level = 0
		var dug_m := _dig.dig_until_destroyed(cell)
		var gained_m := state_m.cargo_count(ItemCatalog.ORE) - before_m
		state_m.dig_level = prev_lv_m
		return {"ok": dug_m and gained_m == 2, "detail": "mineral gained=%d" % gained_m}
	var state := GameStateStore.get_state()
	var prev_lv := state.dig_level
	var before := state.cargo_count(ItemCatalog.ORE)
	state.dig_level = 0 ## Stub drill
	var dug := _dig.dig_until_destroyed(cell)
	var gained := state.cargo_count(ItemCatalog.ORE) - before
	state.dig_level = prev_lv
	return {"ok": dug and gained == 3, "detail": "gained=%d" % gained}


func check_upgrade_spend() -> Dictionary:
	var state := GameStateStore.get_state()
	## HowToDig: the next drill costs credits and stock.
	var prev_lv := state.dig_level
	var prev_inv := state.inventory_snapshot()
	state.dig_level = 0
	state.add_item(ItemCatalog.CREDITS, 500)
	state.add_item(ItemCatalog.ORE, 20)
	state.add_item(ItemCatalog.SCRAP, 5)
	var credits_before := state.item_count(ItemCatalog.CREDITS)
	var bought := ShopCatalog.buy(state, "drill_1")
	var spent := bought and state.dig_level == 1 and state.item_count(ItemCatalog.CREDITS) < credits_before
	state.dig_level = prev_lv
	state.clear_run_inventory()
	for id in prev_inv.keys():
		if int(prev_inv[id]) > 0:
			state.add_item(str(id), int(prev_inv[id]))
	return {"ok": spent, "detail": "bought=%s" % bought}


func check_horizontal_wrap() -> Dictionary:
	## Seamless world: canonical identity after +W, not player teleport.
	var state := GameStateStore.get_state()
	## Width is picked per save (map size preset), not the 512 default.
	var w: int = state.world_width_tiles
	var width_px := float(w * GameStateStore.TILE_SIZE)
	var wrapped := state.wrap_position(Vector2(width_px + 5.0, 100.0))
	var cell := state.wrap_cell(Vector2i(w + 3, 10))
	var near := state.nearest_virtual_cell(Vector2i(w + 40, 10), Vector2i(3, 10))
	var ok := (
		is_equal_approx(wrapped.x, 5.0)
		and cell.x == 3
		and wrapped.y == 100.0
		and near.x == w + 3
	)
	return {"ok": ok, "detail": "canon x=%s near=%s" % [cell.x, near]}


func check_mouse_dig_target() -> Dictionary:
	## Dig aim: nearest diggable to the right of the player.
	if _player == null or _dig == null:
		return {"ok": false, "detail": "missing nodes"}
	var cell := _find_soft_tile()
	if cell.x < 0:
		return {"ok": false, "detail": "no soft tile"}
	var center := _dig.cell_world_center(cell)
	var prev := _player.global_position
	_player.global_position = center + Vector2(-16, 0)
	_dig.clear_selection()
	_dig.hold_aim(_player.global_position, Vector2i(1, 0))
	var state := GameStateStore.get_state()
	var valid := (
		_dig.highlight_valid
		and state.wrap_cell(_dig.highlighted_cell) == state.wrap_cell(cell)
	)
	_player.global_position = prev
	return {"ok": valid, "detail": "cursor=%s valid=%s" % [str(_dig.highlighted_cell), valid]}


func check_depth_background() -> Dictionary:
	## Walks the player down this world's real strata stack (local dig-line, per-save
	## height and layer order) and expects each layer's catalog backdrop style.
	if _bg == null or _player == null:
		return {"ok": false, "detail": "missing bg/player"}
	var prev := _player.global_position
	if "band_fade_seconds" in _bg:
		_bg.set("band_fade_seconds", 0.01)
	var state := GameStateStore.get_state()
	var tile := float(GameStateStore.TILE_SIZE)
	var cell_x := int(floor(prev.x / tile))
	var local_sy: int = state.local_surface_y_at(cell_x)
	var layers := WorldTiles.active_strata_layers()
	var ends := StrataLayerCatalog.end_depths(layers, WorldTiles.active_world_height(), local_sy)
	var depths: Array[int] = [-1]
	var start := WorldTiles.BG_SURFACE_HOLD
	for i in layers.size():
		var end_d := int(ends[i])
		depths.append(maxi((start + end_d) / 2, WorldTiles.BG_SURFACE_HOLD + 4))
		start = end_d
	var styles: Array = []
	var expected: Array = []
	for i in depths.size():
		_player.global_position = Vector2(prev.x, (float(local_sy + depths[i]) + 0.5) * tile)
		_bg.call("_process", 0.05)
		_bg.call("_process", 0.05)
		styles.append(str((_bg.get("_theme_a") as Dictionary).get("style", "")))
		if i > 0:
			var band := StrataLayerCatalog.depth_band(layers[i - 1])
			expected.append(str(BackdropCatalog.theme_for(str(_bg.get("surface_biome")), band).get("style", "")))
	_player.global_position = prev
	_bg.call("_process", 0.05)
	if "band_fade_seconds" in _bg:
		_bg.set("band_fade_seconds", 2.5)
	var surface_ok := str(styles[0]) in ["hills", "ash_sky", "prism_sky", "void_sky"]
	var rest_ok := styles.slice(1) == expected and str(styles[1]) == "roots"
	var biome_ok := str(_bg.get("surface_biome")) in [
		"verdant", "arid", "frost", "swamp", "ash", "prism", "void", "dusk"
	]
	var ok := surface_ok and rest_ok and biome_ok
	return {"ok": ok, "detail": "%s want %s layers=%s biome=%s" % [
		str(styles), str(expected), str(layers), str(_bg.get("surface_biome"))
	]}


func check_lake_undiggable() -> Dictionary:
	var cell := _find_tile(WorldTiles.LAKE)
	if cell.x < 0:
		return {"ok": true, "detail": "no lake left"}
	var state := GameStateStore.get_state()
	var prev := state.dig_level
	state.dig_level = 99
	_dig._cooldown_left = 0.0
	var blocked := not _dig.try_dig_cell(cell)
	state.dig_level = prev
	return {"ok": blocked, "detail": "lake cell %s" % str(cell)}


func check_world_generation() -> Dictionary:
	var g := _grid()
	if g == null:
		return {"ok": false, "detail": "no grid"}
	var state := GameStateStore.get_state()
	var used := g.count_solid()
	var has_art := g.find_atlas(WorldTiles.ARTIFACT).x >= 0
	var has_lake := g.find_atlas(WorldTiles.LAKE).x >= 0
	var has_crystal := g.find_atlas(WorldTiles.CRYSTAL).x >= 0
	var has_hull := g.find_atlas(WorldTiles.HULL).x >= 0
	var size_ok := state.world_width_tiles >= 64 and state.world_height_tiles >= 48
	## Lakes gated by unlock; crystal by strata stack. Dirt always has scarce artifacts
	## (unlock only densifies) — do not fail when relics appear without ARTIFACT unlock.
	var art_ok := (
		has_art if state.has_unlock(WorldUnlockCatalog.ARTIFACT) else true
	)
	var lake_ok := has_lake if state.has_unlock(WorldUnlockCatalog.LAKES) else not has_lake
	var want_crystal := StrataLayerCatalog.owns(state.strata_layers, StrataLayerCatalog.CRYSTAL)
	var crystal_ok := has_crystal if want_crystal else not has_crystal
	var min_solids := 400 if state.unlocked_features.is_empty() else 1000
	var ok := (
		used > min_solids
		and art_ok
		and lake_ok
		and crystal_ok
		and has_hull
		and size_ok
		and state.world_seed != 0
	)
	return {
		"ok": ok,
		"detail": "seed=%s solids=%s art=%s lake=%s crystal=%s hull=%s wl=%s unlocks=%s %dx%d"
		% [
			state.world_seed,
			used,
			has_art,
			has_lake,
			has_crystal,
			has_hull,
			state.world_level,
			state.unlocked_features.size(),
			state.world_width_tiles,
			state.world_height_tiles,
		],
	}


## --- Individual checks -------------------------------------------------


func check_crystal_strata_gate() -> Dictionary:
	## Fast chunk sample (no full regen): World 1 stack → no crystal; crystal stack → crystal; pool roll.
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "missing state"}
	var prev_feats := state.unlocked_features.duplicate()
	var prev_strata := state.strata_layers.duplicate()
	var prev_wl := state.world_level
	var prev_h := state.world_height_tiles
	var prev_w := state.world_width_tiles
	var test_seed := 99117733
	var height := 192
	var width := 256
	var surface := WorldTiles.SURFACE_Y
	state.unlocked_features = PackedStringArray()
	state.strata_layers = StrataLayerCatalog.default_layers()
	state.world_level = 0
	state.world_height_tiles = height
	state.world_width_tiles = width
	var deep_chunk := Vector2i(0, maxi(1, (surface + 40) / ChunkGenerator.CHUNK_SIZE))
	var chunk0 := ChunkGenerator.generate(test_seed, deep_chunk, width, height, surface)
	var none_ok := _chunk_count_atlas(chunk0, WorldTiles.CRYSTAL) == 0
	state.strata_layers = PackedStringArray([
		StrataLayerCatalog.DIRT, StrataLayerCatalog.STONE, StrataLayerCatalog.CRYSTAL
	])
	state.unlocked_features = PackedStringArray([WorldUnlockCatalog.CRYSTAL_STRATA])
	var ends := StrataLayerCatalog.end_depths(state.strata_layers, height, surface)
	var crystal_mid: int = surface + int((ends[1] + ends[2]) / 2)
	var crystal_chunk := Vector2i(0, maxi(0, crystal_mid / ChunkGenerator.CHUNK_SIZE))
	var chunk1 := ChunkGenerator.generate(test_seed, crystal_chunk, width, height, surface)
	var count_a := _chunk_count_atlas(chunk1, WorldTiles.CRYSTAL)
	var has_ok := count_a > 0
	var chunk2 := ChunkGenerator.generate(test_seed, crystal_chunk, width, height, surface)
	var count_b := _chunk_count_atlas(chunk2, WorldTiles.CRYSTAL)
	var det_ok := has_ok and count_a == count_b
	var first_strata := StrataLayerCatalog.roll_new(StrataLayerCatalog.default_layers(), 12345)
	var roll_ok := first_strata != "" and StrataLayerCatalog.is_pool(first_strata)
	var ok := none_ok and has_ok and det_ok and roll_ok
	state.unlocked_features = prev_feats
	state.strata_layers = prev_strata
	state.world_level = prev_wl
	state.world_height_tiles = prev_h
	state.world_width_tiles = prev_w
	return {
		"ok": ok,
		"detail": "none=%s has=%s det=%s strata_roll=%s crystal_cells=%d"
		% [none_ok, has_ok, det_ok, first_strata, count_a],
	}


func _chunk_count_atlas(chunk: PackedInt32Array, atlas: int) -> int:
	var n := 0
	for v in chunk:
		if int(v) == atlas:
			n += 1
	return n


func check_survival_pickups() -> Dictionary:
	## Hub is player-only — no crater pickups / bench props.
	if _world == null:
		return {"ok": false, "detail": "no world"}
	var n: int = 0
	for child in _world.get_children():
		if child is SurvivalPickup:
			n += 1
	var ok := n == 0
	return {"ok": ok, "detail": "pickups=%d (expect 0)" % n}


func check_survival_scrap() -> Dictionary:
	## Scrap comes from inventory grants (no crater pickups).
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "missing"}
	var before_scrap: int = state.scrap
	var before_ore: int = state.ore
	state.add_scrap(1)
	var ok := state.scrap == before_scrap + 1 and state.ore == before_ore + 2
	return {
		"ok": ok,
		"detail": "scrap %d→%d ore %d→%d" % [before_scrap, state.scrap, before_ore, state.ore],
	}


## --- Helpers -----------------------------------------------------------


func check_cave_connectivity() -> Dictionary:
	var plan: CavePlan = CaveGenerator.last_plan
	if plan == null or not plan.valid:
		return {"ok": false, "detail": "no valid cave plan"}
	if plan.entrance_cell.x < 0 or plan.deepest_cell.x < 0:
		return {"ok": false, "detail": "missing entrance/deepest"}
	if not plan.is_open(plan.entrance_cell.x, plan.entrance_cell.y):
		return {"ok": false, "detail": "entrance not open"}
	var reachable := CaveValidator._reachable_set(plan, plan.entrance_cell)
	var deep_key: int = plan.deepest_cell.y * plan.width + posmod(plan.deepest_cell.x, plan.width)
	var reach_deep := CaveValidator._has(reachable, deep_key)
	var ok := reach_deep and plan.nodes.size() >= 2 and plan.carved_count > 20
	return {
		"ok": ok,
		"detail": "nodes=%d carved=%d fallback=%s reach_deep=%s"
		% [plan.nodes.size(), plan.carved_count, plan.used_fallback, reach_deep],
	}


func check_cave_no_magma_carve() -> Dictionary:
	## Magma pad at spawn must remain after cave apply.
	var g := _grid()
	var info: Dictionary = _world.last_gen_info if _world != null else {}
	if g == null:
		return {"ok": false, "detail": "no grid"}
	var sx: int = int(info.get("spawn_x", 0))
	var fy: int = int(info.get("crater_floor_y", -1))
	if fy < 0:
		return {"ok": false, "detail": "no crater floor"}
	var ok := true
	for dx in range(-1, 2):
		var x: int = posmod(sx + dx, g.width)
		if not WorldTiles.is_magma_rock(g.get_effective(x, fy)):
			ok = false
	return {"ok": ok, "detail": "spawn=%d floor_y=%d" % [sx, fy]}


func check_cave_seed_determinism() -> Dictionary:
	## Two fresh regens with the same seed must match (small forced map for speed).
	if _world == null or not _world.has_method("regenerate"):
		return {"ok": false, "detail": "no world"}
	var state := GameStateStore.get_state()
	var seed0: int = 424242
	var prev_force := state.debug_force_map_size
	var prev_w := state.world_width_tiles
	var prev_h := state.world_height_tiles
	var prev_seed := state.world_seed
	state.debug_force_map_size = true
	state.world_width_tiles = 128
	state.world_height_tiles = 128
	_world.call("regenerate", seed0)
	var plan_a: CavePlan = CaveGenerator.last_plan
	if plan_a == null:
		state.debug_force_map_size = prev_force
		state.world_width_tiles = prev_w
		state.world_height_tiles = prev_h
		return {"ok": false, "detail": "first regen produced no plan"}
	var nodes_a: int = plan_a.nodes.size()
	var carved_a: int = plan_a.carved_count
	var entrance_a: Vector2i = plan_a.entrance_cell
	var deepest_a: Vector2i = plan_a.deepest_cell
	_world.call("regenerate", seed0)
	var plan_b: CavePlan = CaveGenerator.last_plan
	var ok := false
	if plan_b != null:
		ok = (
			plan_b.nodes.size() == nodes_a
			and plan_b.carved_count == carved_a
			and plan_b.entrance_cell == entrance_a
			and plan_b.deepest_cell == deepest_a
		)
	var detail := "a nodes=%d carved=%d | b nodes=%d carved=%d" % [
		nodes_a,
		carved_a,
		plan_b.nodes.size() if plan_b else -1,
		plan_b.carved_count if plan_b else -1,
	]
	## Restore prior world.
	state.debug_force_map_size = prev_force
	state.world_width_tiles = prev_w
	state.world_height_tiles = prev_h
	_world.call("regenerate", prev_seed if prev_seed != 0 else seed0)
	return {"ok": ok, "detail": detail}


func check_inventory_craft() -> Dictionary:
	var state := GameStateStore.get_state()
	var prev_lv := state.dig_level
	var prev_map := state.has_minimap
	state.dig_level = 0
	state.has_minimap = false
	state.add_item(ItemCatalog.ORE, 40)
	state.add_item(ItemCatalog.SCRAP, 10)
	state.add_item(ItemCatalog.CREDITS, 100)
	state.add_item(ItemCatalog.ARTIFACT, 1)
	var pick := {"ok": ShopCatalog.buy(state, "drill_1")}
	state.at_surface = true ## the harness crafts wherever it stands
	var mmap := Crafting.try_craft(state, "minimap")
	var ok: bool = (
		bool(pick.get("ok", false))
		and state.dig_level >= 1
		and bool(mmap.get("ok", false))
		and state.has_minimap
	)
	var detail := "pick=%s mmap=%s tool=%d" % [pick.get("ok"), mmap.get("ok"), state.dig_level]
	state.dig_level = prev_lv
	state.has_minimap = prev_map
	return {"ok": ok, "detail": detail}


func check_flare_hotbar_vision() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "no state"}
	var prev_flares := state.flares
	var prev_flare_left := state.flare_left
	var prev_phase := state.day_phase
	var prev_sel := state.hotbar_selected
	state.flare_left = 0.0
	state.add_item(ItemCatalog.ORE, 6)
	state.add_item(ItemCatalog.SCRAP, 2)
	state.at_surface = true ## the harness crafts wherever it stands
	var craft := Crafting.try_craft(state, "craft_flare")
	var stocked := bool(craft.get("ok", false)) and state.item_count(ItemCatalog.FLARE) >= 1
	var no_auto := state.flare_left <= 0.0
	state.ensure_hotbar_defaults()
	state.select_hotbar_slot(0)
	var sel_ok := state.selected_hotbar_item() == ItemCatalog.FLARE
	var used := state.use_flare()
	var lit := used and state.flare_left > 0.0
	state.day_phase = 0.85
	var night := VisionCatalog.is_night(state.day_phase)
	var under_y := float((state.surface_y_tiles + 8) * GameStateStore.TILE_SIZE)
	var dark_under := VisionCatalog.is_low_vision(state, under_y, state.surface_y_tiles) == false
	## With flare active, underground should not be "low vision".
	var surface_y := float(state.surface_y_tiles * GameStateStore.TILE_SIZE)
	state.flare_left = 0.0
	var night_dark := VisionCatalog.is_low_vision(state, surface_y, state.surface_y_tiles)
	## Day + column dig-line: standing near local surface must not report Dark (hills/crater).
	state.day_phase = 0.25
	var local_sy: int = state.local_surface_y_at(0)
	var hill_y := float(local_sy * GameStateStore.TILE_SIZE)
	var hill_ok := VisionCatalog.is_low_vision(state, hill_y, local_sy) == false
	var ok := stocked and no_auto and sel_ok and lit and night and dark_under and night_dark and hill_ok
	## Restore
	state.flare_left = prev_flare_left
	state.day_phase = prev_phase
	state.hotbar_selected = prev_sel
	state.hotbar_changed.emit()
	if state.flares > prev_flares:
		state.add_item(ItemCatalog.FLARE, prev_flares - state.flares)
	return {
		"ok": ok,
		"detail": "stock=%s auto_off=%s sel=%s lit=%s night=%s under_lit=%s night_dark=%s hill_local=%s"
		% [stocked, no_auto, sel_ok, lit, night, dark_under, night_dark, hill_ok],
	}


func check_rebirth_meta() -> Dictionary:
	var state := GameStateStore.get_state()
	var prev_tier := state.resource_tier
	var prev_reb := state.rebirth_count
	var prev_tool := state.meta_start_tool
	var prev_force := state.debug_force_map_size
	var prev_w := state.world_width_tiles
	var prev_h := state.world_height_tiles
	var prev_wl := state.world_level
	var prev_feats := state.unlocked_features.duplicate()
	var prev_strata := state.strata_layers.duplicate()
	state.debug_force_map_size = false
	var before_tier := state.resource_tier
	## Prestige appends strata layer + separate catalog unlock (DESIGN.md).
	state.unlocked_features = PackedStringArray()
	state.strata_layers = StrataLayerCatalog.default_layers()
	state.world_level = 0
	var unlock_info := state.roll_prestige_unlock()
	var strata1 := str(unlock_info.get("strata_layer", ""))
	var unlock1 := str(unlock_info.get("id", ""))
	var info := state.perform_rebirth(GameStateStore.PERM_RESOURCES)
	state.apply_world_size_from_tier()
	var unlock_info2 := state.roll_prestige_unlock()
	var strata2 := str(unlock_info2.get("strata_layer", ""))
	var unlock2 := str(unlock_info2.get("id", ""))
	state.perform_rebirth(GameStateStore.PERM_START_PICKAXE)
	## Simulate void unlock softlock fix: bag wipe must leave fragments.
	if not state.has_unlock(WorldUnlockCatalog.VOID_STRATUM):
		var arr: Array = Array(state.unlocked_features)
		arr.append(WorldUnlockCatalog.VOID_STRATUM)
		state.unlocked_features = PackedStringArray(arr)
	state.clear_run_inventory()
	state.regrant_unlock_bootstraps()
	var void_boot := state.item_count(ItemCatalog.VOID_FRAGMENT) >= 3
	var expected_tier := mini(before_tier + 1, 3)
	var plasma_locked := str(ShopCatalog.drill_def(3).get("need_unlock", "")) == WorldUnlockCatalog.CRYSTAL_STRATA
	var stack_ok := (
		StrataLayerCatalog.is_pool(strata1)
		and StrataLayerCatalog.is_pool(strata2)
		and strata1 != strata2
		and state.strata_layers.size() == 4
		and str(state.strata_layers[2]) == strata1
		and str(state.strata_layers[3]) == strata2
	)
	var ok: bool = (
		int(info.get("rebirth_count", -1)) == prev_reb + 1
		and state.resource_tier == expected_tier
		and stack_ok
		and unlock1 != ""
		and unlock2 != ""
		and unlock1 != unlock2
		and state.world_width_tiles >= 256
		and unlock_info.has("world_level")
		and void_boot
		and plasma_locked
	)
	var detail := "reb %s→%s s1=%s s2=%s u1=%s u2=%s void=%s plasma_gate=%s size %dx%d" % [
		prev_reb, state.rebirth_count, strata1, strata2, unlock1, unlock2, void_boot, plasma_locked,
		state.world_width_tiles, state.world_height_tiles,
	]
	state.resource_tier = prev_tier
	state.rebirth_count = prev_reb
	state.meta_start_tool = prev_tool
	state.debug_force_map_size = prev_force
	state.world_width_tiles = prev_w
	state.world_height_tiles = prev_h
	state.world_level = prev_wl
	state.unlocked_features = prev_feats
	state.strata_layers = prev_strata
	return {"ok": ok, "detail": detail}


func check_surface_biome_climate() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "no state"}
	var pool: Array = [SurfaceBiomeCatalog.FOREST, SurfaceBiomeCatalog.DESERT]
	var circ := maxi(64, state.world_width_tiles)
	var seed_v := state.world_seed if state.world_seed != 0 else 42
	SurfaceBiomeMap.clear_cache()
	var seen: Dictionary = {}
	for x in range(0, circ, maxi(1, circ / 32)):
		seen[SurfaceBiomeMap.biome_at_x(seed_v, x, circ, pool)] = true
	var wrap_a := SurfaceBiomeMap.biome_at_x(seed_v, 0, circ, pool)
	var wrap_b := SurfaceBiomeMap.biome_at_x(seed_v, circ, circ, pool)
	var crash := SurfaceBiomeMap.pick_crash_biome(seed_v, pool, circ)
	var cx := SurfaceBiomeMap.pick_crash_x(seed_v, circ, crash, pool)
	var at_crash := SurfaceBiomeMap.biome_at_x(seed_v, cx, circ, pool)
	var runs: Array[int] = SurfaceBiomeMap.climate_run_widths(seed_v, circ, pool)
	var dump: Array[Dictionary] = SurfaceBiomeMap.climate_dump(seed_v, circ, pool, 0, maxi(32, int(circ / 8)))
	var ok := (
		seen.size() >= 2
		and wrap_a == wrap_b
		and at_crash == crash
		and runs.size() >= 2
		and dump.size() >= 2
	)
	return {
		"ok": ok,
		"detail": "seen=%s wrap=%s crash=%s@%d runs=%d dump=%d" % [
			str(seen.keys()), wrap_a, crash, cx, runs.size(), dump.size()
		],
	}


func check_map_size_presets() -> Dictionary:
	## Smoke: every Esc map preset keeps climate coverage + crash on-biome.
	var pool: Array = SurfaceBiomeCatalog.ALL.duplicate()
	var seed_v := 0x515E
	var bad := ""
	for circ in GameStateStore.MAP_SIZE_PRESETS:
		SurfaceBiomeMap.clear_cache()
		var seen: Dictionary = {}
		for x in range(0, circ, maxi(1, int(circ / 64))):
			seen[SurfaceBiomeMap.biome_at_x(seed_v, x, circ, pool, 0)] = true
		if seen.size() < SurfaceBiomeMap.MIN_BIOMES:
			bad = "cover %d" % circ
			break
		var crash := SurfaceBiomeMap.pick_crash_biome(seed_v, pool, circ, 0)
		var cx := SurfaceBiomeMap.pick_crash_x(seed_v, circ, crash, pool, 0)
		if SurfaceBiomeMap.biome_at_x(seed_v, cx, circ, pool, 0) != crash:
			bad = "crash@%d" % circ
			break
	return {"ok": bad == "", "detail": bad if bad != "" else "presets ok"}


func check_core_hp_gate() -> Dictionary:
	var core := get_tree().get_first_node_in_group("core_portal")
	if core == null:
		core = get_node_or_null("../CorePortal")
	if core == null:
		return {"ok": false, "detail": "no core"}
	if not core.has_method("_chip"):
		return {"ok": false, "detail": "core missing chip"}
	var php: int = int(core.get("phase_hp"))
	core.set("_broken", false)
	core.set("_phase", 1)
	core.set("_hp", php)
	core.set("_weak_hits", 0)
	core.call("_chip", 1)
	var mid_hp: int = int(core.get("_hp"))
	var phase1: int = int(core.get("_phase"))
	## Advance through phases without opening prestige UI.
	core.set("_hp", 0)
	core.call("_enter_phase", 2)
	var phase2: int = int(core.get("_phase"))
	core.call("_enter_phase", 3)
	var phase3: int = int(core.get("_phase"))
	core.set("_broken", false)
	core.set("_phase", 1)
	core.set("_hp", php)
	core.set("_weak_hits", 0)
	if core.has_method("_refresh_label"):
		core.call("_refresh_label")
	var state := GameStateStore.get_state()
	var prev_shards := state.core_shards if state != null else 0
	if state != null:
		state.grant_core_break_rewards()
	var shard_ok := state != null and state.core_shards >= prev_shards + 2
	if state != null:
		state.core_shards = prev_shards
	var ok := (
		mid_hp == php - 1
		and phase1 == 1
		and phase2 == 2
		and phase3 == 3
		and php > 1
		and shard_ok
	)
	return {
		"ok": ok,
		"detail": "chip=%d phases=%d/%d/%d shards=%s" % [mid_hp, phase1, phase2, phase3, shard_ok],
	}


func check_blast_dig() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null or _dig == null:
		return {"ok": false, "detail": "missing dig/state"}
	## Unlock + craft gate.
	var had := state.has_unlock(WorldUnlockCatalog.DIG_BLAST)
	if not had:
		var arr: Array = Array(state.unlocked_features)
		arr.append(WorldUnlockCatalog.DIG_BLAST)
		state.unlocked_features = PackedStringArray(arr)
	state.add_item(ItemCatalog.ORE, 8)
	state.add_item(ItemCatalog.SCRAP, 4)
	state.at_surface = true ## the harness crafts wherever it stands
	var craft := Crafting.try_craft(state, "blast_charge")
	var craft_ok := bool(craft.get("ok", false)) and state.item_count(ItemCatalog.BLAST_CHARGE) >= 1
	var cell := _find_tile(WorldTiles.DIRT)
	if cell.x < 0:
		cell = _find_tile(WorldTiles.STONE)
	if cell.x < 0:
		return {"ok": false, "detail": "no diggable cell"}
	state.dig_level = maxi(state.dig_level, 1)
	var before := state.item_count(ItemCatalog.BLAST_CHARGE)
	var destroyed := _dig.try_blast_radius(cell, 1)
	## Spend charge via BlastSystem path when present.
	var blast := get_node_or_null("../BlastSystem")
	if blast != null and blast.has_method("try_blast"):
		state.add_item(ItemCatalog.BLAST_CHARGE, 1)
		_dig.has_selection = true
		_dig.selected_cell = cell
		_dig.highlight_valid = true
		blast.set("_cooldown_left", 0.0)
		blast.call("try_blast")
	var spent := state.item_count(ItemCatalog.BLAST_CHARGE) < before or destroyed > 0
	var ok: bool = craft_ok and destroyed > 0 and spent
	return {
		"ok": ok,
		"detail": "craft=%s destroyed=%d spent=%s" % [craft_ok, destroyed, spent],
	}

func check_weather_fx() -> Dictionary:
	var snow_ok := WeatherCatalog.weather_for("frost", "forest") == WeatherCatalog.SNOW
	var tundra_snow := WeatherCatalog.weather_for("bloom", "tundra") == WeatherCatalog.SNOW
	var rain_ok := WeatherCatalog.weather_for("storm", "swamp") == WeatherCatalog.RAIN
	var sand_ok := WeatherCatalog.weather_for("drought", "desert") == WeatherCatalog.SANDSTORM
	var arid_frost := WeatherCatalog.weather_for("frost", "desert") == WeatherCatalog.CLEAR
	var leaf_ok := WeatherCatalog.leaf_state("storm") == WeatherCatalog.LEAF_FALLING
	var heat_amb := SurfaceBiomeCatalog.ambient_fx("desert") == SurfaceBiomeCatalog.AMBIENT_HEAT
	var prism_bg := SurfaceBiomeCatalog.backdrop_key("crystal_waste") == "prism"
	var fog_ok := WeatherCatalog.weather_for("bloom", "swamp") == WeatherCatalog.FOG
	var ash_ok := WeatherCatalog.weather_for("ember", "ashland") == WeatherCatalog.ASHFALL
	var bolt_ok := WeatherCatalog.has_lightning(WeatherCatalog.RAIN)
	var sys := get_tree().get_first_node_in_group("weather_system")
	var wired := sys != null
	var ok := (
		snow_ok and tundra_snow and rain_ok and sand_ok and arid_frost
		and leaf_ok and heat_amb and prism_bg and wired and fog_ok and ash_ok and bolt_ok
	)
	return {
		"ok": ok,
		"detail": "snow=%s tundra=%s rain=%s sand=%s arid_frost=%s leaf=%s heat=%s prism=%s wired=%s"
		% [snow_ok, tundra_snow, rain_ok, sand_ok, arid_frost, leaf_ok, heat_amb, prism_bg, wired],
	}


func check_void_meta() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "no state"}
	## Hardness gate.
	var h_void := WorldTiles.dig_hardness(WorldTiles.VOID) == 5
	var paint := WorldTiles.paint_atlas(WorldTiles.VOID) == WorldTiles.CRYSTAL
	## Permanents exist.
	var opts := state.rebirth_options()
	var has_void_perm := false
	for o in opts:
		if str(o.get("id", "")) == GameStateStore.PERM_VOID_AFFINITY:
			has_void_perm = true
	## Singularity craft gated.
	_grant_unlock(state, WorldUnlockCatalog.VOID_STRATUM)
	state.dig_level = 4
	state.add_item(ItemCatalog.VOID_FRAGMENT, 3)
	state.add_item(ItemCatalog.CRYSTAL, 6)
	state.add_item(ItemCatalog.MINERAL, 12)
	state.add_item(ItemCatalog.ORE, 50)
	state.add_item(ItemCatalog.CREDITS, 4000)
	var craft := {"ok": ShopCatalog.buy(state, "drill_5")}
	var sing_ok := bool(craft.get("ok", false)) and state.dig_level >= 5
	## Voidscar in pool when unlocked.
	_grant_unlock(state, WorldUnlockCatalog.BIOME_VOIDSCAR)
	var pool := state.surface_biome_pool()
	var voidscar_pool := pool.has(SurfaceBiomeCatalog.VOIDSCAR)
	var ok := h_void and paint and has_void_perm and sing_ok and voidscar_pool
	return {
		"ok": ok,
		"detail": "h=%s paint=%s perm=%s sing=%s pool=%s"
		% [h_void, paint, has_void_perm, sing_ok, voidscar_pool],
	}


func check_canyon_ashland() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "no state"}
	var kit_ok := Crafting.recipe_by_id("glass_smelt").size() > 0 and Crafting.recipe_by_id("ember_smelt").size() > 0
	var climate_ok := (
		SurfaceBiomeCatalog.climate_kind(SurfaceBiomeCatalog.CANYON) == "cold"
		and SurfaceBiomeCatalog.climate_kind(SurfaceBiomeCatalog.ASHLAND) == "heat"
	)
	var uniq_ok := (
		SurfaceBiomeCatalog.unique_resource(SurfaceBiomeCatalog.CANYON) == ItemCatalog.WIND_GLASS
		and SurfaceBiomeCatalog.unique_resource(SurfaceBiomeCatalog.ASHLAND) == ItemCatalog.EMBER_CRYSTAL
	)
	_grant_unlock(state, WorldUnlockCatalog.BIOME_CANYON)
	_grant_unlock(state, WorldUnlockCatalog.BIOME_ASHLAND)
	var pool := state.surface_biome_pool()
	var pool_ok := pool.has(SurfaceBiomeCatalog.CANYON) and pool.has(SurfaceBiomeCatalog.ASHLAND)
	var unlock_entry := not WorldUnlockCatalog.entry_by_id(WorldUnlockCatalog.BIOME_CANYON).is_empty()
	var ok := kit_ok and climate_ok and uniq_ok and pool_ok and unlock_entry
	return {
		"ok": ok,
		"detail": "kit=%s climate=%s uniq=%s pool=%s entry=%s"
		% [kit_ok, climate_ok, uniq_ok, pool_ok, unlock_entry],
	}


func check_crystal_waste() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "no state"}
	var kit_ok := Crafting.recipe_by_id("prism_smelt").size() > 0
	var climate_ok := SurfaceBiomeCatalog.climate_kind(SurfaceBiomeCatalog.CRYSTAL_WASTE) == "toxic"
	var uniq_ok := (
		SurfaceBiomeCatalog.unique_resource(SurfaceBiomeCatalog.CRYSTAL_WASTE)
		== ItemCatalog.RESONANCE_ORE
	)
	_grant_unlock(state, WorldUnlockCatalog.BIOME_CRYSTAL_WASTE)
	var pool_ok := state.surface_biome_pool().has(SurfaceBiomeCatalog.CRYSTAL_WASTE)
	var ok := kit_ok and climate_ok and uniq_ok and pool_ok
	return {
		"ok": ok,
		"detail": "smelt=%s climate=%s uniq=%s pool=%s"
		% [kit_ok, climate_ok, uniq_ok, pool_ok],
	}


func check_meta_shard_spend() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "no state"}
	var prev_shards := state.core_shards
	var prev_ess := state.world_essence
	var prev_speed := state.meta_dig_speed_bonus
	state.core_shards = 10
	state.world_essence = 5
	var buy := state.try_buy_meta_permanent(GameStateStore.PERM_SPEED)
	var ok := bool(buy.get("ok", false)) and state.core_shards < 10 and state.meta_dig_speed_bonus > prev_speed
	state.core_shards = prev_shards
	state.world_essence = prev_ess
	## Leave speed bonus (permanent) — acceptable for harness pollution; revert amount.
	state.meta_dig_speed_bonus = prev_speed
	return {"ok": ok, "detail": str(buy.get("detail", ""))}


func check_line_dig_mode() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null or _dig == null:
		return {"ok": false, "detail": "no state/dig"}
	_grant_unlock(state, WorldUnlockCatalog.DIG_LINE)
	state.add_item(ItemCatalog.LINE_CHARGE, 1)
	var entry_ok := not WorldUnlockCatalog.entry_by_id(WorldUnlockCatalog.DIG_LINE).is_empty()
	var craft := Crafting.recipe_by_id("line_charge")
	var recipe_ok := not craft.is_empty()
	var origin := Vector2i(64, state.local_surface_y_at(64) + 1)
	var n := _dig.try_line_dig(origin, Vector2i(0, 1), 3)
	var ok := entry_ok and recipe_ok and n >= 0
	return {
		"ok": ok,
		"detail": "entry=%s recipe=%s dug=%d" % [entry_ok, recipe_ok, n],
	}


func check_biome_resources() -> Dictionary:
	var uniq_ok := (
		SurfaceBiomeCatalog.unique_resource(SurfaceBiomeCatalog.DESERT) == ItemCatalog.SUNSTONE
		and SurfaceBiomeCatalog.unique_resource(SurfaceBiomeCatalog.TUNDRA) == ItemCatalog.FROST_IRON
		and SurfaceBiomeCatalog.unique_resource(SurfaceBiomeCatalog.SWAMP) == ItemCatalog.BOG_IRON
		and SurfaceBiomeCatalog.unique_resource(SurfaceBiomeCatalog.FOREST) == ""
	)
	var forest_sec := BiomeResourceCatalog.secondary_entries(SurfaceBiomeCatalog.FOREST)
	var forest_ok := forest_sec.size() >= 3
	var has_wood := false
	for e in forest_sec:
		if str(e.get("id", "")) == ItemCatalog.WOOD:
			has_wood = true
			break
	var lake_ok := (
		SurfaceBiomeCatalog.lake_chance_mult(SurfaceBiomeCatalog.SWAMP) > 1.4
		and SurfaceBiomeCatalog.lake_chance_mult(SurfaceBiomeCatalog.DESERT) < 0.7
		and SurfaceBiomeCatalog.lake_guarantee_half_width(SurfaceBiomeCatalog.SWAMP)
		> SurfaceBiomeCatalog.lake_guarantee_half_width(SurfaceBiomeCatalog.ASHLAND)
	)
	var leaf_ok := WeatherCatalog.leaf_state(SeasonCatalog.STORM) == WeatherCatalog.LEAF_FALLING
	var ok := uniq_ok and forest_ok and has_wood and lake_ok and leaf_ok
	return {
		"ok": ok,
		"detail": "uniq=%s forest=%s wood=%s lake=%s leaf=%s"
		% [uniq_ok, forest_ok, has_wood, lake_ok, leaf_ok],
	}


func check_layer_threats() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null:
		return {"ok": false, "detail": "no state"}
	var L := LayerThreatCatalog
	var map_ok := (
		L.kind_for_layer(StrataLayerCatalog.ICE) == L.COLD
		and L.kind_for_layer(StrataLayerCatalog.TOXIC) == L.TOXIC
		and L.kind_for_layer(StrataLayerCatalog.MAGMA) == L.HEAT
		and L.kind_for_layer(StrataLayerCatalog.TBA) == L.DARK
		and L.kind_at(state.world_height_tiles - 2, state.surface_y_tiles, state.world_height_tiles) == L.HEAT
	)
	var sys := get_tree().get_first_node_in_group("layer_threats")
	var prev := state.active_threats.duplicate()
	state.active_threats = PackedStringArray()
	var m0 := state.move_speed_multiplier()
	state.active_threats = PackedStringArray([L.COLD])
	var slow_ok := state.move_speed_multiplier() < m0
	state.active_threats = prev
	var ok := map_ok and slow_ok and sys != null
	return {"ok": ok, "detail": "map=%s slow=%s system=%s" % [map_ok, slow_ok, sys != null]}


func check_hull_health() -> Dictionary:
	var state := GameStateStore.get_state()
	var prev_hp := state.hp
	var prev_ore := state.item_count(ItemCatalog.ORE)
	state.restore_full_hp()
	var full := state.hp
	state.damage_player(10.0, "test")
	var after_hit := state.hp
	state.heal_player(5.0)
	var after_heal := state.hp
	var safe_fall := HealthCatalog.fall_damage(HealthCatalog.SAFE_FALL_SPEED - 1.0)
	var hard_fall := HealthCatalog.fall_damage(HealthCatalog.SAFE_FALL_SPEED + 300.0)
	state.add_item(ItemCatalog.ORE, 40 - prev_ore if prev_ore < 40 else 0)
	var before_pen := state.item_count(ItemCatalog.ORE)
	var lost: Dictionary = HealthSystem.apply_death_penalty(state)
	var lost_ore := int(lost.get(ItemCatalog.ORE, 0))
	var ok := (
		is_equal_approx(full, state.max_hp())
		and is_equal_approx(after_hit, full - 10.0)
		and is_equal_approx(after_heal, full - 5.0)
		and safe_fall == 0.0
		and hard_fall > 0.0
		and lost_ore == int(floor(float(before_pen) * HealthCatalog.DEATH_LOSS_FRACTION))
	)
	state.add_item(ItemCatalog.ORE, prev_ore - state.item_count(ItemCatalog.ORE))
	state.hp = prev_hp
	state.hp_changed.emit(state.hp, state.max_hp())
	return {"ok": ok, "detail": "hit=%.0f heal=%.0f fall=%.1f lost_ore=%d" % [after_hit, after_heal, hard_fall, lost_ore]}


func check_rig_items_craft() -> Dictionary:
	var state := GameStateStore.get_state()
	var saved := {}
	for id in [ItemCatalog.ORE, ItemCatalog.SCRAP, ItemCatalog.MINERAL, ItemCatalog.SCAFFOLD, ItemCatalog.RECALL_BEACON]:
		saved[id] = state.item_count(id)
	state.add_item(ItemCatalog.ORE, 20)
	state.add_item(ItemCatalog.SCRAP, 10)
	state.add_item(ItemCatalog.MINERAL, 2)
	state.at_surface = true ## the harness crafts wherever it stands
	var sc := Crafting.try_craft(state, "scaffold")
	var rb := Crafting.try_craft(state, "recall_beacon")
	var ok := (
		bool(sc.get("ok", false))
		and state.item_count(ItemCatalog.SCAFFOLD) == int(saved[ItemCatalog.SCAFFOLD]) + 4
		and bool(rb.get("ok", false))
		and state.item_count(ItemCatalog.RECALL_BEACON) == int(saved[ItemCatalog.RECALL_BEACON]) + 1
		and WorldTiles.dig_hardness(WorldTiles.SCAFFOLD) == 0
	)
	for id in saved.keys():
		state.add_item(id, int(saved[id]) - state.item_count(id))
	return {"ok": ok, "detail": "scaffold=%s beacon=%s" % [sc.get("ok"), rb.get("ok")]}


## Loose sand falls straight, slides off a ledge, and never moves into the player.
func check_falling_blocks() -> Dictionary:
	var fall = get_tree().get_first_node_in_group("falling_blocks")
	var g := _grid()
	if fall == null or g == null or _dig == null or _player == null:
		return {"ok": false, "detail": "missing falling system/grid/player"}
	var S := WorldTiles.SAND
	var R := WorldTiles.STONE
	var E := WorldGrid.EMPTY
	var pc := _dig.cell_at_world(_player.global_position)
	var o := Vector2i(pc.x + 60, clampi(pc.y + 40, 20, g.height - 20))
	## Layout rows y=0..3: column A at x=0 (fall), ledge B at x=4 (slide right).
	var plan := {}
	## Row -1 is a stone lid so natural loose ground above cannot refill the columns.
	for y in range(-1, 4):
		for x in range(-1, 7):
			plan[o + Vector2i(x, y)] = R
	plan[o] = S
	plan[o + Vector2i(0, 1)] = E
	plan[o + Vector2i(0, 2)] = E
	plan[o + Vector2i(4, 0)] = S
	plan[o + Vector2i(5, 0)] = E
	plan[o + Vector2i(5, 1)] = E
	## Player guard: sand right above the player with the player's cell open.
	plan[pc + Vector2i(0, -1)] = S
	plan[pc] = E
	var saved := {}
	for c in plan:
		saved[c] = g.get_effective_cell(c)
		g.set_atlas_cell(c, int(plan[c]))
	## Straight falls always happen; force the slide roll so the ledge case is deterministic.
	fall.slide_chance = 1.0
	fall.wake_around(o + Vector2i(0, 1))
	fall.wake_around(o + Vector2i(5, 1))
	fall.wake_around(pc)
	for _i in FallingBlockSystem.WARN_STEPS + 6:
		fall.step_all()
	fall.slide_chance = 0.3
	var fell: bool = g.get_effective_cell(o + Vector2i(0, 2)) == S and g.get_effective_cell(o) == E
	var slid: bool = g.get_effective_cell(o + Vector2i(5, 1)) == S and g.get_effective_cell(o + Vector2i(4, 0)) == E
	var held: bool = g.get_effective_cell(pc + Vector2i(0, -1)) == S and g.get_effective_cell(pc) == E
	for c in saved:
		g.set_atlas_cell(c, int(saved[c]))
		var a := int(saved[c])
		if a == E:
			_ground.erase_cell(c)
		else:
			_ground.set_cell(c, WorldTiles.paint_source_id(a), WorldTiles.paint_coords(a, g.canonical_cell(c)))
	fall.step_all()
	return {"ok": fell and slid and held, "detail": "fell=%s slid=%s held_over_player=%s" % [fell, slid, held]}


func _run(check_name: String, fn: Callable) -> Dictionary:
	var result: Dictionary = fn.call()
	return {
		"name": check_name,
		"ok": bool(result.get("ok", false)),
		"detail": str(result.get("detail", "")),
	}


func _grid() -> WorldGrid:
	if _world != null and _world.has_method("get_grid"):
		return _world.call("get_grid") as WorldGrid
	return null


func _find_tile(atlas_x: int) -> Vector2i:
	var g := _grid()
	if g == null:
		return Vector2i(-1, -1)
	var canon := g.find_atlas(atlas_x)
	if canon.x < 0:
		return canon
	var state := GameStateStore.get_state()
	var virtual_cell := canon
	if _player != null and _ground != null and state != null:
		var pref := _ground.local_to_map(_ground.to_local(_player.global_position))
		virtual_cell = state.nearest_virtual_cell(pref, canon)
	if _world != null and _world.has_method("ensure_visible"):
		_world.call("ensure_visible", virtual_cell)
	return virtual_cell


## Any hand-diggable ground tile. Biome worlds swap dirt for sand, snow, ash, mud or void soil.
func _find_soft_tile() -> Vector2i:
	for atlas in [WorldTiles.DIRT, WorldTiles.GRASS, WorldTiles.SAND, WorldTiles.SNOW,
			WorldTiles.ASH, WorldTiles.MUD, WorldTiles.VOID_SOIL, WorldTiles.SANDSTONE,
			WorldTiles.PRISM_CRUST]:
		var cell := _find_tile(atlas)
		if cell.x >= 0:
			return cell
	return Vector2i(-1, -1)


func _band_world_y(band: int) -> float:
	var tile := float(GameStateStore.TILE_SIZE)
	var surface := float(WorldTiles.SURFACE_Y) * tile
	var hold := float(WorldTiles.BG_SURFACE_HOLD)
	match band:
		WorldTiles.DepthBand.SURFACE:
			return surface - tile
		WorldTiles.DepthBand.DIRT:
			## Past sky hold so latch leaves SURFACE (hold is 20+).
			return surface + (hold + 4.0) * tile
		WorldTiles.DepthBand.STONE:
			return surface + float((WorldTiles.BAND_DIRT_END + WorldTiles.BAND_STONE_END) / 2) * tile
		WorldTiles.DepthBand.DEEP:
			return surface + float((WorldTiles.BAND_STONE_END + WorldTiles.BAND_DEEP_END) / 2) * tile
		_:
			return surface + float(WorldTiles.BAND_DEEP_END + 20) * tile


func _build_debug_ui() -> void:
	_panel = CanvasLayer.new()
	_panel.layer = 80
	_panel.visible = false
	add_child(_panel)
	var root := PanelContainer.new()
	root.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	root.offset_left = -360.0
	root.offset_top = 12.0
	root.offset_right = -12.0
	root.offset_bottom = 280.0
	_panel.add_child(root)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	root.add_child(margin)
	var vbox := VBoxContainer.new()
	margin.add_child(vbox)
	var title := Label.new()
	title.text = "Build mode (F1)"
	vbox.add_child(title)
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.text = (
		"F2 +ore · F3 dig lv+ · F5 rig kit (gear) · F6 run checks\n"
		+ "F7 crash site · F8 stone · F4 crystal · F12 core heat · F9 new world · F10 break core · F11 caves\n"
		+ "Shift+: F2 all resources · F3 +5 SP · F5 bench tier · F7 next unlock · F9 rebirth+1 · F12 heal\n"
		+ "Shift+: F4 god mode · F6 hull -25\n"
		+ "Ctrl+: F2 gas · F3 lava · F4 crumble floor · F5 cave-in\n"
		+ "Ctrl+: B borer · M mite · N flitter · K clear creatures / toggle spawns\n"
		+ "Ctrl+: R ruin · V vault (+key) · J mother lode · L next landmark\n"
		+ "Ctrl+: U +10 SP · I take a Core perk\n"
		+ "Ctrl+: E meteor · T storm · Y trader drone"
	)
	vbox.add_child(help)
	_log_label = Label.new()
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.text = "Press F6 to run mechanic checks."
	vbox.add_child(_log_label)


func _toggle_debug() -> void:
	_visible_debug = not _visible_debug
	_panel.visible = _visible_debug
	if _visible_debug:
		_refresh_debug_log()


func _flash(msg: String) -> void:
	if _log_label:
		_log_label.text = msg + "\n" + _format_report(_last_report)
	print("[MechanicHarness] ", msg)


func _refresh_debug_log() -> void:
	if _log_label:
		_log_label.text = _format_report(_last_report if not _last_report.is_empty() else snapshot())


func _format_report(report: Dictionary) -> String:
	if report.has("results"):
		var lines: PackedStringArray = []
		lines.append("passed=%s failed=%s" % [report.get("passed"), report.get("failed")])
		for r in report.get("results", []):
			lines.append("%s %s — %s" % ["OK" if r.get("ok") else "FAIL", r.get("name"), r.get("detail")])
		return "\n".join(lines)
	return str(report)


func _grant_unlock(state: GameStateStore, id: String) -> void:
	if state.has_unlock(id):
		return
	var arr: Array = Array(state.unlocked_features)
	arr.append(id)
	state.unlocked_features = PackedStringArray(arr)


func _count_dirt_ores_sample(map_seed: int, circ: int, height: int, surface_y: int) -> Dictionary:
	var mineral := 0
	var artifact := 0
	var stone_mineral := 0
	var chunks_x: int = maxi(1, circ / ChunkGenerator.CHUNK_SIZE)
	var chunks_y: int = maxi(1, int(ceili(float(height) / float(ChunkGenerator.CHUNK_SIZE))))
	for cy in mini(chunks_y, 4):
		for cx in mini(chunks_x, 8):
			var data: PackedInt32Array = ChunkGenerator.generate(
				map_seed, Vector2i(cx, cy), circ, height, surface_y
			)
			for i in data.size():
				var a: int = data[i]
				if a == WorldTiles.MINERAL:
					mineral += 1
					if cy >= 2:
						stone_mineral += 1
				elif a == WorldTiles.ARTIFACT:
					artifact += 1
	return {"mineral": mineral, "artifact": artifact, "stone_mineral": stone_mineral}
