extends CanvasLayer
## Esc pause: menu on the left, the current run on the right. Save / Load slot cards and the
## shared SettingsPanel replace the main view while open.


const MAIN_MENU := "res://scenes/ui/main_menu.tscn"

var _root: Control
var _panel: VBoxContainer
var _main_chrome: PanelContainer
var _slot_panel: PanelContainer
var _settings: SettingsPanel
var _slot_list: VBoxContainer
var _slot_title: Label
var _slot_back: Button
var _slot_mode: String = "" ## "save" | "load"
var _info_grid: GridContainer
var _core_bar: ProgressBar
var _core_label: Label
var _open: bool = false


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	add_to_group("pause_menu")
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	for n in get_tree().get_nodes_in_group("upgrades_ui"):
		if n.has_method("is_open") and bool(n.call("is_open")):
			return
	for n in get_tree().get_nodes_in_group("inventory_ui"):
		if n.has_method("is_open") and bool(n.call("is_open")):
			return
	if _slot_panel.visible or _settings.visible:
		_close_subpanels()
		get_viewport().set_input_as_handled()
		return
	toggle_menu()
	get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _open


func toggle_menu() -> void:
	if _open:
		close_menu()
	else:
		open_menu()


func open_menu() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.call("play", "ui_open", 0.02)
	_open = true
	visible = true
	get_tree().paused = true
	_refresh_info()
	_close_subpanels()
	UiJuice.open_panel(_main_chrome)


func close_menu() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.call("play", "ui_close", 0.02)
	_open = false
	visible = false
	_close_subpanels()
	for n in get_tree().get_nodes_in_group("upgrades_ui"):
		if n.has_method("is_open") and bool(n.call("is_open")):
			return
	get_tree().paused = false


func _open_skill_tree() -> void:
	close_menu()
	for n in get_tree().get_nodes_in_group("upgrades_ui"):
		if n.has_method("open_panel"):
			n.open_panel()
			return



func _close_subpanels() -> void:
	## Settings persist however the panel is left (Back or Esc).
	_settings.close()
	_slot_panel.visible = false
	_show_main()


func _show_main() -> void:
	_main_chrome.visible = true
	if _open and visible:
		(_panel.get_child(0) as Button).grab_focus()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	DigMenuChrome.apply_theme(_root)
	add_child(_root)
	_root.add_child(DigMenuChrome.make_backdrop(true))

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	_main_chrome = DigMenuChrome.make_iron_panel(Vector2(1000, 0))
	center.add_child(_main_chrome)
	var v := _padded_column(_main_chrome, DigTokens.SPACE_LG)

	var title := Label.new()
	title.text = "PAUSED"
	DigMenuChrome.style_title(title)
	v.add_child(title)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", DigTokens.SPACE_XL)
	v.add_child(columns)

	_panel = VBoxContainer.new()
	_panel.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	columns.add_child(_panel)

	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", DigTokens.make_chip_style())
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(info)
	var info_col := _padded_column(info, DigTokens.SPACE_SM)
	info_col.add_child(DigMenuChrome.category_header("THIS RUN"))
	_core_label = Label.new()
	info_col.add_child(_core_label)
	_core_bar = ProgressBar.new()
	_core_bar.show_percentage = false
	_core_bar.custom_minimum_size = Vector2(0, 20)
	_core_bar.add_theme_stylebox_override("background", DigTokens.make_frame("track", 4, 0, 0))
	_core_bar.add_theme_stylebox_override("fill", DigTokens.make_frame("track_fill", 4, 0, 0))
	info_col.add_child(_core_bar)
	_info_grid = GridContainer.new()
	_info_grid.columns = 2
	_info_grid.add_theme_constant_override("h_separation", DigTokens.SPACE_XL)
	_info_grid.add_theme_constant_override("v_separation", DigTokens.SPACE_SM)
	info_col.add_child(_info_grid)

	v.add_child(DigMenuChrome.prompt_caption([
		{"action": "ui_up"}, {"action": "ui_down"}, "choose   ",
		{"action": "ui_accept"}, "confirm   ",
		{"action": "ui_cancel"}, "resume",
	]))

	var pause_btns: Array = []
	pause_btns.append(_add_btn(_panel, "Resume", close_menu))
	pause_btns.append(_add_btn(_panel, "Upgrades", _open_skill_tree))
	pause_btns.append(_add_btn(_panel, "Save", _open_slots.bind("save")))
	pause_btns.append(_add_btn(_panel, "Load", _open_slots.bind("load")))
	pause_btns.append(_add_btn(_panel, "Settings", _open_settings))
	pause_btns.append(_add_btn(_panel, "Quit to Main Menu", _quit_to_menu))
	DigMenuChrome.wire_vertical_focus(pause_btns)

	_build_slot_ui(center)
	_settings = SettingsPanel.new()
	center.add_child(_settings)
	_settings.closed.connect(_show_main)
	UiJuice.wire_focus(_root)


