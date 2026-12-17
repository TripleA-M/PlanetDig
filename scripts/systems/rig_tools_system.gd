extends Node2D
class_name RigToolsSystem
## Keyboard rig tools: F places a Scaffold block, R channels a Recall Beacon back to the crash site.
## Scaffold target: the aimed empty cell next to the robot (arrows), else the cell under the feet
## (pillar up: jump, then F), else the cell in front. Draws the recall channel ring.

signal scaffold_placed(cell: Vector2i)
signal recall_started
signal recall_finished

const RECALL_CHANNEL := 1.2

@export var player_path: NodePath = NodePath("../Player")
@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var world_path: NodePath = NodePath("../World")

var _player: CharacterBody2D
var _dig: DigSystem
var _world: Node
var _recall_t: float = -1.0


func _ready() -> void:
	add_to_group("rig_tools")
	z_index = 30
	_player = get_node_or_null(player_path) as CharacterBody2D
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_world = get_node_or_null(world_path)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused or _player == null or not _player.is_physics_processing():
		return
	if event.is_action_pressed("place_scaffold") and not event.is_echo():
		if try_place_scaffold():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("recall") and not event.is_echo():
		start_recall()


func is_recalling() -> bool:
	return _recall_t >= 0.0


func start_recall() -> bool:
	var st := GameStateStore.get_state()
	if st == null or is_recalling() or st.item_count(ItemCatalog.RECALL_BEACON) < 1:
		_sfx("craft_fail")
		return false
	_recall_t = 0.0
	recall_started.emit()
	_sfx("recall")
	return true


func _process(delta: float) -> void:
	if _recall_t < 0.0:
		return
	if _player == null or not _player.is_physics_processing():
		_recall_t = -1.0 ## Died mid-channel.
		queue_redraw()
		return
	_recall_t += delta
	if _recall_t >= RECALL_CHANNEL:
		_finish_recall()
	queue_redraw()


func _finish_recall() -> void:
	_recall_t = -1.0
	var st := GameStateStore.get_state()
	if st == null or not st.spend_items({ItemCatalog.RECALL_BEACON: 1}):
		return
	if _world != null and _world.has_method("respawn_player_at_crater"):
		_world.call("respawn_player_at_crater")
	var hs := get_tree().get_first_node_in_group("health_system")
	if hs != null and hs.has_method("grant_grace"):
		hs.call("grant_grace", 1.5)
	FXLibrary.camera_nudge(self, 1.2)
	recall_finished.emit()
	st.request_save("recall", false)


func try_place_scaffold() -> bool:
	var st := GameStateStore.get_state()
	if st == null or _dig == null or _player == null:
		return false
	if st.item_count(ItemCatalog.SCAFFOLD) < 1:
		_sfx("craft_fail")
		return false
	var cell := _scaffold_target()
	if cell == Vector2i(-99999, -99999):
		_sfx("dig_blocked")
		return false
	if not st.spend_items({ItemCatalog.SCAFFOLD: 1}):
		return false
	var grid := _grid()
	grid.set_override(cell, WorldTiles.SCAFFOLD)
	var layer := _dig.get_layer()
	if layer != null:
		layer.set_cell(cell, WorldTiles.paint_source_id(WorldTiles.SCAFFOLD), WorldTiles.paint_coords(WorldTiles.SCAFFOLD, cell))
	## Standing inside the new block (pillar up): pop the robot on top of it.
	var top := _dig.cell_world_center(cell).y - 8.0
	if _overlaps_cell(cell):
		_player.global_position.y = top - 8.0
		_player.velocity.y = minf(_player.velocity.y, 0.0)
	scaffold_placed.emit(cell)
	_sfx("place")
	st.request_save("scaffold", false)
	var decor := get_tree().get_first_node_in_group("terrain_decor")
	if decor != null:
		decor.call("mark_dirty")
	return true


func _grid() -> WorldGrid:
	var tw := get_tree().get_first_node_in_group("tile_world")
	return tw.call("get_grid") as WorldGrid if tw != null else null


func _player_cell() -> Vector2i:
	return _dig.cell_at_world(_player.global_position)


func _scaffold_target() -> Vector2i:
	var pc := _player_cell()
	var aim := Vector2i.ZERO
	if Input.is_action_pressed("cursor_left"):
		aim.x -= 1
	if Input.is_action_pressed("cursor_right"):
		aim.x += 1
	if Input.is_action_pressed("cursor_up"):
		aim.y -= 1
	if Input.is_action_pressed("cursor_down"):
		aim.y += 1
	var candidates: Array[Vector2i] = []
	if aim != Vector2i.ZERO:
		candidates.append(pc + aim)
		candidates.append(pc + Vector2i(0, 1) + aim)
	## Under the feet: the body is 16 px tall centred on its origin; feet cell is one below centre.
	candidates.append(_dig.cell_at_world(_player.global_position + Vector2(0, 9)))
	var facing: Vector2 = _player.get("facing") if "facing" in _player else Vector2.RIGHT
	candidates.append(pc + Vector2i(int(signf(facing.x)), 1))
	candidates.append(pc + Vector2i(int(signf(facing.x)), 0))
	for c in candidates:
		if _can_place(c):
			return c
	return Vector2i(-99999, -99999)


func _can_place(cell: Vector2i) -> bool:
	var grid := _grid()
	if grid == null or not grid.in_bounds_y(cell.y):
		return false
	if WorldTiles.is_solid(grid.get_effective_cell(cell)):
		return false
	if cell.distance_to(_player_cell()) > 2.0:
		return false
	## Allow a cell overlapping the body only when it is the feet cell (pillar up while airborne).
	if _overlaps_cell(cell):
		var feet := _dig.cell_at_world(_player.global_position + Vector2(0, 9))
		return cell == feet and not _player.is_on_floor()
	return true


func _overlaps_cell(cell: Vector2i) -> bool:
	var c := _dig.cell_world_center(cell)
	var r := Rect2(c - Vector2(8, 8), Vector2(16, 16))
	var body := Rect2(_player.global_position - Vector2(5, 8), Vector2(10, 16))
	return r.intersects(body)


func _sfx(id: String) -> void:
	if has_node("/root/Sfx"):
		get_node("/root/Sfx").call("play", id, 0.04)


func _draw() -> void:
	if _recall_t < 0.0 or _player == null:
		return
	var k := clampf(_recall_t / RECALL_CHANNEL, 0.0, 1.0)
	var c := to_local(_player.global_position)
	var col := ArtPalette.role("tech", 0.85)
	draw_arc(c, 13.0, -PI * 0.5, -PI * 0.5 + TAU * k, 32, col, 2.0)
	draw_arc(c, 13.0 + 6.0 * k, 0, TAU, 32, Color(col, 0.35 * (1.0 - k)), 1.0)
	for i in 6:
		var a := float(i) / 6.0 * TAU + _recall_t * 6.0
		var rr := 18.0 * (1.0 - k) + 4.0
		draw_circle(c + Vector2(cos(a), sin(a)) * rr, 1.2, ArtPalette.light("cyan", 0.8))
	if k > 0.85:
		draw_rect(Rect2(c - Vector2(1.5, 200), Vector2(3, 200)), ArtPalette.light("cyan", (k - 0.85) * 5.0))
