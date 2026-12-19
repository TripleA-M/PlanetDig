extends Node
class_name DigSystem
## Dig aim (nearest in direction) + multi-hit block HP (chip then break).
## Includes blast radius dig helper.

signal dug(cell: Vector2i, ore_gained: int, atlas_x: int)
signal chipped(cell: Vector2i, remaining: int, max_hp: int, atlas_x: int)
signal dig_blocked(cell: Vector2i, atlas_x: int, hardness: int)
signal target_changed(cell: Vector2i, valid: bool)
signal cell_hp_changed(cell: Vector2i, remaining: int, max_hp: int)

@export var tile_layer_path: NodePath
@export var world_path: NodePath = NodePath("../World")
@export var dig_cooldown: float = 0.28
@export var dig_range_tiles: float = 3.5

var _layer: TileMapLayer
var _world: Node
var _cooldown_left: float = 0.0
var last_dug_atlas: int = -1
var selected_cell: Vector2i = Vector2i(-9999, -9999)
var has_selection: bool = false
var highlighted_cell: Vector2i:
	get:
		return selected_cell
var highlight_valid: bool = false
var last_aim_dir: Vector2i = Vector2i.ZERO
var last_dig_destroyed: bool = false
var _cell_hp: Dictionary = {}
var _spill_at: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group("dig_system")
	if tile_layer_path != NodePath(""):
		_layer = get_node(tile_layer_path) as TileMapLayer
	_world = get_node_or_null(world_path)
	var state := GameStateStore.get_state()
	if state != null and not state.world_regenerated.is_connected(_on_world_regenerated):
		state.world_regenerated.connect(_on_world_regenerated)
	if state != null:
		state.cargo_spilled.connect(_on_cargo_spilled)


## A full hold drops what the last dig yielded where the block was.
func _on_cargo_spilled(id: String, amount: int, credits: float) -> void:
	DroppedLoot.spawn(self, _spill_at, id, amount, credits)


func _on_world_regenerated(_info: Dictionary) -> void:
	clear_all_cell_hp()


func _process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)


func set_layer(layer: TileMapLayer) -> void:
	_layer = layer


func get_layer() -> TileMapLayer:
	return _layer


func _grid():
	if _world != null and _world.has_method("get_grid"):
		return _world.call("get_grid")
	return null


func can_dig() -> bool:
	return _cooldown_left <= 0.0 and _layer != null and _grid() != null


func clear_all_cell_hp() -> void:
	_cell_hp.clear()


## Drop partial dig damage on a cell (its block moved away or fell in).
func forget_cell_hp(cell: Vector2i) -> void:
	var state = GameStateStore.get_state()
	if state != null:
		_cell_hp.erase(state.wrap_cell(cell))


func cell_at_world(world_pos: Vector2) -> Vector2i:
	if _layer == null:
		return Vector2i(-9999, -9999)
	return _layer.local_to_map(_layer.to_local(world_pos))


func cell_world_center(cell: Vector2i) -> Vector2:
	if _layer == null:
		return Vector2.ZERO
	return _layer.to_global(_layer.map_to_local(cell))


func effective_dig_range_tiles() -> float:
	var state := GameStateStore.get_state()
	var bonus := 0.0
	if state != null:
		bonus = state.skill_dig_range_bonus
	return dig_range_tiles + bonus


func is_in_dig_range(from_world: Vector2, cell: Vector2i) -> bool:
	if _layer == null:
		return false
	var center := cell_world_center(cell)
	var max_dist := effective_dig_range_tiles() * float(GameStateStore.TILE_SIZE)
	return from_world.distance_to(center) <= max_dist


func is_diggable_cell(cell: Vector2i) -> bool:
	var g = _grid()
	if g == null:
		return false
	var atlas_x: int = g.get_effective_cell(cell)
	if atlas_x == WorldGrid.EMPTY:
		return false
	if WorldTiles.is_lake(atlas_x) or WorldTiles.is_hull(atlas_x):
		return false
	## Bottom row is bedrock: digging it would open the void under the world.
	if cell.y >= g.height - 1:
		return false
	return WorldTiles.is_solid(atlas_x) or WorldTiles.is_prop(atlas_x)


