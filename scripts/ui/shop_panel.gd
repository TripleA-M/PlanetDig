extends CanvasLayer
class_name ShopPanel
## HowToDig: the shop. Y opens it from anywhere (it only needs credits), drawn as an old
## tube TV in pixel art. Up/Down choose, Enter buys, Y or Esc closes. Stock lives in ShopCatalog.

const PIXEL := 4.0
const TV_SIZE := Vector2(900, 700)
const SCREEN := Rect2(Vector2(48, 96), Vector2(600, 520))

var _open := false
var _root: Control
var _tv: Control
var _rows_box: VBoxContainer
var _credits: Label
var _status: Label
var _index := 0
var _rows: Array[Dictionary] = []
var _time := 0.0


func _ready() -> void:
	add_to_group("shop_panel")
	layer = 31
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_tv = Control.new()
	_tv.custom_minimum_size = TV_SIZE
	_tv.size = TV_SIZE
	_tv.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_tv.offset_left = -TV_SIZE.x * 0.5
	_tv.offset_right = TV_SIZE.x * 0.5
	_tv.offset_top = -TV_SIZE.y * 0.5
	_tv.offset_bottom = TV_SIZE.y * 0.5
	_tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tv.draw.connect(_draw_tv)
	_root.add_child(_tv)

	var screen := VBoxContainer.new()
	screen.position = SCREEN.position + Vector2(24, 18)
	screen.size = SCREEN.size - Vector2(48, 64)
	screen.add_theme_constant_override("separation", 10)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tv.add_child(screen)
	var title := _label("HOWTODIG", 28, ArtPalette.tone("toxic", 3))
	screen.add_child(title)
	_credits = _label("", 18, ArtPalette.tone("gold", 3))
	screen.add_child(_credits)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 8)
	_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(_rows_box)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(spacer)
	_status = _label("", 16, ArtPalette.tone("cyan", 2))
	screen.add_child(_status)
	var keys := DigMenuChrome.prompt_caption([
		{"action": "ui_up"}, {"action": "ui_down"}, " choose  ·  ",
		{"action": "ui_accept"}, " buy  ·  ",
		{"action": "shop"}, "/", {"action": "ui_cancel"}, " off",
	])
	screen.add_child(keys)

	## Scanlines over the glass.
	var glass := Control.new()
	glass.position = SCREEN.position
	glass.size = SCREEN.size
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.draw.connect(_draw_glass.bind(glass))
	_tv.add_child(glass)
	var state := GameStateStore.get_state()
	if state != null:
		state.inventory_changed.connect(_on_changed)
		state.shop_changed.connect(_on_changed)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func is_open() -> bool:
	return _open


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if not _open:
		if event.is_action_pressed("shop") and not get_tree().paused:
			open_shop()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("shop") or event.is_action_pressed("ui_cancel"):
		close_shop()
	elif event.is_action_pressed("ui_up"):
		_move(-1)
	elif event.is_action_pressed("ui_down"):
		_move(1)
	elif event.is_action_pressed("ui_accept"):
		_buy()
	get_viewport().set_input_as_handled()


func open_shop() -> void:
	if _open:
		return
	_open = true
	visible = true
	get_tree().paused = true
	_index = 0
	_status.text = "WELCOME. CREDITS BUY DRILLS AND RACKS."
	_refresh()
	Sfx.play("ui_open")
	UiJuice.open_panel(_tv)


func close_shop() -> void:
	if not _open:
		return
	_open = false
	visible = false
	get_tree().paused = false
	Sfx.play("ui_open")


func _on_changed() -> void:
	if _open:
		_refresh()


func _move(step: int) -> void:
	if _rows.is_empty():
		return
	_index = posmod(_index + step, _rows.size())
	_refresh()


func _buy() -> void:
	var state := GameStateStore.get_state()
	if state == null or _rows.is_empty():
		return
	var row := _rows[_index]
	var status := str(row.get("status", ""))
	if status == "":
		if ShopCatalog.buy(state, str(row["id"])):
			Sfx.play("ui_confirm")
			_status.text = "BOUGHT: %s." % str(row["name"]).to_upper()
			return
	Sfx.play("shop_fail")
	match status:
		"MAX":
			_status.text = "ALREADY MAXED."
		"LOCKED":
			_status.text = "LOCKED. DIG DEEPER."
		_:
			_status.text = "NOT ENOUGH STOCK."


func _cost_text(cost: Dictionary) -> String:
	var bits: PackedStringArray = []
	for k in cost.keys():
		if str(k) == ItemCatalog.CREDITS:
			bits.append("%d CR" % int(cost[k]))
		else:
			bits.append("%d %s" % [int(cost[k]), ItemCatalog.display_name(str(k)).to_upper()])
	return " + ".join(bits)


func _refresh() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	_rows = ShopCatalog.rows(state)
	_index = clampi(_index, 0, maxi(_rows.size() - 1, 0))
	_credits.text = "CREDITS %d    %s" % [
		state.item_count(ItemCatalog.CREDITS), CargoCatalog.readout(state.cargo_total(), state.cargo_capacity())
	]
	for c in _rows_box.get_children():
		_rows_box.remove_child(c)
		c.queue_free()
	for i in _rows.size():
		_rows_box.add_child(_build_row(_rows[i], i == _index))


