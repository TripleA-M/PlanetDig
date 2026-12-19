extends CanvasLayer
## LAlt: inventory + crafting. DigTokens chrome; grid bag, recipe preview, tool path.
## Keyboard: arrows move through tabs, bag, recipes and buttons. Space/Enter on a recipe asks to
## confirm; a second press crafts, Esc cancels. 1–4 put the focused item (or the recipe's product)
## on the hotbar, Esc/LAlt close. Recipes appear once their rarest component is known.


const _GRID_COLS := 6
const _SLOT_SIZE := Vector2(56, 56)
const _NEW_HIGHLIGHT_SEC := 4.0
## Preload avoids class_name cache races (same pattern as HotbarCatalog -> ItemIconCatalog).
const _HotbarCatalogScript: GDScript = preload("res://scripts/meta/hotbar_catalog.gd")

var _root: Control
var _status: Label
var _hint: Label
var _close_btn: Button
var _open: bool = false

## Inventory column
var _inv_tabs: HBoxContainer
var _grid: GridContainer
var _item_tip: RichTextLabel
var _inv_cat: String = ItemCatalog.CAT_ALL
var _selected_item_id: String = ""
var _prev_counts: Dictionary = {}
var _new_until: Dictionary = {} ## item_id -> Time.get_ticks_msec() expiry

## Craft column
var _craft_tabs: HBoxContainer
var _recipe_list: VBoxContainer
var _recipe_scroll: ScrollContainer
var _preview_name: Label
var _preview_desc: Label
var _preview_mats: RichTextLabel
var _mats_hdr: Control
var _craft_btn: Button
var _cargo_line: Label
var _pending_id: String = "" ## recipe waiting for the confirming press
var _upgrade_row: HBoxContainer
var _craft_tab: String = Crafting.TAB_ALL
var _selected_recipe_id: String = ""
var _recipe_buttons: Dictionary = {} ## recipe_id -> Button


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("inventory_ui")
	_build_ui()
	_root.visible = false
	var state := GameStateStore.get_state()
	if state != null:
		state.inventory_changed.connect(_on_inventory_changed)
		state.dig_level_changed.connect(func(_l): _refresh())
		state.unlocks_changed.connect(_refresh)
		state.cargo_changed.connect(_refresh)
		state.crafted.connect(_on_crafted_signal)
		state.item_discovered.connect(_on_item_discovered)
		_snapshot_counts(state)
	_rebuild_recipe_list()
	_refresh()


func is_open() -> bool:
	return _open


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if _open and event.is_action_pressed("ui_cancel"):
		if _pending_id != "":
			_cancel_confirm()
		else:
			toggle()
		get_viewport().set_input_as_handled()
		return
	if _open:
		for i in HotbarCatalog.SLOT_COUNT:
			if event.is_action_pressed("hotbar_%d" % (i + 1)):
				_assign_hotbar(i)
				get_viewport().set_input_as_handled()
				return


## Put the focused bag item, or the focused recipe's usable product, on hotbar slot `index`.
func _assign_hotbar(index: int) -> void:
	var state := GameStateStore.get_state()
	var focused := get_viewport().gui_get_focus_owner()
	if state == null or focused == null:
		return
	var ids: Array = []
	if focused.has_meta("item_id"):
		ids.append(str(focused.get_meta("item_id")))
	elif focused.has_meta("recipe_id"):
		ids = Crafting.recipe_outputs(Crafting.recipe_by_id(str(focused.get_meta("recipe_id")))).keys()
	for id in ids:
		if HotbarCatalog.is_hotbar_item(str(id)) and state.set_hotbar_slot(index, str(id)):
			_status.text = "%s → hotbar %d" % [ItemCatalog.display_name(str(id)), index + 1]
			return
	_status.text = "Not a hotbar item"


func toggle() -> void:
	_open = not _open
	_disarm()
	_root.visible = _open
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.call("play", "ui_open" if _open else "ui_close", 0.02)
	if _open:
		get_tree().paused = true
		_rebuild_recipe_list()
		_refresh()
		_focus_craft()
	else:
		_release_pause_if_safe()


