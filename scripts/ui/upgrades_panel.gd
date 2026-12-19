extends CanvasLayer
## One upgrades screen (K): "This run" skills bought with SP, and "Permanent" upgrades
## bought with core shards / essence plus the rebirth perks already taken. Keyboard only:
## Left/Right switch tabs, Up/Down pick, Enter buys, K or Esc closes.


const TAB_RUN := 0
const TAB_PERM := 1

var _root: Control
var _title_run: Button
var _title_perm: Button
var _counter: Label
var _info: Label
var _list: VBoxContainer
var _tab: int = TAB_RUN
var _open: bool = false


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("upgrades_ui")
	_build_ui()
	_root.visible = false
	var state := GameStateStore.get_state()
	if state != null:
		state.skill_points_changed.connect(func(_p: int) -> void: _refresh_if_open())
		state.skill_changed.connect(_refresh_if_open)


func is_open() -> bool:
	return _open


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("skill_tree"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not _open:
		return
	if event.is_action_pressed("ui_cancel"):
		close_panel()
		get_viewport().set_input_as_handled()


## Left/Right switch tabs before focus navigation can eat them.
func _input(event: InputEvent) -> void:
	if _open and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		_set_tab(TAB_PERM if _tab == TAB_RUN else TAB_RUN)
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if _open:
		close_panel()
	else:
		open_panel()


func open_panel(tab: int = -1) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.call("play", "ui_open", 0.02)
	_open = true
	_root.visible = true
	get_tree().paused = true
	if tab >= 0:
		_tab = tab
	_refresh()


func close_panel() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.call("play", "ui_close", 0.02)
	_open = false
	_root.visible = false
	for g in ["inventory_ui", "pause_menu"]:
		for n in get_tree().get_nodes_in_group(g):
			if n.has_method("is_open") and bool(n.call("is_open")):
				return
	get_tree().paused = false


func _set_tab(tab: int) -> void:
	_tab = tab
	_refresh()


func _refresh_if_open() -> void:
	if _open:
		_refresh()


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
	var panel := DigMenuChrome.make_iron_panel(Vector2(640, 520))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, DigTokens.PANEL_MARGIN)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	margin.add_child(v)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", DigTokens.SPACE_MD)
	v.add_child(header)
	var title := Label.new()
	title.text = "UPGRADES"
	DigMenuChrome.style_title(title)
	title.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_child(title)
	_counter = DigMenuChrome.make_counter_label("")
	header.add_child(_counter)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	v.add_child(tabs)
	_title_run = _tab_button("This run", TAB_RUN)
	_title_perm = _tab_button("Permanent", TAB_PERM)
	tabs.add_child(_title_run)
	tabs.add_child(_title_perm)

	_info = DigMenuChrome.muted_caption("")
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_info)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 340)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	scroll.add_child(_list)

	v.add_child(DigMenuChrome.prompt_caption([
		{"action": "ui_left"}, "/", {"action": "ui_right"}, " tab   ",
		{"action": "ui_accept"}, " buy   ",
		{"action": "skill_tree"}, "/", {"action": "ui_cancel"}, " close",
	]))


func _tab_button(text: String, tab: int) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(_set_tab.bind(tab))
	return b


func _refresh() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	_title_run.button_pressed = _tab == TAB_RUN
	_title_perm.button_pressed = _tab == TAB_PERM
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if _tab == TAB_RUN:
		_fill_run(state)
	else:
		_fill_perm(state)
	var focusables: Array = []
	for c in _list.get_children():
		if c is Button:
			focusables.append(c)
	DigMenuChrome.wire_vertical_focus(focusables)
	for b in focusables:
		if not (b as Button).disabled:
			(b as Button).grab_focus()
			return
	if not focusables.is_empty():
		(focusables[0] as Button).grab_focus()


