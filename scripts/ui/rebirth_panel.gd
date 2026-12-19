extends CanvasLayer
## Prestige / rebirth: core status, permanents, confirmation step.
## Target 1920×1080: compact panel, no ScrollContainer — 2-col grid + confirm page.


signal closed

const _PANEL_SIZE := Vector2(880, 640)

var _root: Control
var _chrome: PanelContainer
var _page_select: VBoxContainer
var _page_confirm: VBoxContainer
var _core_label: Label
var _reward_label: Label
var _owned_label: Label
var _select_hint: Label
var _confirm_body: RichTextLabel
var _confirm_btn: Button
var _continue_btn: Button
var _perm_buttons: Dictionary = {} ## id -> Button
var _selected_id: String = ""
var _all_perks_taken: bool = false
var _open: bool = false


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root.visible = false
	var state := GameStateStore.get_state()
	if state != null and not state.rebirth_completed.is_connected(_on_rebirth_done):
		state.rebirth_completed.connect(_on_rebirth_done)


func open_panel() -> void:
	_open = true
	_root.visible = true
	_selected_id = ""
	_show_select_page()
	_refresh()
	_rebuild_perm_grid()
	_focus_select_page()


func close_panel() -> void:
	_open = false
	_root.visible = false
	closed.emit()


## The choice is modal: no menu may open over it and take the keyboard focus.
func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("inventory") or event.is_action_pressed("skill_tree"):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		if _page_confirm.visible:
			_show_select_page()
		## Prestige flow expects a choice; Esc backs out of the confirm page only.
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	DigMenuChrome.apply_theme(_root)
	add_child(_root)

	_root.add_child(DigMenuChrome.make_backdrop(true))

	var holder := Control.new()
	holder.custom_minimum_size = _PANEL_SIZE
	holder.size = _PANEL_SIZE
	holder.set_anchors_preset(Control.PRESET_CENTER)
	holder.position = -_PANEL_SIZE * 0.5
	holder.clip_contents = true
	_root.add_child(holder)

	_chrome = DigMenuChrome.make_iron_panel(Vector2.ZERO)
	_chrome.clip_contents = true
	_chrome.custom_minimum_size = Vector2.ZERO
	holder.add_child(_chrome)
	_chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, DigTokens.PANEL_MARGIN)
	_chrome.add_child(margin)

	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(stack)

	_page_select = VBoxContainer.new()
	_page_select.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page_select.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	stack.add_child(_page_select)

	_page_confirm = VBoxContainer.new()
	_page_confirm.visible = false
	_page_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page_confirm.add_theme_constant_override("separation", DigTokens.SPACE_MD)
	stack.add_child(_page_confirm)

	_build_select_page()
	_build_confirm_page()


func _build_select_page() -> void:
	var title := Label.new()
	title.text = "PRESTIGE — REBIRTH"
	DigMenuChrome.style_title(title)
	title.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	_page_select.add_child(title)

	_page_select.add_child(DigMenuChrome.category_header("CORE STATUS"))
	_core_label = Label.new()
	_core_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_core_label.add_theme_font_size_override("font_size", DigTokens.FONT_BODY)
	_core_label.add_theme_color_override("font_color", DigTokens.TEXT_PRIMARY)
	_page_select.add_child(_core_label)

	_page_select.add_child(DigMenuChrome.category_header("REWARDS & RESET"))
	_reward_label = Label.new()
	_reward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reward_label.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	_reward_label.add_theme_color_override("font_color", DigTokens.AMBER)
	_page_select.add_child(_reward_label)

	_owned_label = DigMenuChrome.muted_caption("Owned permanents: —")
	_owned_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_page_select.add_child(_owned_label)

	_page_select.add_child(DigMenuChrome.category_header("CHOOSE ONE PERMANENT"))
	_select_hint = DigMenuChrome.muted_caption(
		"SELECT ONE."
	)
	_select_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_page_select.add_child(_select_hint)
	_page_select.add_child(DigMenuChrome.prompt_caption([
		{"action": "ui_accept"}, " select",
	]))

	## Compact 2-col grid — 8 options fit without scroll at 1080p.
	var grid := GridContainer.new()
	grid.name = "PermGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", DigTokens.SPACE_SM)
	grid.add_theme_constant_override("v_separation", DigTokens.SPACE_XS)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_select.add_child(grid)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	_page_select.add_child(footer)
	_continue_btn = Button.new()
	_continue_btn.text = "Continue"
	_continue_btn.disabled = true
	_continue_btn.focus_mode = Control.FOCUS_ALL
	_continue_btn.pressed.connect(_on_continue_to_confirm)
	footer.add_child(_continue_btn)


