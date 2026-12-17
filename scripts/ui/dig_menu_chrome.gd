extends Object
class_name DigMenuChrome
## Shared menu chrome helpers (iron panels, captions, slot buttons).
## Thin facade over DigTokens / UiPanelStyle for player-facing menus (Phase 9).


static func apply_theme(root: Control) -> void:
	if root == null:
		return
	root.theme = DigTokens.theme()


static func make_iron_panel(min_size: Vector2 = Vector2(320, 240)) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	UiPanelStyle.apply_iron_panel(panel)
	return panel


static func make_backdrop(dim_more: bool = false) -> ColorRect:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.015, 0.02, 0.82 if dim_more else 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	return dim


static func style_title(label: Label) -> void:
	if label == null:
		return
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", DigTokens.FONT_TITLE if DigTokens.FONT_TITLE else 22)
	label.add_theme_color_override("font_color", DigTokens.BRASS_HOT)


static func muted_caption(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	label.add_theme_color_override("font_color", DigTokens.TEXT_MUTED)
	return label


## Short key names for keycaps (arrows as glyphs).
const KEY_SHORT := {"Up": "↑", "Down": "↓", "Left": "←", "Right": "→", "Escape": "Esc"}


## A keycap showing the key currently bound to `action`.
static func keycap(action: String) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", DigTokens.make_chip_style(DigTokens.BRASS))
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label := Label.new()
	var key := TipCatalog.key_name(action)
	label.text = str(KEY_SHORT.get(key, key))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(16, 0)
	cap.add_child(label)
	return cap


## Menu prompt row: plain Strings mixed with `{"action": "ui_accept"}` keycaps.
static func prompt_caption(parts: Array) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for part in parts:
		if typeof(part) == TYPE_DICTIONARY:
			row.add_child(keycap(str((part as Dictionary).get("action", ""))))
		else:
			row.add_child(_caption_label(str(part)))
	return row


static func _caption_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	label.add_theme_color_override("font_color", DigTokens.TEXT_MUTED)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func category_header(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", DigTokens.FONT_HUD)
	label.add_theme_color_override("font_color", DigTokens.BRASS_HOT)
	return label


static func make_slot_button(sum: Dictionary, is_active: bool = false) -> Button:
	var slot_n: int = int(sum.get("slot", 0)) + 1
	var label: String = str(sum.get("label", "Empty"))
	var mark := " (active)" if is_active else ""
	var btn := Button.new()
	var detail := str(sum.get("detail", ""))
	btn.text = "Slot %d — %s%s" % [slot_n, label, mark]
	if not detail.is_empty():
		btn.text += "\n" + detail
	btn.custom_minimum_size = Vector2(440, 64)
	btn.focus_mode = Control.FOCUS_ALL
	return btn


static func animate_brand_title(host: Node, brand: Control) -> void:
	if host == null or brand == null or not is_instance_valid(brand):
		return
	brand.modulate.a = 0.0
	var tw := host.create_tween()
	tw.tween_property(brand, "modulate:a", 1.0, 0.45)


## Compact state legend chip (skill tree locked/available/purchased/maxed).
static func make_state_chip(text: String, accent: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(10, 10)
	swatch.color = accent
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(swatch)
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_size_override("font_size", DigTokens.FONT_MICRO)
	lab.add_theme_color_override("font_color", DigTokens.TEXT_MUTED)
	row.add_child(lab)
	return row


## SP / currency counter label (cyan accent).
static func make_counter_label(text: String) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	lab.add_theme_color_override("font_color", DigTokens.CYAN_PALE)
	return lab


## Vertical focus ring for keyboard navigation (menus, pause, slots).
static func wire_vertical_focus(controls: Array) -> void:
	var focusables: Array = []
	for c in controls:
		if not (c is Control):
			continue
		var ctrl := c as Control
		if ctrl == null or ctrl.focus_mode == Control.FOCUS_NONE:
			continue
		focusables.append(ctrl)
	var n: int = focusables.size()
	if n < 2:
		return
	for i in n:
		var ctrl := focusables[i] as Control
		var prev := focusables[(i - 1 + n) % n] as Control
		var next := focusables[(i + 1) % n] as Control
		if ctrl == null or prev == null or next == null:
			continue
		ctrl.focus_neighbor_top = ctrl.get_path_to(prev)
		ctrl.focus_neighbor_bottom = ctrl.get_path_to(next)
		ctrl.focus_neighbor_left = ctrl.focus_neighbor_top
		ctrl.focus_neighbor_right = ctrl.focus_neighbor_bottom
		ctrl.focus_previous = ctrl.focus_neighbor_top
		ctrl.focus_next = ctrl.focus_neighbor_bottom


static func style_muted_label(label: Label) -> void:
	if label == null:
		return
	label.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	label.add_theme_color_override("font_color", DigTokens.TEXT_MUTED)