func get_cell_max_hp(cell: Vector2i) -> int:
	var g = _grid()
	if g == null:
		return 1
	var atlas_x: int = g.get_effective_cell(cell)
	if atlas_x == WorldGrid.EMPTY:
		return 1
	return maxi(1, WorldTiles.cell_dig_hp(atlas_x, cell))


func get_cell_hp(cell: Vector2i) -> int:
	var state = GameStateStore.get_state()
	var key = state.wrap_cell(cell)
	if _cell_hp.has(key):
		return int(_cell_hp[key])
	return get_cell_max_hp(cell)


func clear_selection() -> void:
	if not has_selection and not highlight_valid:
		return
	has_selection = false
	highlight_valid = false
	selected_cell = Vector2i(-9999, -9999)
	target_changed.emit(selected_cell, false)


func _set_selection(cell: Vector2i, from_world: Vector2) -> void:
	selected_cell = cell
	has_selection = true
	highlight_valid = is_diggable_cell(cell) and is_in_dig_range(from_world, cell)
	target_changed.emit(selected_cell, highlight_valid)


func find_diggable_along(from_world: Vector2, dir: Vector2i) -> Vector2i:
	## Closest diggable in dig range in that 8-way direction (cardinal or diagonal).
	if dir == Vector2i.ZERO or _layer == null:
		return Vector2i(-9999, -9999)
	var origin := cell_at_world(from_world)
	var radius: int = maxi(1, int(ceil(effective_dig_range_tiles())) + 1)
	var best := Vector2i(-9999, -9999)
	var best_dist := INF
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx == 0 and dy == 0:
				continue
			if not _offset_matches_aim(Vector2i(dx, dy), dir):
				continue
			var cell := origin + Vector2i(dx, dy)
			if not is_in_dig_range(from_world, cell):
				continue
			if not is_diggable_cell(cell):
				continue
			var dist := from_world.distance_squared_to(cell_world_center(cell))
			if dist < best_dist:
				best_dist = dist
				best = cell
	return best


func _offset_matches_aim(offset: Vector2i, dir: Vector2i) -> bool:
	if dir.x != 0 and signi(offset.x) != signi(dir.x):
		return false
	if dir.y != 0 and signi(offset.y) != signi(dir.y):
		return false
	if dir.x == 0:
		return absi(offset.y) >= absi(offset.x)
	if dir.y == 0:
		return absi(offset.x) >= absi(offset.y)
	## Diagonal: both axes must contribute (true quadrant).
	return offset.x != 0 and offset.y != 0


