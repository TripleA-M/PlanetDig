extends Control
## Main menu: title over the animated planet backdrop. Continue / New game / Settings / Credits / Quit,
## with a save-slot picker (world size per new save). Keyboard only; Esc closes overlays.


const STAR_FADE_SEC := 0.8
const MAIN_SCENE := "res://scenes/main.tscn"
const BackdropScript := preload("res://scripts/ui/menu_backdrop.gd")
const BUTTON_SIZE := Vector2(460, 64)
enum Backdrop { PLANET, STARS, CLOSEUP }

var _column: VBoxContainer
var _backdrop: Control
var _backdrop_shown := Backdrop.PLANET
var _buttons: VBoxContainer
var _settings: SettingsPanel
var _credits: CreditsPanel
var _overlay: ColorRect
var _slot_panel: PanelContainer
var _slot_list: VBoxContainer
var _continue_btn: Button
var _continue_info: Label
var _size_btn: Button
var _settings_open: bool = false
var _credits_open: bool = false
var _slot_pick_open: bool = false
var _armed_slot: int = -1 ## filled slot waiting for a second press before overwrite


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	## The project keeps its old name (it decides the save folder); players see the game's name.
	get_window().title = "Planet Dig"
	SettingsPanel.apply_saved()
	_build()
	_refresh_continue()
	if PreloadCatalog.needs_load():
		_boot_load()
	else:
		call_deferred("_focus_primary")
		call_deferred("_intro_anim")


## First visit only: load shared resources before the menu (and any intro) can be used.
func _boot_load() -> void:
	_column.modulate.a = 0.0
	var loading := LoadingScreen.new()
	loading.finished.connect(_focus_primary)
	loading.finished.connect(_intro_anim)
	add_child(loading)


## Menu entries slide in one after another.
func _intro_anim() -> void:
	_column.modulate.a = 0.0
	var home := _column.position
	_column.position = home - Vector2(48, 0)
	var tw := create_tween().set_parallel()
	tw.tween_property(_column, "modulate:a", 1.0, 0.45)
	tw.tween_property(_column, "position", home, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _input(event: InputEvent) -> void:
	## Build mode: F7 steps through the title backdrops.
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F7 and BuildMode.enabled():
		_show_backdrop((_backdrop_shown + 1) % Backdrop.size())
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("inventory"):
		if _slot_pick_open:
			_close_slot_pick()
			get_viewport().set_input_as_handled()
		elif _settings_open:
			_settings.close()
			get_viewport().set_input_as_handled()
		elif _credits_open:
			_credits.close()
			get_viewport().set_input_as_handled()


func _build() -> void:
	DigMenuChrome.apply_theme(self)
	_show_backdrop(_backdrop_kind())

	_column = VBoxContainer.new()
	_column.position = Vector2(128, 120)
	_column.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	add_child(_column)

	var brand := Label.new()
	brand.text = "PLANET DIG"
	brand.add_theme_font_size_override("font_size", 96)
	brand.add_theme_color_override("font_color", DigTokens.BRASS_HOT)
	brand.add_theme_color_override("font_shadow_color", ArtPalette.tone("copper", 0))
	brand.add_theme_constant_override("shadow_offset_x", 0)
	brand.add_theme_constant_override("shadow_offset_y", 12)
	_column.add_child(brand)

	var tag := Label.new()
	tag.text = "Crash.  Dig.  Rebirth."
	tag.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	_column.add_child(tag)

	var story := DigMenuChrome.muted_caption("A crashed digger on a looping world.")
	story.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	story.autowrap_mode = TextServer.AUTOWRAP_OFF
	_column.add_child(story)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 48)
	_column.add_child(spacer)

	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", DigTokens.SPACE_MD)
	_column.add_child(_buttons)

	_continue_btn = _make_btn("Continue", _on_continue)
	_buttons.add_child(_continue_btn)
	_continue_info = DigMenuChrome.muted_caption("")
	_continue_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_continue_info.autowrap_mode = TextServer.AUTOWRAP_OFF
	_buttons.add_child(_continue_info)
	_buttons.add_child(_make_btn("New Game", _open_slot_pick))
	_buttons.add_child(_make_btn("Settings", _open_settings))
	_buttons.add_child(_make_btn("Credits", _open_credits))
	_buttons.add_child(_make_btn("Quit", _on_quit))

	var hints := DigMenuChrome.prompt_caption([
		{"action": "ui_up"}, {"action": "ui_down"}, "choose   ",
		{"action": "ui_accept"}, "confirm   ",
		{"action": "ui_cancel"}, "back",
	])
	(hints as BoxContainer).alignment = BoxContainer.ALIGNMENT_BEGIN
	hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hints.offset_left = 128.0
	hints.offset_top = -72.0
	add_child(hints)

	var ver := Label.new()
	ver.text = "v%s" % _read_version()
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.offset_left = -200.0
	ver.offset_right = -24.0
	ver.offset_top = -48.0
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.add_theme_color_override("font_color", DigTokens.TEXT_MUTED)
	add_child(ver)

	_build_overlay()
	UiJuice.wire_focus(self)


