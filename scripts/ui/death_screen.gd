extends CanvasLayer
class_name DeathScreen
## "HULL BREACHED" overlay shown between death and crater respawn; lists dropped resources.

var _root: Control
var _dim: ColorRect
var _title: Label
var _cause: Label
var _lost: Label
var _hint: Label
var _t: float = 0.0
var _active: bool = false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.12, 0.0, 0.0, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	_root.add_child(box)
	_title = _make_label(box, "HULL BREACHED", 64, DigTokens.DANGER)
	_cause = _make_label(box, "", 24, DigTokens.TEXT_PRIMARY)
	_lost = _make_label(box, "", 16, DigTokens.AMBER)
	_hint = _make_label(box, "Rebooting at crash site…", 16, DigTokens.TEXT_MUTED)
	_root.visible = false
	var st := GameStateStore.get_state()
	st.player_died.connect(_on_died)
	call_deferred("_bind_health")


func _bind_health() -> void:
	var hs := get_tree().get_first_node_in_group("health_system")
	if hs == null:
		return
	hs.connect("respawning", _on_respawning)
	hs.connect("respawned", _on_respawned)


func _make_label(parent: Control, text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", 8)
	parent.add_child(l)
	return l


func _on_died(source: String) -> void:
	_cause.text = "Cause: %s" % HealthCatalog.source_label(source)
	_lost.text = ""
	_t = 0.0
	_active = true
	_root.visible = true


func _on_respawning(lost: Dictionary) -> void:
	if lost.is_empty():
		_lost.text = "Cargo intact."
		return
	var parts: PackedStringArray = []
	for id in lost.keys():
		parts.append("-%d %s" % [int(lost[id]), ItemCatalog.display_name(String(id))])
	_lost.text = "Dropped: " + ", ".join(parts)


func _on_respawned() -> void:
	_active = false


func _process(delta: float) -> void:
	if not _root.visible:
		return
	_t += delta
	if _active:
		## Dim waits a beat so the robot's pixel breakdown reads first.
		_dim.color.a = minf(0.72, maxf(0.0, _t - 0.5) * 1.6)
		var s := 1.0 + 0.25 * maxf(0.0, 1.0 - _t * 3.0)
		_title.pivot_offset = _title.size * 0.5
		_title.scale = Vector2(s, s)
		_title.modulate.a = minf(1.0, _t * 3.0)
		_hint.modulate.a = 0.55 + 0.45 * sin(_t * 4.0)
	else:
		_dim.color.a = maxf(0.0, _dim.color.a - delta * 1.8)
		_root.modulate.a = _dim.color.a / 0.72
		if _dim.color.a <= 0.0:
			_root.visible = false
			_root.modulate.a = 1.0