func _release_pause_if_safe() -> void:
	for n in get_tree().get_nodes_in_group("upgrades_ui"):
		if n.has_method("is_open") and n.is_open():
			return
	for n in get_tree().get_nodes_in_group("pause_menu"):
		if n.has_method("is_open") and n.is_open():
			return
	get_tree().paused = false


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	DigMenuChrome.apply_theme(_root)
	add_child(_root)

	var dim := DigMenuChrome.make_backdrop(true)
	_root.add_child(dim)

	## Design target 1920×1080 — large enough to fit most bag/recipe rows without scroll.
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(1760, 860)
	holder.size = Vector2(1760, 860)
	holder.set_anchors_preset(Control.PRESET_CENTER)
	holder.position = Vector2(-880, -430)
	holder.clip_contents = true
	_root.add_child(holder)

	var chrome := DigMenuChrome.make_iron_panel(Vector2(0, 0))
	chrome.clip_contents = true
	chrome.custom_minimum_size = Vector2.ZERO
	holder.add_child(chrome)
	chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, DigTokens.PANEL_MARGIN)
	chrome.add_child(margin)

	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	margin.add_child(outer)

	var header := HBoxContainer.new()
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_constant_override("separation", DigTokens.SPACE_MD)
	outer.add_child(header)

	var title := Label.new()
	title.text = "Inventory & Craft"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	DigMenuChrome.style_title(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_child(title)

	_close_btn = Button.new()
	_close_btn.text = "Close"
	_close_btn.focus_mode = Control.FOCUS_ALL
	_close_btn.pressed.connect(toggle)
	header.add_child(_close_btn)

	var hint_row := HBoxContainer.new()
	hint_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_row.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	outer.add_child(hint_row)
	hint_row.add_child(DigMenuChrome.prompt_caption([
		{"action": "ui_up"}, {"action": "ui_down"}, {"action": "ui_left"}, {"action": "ui_right"}, " move  ·  ",
		{"action": "ui_accept"}, " select, again to craft  ·  ",
		{"action": "inventory"}, "/", {"action": "ui_cancel"}, " close",
	]))
	_hint = DigMenuChrome.muted_caption("1–4: focused item → hotbar")
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.clip_text = true
	hint_row.add_child(_hint)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", DigTokens.SPACE_MD)
	outer.add_child(body)

	body.add_child(_build_inventory_column())
	body.add_child(_build_craft_column())

	_status = Label.new()
	_status.text = ""
	_status.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	_status.add_theme_color_override("font_color", DigTokens.CYAN_PALE)
	outer.add_child(_status)


func _build_inventory_column() -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(360, 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", DigTokens.SPACE_SM)

	col.add_child(DigMenuChrome.category_header("BAG"))
	## Dug material waits in the hold; only the incinerator moves it into the bag.
	_cargo_line = DigMenuChrome.muted_caption("")
	_cargo_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_cargo_line)

	_inv_tabs = HBoxContainer.new()
	_inv_tabs.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	col.add_child(_inv_tabs)
	for cat in [
		ItemCatalog.CAT_ALL,
		ItemCatalog.CAT_TOOLS,
		ItemCatalog.CAT_RESOURCES,
		ItemCatalog.CAT_PARTS,
		ItemCatalog.CAT_CONSUMABLES,
		ItemCatalog.CAT_MACHINES,
		ItemCatalog.CAT_QUEST,
	]:
		var lbl: String = str(ItemCatalog.CATEGORY_LABELS.get(cat, cat))
		var b := Button.new()
		b.text = lbl
		b.toggle_mode = true
		b.button_pressed = cat == ItemCatalog.CAT_ALL
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0, 28)
		b.add_theme_font_size_override("font_size", DigTokens.FONT_MICRO)
		b.pressed.connect(_on_inv_tab.bind(cat))
		b.set_meta("inv_cat", cat)
		_inv_tabs.add_child(b)

	## Scroll allowed only for inventory/craft overflow at 1080p.
	var grid_scroll := ScrollContainer.new()
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_scroll.custom_minimum_size = Vector2(0, 320)
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	grid_scroll.follow_focus = true
	col.add_child(grid_scroll)

	_grid = GridContainer.new()
	_grid.columns = _GRID_COLS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", DigTokens.SPACE_XS)
	_grid.add_theme_constant_override("v_separation", DigTokens.SPACE_XS)
	grid_scroll.add_child(_grid)

	## Dedicated tip panel under the grid — never floats over cells.
	var tip_panel := PanelContainer.new()
	UiPanelStyle.apply_iron_panel(tip_panel)
	tip_panel.custom_minimum_size = Vector2(0, 64)
	tip_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tip_panel.clip_contents = true
	col.add_child(tip_panel)
	var tip_margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		tip_margin.add_theme_constant_override(s, DigTokens.SPACE_SM)
	tip_panel.add_child(tip_margin)
	_item_tip = RichTextLabel.new()
	_item_tip.bbcode_enabled = true
	_item_tip.fit_content = false
	_item_tip.scroll_active = false
	_item_tip.custom_minimum_size = Vector2(0, 40)
	_item_tip.focus_mode = Control.FOCUS_NONE
	_item_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_item_tip.add_theme_font_size_override("normal_font_size", DigTokens.FONT_CAPTION)
	_item_tip.text = "[color=#a89888]Select a slot.[/color]"
	tip_margin.add_child(_item_tip)

	return col


