extends CanvasLayer
## Top-of-screen hotbar slots 1–4 (DigTokens chrome). Selection drives right dig hand.


const _SLOT_PX := 60
const _ICON_PX := 32

var _root: HBoxContainer
var _slots: Array[PanelContainer] = []
var _icons: Array[TextureRect] = []
var _counts: Array[Label] = []
var _keys: Array[Label] = []
var _name: Label


func _ready() -> void:
	layer = 25
	add_to_group("hotbar_hud")
	_build()
	var state := GameStateStore.get_state()
	if state != null:
		state.ensure_hotbar_defaults()
		if state.has_signal("hotbar_changed"):
			state.hotbar_changed.connect(_refresh)
		if state.has_signal("inventory_changed"):
			state.inventory_changed.connect(_refresh)
		if state.has_signal("flares_changed"):
			state.flares_changed.connect(func(_n): _refresh())
		if state.has_signal("rations_changed"):
			state.rations_changed.connect(func(_n): _refresh())
	_refresh()


func _build() -> void:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(host)

	_root = HBoxContainer.new()
	_root.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.offset_top = float(DigTokens.HUD_INSET)
	_root.offset_bottom = float(DigTokens.HUD_INSET + _SLOT_PX)
	## Center 4 slots: ~ (4*52 + 3*8) = 232 wide
	var total_w := float(HotbarCatalog.SLOT_COUNT * _SLOT_PX + (HotbarCatalog.SLOT_COUNT - 1) * DigTokens.SPACE_SM)
	_root.offset_left = -total_w * 0.5
	_root.offset_right = total_w * 0.5
	host.add_child(_root)

	for i in HotbarCatalog.SLOT_COUNT:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(_SLOT_PX, _SLOT_PX)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(panel)
		_slots.append(panel)

		var stack := Control.new()
		stack.custom_minimum_size = Vector2(_SLOT_PX - 8, _SLOT_PX - 8)
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(stack)

		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(_ICON_PX, _ICON_PX)
		icon.size = Vector2(_ICON_PX, _ICON_PX)
		icon.position = Vector2((_SLOT_PX - 8 - _ICON_PX) * 0.5, 4)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(icon)
		_icons.append(icon)

		var key := Label.new()
		key.text = str(i + 1)
		key.add_theme_font_size_override("font_size", DigTokens.FONT_MICRO)
		key.add_theme_color_override("font_color", DigTokens.TEXT_DIM)
		key.position = Vector2(2, 0)
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(key)
		_keys.append(key)

		var count := Label.new()
		count.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
		count.add_theme_color_override("font_color", DigTokens.AMBER)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.position = Vector2(0, _SLOT_PX - 28)
		count.size = Vector2(_SLOT_PX - 12, 16)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(count)
		_counts.append(count)

	## Name of the selected item, under the slots.
	_name = Label.new()
	_name.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_name.offset_top = float(DigTokens.HUD_INSET + _SLOT_PX + 6)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", DigTokens.FONT_BODY)
	_name.add_theme_color_override("font_color", DigTokens.TEXT_PRIMARY)
	_name.add_theme_color_override("font_outline_color", Color.BLACK)
	_name.add_theme_constant_override("outline_size", 4)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(_name)


func _refresh() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	state.ensure_hotbar_defaults()
	var picked := state.hotbar_slot_id(state.hotbar_selected) if state.hotbar_selected >= 0 else ""
	_name.text = ItemCatalog.display_name(picked) if picked != "" else ""
	for i in HotbarCatalog.SLOT_COUNT:
		var id := state.hotbar_slot_id(i)
		var n := state.item_count(id) if id != "" else 0
		var selected := state.hotbar_selected == i
		var tex := HotbarCatalog.load_icon(id) if id != "" else null
		_icons[i].texture = tex
		_icons[i].modulate = Color(1, 1, 1, 1.0 if n > 0 else 0.35)
		_counts[i].text = str(n) if n > 0 else ""
		_keys[i].add_theme_color_override(
			"font_color", DigTokens.BRASS_HOT if selected else DigTokens.TEXT_DIM
		)
		_tint_slot(_slots[i], selected, n > 0 and id != "")


func _tint_slot(panel: PanelContainer, selected: bool, filled: bool) -> void:
	var sb := DigTokens.make_slot_style(selected)
	if not filled and not selected:
		sb.modulate_color.a = 0.7
	panel.add_theme_stylebox_override("panel", sb)
