extends Node2D
class_name CaveDebugOverlay
## Debug visualization for cave graph, carved cells, regions, spawn markers.
## Toggle with F11 while playing (PROCESS_MODE_ALWAYS).


@export var tile_size: float = 16.0
@export var draw_mask: bool = true
@export var draw_graph: bool = true
@export var draw_markers: bool = true
@export var draw_regions: bool = false

var _enabled: bool = false
var _cam: Camera2D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 80
	add_to_group("cave_debug")
	visible = false
	_cam = get_viewport().get_camera_2d()



func _unhandled_input(event: InputEvent) -> void:
	if not BuildMode.enabled():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			toggle()
			get_viewport().set_input_as_handled()


func toggle() -> void:
	_enabled = not _enabled
	visible = _enabled
	queue_redraw()


func _process(_delta: float) -> void:
	if _enabled:
		queue_redraw()


func _draw() -> void:
	if not _enabled:
		return
	var plan: CavePlan = CaveGenerator.last_plan
	if plan == null or plan.width <= 0:
		return
	var origin := Vector2.ZERO
	if _cam == null:
		_cam = get_viewport().get_camera_2d()
	if _cam != null:
		## Draw in world space; this node should be under Main/World or Main.
		pass

	var ts: float = tile_size
	var view_center: Vector2 = _cam.global_position if _cam else Vector2.ZERO
	var view_half := Vector2(640, 360)
	if get_viewport():
		view_half = get_viewport().get_visible_rect().size * 0.5 / maxf(_cam.zoom.x if _cam else 1.0, 0.01)
	var min_x: int = int(floor((view_center.x - view_half.x) / ts)) - 2
	var max_x: int = int(ceil((view_center.x + view_half.x) / ts)) + 2
	var min_y: int = maxi(0, int(floor((view_center.y - view_half.y) / ts)) - 2)
	var max_y: int = mini(plan.height - 1, int(ceil((view_center.y + view_half.y) / ts)) + 2)

	if draw_mask:
		for y in range(min_y, max_y + 1):
			for vx in range(min_x, max_x + 1):
				var x: int = posmod(vx, plan.width)
				if not plan.is_open(x, y):
					continue
				var col := Color(0.2, 0.75, 1.0, 0.18)
				if plan.is_skeleton(x, y):
					col = Color(0.3, 1.0, 0.5, 0.22)
				if draw_regions and plan.region_ids.size() == plan.width * plan.height:
					var rid: int = plan.region_ids[y * plan.width + x]
					if rid >= 0:
						col = Color.from_hsv(fmod(float(rid) * 0.17, 1.0), 0.55, 0.9, 0.2)
				draw_rect(Rect2(Vector2(vx, y) * ts, Vector2(ts, ts)), col, true)

	if draw_graph:
		for e in plan.edges:
			var a := plan.node_by_id(int(e["a"]))
			var b := plan.node_by_id(int(e["b"]))
			if a.is_empty() or b.is_empty():
				continue
			var ca: Vector2i = a["cell"]
			var cb: Vector2i = b["cell"]
			var pa := _nearest_virtual(ca, view_center, plan.width, ts)
			var pb := _nearest_virtual(cb, view_center, plan.width, ts)
			var ec := Color(1.0, 0.85, 0.2, 0.7) if bool(e.get("shaft", false)) else Color(1.0, 0.5, 0.1, 0.55)
			draw_line(pa, pb, ec, 1.5)
		for n in plan.nodes:
			var cell: Vector2i = n["cell"]
			var p := _nearest_virtual(cell, view_center, plan.width, ts)
			var t: int = int(n.get("type", 0))
			var nc := _color_for_type(t)
			draw_circle(p, 3.5, nc)

	if draw_markers:
		for m in plan.spawn_markers:
			var cell2: Vector2i = m["cell"]
			var p2 := _nearest_virtual(cell2, view_center, plan.width, ts)
			draw_rect(Rect2(p2 - Vector2(3, 3), Vector2(6, 6)), Color(1, 0.2, 0.3, 0.85), false, 1.0)

	## Entrance / deepest.
	if plan.entrance_cell.x >= 0:
		var pe := _nearest_virtual(plan.entrance_cell, view_center, plan.width, ts)
		draw_circle(pe, 6.0, Color(0.2, 1.0, 0.4, 0.9))
	if plan.deepest_cell.x >= 0:
		var pd := _nearest_virtual(plan.deepest_cell, view_center, plan.width, ts)
		draw_circle(pd, 6.0, Color(1.0, 0.3, 1.0, 0.9))


func _nearest_virtual(cell: Vector2i, view_center: Vector2, width: int, ts: float) -> Vector2:
	var ideal_x: float = view_center.x / ts
	var best_x: int = cell.x
	var best_d: float = INF
	for k in range(-2, 3):
		var vx: int = cell.x + k * width
		var d: float = absf(float(vx) - ideal_x)
		if d < best_d:
			best_d = d
			best_x = vx
	return Vector2(float(best_x) + 0.5, float(cell.y) + 0.5) * ts


func _color_for_type(t: int) -> Color:
	match t:
		CavePlan.NodeType.ENTRANCE:
			return Color(0.3, 1.0, 0.4)
		CavePlan.NodeType.TUNNEL:
			return Color(0.8, 0.8, 0.8)
		CavePlan.NodeType.SMALL_ROOM:
			return Color(0.5, 0.8, 1.0)
		CavePlan.NodeType.MEDIUM_ROOM:
			return Color(0.3, 0.6, 1.0)
		CavePlan.NodeType.LARGE_CHAMBER:
			return Color(0.2, 0.4, 1.0)
		CavePlan.NodeType.DEAD_END:
			return Color(1.0, 0.9, 0.2)
		CavePlan.NodeType.TREASURE_ROOM:
			return Color(1.0, 0.6, 0.1)
		_:
			return Color.WHITE