func _build_craft_column() -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(480, 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", DigTokens.SPACE_SM)

	col.add_child(DigMenuChrome.category_header("CRAFT"))

	_craft_tabs = HBoxContainer.new()
	_craft_tabs.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	col.add_child(_craft_tabs)
	for tab in [
		Crafting.TAB_ALL,
		Crafting.TAB_TOOLS,
		Crafting.TAB_PARTS,
		Crafting.TAB_SMELT,
		Crafting.TAB_GEAR,
		Crafting.TAB_UPGRADES,
		Crafting.TAB_CONSUMABLES,
	]:
		var lbl: String = str(Crafting.TAB_LABELS.get(tab, tab))
		var b := Button.new()
		b.text = lbl
		b.toggle_mode = true
		b.button_pressed = tab == Crafting.TAB_ALL
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0, 28)
		b.add_theme_font_size_override("font_size", DigTokens.FONT_MICRO)
		b.pressed.connect(_on_craft_tab.bind(tab))
		b.set_meta("craft_tab", tab)
		_craft_tabs.add_child(b)

	var craft_body := HBoxContainer.new()
	craft_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	craft_body.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	col.add_child(craft_body)

	_recipe_scroll = ScrollContainer.new()
	_recipe_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recipe_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_recipe_scroll.custom_minimum_size = Vector2(220, 320)
	_recipe_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_recipe_scroll.follow_focus = true
	craft_body.add_child(_recipe_scroll)

	_recipe_list = VBoxContainer.new()
	_recipe_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recipe_list.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	_recipe_scroll.add_child(_recipe_list)

	var preview := PanelContainer.new()
	UiPanelStyle.apply_iron_panel(preview)
	preview.custom_minimum_size = Vector2(240, 0)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	craft_body.add_child(preview)

	var pv_m := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		pv_m.add_theme_constant_override(s, DigTokens.SPACE_SM)
	preview.add_child(pv_m)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	pv_m.add_child(pv)

	_preview_name = Label.new()
	_preview_name.text = "Select a recipe"
	_preview_name.add_theme_font_size_override("font_size", DigTokens.FONT_BODY)
	_preview_name.add_theme_color_override("font_color", DigTokens.BRASS_HOT)
	_preview_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_preview_name)

	_preview_desc = Label.new()
	_preview_desc.text = ""
	_preview_desc.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	_preview_desc.add_theme_color_override("font_color", DigTokens.TEXT_MUTED)
	_preview_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_preview_desc)

	_mats_hdr = DigMenuChrome.category_header("MATERIALS")
	_mats_hdr.visible = false
	pv.add_child(_mats_hdr)

	_preview_mats = RichTextLabel.new()
	_preview_mats.bbcode_enabled = true
	_preview_mats.fit_content = true
	_preview_mats.scroll_active = false
	_preview_mats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_mats.focus_mode = Control.FOCUS_NONE
	_preview_mats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_mats.add_theme_font_size_override("normal_font_size", DigTokens.FONT_CAPTION)
	pv.add_child(_preview_mats)

	_craft_btn = Button.new()
	_craft_btn.text = "Craft"
	_craft_btn.focus_mode = Control.FOCUS_ALL
	_craft_btn.disabled = true
	_craft_btn.pressed.connect(_on_craft_pressed)
	_craft_btn.focus_exited.connect(_disarm)
	pv.add_child(_craft_btn)

	col.add_child(DigMenuChrome.category_header("TOOL PATH"))
	## Wrap chips in-frame — no horizontal ScrollContainer on the tool path.
	_upgrade_row = HBoxContainer.new()
	_upgrade_row.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	_upgrade_row.custom_minimum_size = Vector2(0, 44)
	_upgrade_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_upgrade_row)

	return col