func hold_aim(from_world: Vector2, dir: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	last_aim_dir = dir
	var cell := find_diggable_along(from_world, dir)
	if cell.x < -9000:
		_set_selection(cell_at_world(from_world) + dir, from_world)
		return
	if cell != selected_cell or not highlight_valid:
		_set_selection(cell, from_world)
	else:
		refresh_selection(from_world)


func refresh_selection(from_world: Vector2) -> void:
	if not has_selection:
		return
	var valid := is_diggable_cell(selected_cell) and is_in_dig_range(from_world, selected_cell)
	if not valid:
		clear_selection()
		return
	if not highlight_valid:
		highlight_valid = true
		target_changed.emit(selected_cell, true)


func try_dig_targeted(from_world: Vector2 = Vector2.ZERO, hold_dir: Vector2i = Vector2i.ZERO) -> bool:
	if not has_selection or not highlight_valid:
		return false
	var ok := try_dig_cell(selected_cell)
	if not ok:
		return false
	if not last_dig_destroyed:
		target_changed.emit(selected_cell, highlight_valid)
		return true
	var dir := hold_dir if hold_dir != Vector2i.ZERO else last_aim_dir
	if dir != Vector2i.ZERO and from_world != Vector2.ZERO:
		hold_aim(from_world, dir)
	else:
		clear_selection()
	return true


func try_dig_cell(cell: Vector2i) -> bool:
	last_dig_destroyed = false
	if not can_dig():
		return false
	var g = _grid()
	var state = GameStateStore.get_state()
	var atlas_x: int = g.get_effective_cell(cell)
	if atlas_x == WorldGrid.EMPTY:
		return false
	if WorldTiles.is_lake(atlas_x) or WorldTiles.is_hull(atlas_x):
		return false
	if cell.y >= g.height - 1:
		return false
	var hardness := WorldTiles.cell_dig_hardness(atlas_x, cell)
	if state.dig_power() < hardness:
		dig_blocked.emit(state.wrap_cell(cell), atlas_x, hardness)
		_cooldown_left = dig_cooldown * 0.45
		return false
	var key = state.wrap_cell(cell)
	var max_hp := maxi(1, WorldTiles.cell_dig_hp(atlas_x, cell))
	var hp: int = max_hp
	if _cell_hp.has(key):
		hp = int(_cell_hp[key])
	var chip := ToolCatalog.chip_damage(state.dig_level)
	hp -= chip
	_cooldown_left = dig_cooldown / state.dig_speed_multiplier()
	last_dug_atlas = atlas_x
	if hp > 0:
		_cell_hp[key] = hp
		chipped.emit(cell, hp, max_hp, atlas_x)
		cell_hp_changed.emit(cell, hp, max_hp)
		return true
	_cell_hp.erase(key)
	var gained := WorldTiles.ore_yield(atlas_x)
	g.dig_out(cell)
	if _layer != null:
		_layer.erase_cell(cell)
	_spill_at = cell_world_center(cell)
	state.load_fodder(atlas_x, cell)
	state.grant_dig_loot(atlas_x, gained, cell.y)
	## Persist dig holes into world_changes so Continue can skip full regen.
	state.request_save("dig", false)
	last_dig_destroyed = true
	dug.emit(cell, gained, atlas_x)
	cell_hp_changed.emit(cell, 0, max_hp)
	return true


func dig_until_destroyed(cell: Vector2i, max_hits: int = 32) -> bool:
	for _i in range(max_hits):
		_cooldown_left = 0.0
		if not is_diggable_cell(cell):
			return true
		if not try_dig_cell(cell):
			return false
		if last_dig_destroyed:
			return true
	return not is_diggable_cell(cell)


func try_blast_radius(center: Vector2i, radius: int = 1) -> int:
	## Instant-destroy diggable cells in Chebyshev radius if dig power clears hardness.
	var destroyed := 0
	var state = GameStateStore.get_state()
	if state == null:
		return 0
	var g = _grid()
	if g == null:
		return 0
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var cell := Vector2i(center.x + dx, center.y + dy)
			var atlas_x: int = g.get_effective_cell(cell)
			if atlas_x == WorldGrid.EMPTY:
				continue
			if WorldTiles.is_lake(atlas_x) or WorldTiles.is_hull(atlas_x):
				continue
			var hardness := WorldTiles.cell_dig_hardness(atlas_x, cell)
			if state.dig_power() < hardness:
				continue
			_cooldown_left = 0.0
			if dig_until_destroyed(cell, 48):
				destroyed += 1
	_cooldown_left = dig_cooldown * 1.6 / state.dig_speed_multiplier()
	return destroyed


## Dig a 1-wide tunnel along dir for `length` tiles (Line Digging).
func try_line_dig(origin: Vector2i, dir: Vector2i, length: int = 5) -> int:
	var destroyed := 0
	var state = GameStateStore.get_state()
	if state == null:
		return 0
	var step := dir
	if step == Vector2i.ZERO:
		step = Vector2i(0, 1)
	## Normalize to 8-way unit step.
	step = Vector2i(clampi(step.x, -1, 1), clampi(step.y, -1, 1))
	for i in range(maxi(1, length)):
		var cell := Vector2i(origin.x + step.x * i, origin.y + step.y * i)
		_cooldown_left = 0.0
		if dig_until_destroyed(cell, 48):
			destroyed += 1
	_cooldown_left = dig_cooldown * 1.25 / state.dig_speed_multiplier()
	return destroyed


func facing_cell_from(global_pos: Vector2, facing: Vector2) -> Vector2i:
	var tip := global_pos + facing.normalized() * float(GameStateStore.TILE_SIZE)
	return cell_at_world(tip)