## Tutorial finished once: the rig at its bench. A new player (no save anywhere) sits in space,
## so New game flows straight into the fall. Otherwise the planet cross-section.
func _backdrop_kind() -> int:
	var state := GameStateStore.get_state()
	var has_saves := false
	for i in GameStateStore.SLOT_COUNT:
		has_saves = has_saves or (state != null and state.slot_exists(i))
	CrashTutorial.adopt_old_saves(has_saves)
	if CrashTutorial.completed():
		return Backdrop.CLOSEUP
	return Backdrop.PLANET if has_saves else Backdrop.STARS


func _show_backdrop(kind: int) -> void:
	if _backdrop != null:
		_backdrop.queue_free()
	_backdrop_shown = kind
	match kind:
		Backdrop.CLOSEUP:
			_backdrop = MenuCloseup.new()
		Backdrop.STARS:
			_backdrop = StarBackdrop.new()
		_:
			_backdrop = BackdropScript.new()
	add_child(_backdrop)
	move_child(_backdrop, 0)


func _build_overlay() -> void:
	_overlay = DigMenuChrome.make_backdrop(false)
	_overlay.visible = false
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	_settings = SettingsPanel.new()
	center.add_child(_settings)
	_settings.closed.connect(_on_settings_closed)

	_credits = CreditsPanel.new()
	center.add_child(_credits)
	_credits.closed.connect(_on_credits_closed)

	_slot_panel = DigMenuChrome.make_iron_panel(Vector2(760, 0))
	center.add_child(_slot_panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, DigTokens.SPACE_XL)
	_slot_panel.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", DigTokens.SPACE_MD)
	margin.add_child(v)
	var title := Label.new()
	title.text = "NEW GAME"
	DigMenuChrome.style_title(title)
	v.add_child(title)

	v.add_child(DigMenuChrome.category_header("WORLD SIZE"))
	_size_btn = _make_btn("", _cycle_world_size.bind(1))
	_size_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_size_btn.gui_input.connect(_on_size_input)
	v.add_child(_size_btn)
	v.add_child(DigMenuChrome.muted_caption("Bigger worlds have wider biomes."))

	v.add_child(DigMenuChrome.category_header("SAVE SLOT"))
	_slot_list = VBoxContainer.new()
	_slot_list.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	v.add_child(_slot_list)
	v.add_child(DigMenuChrome.prompt_caption([
		{"action": "ui_left"}, {"action": "ui_right"}, "world size   ",
		{"action": "ui_accept"}, "start   ",
		{"action": "ui_cancel"}, "back",
	]))
	var back := _make_btn("Back", _close_slot_pick)
	back.name = "SlotBack"
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(back)
	_slot_panel.visible = false


