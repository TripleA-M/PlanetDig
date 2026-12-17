extends CanvasLayer
## Bottom-centre hotbar: the dig tool, then slots 1–4. A slot appears only while its
## item is in stock, so the keys stay fixed (1 is always the flare slot).


const _SLOT_PX := 64
const _ICON_PX := 32
const _TOOL_NOTE_SEC := 2.5

var _root: HBoxContainer
var _tool_icon: TextureRect
var _tool_panel: PanelContainer
var _divider: ColorRect
var _slots: Array[PanelContainer] = []
var _icons: Array[TextureRect] = []
var _counts: Array[Label] = []
var _keys: Array[Label] = []
var _name: Label
var _tool_note_left: float = 0.0
var _last_dig_level: int = 0


func _ready() -> void:
	layer = 25
	add_to_group("hotbar_hud")
	set_process(false)
	_build()
	var state := GameStateStore.get_state()
	if state != null:
		state.ensure_hotbar_defaults()
		state.hotbar_changed.connect(_refresh)
		state.inventory_changed.connect(_refresh)
		state.flares_changed.connect(func(_n): _refresh())
		state.rations_changed.connect(func(_n): _refresh())
		state.dig_level_changed.connect(_on_dig_level)
		state.world_regenerated.connect(func(_i): _refresh())
		_last_dig_level = state.dig_level
	_refresh()


func _build() -> void:
	var host := Control.new()
	host.theme = DigTokens.theme()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(host)

	_root = HBoxContainer.new()
	_root.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.offset_top = -float(DigTokens.HUD_INSET + _SLOT_PX)
	_root.offset_bottom = -float(DigTokens.HUD_INSET)
	host.add_child(_root)

	_tool_panel = _make_slot()
	_tool_icon = _add_icon(_tool_panel.get_child(0) as Control)

	_divider = ColorRect.new()
	_divider.color = DigTokens.BRASS
	_divider.custom_minimum_size = Vector2(4, _SLOT_PX - 16)
	_divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_divider)

	for i in HotbarCatalog.SLOT_COUNT:
		var panel := _make_slot()
		panel.visible = false
		_slots.append(panel)
		var stack := panel.get_child(0) as Control
		_icons.append(_add_icon(stack))
		var key := Label.new()
		key.text = str(i + 1)
		key.add_theme_font_size_override("font_size", DigTokens.FONT_MICRO)
		key.position = Vector2(2, -2)
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(key)
		_keys.append(key)
		_counts.append(_add_corner_label(stack, DigTokens.AMBER))

	## Name of the selected item (or a new tool), above the slots.
	_name = Label.new()
	_name.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_name.offset_top = -float(DigTokens.HUD_INSET + _SLOT_PX + 28)
	_name.offset_bottom = -float(DigTokens.HUD_INSET + _SLOT_PX + 4)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", DigTokens.FONT_BODY)
	_name.add_theme_color_override("font_color", DigTokens.TEXT_PRIMARY)
	_name.add_theme_color_override("font_outline_color", Color.BLACK)
	_name.add_theme_constant_override("outline_size", 4)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(_name)


func _make_slot() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(_SLOT_PX, _SLOT_PX)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", DigTokens.make_slot_style(false))
	_root.add_child(panel)
	var stack := Control.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(stack)
	return panel


func _add_icon(stack: Control) -> TextureRect:
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(_ICON_PX, _ICON_PX)
	icon.position = Vector2((_SLOT_PX - 8 - _ICON_PX) * 0.5, (_SLOT_PX - 8 - _ICON_PX) * 0.5)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(icon)
	return icon


## Bottom-right number inside a slot.
func _add_corner_label(stack: Control, color: Color) -> Label:
	var lab := Label.new()
	lab.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	lab.add_theme_color_override("font_color", color)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lab.position = Vector2(0, _SLOT_PX - 28)
	lab.size = Vector2(_SLOT_PX - 8, 16)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(lab)
	return lab


func _refresh() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	state.ensure_hotbar_defaults()
	_tool_icon.texture = ToolCatalog.icon(state.dig_level)
	var any_item := false
	for i in HotbarCatalog.SLOT_COUNT:
		var id := state.hotbar_slot_id(i)
		var n := state.item_count(id) if id != "" else 0
		var panel := _slots[i]
		var appeared := n > 0 and not panel.visible
		panel.visible = n > 0
		if n <= 0:
			continue
		any_item = true
		var selected := state.hotbar_selected == i
		_icons[i].texture = HotbarCatalog.load_icon(id)
		_counts[i].text = str(n)
		_keys[i].add_theme_color_override(
			"font_color", DigTokens.BRASS_HOT if selected else DigTokens.TEXT_DIM
		)
		panel.add_theme_stylebox_override("panel", DigTokens.make_slot_style(selected))
		if appeared:
			_pop(panel)
	_divider.visible = any_item
	_refresh_name()


func _refresh_name() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	if _tool_note_left > 0.0:
		_name.text = state.dig_tool_name().to_upper()
		return
	var picked := state.selected_hotbar_item()
	_name.text = ItemCatalog.display_name(picked) if picked != "" and state.item_count(picked) > 0 else ""


## Name a newly built tool for a moment.
func _on_dig_level(level: int) -> void:
	if level > _last_dig_level:
		_tool_note_left = _TOOL_NOTE_SEC
		set_process(true)
		_pop(_tool_panel)
	_last_dig_level = level
	_refresh()


func _process(delta: float) -> void:
	_tool_note_left -= delta
	if _tool_note_left <= 0.0:
		set_process(false)
		_refresh_name()


func _pop(panel: Control) -> void:
	if not panel.is_inside_tree():
		return
	panel.pivot_offset = Vector2(_SLOT_PX, _SLOT_PX) * 0.5
	panel.modulate = Color(1.8, 1.6, 1.2)
	panel.scale = Vector2.ONE * 1.25
	var tw := panel.create_tween().set_parallel()
	tw.tween_property(panel, "scale", Vector2.ONE, 0.2)
	tw.tween_property(panel, "modulate", Color.WHITE, 0.35)