func _on_inv_tab(cat: String) -> void:
	_inv_cat = cat
	for c in _inv_tabs.get_children():
		if c is Button:
			(c as Button).set_pressed_no_signal(str(c.get_meta("inv_cat", "")) == cat)
	_refresh_grid()
	_wire_focus_neighbors()


func _on_craft_tab(tab: String) -> void:
	_craft_tab = tab
	for c in _craft_tabs.get_children():
		if c is Button:
			(c as Button).set_pressed_no_signal(str(c.get_meta("craft_tab", "")) == tab)
	_rebuild_recipe_list()
	_refresh_recipes()
	_focus_craft(_selected_recipe_id)


func _snapshot_counts(state: GameStateStore) -> void:
	_prev_counts.clear()
	if state == null:
		return
	for id in ItemCatalog.ALL:
		_prev_counts[id] = state.item_count(id)


func _on_inventory_changed() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	var now := Time.get_ticks_msec()
	var ids: Array = ItemCatalog.ALL.duplicate()
	for id in ids:
		var sid := str(id)
		var cur := state.item_count(sid)
		var prev: int = int(_prev_counts.get(sid, 0))
		if cur > prev:
			_new_until[sid] = now + int(_NEW_HIGHLIGHT_SEC * 1000.0)
		_prev_counts[sid] = cur
	_refresh()


func _on_crafted_signal(_recipe_id: String) -> void:
	pass


func _on_item_discovered(_item_id: String) -> void:
	_rebuild_recipe_list()
	if _open:
		_refresh_recipes()


func _rebuild_recipe_list() -> void:
	for c in _recipe_list.get_children():
		_recipe_list.remove_child(c)
		c.queue_free()
	_recipe_buttons.clear()
	var state := GameStateStore.get_state()
	var unknown := 0
	for recipe in Crafting.recipes():
		if not Crafting.matches_tab(recipe, _craft_tab):
			continue
		if not Crafting.is_known(state, recipe):
			unknown += 1
			continue
		var rid := str(recipe.get("id", ""))
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_ALL
		btn.custom_minimum_size = Vector2(0, 32)
		btn.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
		btn.set_meta("recipe_id", rid)
		btn.pressed.connect(_on_recipe_pressed.bind(rid))
		btn.focus_entered.connect(_on_recipe_focused.bind(rid))
		_recipe_list.add_child(btn)
		_recipe_buttons[rid] = btn
	if unknown > 0:
		var hidden := Label.new()
		hidden.text = "%d schematics unknown. Find components." % unknown
		hidden.add_theme_font_size_override("font_size", DigTokens.FONT_MICRO)
		hidden.add_theme_color_override("font_color", DigTokens.TEXT_DIM)
		_recipe_list.add_child(hidden)
	call_deferred("_wire_focus_neighbors")