func _build_confirm_page() -> void:
	var title := Label.new()
	title.text = "CONFIRM REBIRTH"
	DigMenuChrome.style_title(title)
	title.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	_page_confirm.add_child(title)

	_confirm_body = RichTextLabel.new()
	_confirm_body.bbcode_enabled = true
	_confirm_body.fit_content = true
	_confirm_body.scroll_active = false
	_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_body.custom_minimum_size = Vector2(0, 280)
	_confirm_body.add_theme_font_size_override("normal_font_size", DigTokens.FONT_BODY)
	_confirm_body.add_theme_color_override("default_color", DigTokens.TEXT_PRIMARY)
	_page_confirm.add_child(_confirm_body)

	var warn := DigMenuChrome.muted_caption(
		"CARGO AND SKILLS RESET. PERMANENTS HOLD. IRREVERSIBLE."
	)
	warn.add_theme_color_override("font_color", DigTokens.WARNING)
	_page_confirm.add_child(warn)
	_page_confirm.add_child(DigMenuChrome.prompt_caption([
		{"action": "ui_cancel"}, " back  ·  ",
		{"action": "ui_accept"}, " confirm rebirth",
	]))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_confirm.add_child(spacer)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	_page_confirm.add_child(row)

	var back := Button.new()
	back.text = "Back"
	back.focus_mode = Control.FOCUS_ALL
	back.pressed.connect(_show_select_page)
	row.add_child(back)

	_confirm_btn = Button.new()
	_confirm_btn.text = "Confirm rebirth"
	_confirm_btn.focus_mode = Control.FOCUS_ALL
	_confirm_btn.pressed.connect(_on_confirm_rebirth)
	row.add_child(_confirm_btn)
	DigMenuChrome.wire_vertical_focus([back, _confirm_btn])


func _show_select_page() -> void:
	_page_select.visible = true
	_page_confirm.visible = false
	_update_continue_enabled()
	if _open and _continue_btn != null and not _continue_btn.disabled:
		_continue_btn.grab_focus()


func _focus_select_page() -> void:
	for b: Button in _perm_buttons.values():
		b.grab_focus()
		return
	_continue_btn.grab_focus()


func _show_confirm_page() -> void:
	_page_select.visible = false
	_page_confirm.visible = true
	_fill_confirm_body()
	FXLibrary.rebirth_confirm_feedback(self, _chrome)
	_confirm_btn.grab_focus()


func _rebuild_perm_grid() -> void:
	var grid := _page_select.get_node_or_null("PermGrid") as GridContainer
	if grid == null:
		return
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	_perm_buttons.clear()
	var state := GameStateStore.get_state()
	if state == null:
		return
	var offer := state.rebirth_offer()
	_all_perks_taken = offer.is_empty()
	if _all_perks_taken:
		var done := Label.new()
		done.text = "Every perk is already yours. Rebirth without a new perk."
		grid.add_child(done)
	for opt in offer:
		var id := str(opt.get("id", ""))
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 48)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_ALL
		btn.text = _perm_button_text(state, opt)
		btn.tooltip_text = str(opt.get("desc", ""))
		btn.pressed.connect(_on_perm_selected.bind(id))
		btn.focus_entered.connect(_show_perm_hint.bind(id, false))
		grid.add_child(btn)
		_perm_buttons[id] = btn
	var focus_chain: Array = []
	for c in grid.get_children():
		if c is Control:
			focus_chain.append(c)
	if _continue_btn != null:
		focus_chain.append(_continue_btn)
	DigMenuChrome.wire_vertical_focus(focus_chain)
	_highlight_selection()
	_update_continue_enabled()


func _perm_button_text(state: Node, opt: Dictionary) -> String:
	var id := str(opt.get("id", ""))
	var owned := _perm_status_suffix(state, id)
	## Single line — fits 2-col grid at 1080p without scroll; desc on tooltip.
	return "%s%s" % [str(opt.get("name", "?")), owned]


func _perm_status_suffix(state: Node, id: String) -> String:
	match id:
		GameStateStore.PERM_START_PICKAXE:
			return "  [owned]" if state.meta_start_tool >= 1 else ""
		GameStateStore.PERM_MINIMAP:
			return "  [owned]" if state.meta_minimap else ""
		GameStateStore.PERM_DRONE:
			return "  [owned]" if state.meta_drone else ""
		GameStateStore.PERM_RESOURCES:
			return "  [tier %d]" % int(state.resource_tier)
		GameStateStore.PERM_SPEED:
			var stacks: int = int(round(float(state.meta_dig_speed_bonus) / 0.15))
			return "  [×%d]" % stacks if stacks > 0 else ""
		GameStateStore.PERM_HEAT_MASTER:
			return "  [owned]" if state.meta_heat_master else ""
		GameStateStore.PERM_ORE_SENSE:
			var os: int = int(round(float(state.meta_ore_bonus) / 0.20))
			return "  [×%d]" % os if os > 0 else ""
		GameStateStore.PERM_VOID_AFFINITY:
			return "  [owned]" if state.meta_void_affinity else ""
		_:
			return ""