func _padded_column(parent: Control, separation: int) -> VBoxContainer:
	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, DigTokens.PANEL_MARGIN)
	parent.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", separation)
	margin.add_child(v)
	return v


func _refresh_info() -> void:
	for c in _info_grid.get_children():
		c.queue_free()
	var state := GameStateStore.get_state()
	if state == null:
		return
	var tree := get_tree()
	var core := RunInfo.core_percent(tree)
	_core_label.text = "Core: %d%% down" % core
	_core_bar.value = core
	for row in [
		["Layer", "%s · %dm" % [RunInfo.layer_name(tree), RunInfo.depth_m(tree)]],
		["Hull", "%d / %d" % [ceili(state.hp), int(state.max_hp())]],
		["Tool", "%s Lv%d" % [state.dig_tool_name(), state.dig_level]],
		["Ore / Scrap", "%d / %d" % [state.ore, state.scrap]],
		["Skill points", str(state.skill_points)],
		["Save slot", str(state.active_slot + 1)],
	]:
		var key := Label.new()
		key.text = row[0]
		key.add_theme_color_override("font_color", DigTokens.TEXT_MUTED)
		_info_grid.add_child(key)
		var value := Label.new()
		value.text = row[1]
		_info_grid.add_child(value)


func _add_btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(340, 52)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _build_slot_ui(parent: Node) -> void:
	_slot_panel = DigMenuChrome.make_iron_panel(Vector2(760, 0))
	_slot_panel.visible = false
	parent.add_child(_slot_panel)
	var v := _padded_column(_slot_panel, DigTokens.SPACE_MD)
	_slot_title = Label.new()
	DigMenuChrome.style_title(_slot_title)
	v.add_child(_slot_title)
	_slot_list = VBoxContainer.new()
	_slot_list.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	v.add_child(_slot_list)
	v.add_child(DigMenuChrome.prompt_caption([{"action": "ui_cancel"}, "back to pause"]))
	_slot_back = _add_btn(v, "Back", _close_subpanels)
	_slot_back.alignment = HORIZONTAL_ALIGNMENT_CENTER


func _open_slots(mode: String) -> void:
	_slot_mode = mode
	_refresh_slots()
	_main_chrome.visible = false
	_slot_panel.visible = true
	UiJuice.open_panel(_slot_panel)
	for c in _slot_list.get_children():
		if not (c as Button).disabled:
			(c as Button).grab_focus()
			return
	_slot_back.grab_focus()


func _refresh_slots() -> void:
	for c in _slot_list.get_children():
		_slot_list.remove_child(c)
		c.queue_free()
	_slot_title.text = "SAVE GAME" if _slot_mode == "save" else "LOAD GAME"
	var state := GameStateStore.get_state()
	if state == null:
		return
	var chain: Array = []
	for i in GameStateStore.SLOT_COUNT:
		var sum: Dictionary = state.slot_summary(i)
		var b: Button = DigMenuChrome.make_slot_button(sum, i == state.active_slot)
		b.disabled = _slot_mode == "load" and bool(sum.get("empty", true))
		if b.disabled:
			b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_on_slot.bind(i))
		_slot_list.add_child(b)
		chain.append(b)
	chain.append(_slot_back)
	DigMenuChrome.wire_vertical_focus(chain)
	UiJuice.wire_focus(_slot_list)


func _on_slot(slot: int) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	if _slot_mode == "save":
		state.set_active_slot(slot)
		state.flush_save("manual")
		_close_subpanels()
		return
	## Load
	close_menu()
	if state.load_game_slot(slot):
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _open_settings() -> void:
	_main_chrome.visible = false
	_settings.open()


func _quit_to_menu() -> void:
	var state := GameStateStore.get_state()
	if state != null:
		state.flush_save("quit_menu")
	close_menu()
	UiJuice.change_scene(get_tree(), MAIN_MENU)
