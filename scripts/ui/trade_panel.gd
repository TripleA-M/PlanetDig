extends CanvasLayer
class_name TradePanel
## Trader drone deals (EventSystem opens it near the drone). Keyboard only:
## Up/Down pick, Enter trades, E or Esc closes. Pauses the game while open.

signal traded(trade_id: String, ok: bool)

var trades: Array = []
var _root: Control
var _list: VBoxContainer
var _open: bool = false


func _ready() -> void:
	layer = 46
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("trade_ui")
	_build_ui()
	_root.visible = false


func is_open() -> bool:
	return _open


func open_panel(offers: Array) -> void:
	trades = offers
	_open = true
	_root.visible = true
	get_tree().paused = true
	_play("ui_open")
	_refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	_root.visible = false
	get_tree().paused = false
	_play("ui_close")


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("dig"):
		close_panel()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	DigMenuChrome.apply_theme(_root)
	add_child(_root)
	_root.add_child(DigMenuChrome.make_backdrop(true))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := DigMenuChrome.make_iron_panel(Vector2(520, 260))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, DigTokens.PANEL_MARGIN)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	margin.add_child(v)
	var title := Label.new()
	title.text = "TRADER DRONE"
	DigMenuChrome.style_title(title)
	title.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	v.add_child(title)
	var info := DigMenuChrome.muted_caption("Offers expire when it leaves.")
	v.add_child(info)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	v.add_child(_list)
	v.add_child(DigMenuChrome.prompt_caption([
		{"action": "ui_accept"}, " trade   ", {"action": "dig"}, "/", {"action": "ui_cancel"}, " close",
	]))


func _refresh() -> void:
	var st := GameStateStore.get_state()
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var buttons: Array = []
	for t in trades:
		var b := Button.new()
		var ok := st != null and EventCatalog.can_afford(st, t)
		b.text = "%s   [%s]" % [EventCatalog.trade_text(t), "trade" if ok else "need more"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_ALL
		b.disabled = not ok
		b.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
		b.pressed.connect(_on_trade.bind(t))
		_list.add_child(b)
		buttons.append(b)
	DigMenuChrome.wire_vertical_focus(buttons)
	for b in buttons:
		if not (b as Button).disabled:
			(b as Button).grab_focus()
			return
	if not buttons.is_empty():
		(buttons[0] as Button).grab_focus()


func _on_trade(t: Dictionary) -> void:
	var ok := EventCatalog.do_trade(GameStateStore.get_state(), t)
	_play("craft" if ok else "craft_fail")
	traded.emit(str(t.get("id", "")), ok)
	_refresh()


func _play(id: String) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.call("play", id, 0.02)