func _owned_summary(state: Node) -> String:
	var bits: PackedStringArray = []
	if state.meta_start_tool >= 1:
		bits.append("Drill Mk I start")
	if state.meta_minimap:
		bits.append("Cartographer")
	if state.meta_drone:
		bits.append("Drone")
	if int(state.resource_tier) > 0:
		bits.append("Veins T%d" % int(state.resource_tier))
	if float(state.meta_dig_speed_bonus) > 0.01:
		bits.append("Servo +%d%%" % int(round(float(state.meta_dig_speed_bonus) * 100.0)))
	if state.meta_heat_master:
		bits.append("Heat Mastery")
	if float(state.meta_ore_bonus) > 0.01:
		bits.append("Ore Sense +%d%%" % int(round(float(state.meta_ore_bonus) * 100.0)))
	if state.meta_void_affinity:
		bits.append("Void Affinity")
	if bits.is_empty():
		return "Owned permanents: none yet"
	return "Owned permanents: " + ", ".join(bits)


func _on_perm_selected(perm_id: String) -> void:
	_selected_id = perm_id
	_highlight_selection()
	_update_continue_enabled()
	_show_perm_hint(perm_id, true)
	_continue_btn.grab_focus()


## Tooltips need a mouse, so the description follows the keyboard focus.
func _show_perm_hint(perm_id: String, selected: bool) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	for opt in state.rebirth_options():
		if str(opt.get("id", "")) == perm_id:
			var lead := "Selected: " if selected or perm_id == _selected_id else ""
			_select_hint.text = "%s%s — %s" % [lead, opt.get("name", "?"), opt.get("desc", "")]
			break


func _highlight_selection() -> void:
	for id in _perm_buttons.keys():
		var btn: Button = _perm_buttons[id]
		if btn == null:
			continue
		btn.modulate = Color(1.15, 1.05, 0.85, 1.0) if id == _selected_id else Color.WHITE


func _update_continue_enabled() -> void:
	if _continue_btn != null:
		_continue_btn.disabled = _selected_id.is_empty() and not _all_perks_taken


func _on_continue_to_confirm() -> void:
	if _selected_id.is_empty() and not _all_perks_taken:
		return
	_show_confirm_page()


func _fill_confirm_body() -> void:
	var state := GameStateStore.get_state()
	if state == null or _confirm_body == null:
		return
	var name := _selected_id if _selected_id != "" else "No new perk"
	var desc := ""
	for opt in state.rebirth_options():
		if str(opt.get("id", "")) == _selected_id:
			name = str(opt.get("name", _selected_id))
			desc = str(opt.get("desc", ""))
			break
	var unlock_line := ""
	if state.last_unlock_id != "":
		var e := WorldUnlockCatalog.entry_by_id(state.last_unlock_id)
		unlock_line = "\nJust unlocked: [color=#8cc9d9]%s[/color]" % str(e.get("name", state.last_unlock_id))
	_confirm_body.text = (
		"[b]Permanent[/b]\n[color=#f2c86e]%s[/color]\n%s\n\n"
		+ "[b]Core[/b]\nCycle %d → %d\n"
		+ "Shards %d · Essence %d%s"
	) % [
		name,
		desc,
		state.rebirth_count + 1,
		state.rebirth_count + 2,
		state.core_shards,
		state.world_essence,
		unlock_line,
	]


func _refresh() -> void:
	var state := GameStateStore.get_state()
	if state == null or _core_label == null:
		return
	## Only what can be spent; no world, map size or tier readouts.
	_core_label.text = "Cycle %d  ·  Core shards %d  ·  Essence %d" % [
		state.rebirth_count + 1, state.core_shards, state.world_essence
	]
	var unlock_bit := ""
	if state.last_unlock_id != "":
		var e := WorldUnlockCatalog.entry_by_id(state.last_unlock_id)
		unlock_bit = "Unlock kept: %s. " % str(e.get("name", state.last_unlock_id))
	_reward_label.text = (
		"%sSEASON ADVANCES. CARGO AND SKILLS RESET. PERMANENTS HOLD."
		% unlock_bit
	)
	_owned_label.text = _owned_summary(state)


func _on_confirm_rebirth() -> void:
	if _selected_id.is_empty() and not _all_perks_taken:
		return
	var state := GameStateStore.get_state()
	if state == null:
		return
	FXLibrary.rebirth_confirm_feedback(self, _confirm_btn)
	state.perform_rebirth(_selected_id)
	var world := get_tree().get_first_node_in_group("tile_world")
	if world != null and world.has_method("regenerate"):
		world.call("regenerate", -1)
	close_panel()


func _on_rebirth_done(_info: Dictionary) -> void:
	_refresh()