## Arrow-key map of the whole panel: bag tabs and grid on the left, craft tabs, recipes and the
## Craft button on the right, Close above everything. Rebuilt whenever a list changes.
func _wire_focus_neighbors() -> void:
	var inv_tabs := _buttons_in(_inv_tabs)
	var craft_tabs := _buttons_in(_craft_tabs)
	var items := _buttons_in(_grid)
	var recipes := _buttons_in(_recipe_list)
	var inv_tab := _active_tab(inv_tabs)
	var craft_tab := _active_tab(craft_tabs)
	var item: Button = inv_tab if items.is_empty() else items[0]
	for b: Button in items:
		if str(b.get_meta("item_id", "")) == _selected_item_id:
			item = b
	var recipe: Button = _recipe_buttons.get(_selected_recipe_id, null)
	if recipe == null:
		recipe = craft_tab if recipes.is_empty() else recipes[0]

	_neighbors(_close_btn, inv_tab, craft_tab, _close_btn, craft_tab)
	for i in inv_tabs.size():
		var right: Button = inv_tabs[i + 1] if i + 1 < inv_tabs.size() else craft_tabs[0]
		_neighbors(inv_tabs[i], inv_tabs[maxi(i - 1, 0)], right, _close_btn, item)
	for i in craft_tabs.size():
		var left: Button = craft_tabs[i - 1] if i > 0 else inv_tabs.back()
		var below: Button = recipe if recipes.is_empty() else recipes[0]
		_neighbors(craft_tabs[i], left, craft_tabs[mini(i + 1, craft_tabs.size() - 1)], _close_btn, below)
	for i in items.size():
		var col := i % _GRID_COLS
		var left: Button = items[i - 1] if col > 0 else items[i]
		var right: Button = items[i + 1] if col < _GRID_COLS - 1 and i + 1 < items.size() else recipe
		var up: Button = items[i - _GRID_COLS] if i >= _GRID_COLS else inv_tab
		var down: Button = items[mini(i + _GRID_COLS, items.size() - 1)]
		if i / _GRID_COLS == (items.size() - 1) / _GRID_COLS:
			down = items[i]
		_neighbors(items[i], left, right, up, down)
	for i in recipes.size():
		var up: Button = recipes[i - 1] if i > 0 else craft_tab
		var down: Button = recipes[mini(i + 1, recipes.size() - 1)]
		_neighbors(recipes[i], item, _craft_btn, up, down)
	_neighbors(_craft_btn, recipe, _craft_btn, craft_tab, _craft_btn)


static func _buttons_in(box: Node) -> Array:
	return box.get_children().filter(func(c: Node) -> bool: return c is Button and not c.is_queued_for_deletion())


static func _active_tab(tabs: Array) -> Button:
	for b: Button in tabs:
		if b.button_pressed:
			return b
	return tabs[0]


static func _neighbors(c: Control, left: Control, right: Control, up: Control, down: Control) -> void:
	c.focus_neighbor_left = c.get_path_to(left)
	c.focus_neighbor_right = c.get_path_to(right)
	c.focus_neighbor_top = c.get_path_to(up)
	c.focus_neighbor_bottom = c.get_path_to(down)


func _focus_craft(prefer_id: String = "") -> void:
	var first_enabled: Button = null
	var preferred: Button = null
	for c in _recipe_list.get_children():
		if not (c is Button):
			continue
		var btn := c as Button
		if first_enabled == null and not btn.disabled:
			first_enabled = btn
		if prefer_id != "" and str(btn.get_meta("recipe_id", "")) == prefer_id:
			preferred = btn
	var target: Button = preferred if preferred != null else first_enabled
	if target == null:
		target = _close_btn
	if target != null:
		target.call_deferred("grab_focus")


func _on_recipe_focused(recipe_id: String) -> void:
	_selected_recipe_id = recipe_id
	_refresh_preview()
	_wire_focus_neighbors()


## First press only selects and asks; nothing is crafted until it is confirmed.
func _on_recipe_pressed(recipe_id: String) -> void:
	_selected_recipe_id = recipe_id
	_refresh_preview()
	_request_confirm()


func _on_craft_pressed() -> void:
	if _selected_recipe_id == "":
		return
	if _pending_id == _selected_recipe_id:
		_pending_id = ""
		_try_craft(_selected_recipe_id)
	else:
		_request_confirm()


func _request_confirm() -> void:
	var state := GameStateStore.get_state()
	var recipe := Crafting.recipe_by_id(_selected_recipe_id)
	if state == null or recipe.is_empty():
		return
	if not Crafting.can_craft(state, recipe):
		_set_status(Crafting.craft_block_reason(state, recipe), DigTokens.DANGER)
		return
	_craft_btn.grab_focus()
	_pending_id = _selected_recipe_id
	_refresh_preview()
	_set_status(
		"Craft %s? Press again to confirm, Esc to cancel." % str(recipe.get("name", _pending_id)),
		DigTokens.WARNING
	)


func _cancel_confirm() -> void:
	var id := _pending_id
	_disarm()
	_focus_craft(id)