func _fill_run(state: GameStateStore) -> void:
	_counter.text = "SP %d" % state.skill_points
	_info.text = "Ore to next SP: %d/25. Resets on rebirth." % state.skill_ore_progress
	## Tracks: one row each, showing the next tier to buy.
	_list.add_child(DigMenuChrome.category_header("Tracks"))
	var shown := {}
	for e in RunSkillCatalog.entries():
		if str(e.get("kind", "")) != RunSkillCatalog.KIND_TRACK:
			continue
		var track := str(e.get("track", e["id"]))
		if shown.has(track):
			continue
		var id := str(e["id"])
		if RunSkillCatalog.is_owned(state, id) and int(e.get("tier", 1)) < int(e.get("tiers", 1)):
			continue ## a higher tier comes next
		shown[track] = true
		_add_skill_row(state, e)
	_list.add_child(DigMenuChrome.category_header("Side-grades · one of each pair"))
	for e in RunSkillCatalog.entries():
		if str(e.get("kind", "")) == RunSkillCatalog.KIND_SIDE:
			_add_skill_row(state, e)
	_list.add_child(DigMenuChrome.category_header("Wildcards · this run only"))
	for id in RunSkillCatalog.wildcard_offer(state):
		_add_skill_row(state, RunSkillCatalog.entry(id))


func _add_skill_row(state: GameStateStore, e: Dictionary) -> void:
	var id := str(e["id"])
	var price := RunSkillCatalog.cost(id)
	var status := "%d SP" % price
	var can := true
	if RunSkillCatalog.is_owned(state, id):
		status = "owned" if int(e.get("tier", 1)) < int(e.get("tiers", 1)) or str(e.get("kind", "")) != RunSkillCatalog.KIND_TRACK else "maxed"
		can = false
	elif RunSkillCatalog.blocked_by(state, id) != "":
		status = "locked by %s" % str(RunSkillCatalog.entry(RunSkillCatalog.blocked_by(state, id)).get("name", ""))
		can = false
	elif not RunSkillCatalog.is_unlocked(state, id):
		status = "needs %s" % str(RunSkillCatalog.entry(str(e["requires"])).get("name", ""))
		can = false
	elif state.skill_points < price:
		can = false
	var b := _row("%s · %s" % [str(e["name"]), str(e["desc"])], status, can)
	b.pressed.connect(_on_take_skill.bind(id))
	_list.add_child(b)


func _fill_perm(state: GameStateStore) -> void:
	_counter.text = "Shards %d · Essence %d" % [state.core_shards, state.world_essence]
	_info.text = "Core salvage. Permanent."
	for e in MetaSpendCatalog.entries():
		var id := str(e.get("id", ""))
		var shard := int(e.get("shard_cost", 0))
		var ess := int(e.get("essence_cost", 0))
		var owned := bool(e.get("once", false)) and state.has_meta_permanent(id)
		var cost := "%d shard" % shard + (" + %d essence" % ess if ess > 0 else "")
		var afford := state.core_shards >= shard and state.world_essence >= ess
		var b := _row(
			"%s · %s" % [str(e.get("name", id)), str(e.get("desc", ""))],
			"owned" if owned else cost,
			afford and not owned,
		)
		b.pressed.connect(_on_buy_perm.bind(id))
		_list.add_child(b)
	var perks := PackedStringArray()
	for opt in state.rebirth_options():
		if state.rebirth_picks.has(str(opt["id"])):
			perks.append(str(opt["name"]))
	if perks.is_empty():
		return
	_list.add_child(DigMenuChrome.category_header("Rebirth perks"))
	var lab := DigMenuChrome.muted_caption(", ".join(perks))
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(lab)


func _row(text: String, status: String, enabled: bool) -> Button:
	var b := Button.new()
	b.text = "%s   [%s]" % [text, status]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.disabled = not enabled
	b.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	return b


func _on_take_skill(id: String) -> void:
	var state := GameStateStore.get_state()
	var ok := state != null and RunSkillCatalog.try_take(state, id)
	FXLibrary.skill_allocate_feedback(self, ok, _counter)
	_refresh()


func _on_buy_perm(id: String) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	var ok := bool(state.try_buy_meta_permanent(id).get("ok", false))
	FXLibrary.skill_allocate_feedback(self, ok, _counter)
	_refresh()