func _build_row(row: Dictionary, selected: bool) -> Control:
	var status := str(row.get("status", ""))
	var buyable := status == ""
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = ArtPalette.tone("toxic", 0, 0.55) if selected else Color(0, 0, 0, 0)
	sb.border_color = ArtPalette.tone("toxic", 3) if selected else Color(0, 0, 0, 0)
	sb.set_border_width_all(2 if selected else 0)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var main_col := ArtPalette.tone("toxic", 3) if buyable else ArtPalette.tone("toxic", 1)
	var lv := ""
	if str(row["kind"]) == "level":
		lv = "  LV %d/%d" % [int(row["level"]), int(row["max"])]
	var head := ("> " if selected else "  ") + str(row["name"]).to_upper() + lv
	if not buyable:
		head += "   [%s]" % status
	v.add_child(_label(head, 20, main_col))
	var cost: Dictionary = row.get("cost", {})
	var detail := str(row["desc"]).to_upper()
	if not cost.is_empty():
		detail += "   " + _cost_text(cost)
	var d := _label(detail, 14, ArtPalette.tone("cyan", 2) if buyable else ArtPalette.tone("cyan", 0))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(SCREEN.size.x - 90, 0)
	v.add_child(d)
	return panel


func _process(delta: float) -> void:
	if _open:
		_time += delta


func _px_box(r: Rect2, fill: Color) -> void:
	_tv.draw_rect(r.grow(PIXEL), ArtPalette.OUTLINE)
	_tv.draw_rect(r, fill)


## Old tube set: rabbit ears, wood cabinet, rounded glass, knobs and a speaker grille.
func _draw_tv() -> void:
	var w := TV_SIZE.x
	## Rabbit ears.
	for dir in [-1.0, 1.0]:
		var base := Vector2(w * 0.5 + dir * 40.0, 84.0)
		var tip := Vector2(w * 0.5 + dir * 190.0, 8.0)
		_tv.draw_line(base, tip, ArtPalette.OUTLINE, PIXEL * 2.5)
		_tv.draw_line(base, tip, ArtPalette.tone("iron", 3), PIXEL)
		_tv.draw_rect(Rect2(tip - Vector2(PIXEL * 2.0, PIXEL * 2.0), Vector2(PIXEL * 4.0, PIXEL * 4.0)), ArtPalette.tone("brass", 2))
	## Cabinet.
	var body := Rect2(Vector2(0, 84), Vector2(w, TV_SIZE.y - 84.0))
	_px_box(body, ArtPalette.tone("wood", 1))
	_tv.draw_rect(Rect2(body.position, Vector2(w, PIXEL * 2.0)), ArtPalette.tone("wood", 3))
	_tv.draw_rect(Rect2(body.position + Vector2(0, body.size.y - PIXEL * 2.0), Vector2(w, PIXEL * 2.0)), ArtPalette.tone("wood", 0))
	## Feet.
	for fx in [60.0, w - 100.0]:
		_px_box(Rect2(Vector2(fx, TV_SIZE.y - 2.0), Vector2(40, 12)), ArtPalette.tone("wood", 0))
	## Glass: bezel, then the lit screen.
	_px_box(SCREEN.grow(PIXEL * 3.0), ArtPalette.tone("iron", 0))
	_tv.draw_rect(SCREEN, ArtPalette.tone("deep", 0))
	for corner in [SCREEN.position, SCREEN.position + Vector2(SCREEN.size.x - PIXEL * 3.0, 0),
			SCREEN.position + Vector2(0, SCREEN.size.y - PIXEL * 3.0), SCREEN.end - Vector2(PIXEL * 3.0, PIXEL * 3.0)]:
		_tv.draw_rect(Rect2(corner, Vector2(PIXEL * 3.0, PIXEL * 3.0)), ArtPalette.tone("iron", 0))
	## Side panel: grille, two knobs, a power light.
	var px := SCREEN.end.x + 56.0
	var panel := Rect2(Vector2(px, SCREEN.position.y), Vector2(w - px - 40.0, SCREEN.size.y))
	_px_box(panel, ArtPalette.tone("wood", 0))
	for i in 12:
		_tv.draw_rect(Rect2(panel.position + Vector2(16, 190.0 + i * 22.0), Vector2(panel.size.x - 32.0, 8)), ArtPalette.OUTLINE)
	for k in 2:
		var c := panel.position + Vector2(panel.size.x * 0.5, 50.0 + k * 62.0)
		_tv.draw_rect(Rect2(c - Vector2(24, 24), Vector2(48, 48)).grow(PIXEL), ArtPalette.OUTLINE)
		_tv.draw_rect(Rect2(c - Vector2(24, 24), Vector2(48, 48)), ArtPalette.tone("iron", 2))
		_tv.draw_rect(Rect2(c - Vector2(PIXEL, 22), Vector2(PIXEL * 2.0, 18)), ArtPalette.tone("iron", 0))
	_tv.draw_rect(Rect2(panel.position + Vector2(panel.size.x * 0.5 - 8, panel.size.y - 40), Vector2(16, 16)), ArtPalette.tone("ember", 2))


func _draw_glass(glass: Control) -> void:
	var s := glass.size
	var y := 0.0
	while y < s.y:
		glass.draw_rect(Rect2(0, y, s.x, 2), Color(0, 0, 0, 0.22))
		y += PIXEL
	## A slow rolling bar, like a cheap tube.
	var bar := fposmod(_time * 90.0, s.y + 80.0) - 80.0
	glass.draw_rect(Rect2(0, bar, s.x, 60), Color(0.6, 1.0, 0.7, 0.04))
	glass.draw_rect(Rect2(Vector2.ZERO, s), Color(0.5, 1.0, 0.8, 0.04))
	if _open:
		glass.queue_redraw()