func _disarm() -> void:
	if _pending_id == "":
		return
	_pending_id = ""
	_set_status("", DigTokens.CYAN_PALE)
	_refresh_preview()


func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _try_craft(recipe_id: String) -> void:
	var state := GameStateStore.get_state()
	var result := Crafting.try_craft(state, recipe_id)
	var ok := bool(result.get("ok", false))
	if _status:
		_status.text = str(result.get("detail", ""))
		_status.add_theme_color_override(
			"font_color", DigTokens.OK if ok else DigTokens.DANGER
		)
	var pulse_target: Control = _craft_btn
	if _recipe_buttons.has(recipe_id):
		pulse_target = _recipe_buttons[recipe_id] as Control
	FXLibrary.craft_feedback(self, ok, pulse_target)
	_refresh()
	if _open:
		_focus_craft(recipe_id)


func _refresh_cargo_line(state: GameStateStore) -> void:
	if _cargo_line == null:
		return
	var bits: PackedStringArray = []
	var snap := state.cargo_snapshot()
	if state.cargo_ground() > 0:
		bits.append("%d ground" % state.cargo_ground())
	for k in snap.keys():
		bits.append("%d %s" % [int(snap[k]), ItemCatalog.display_name(str(k)).to_lower()])
	var line := CargoCatalog.readout(state.cargo_total(), state.cargo_capacity())
	line += (": " + ", ".join(bits)) if not bits.is_empty() else ": empty"
	line += ". Incinerate (B, surface) to stock it."
	_cargo_line.text = line


func _refresh() -> void:
	var state := GameStateStore.get_state()
	if state == null or _grid == null:
		return
	_refresh_grid()
	_refresh_cargo_line(state)
	_refresh_recipes()
	_refresh_preview()
	_refresh_upgrade_path()
	if _open:
		_wire_focus_neighbors()
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and focused.has_meta("recipe_id"):
			_focus_craft(str(focused.get_meta("recipe_id", "")))
		elif get_viewport().gui_get_focus_owner() == null:
			_focus_craft(_selected_recipe_id)


func _refresh_grid() -> void:
	var state := GameStateStore.get_state()
	if state == null or _grid == null:
		return
	var focused := get_viewport().gui_get_focus_owner()
	var keep_id := ""
	if focused != null and focused.get_parent() == _grid:
		keep_id = str(focused.get_meta("item_id", ""))
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var now := Time.get_ticks_msec()
	var shown := 0
	var ids: Array = []
	for id in ItemCatalog.ALL:
		ids.append(id)
	for id in ids:
		var sid := str(id)
		var n := state.item_count(sid)
		if n <= 0:
			continue
		if not ItemCatalog.matches_category(sid, _inv_cat):
			continue
		var is_new := int(_new_until.get(sid, 0)) > now
		_grid.add_child(_make_item_slot(sid, n, is_new))
		shown += 1
	if shown == 0:
		var empty := Label.new()
		empty.text = "EMPTY."
		empty.add_theme_color_override("font_color", DigTokens.TEXT_DIM)
		empty.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
		_grid.add_child(empty)
	if keep_id != "":
		var buttons := _buttons_in(_grid)
		var target: Button = _close_btn if buttons.is_empty() else buttons[0]
		for b: Button in buttons:
			if str(b.get_meta("item_id")) == keep_id:
				target = b
		target.grab_focus()
	## Expire finished highlights cheaply.
	var expired: Array[String] = []
	for k in _new_until.keys():
		if int(_new_until[k]) <= now:
			expired.append(str(k))
	for k in expired:
		_new_until.erase(k)


