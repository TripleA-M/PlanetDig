extends Node2D
## The selected hotbar item, or else the dig tool, carried in the robot's front hand.
## Jabs toward the target on each dig hit. Pure presentation.

@export var player_path: NodePath = NodePath("..")
@export var dig_system_path: NodePath = NodePath("../../DigSystem")
@export var item_size: float = 7.0
@export var tool_size: float = 10.0
@export var carry_offset: Vector2 = Vector2(7.0, 2.0)
@export var bob_amp: float = 0.8
@export var bob_speed: float = 3.2

var _player: CharacterBody2D
var _dig: DigSystem
var _icon: Sprite2D
var _t: float = 0.0
var _shown_item_id: String = ""
## Dig punch: 1 on hit, decays; the item jabs toward the target and snaps back.
var _punch: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as CharacterBody2D
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_icon = Sprite2D.new()
	_icon.name = "Icon"
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.visible = false
	add_child(_icon)
	if _dig != null:
		_dig.chipped.connect(func(_c: Vector2i, _r: int, _m: int, _a: int) -> void: _punch = 1.0)
		_dig.dug.connect(func(_c: Vector2i, _o: int, _a: int) -> void: _punch = 1.0)
	var state := GameStateStore.get_state()
	if state != null and state.has_signal("hotbar_changed"):
		state.hotbar_changed.connect(_sync_item)
		state.dig_level_changed.connect(func(_l: int) -> void: _sync_item())
	_sync_item()


func _sync_item() -> void:
	var state := GameStateStore.get_state()
	var id := ""
	if state != null:
		id = state.selected_hotbar_item()
		## Only show when the stack is non-empty.
		if id != "" and state.item_count(id) <= 0:
			id = ""
	## Bare hands are already on the sprite; a built tool shows when nothing else is held.
	var tool_level := 0
	if state != null and id == "":
		tool_level = state.dig_level
	var key := id if id != "" else ("tool_%d" % tool_level if tool_level > 0 else "")
	if key != _shown_item_id:
		_shown_item_id = key
		var tex: Texture2D = null
		if id != "":
			tex = HotbarCatalog.load_icon(id)
		elif tool_level > 0:
			tex = ToolCatalog.icon(tool_level)
		_icon.texture = tex
		if tex != null:
			var px := tool_size if id == "" else item_size
			_icon.scale = Vector2.ONE * (px / maxf(float(tex.get_width()), 1.0))
	_icon.visible = _icon.texture != null


func _process(delta: float) -> void:
	if _player == null:
		return
	_t += delta
	## Keep in sync if the stack empties mid-use without a hotbar signal.
	if Engine.get_process_frames() % 15 == 0:
		_sync_item()
	_punch = move_toward(_punch, 0.0, delta * 7.0)
	var facing: Vector2 = _player.get("facing")
	var side := -1.0 if facing.x < 0.0 else 1.0
	var aim := Vector2(side, 0.0)
	if _dig != null and _dig.has_selection:
		aim = (_dig.cell_world_center(_dig.selected_cell) - _player.global_position).normalized()
	var carry := Vector2(carry_offset.x * side, carry_offset.y + sin(_t * bob_speed) * bob_amp)
	_icon.flip_h = side < 0.0
	_icon.position = carry + aim * (_punch * _punch) * 5.0
