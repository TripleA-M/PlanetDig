extends CanvasLayer
## Dig overview — only visible when has_minimap unlock is true.

@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var world_path: NodePath = NodePath("../World")

var _dig: DigSystem
var _world: Node
var _panel: PanelContainer
var _draw: Control
var _label: Label
var _known: Dictionary = {} ## "x,y" -> atlas or -1 dug


func _ready() -> void:
	layer = 15
	set_process(false)
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_world = get_node_or_null(world_path)
	_build()
	var state := GameStateStore.get_state()
	if state != null:
		state.unlocks_changed.connect(_on_unlocks)
		state.world_regenerated.connect(func(_i): _known.clear(); queue_redraw_map())
	if _dig != null:
		_dig.dug.connect(_on_dug)
		_dig.chipped.connect(func(c, _r, _m, _a): _mark(c, true))
		_dig.target_changed.connect(func(c, v): if v: _mark(c, true))
	_on_unlocks()


func _process(_delta: float) -> void:
	## Only runs while minimap unlocked (see _on_unlocks).
	if _draw:
		_draw.queue_redraw()


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.offset_left = -188
	_panel.offset_top = 8
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_right = -48
	_panel.offset_bottom = 128
	_panel.theme = DigTokens.theme()
	add_child(_panel)

	var v := VBoxContainer.new()
	_panel.add_child(v)

	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 16)
	v.add_child(_label)

	_draw = Control.new()
	_draw.custom_minimum_size = Vector2(132, 88)
	_draw.draw.connect(_draw_map)
	v.add_child(_draw)


func _on_unlocks() -> void:
	var state := GameStateStore.get_state()
	var on := state != null and state.has_minimap
	_panel.visible = on
	set_process(on)
	if on:
		queue_redraw_map()


func queue_redraw_map() -> void:
	var state := GameStateStore.get_state()
	if state != null and _label != null:
		_label.text = "MAP · tier %d" % state.resource_tier
	if _draw:
		_draw.queue_redraw()


func _on_dug(cell: Vector2i, _ore: int, _atlas: int) -> void:
	_mark(cell, false)


func _mark(cell: Vector2i, _solid: bool) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	var c := state.wrap_cell(cell)
	_known["%d,%d" % [c.x, c.y]] = 1
	queue_redraw_map()


func _draw_map() -> void:
	var state := GameStateStore.get_state()
	if state == null or _draw == null:
		return
	var w: int = state.world_width_tiles
	var h: int = state.world_height_tiles
	var sz := _draw.size
	_draw.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.1, 0.12, 0.9), true)
	if w <= 0 or h <= 0:
		return
	var scale_x := sz.x / float(w)
	var scale_y := sz.y / float(h)
	for key in _known.keys():
		var parts := str(key).split(",")
		if parts.size() < 2:
			continue
		var x := int(parts[0])
		var y := int(parts[1])
		var px := x * scale_x
		var py := y * scale_y
		_draw.draw_rect(Rect2(px, py, maxf(scale_x, 1.0), maxf(scale_y, 1.0)), Color(0.75, 0.7, 0.35, 0.85), true)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player != null and _dig != null:
		var pc := _dig.cell_at_world(player.global_position)
		pc = state.wrap_cell(pc)
		_draw.draw_circle(Vector2(pc.x * scale_x, pc.y * scale_y), 2.5, Color(0.3, 0.95, 0.5))