func _make_item_slot(item_id: String, count: int, is_new: bool) -> Control:
	var slot := Button.new()
	slot.custom_minimum_size = _SLOT_SIZE
	slot.focus_mode = Control.FOCUS_ALL
	slot.toggle_mode = true
	slot.button_pressed = item_id == _selected_item_id
	slot.set_meta("item_id", item_id)
	## No Control.tooltip_text — tip lives under the grid.
	slot.pressed.connect(_on_item_slot.bind(item_id))
	slot.mouse_entered.connect(_show_item_tip.bind(item_id, count))
	slot.focus_entered.connect(_show_item_tip.bind(item_id, count))
	slot.focus_entered.connect(func() -> void:
		_selected_item_id = item_id
		for b: Button in _buttons_in(_grid):
			b.set_pressed_no_signal(b == slot)
		_wire_focus_neighbors.call_deferred()
	)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	slot.add_child(v)

	## Item icons via HotbarCatalog (preload-safe; no class_name at parse time).
	var tex := _HotbarCatalogScript.call("load_icon", item_id) as Texture2D
	if tex != null:
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = tex
		if is_new:
			icon.modulate = DigTokens.CYAN_PALE
		v.add_child(icon)
	else:
		## Fallback swatch if icon missing.
		var ph := ColorRect.new()
		ph.custom_minimum_size = Vector2(28, 28)
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ph.color = _placeholder_icon_color(item_id)
		if is_new:
			ph.color = DigTokens.CYAN_PALE
		v.add_child(ph)

	var lbl := Label.new()
	lbl.text = "×%d" % count
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", DigTokens.FONT_MICRO)
	lbl.add_theme_color_override("font_color", DigTokens.TEXT_PRIMARY)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(lbl)

	if is_new:
		slot.add_theme_color_override("font_color", DigTokens.CYAN_PALE)
		var flash := StyleBoxFlat.new()
		flash.bg_color = Color(0.12, 0.18, 0.2, 0.95)
		flash.set_border_width_all(2)
		flash.border_color = DigTokens.CYAN_PALE
		flash.set_corner_radius_all(2)
		slot.add_theme_stylebox_override("normal", flash)
		slot.add_theme_stylebox_override("hover", flash)
		slot.add_theme_stylebox_override("pressed", flash)
		slot.add_theme_stylebox_override("focus", flash)

	return slot


func _placeholder_icon_color(item_id: String) -> Color:
	match ItemCatalog.category(item_id):
		ItemCatalog.CAT_TOOLS:
			return Color(0.55, 0.48, 0.35, 1.0)
		ItemCatalog.CAT_MACHINES:
			return Color(0.4, 0.45, 0.55, 1.0)
		ItemCatalog.CAT_QUEST:
			return Color(0.7, 0.55, 0.25, 1.0)
		ItemCatalog.CAT_CONSUMABLES:
			return Color(0.45, 0.55, 0.4, 1.0)
		_:
			return Color(0.42, 0.38, 0.36, 1.0)


func _on_item_slot(item_id: String) -> void:
	_selected_item_id = item_id
	var state := GameStateStore.get_state()
	var n := state.item_count(item_id) if state else 0
	_show_item_tip(item_id, n)
	for b: Button in _buttons_in(_grid):
		b.set_pressed_no_signal(str(b.get_meta("item_id")) == item_id)


func _show_item_tip(item_id: String, count: int) -> void:
	if _item_tip == null:
		return
	var cat := ItemCatalog.category(item_id)
	var cat_lbl: String = str(ItemCatalog.CATEGORY_LABELS.get(cat, cat))
	var hint := "  ·  1–4: hotbar" if HotbarCatalog.is_hotbar_item(item_id) else ""
	_item_tip.text = "[b]%s[/b]  ×%d  [color=#a89888]%s%s[/color]\n%s" % [
		ItemCatalog.display_name(item_id),
		count,
		cat_lbl,
		hint,
		ItemCatalog.description(item_id),
	]


func _refresh_recipes() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	for c in _recipe_list.get_children():
		if not (c is Button):
			continue
		var btn := c as Button
		var rid: String = str(btn.get_meta("recipe_id", ""))
		var recipe := Crafting.recipe_by_id(rid)
		var reason := Crafting.craft_block_reason(state, recipe)
		var can := Crafting.can_craft(state, recipe)
		btn.text = str(recipe.get("name", rid))
		var cap := int(recipe.get("max_owned", 0))
		if cap > 1:
			btn.text += "  %d/%d" % [state.item_count(str(recipe.get("item", ""))), cap]
		btn.disabled = false ## Keep focusable; craft gating on press + Craft button.
		if can:
			btn.add_theme_color_override("font_color", DigTokens.TEXT_PRIMARY)
			btn.modulate = Color.WHITE
		elif reason == "Owned":
			btn.add_theme_color_override("font_color", DigTokens.TEXT_DIM)
			btn.modulate = Color(1, 1, 1, 0.55)
		elif reason == "Locked" or reason.begins_with("Need"):
			btn.add_theme_color_override("font_color", DigTokens.WARNING)
			btn.modulate = Color(1, 1, 1, 0.75)
		else:
			btn.add_theme_color_override("font_color", DigTokens.TEXT_MUTED)
			btn.modulate = Color(1, 1, 1, 0.85)
		## Disabled StyleBox only when truly unavailable for keyboard skip? Keep enabled for select.
		btn.set_meta("can_craft", can)
		btn.set_meta("block_reason", reason)