func _make_btn(text: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = BUTTON_SIZE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	btn.pressed.connect(cb)
	return btn


func _focus_primary() -> void:
	Sfx.play("title", 0.0)
	if not _continue_btn.disabled:
		_continue_btn.grab_focus()
	else:
		(_buttons.get_child(2) as Control).grab_focus()


func _refresh_continue() -> void:
	var state := GameStateStore.get_state()
	var can := state != null and state.can_continue()
	_continue_btn.disabled = not can
	_continue_btn.focus_mode = Control.FOCUS_ALL if can else Control.FOCUS_NONE
	if can:
		var sum: Dictionary = state.slot_summary(state.active_slot)
		_continue_info.text = "Slot %d  %s" % [state.active_slot + 1, str(sum.get("detail", ""))]
	else:
		_continue_info.text = "No save yet. Start a new game."
	var chain: Array = []
	for c in _buttons.get_children():
		if c is Button:
			chain.append(c)
	DigMenuChrome.wire_vertical_focus(chain)


func _on_continue() -> void:
	var state := GameStateStore.get_state()
	if state == null or not state.can_continue():
		return
	state.continue_game()
	UiJuice.change_scene(get_tree(), MAIN_SCENE)


func _open_overlay() -> void:
	_overlay.visible = true
	_column.visible = false


func _close_overlay() -> void:
	_overlay.visible = false
	_column.visible = true
	_focus_primary()


func _open_slot_pick() -> void:
	_slot_pick_open = true
	_armed_slot = -1
	_open_overlay()
	_slot_panel.visible = true
	_fill_slots()
	_refresh_size_btn()
	UiJuice.open_panel(_slot_panel)
	_size_btn.grab_focus()


func _fill_slots() -> void:
	for c in _slot_list.get_children():
		_slot_list.remove_child(c)
		c.queue_free()
	var state := GameStateStore.get_state()
	if state == null:
		return
	var chain: Array = [_size_btn]
	for i in GameStateStore.SLOT_COUNT:
		var b := DigMenuChrome.make_slot_button(state.slot_summary(i), false)
		b.pressed.connect(_on_slot_pressed.bind(i, b))
		_slot_list.add_child(b)
		chain.append(b)
	chain.append(_overlay.find_child("SlotBack", true, false))
	DigMenuChrome.wire_vertical_focus(chain)
	UiJuice.wire_focus(_slot_list)


## Filled slots need a second press, so a save is never overwritten by one key.
func _on_slot_pressed(slot: int, button: Button) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	if not bool(state.slot_summary(slot).get("empty", true)) and _armed_slot != slot:
		_armed_slot = slot
		button.text = "Overwrite slot %d? Press again." % (slot + 1)
		button.add_theme_color_override("font_focus_color", DigTokens.DANGER.lightened(0.25))
		return
	state.begin_new_game(slot)
	## Stars cover the load and become the start of the crash intro. Build mode has no intro.
	if BuildMode.enabled():
		UiJuice.change_scene(get_tree(), MAIN_SCENE)
	else:
		StarCover.change_scene(get_tree(), MAIN_SCENE, STAR_FADE_SEC)


func _cycle_world_size(step: int) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	state.pending_world_size = posmod(state.pending_world_size + step, GameStateStore.WORLD_SIZES.size())
	_refresh_size_btn()


func _on_size_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		_cycle_world_size(-1)
		_size_btn.accept_event()
	elif event.is_action_pressed("ui_right"):
		_cycle_world_size(1)
		_size_btn.accept_event()


func _refresh_size_btn() -> void:
	var state := GameStateStore.get_state()
	if state == null or _size_btn == null:
		return
	var d: Dictionary = GameStateStore.WORLD_SIZES[clampi(state.pending_world_size, 0, GameStateStore.WORLD_SIZES.size() - 1)]
	_size_btn.text = "←   %s   →" % str(d["name"])


func _close_slot_pick() -> void:
	_slot_pick_open = false
	_slot_panel.visible = false
	_close_overlay()


func _on_quit() -> void:
	var state := GameStateStore.get_state()
	if state != null:
		state.flush_save("quit")
	get_tree().quit()


func _open_settings() -> void:
	_settings_open = true
	_open_overlay()
	_settings.open()


func _on_settings_closed() -> void:
	_settings_open = false
	_close_overlay()


func _open_credits() -> void:
	_credits_open = true
	_open_overlay()
	_credits.open()


func _on_credits_closed() -> void:
	_credits_open = false
	_close_overlay()


func _read_version() -> String:
	if FileAccess.file_exists("res://VERSION"):
		var f := FileAccess.open("res://VERSION", FileAccess.READ)
		if f != null:
			return f.get_as_text().strip_edges()
	return "?"