func _refresh_preview() -> void:
	var state := GameStateStore.get_state()
	if _preview_name == null:
		return
	if _selected_recipe_id == "":
		_preview_name.text = "Select a recipe"
		_preview_desc.text = ""
		_preview_mats.text = ""
		_mats_hdr.visible = false
		_craft_btn.disabled = true
		_craft_btn.text = "Craft"
		return
	var recipe := Crafting.recipe_by_id(_selected_recipe_id)
	if recipe.is_empty():
		return
	_mats_hdr.visible = true
	_preview_name.text = str(recipe.get("name", _selected_recipe_id))
	_preview_desc.text = str(recipe.get("desc", ""))
	var costs: Dictionary = Crafting.scaled_costs(state, recipe)
	var lines: PackedStringArray = []
	if state != null:
		for k in costs.keys():
			var need: int = int(costs[k])
			var have: int = state.item_count(str(k))
			var ok := have >= need
			var col := "#8cc87a" if ok else "#d95248"
			lines.append(
				"[color=%s]%s[/color]  %d / %d" % [col, ItemCatalog.display_name(str(k)), have, need]
			)
	if lines.is_empty():
		lines.append("[color=#a89888]No materials[/color]")
	var reason := Crafting.craft_block_reason(state, recipe) if state else "—"
	if reason != "":
		lines.append("\n[color=#e0b85a]%s[/color]" % reason)
	_preview_mats.text = "\n".join(lines)
	var can := state != null and Crafting.can_craft(state, recipe)
	_craft_btn.disabled = not can
	if can:
		_craft_btn.text = "Confirm craft" if _pending_id == _selected_recipe_id else "Craft"
	elif reason == "Owned":
		_craft_btn.text = "Owned"
	elif reason == "Locked" or reason.begins_with("Need") or reason == "Surface only":
		_craft_btn.text = reason
	else:
		_craft_btn.text = "Missing materials"


func _refresh_upgrade_path() -> void:
	if _upgrade_row == null:
		return
	for c in _upgrade_row.get_children():
		c.queue_free()
	var state := GameStateStore.get_state()
	var cur := state.dig_level if state else 0
	## Only owned tiers and the next one: later tools stay unknown until reached.
	var path: Array = []
	for node_info in Crafting.tool_upgrade_path():
		if int((node_info as Dictionary).get("tool_level", 0)) <= cur + 1:
			path.append(node_info)
	for i in path.size():
		var node_info: Dictionary = path[i]
		var tier: int = int(node_info.get("tool_level", 0))
		var chip := PanelContainer.new()
		var sb := DigTokens.make_slot_style(tier == cur)
		if tier < cur:
			sb.modulate_color = Color(0.75, 1.0, 0.7)
		chip.add_theme_stylebox_override("panel", sb)
		var lbl := Label.new()
		lbl.text = str(node_info.get("name", "?")) if tier <= cur else "?"
		lbl.add_theme_font_size_override("font_size", DigTokens.FONT_MICRO)
		if tier == cur:
			lbl.add_theme_color_override("font_color", DigTokens.BRASS_HOT)
		elif tier < cur:
			lbl.add_theme_color_override("font_color", DigTokens.OK)
		else:
			lbl.add_theme_color_override("font_color", DigTokens.TEXT_DIM)
		chip.add_child(lbl)
		_upgrade_row.add_child(chip)
		if i < path.size() - 1:
			var arrow := Label.new()
			arrow.text = ">"
			arrow.add_theme_color_override("font_color", DigTokens.TEXT_DIM)
			arrow.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
			_upgrade_row.add_child(arrow)
