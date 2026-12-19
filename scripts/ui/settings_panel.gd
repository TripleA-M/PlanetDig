extends PanelContainer
class_name SettingsPanel
## The one settings screen, shared by the main menu and the pause menu. Owns user://settings.cfg.
## Host shows it with open(); it saves itself and emits `closed` from the Back button or close().

signal closed

const SETTINGS_PATH := "user://settings.cfg"

var _vol: HSlider
var _fx: HSlider
var _shake: HSlider
var _fullscreen: CheckButton
var _weather: CheckButton
var _tips: CheckButton
var _build_mode: CheckButton
var _back: Button
var _reset: Button
var _reset_armed: bool = false ## the first press only asks

const RESET_TEXT := "Reset all data"


## Apply saved volume, fullscreen and FX choices (call once at boot).
static func apply_saved() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_set_volume(float(cfg.get_value("audio", "master", 1.0)))
		if bool(cfg.get_value("display", "fullscreen", false)):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	FXLibrary.load_fx_intensity()


func _ready() -> void:
	custom_minimum_size = Vector2(760, 0)
	add_theme_stylebox_override("panel", DigTokens.make_panel_style())
	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, DigTokens.SPACE_XL)
	add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	margin.add_child(v)

	var title := Label.new()
	title.text = "SETTINGS"
	DigMenuChrome.style_title(title)
	v.add_child(title)

	v.add_child(DigMenuChrome.category_header("AUDIO & DISPLAY"))
	_vol = _add_slider(v, "Master volume", 1.0, _set_volume)
	_fx = _add_slider(v, "FX intensity", 1.5, FXLibrary.set_fx_intensity)
	_shake = _add_slider(v, "Screen shake", 1.5, FXLibrary.set_screen_shake)
	_fullscreen = _add_check(v, "Fullscreen", func(on: bool) -> void:
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED
		))
	_weather = _add_check(v, "Weather / biome FX", FXLibrary.set_weather_enabled)
	_tips = _add_check(v, "First-time tips", TipCatalog.set_enabled)
	## Build mode: dev builds only (cheat keys F1-F12, skips the crash cutscene).
	_build_mode = _add_check(v, "Build mode (cheats, skip intros)", BuildMode.set_enabled)
	_build_mode.visible = OS.is_debug_build()

	v.add_child(DigMenuChrome.category_header("CONTROLS"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", DigTokens.SPACE_XL)
	grid.add_theme_constant_override("v_separation", DigTokens.SPACE_XS)
	v.add_child(grid)
	for row in [
		["Move / jump", ["move_left", "move_right", "jump"]],
		["Dig / aim", ["action", "cursor_left", "cursor_right", "cursor_up", "cursor_down"]],
		["Bag & craft", ["inventory"]],
		["Upgrades", ["skill_tree"]],
		["Scaffold / recall", ["place_scaffold", "recall"]],
	]:
		var name_label := Label.new()
		name_label.text = row[0]
		name_label.add_theme_color_override("font_color", DigTokens.TEXT_MUTED)
		grid.add_child(name_label)
		var keys := HBoxContainer.new()
		keys.add_theme_constant_override("separation", DigTokens.SPACE_XS)
		grid.add_child(keys)
		for action in row[1]:
			keys.add_child(DigMenuChrome.keycap(action))

	v.add_child(DigMenuChrome.prompt_caption([
		{"action": "ui_up"}, {"action": "ui_down"}, "choose   ",
		{"action": "ui_left"}, {"action": "ui_right"}, "adjust",
	]))
	_reset = Button.new()
	_reset.custom_minimum_size = Vector2(0, 48)
	_reset.pressed.connect(_on_reset_pressed)
	_reset.focus_exited.connect(_disarm_reset)
	v.add_child(_reset)
	_disarm_reset()

	_back = Button.new()
	_back.text = "Back"
	_back.custom_minimum_size = Vector2(0, 48)
	_back.pressed.connect(close)
	v.add_child(_back)

	var chain: Array = [_vol, _fx, _shake, _fullscreen, _weather, _tips]
	if _build_mode.visible:
		chain.append(_build_mode)
	chain.append(_reset)
	chain.append(_back)
	DigMenuChrome.wire_vertical_focus(chain)
	## Sliders keep left/right for adjusting.
	for s in [_vol, _fx, _shake]:
		(s as Control).focus_neighbor_left = NodePath()
		(s as Control).focus_neighbor_right = NodePath()
	UiJuice.wire_focus(self)
	visible = false


func open() -> void:
	_disarm_reset()
	_vol.value = 0.0 if AudioServer.is_bus_mute(0) else db_to_linear(AudioServer.get_bus_volume_db(0))
	_fx.value = FXLibrary.get_fx_intensity()
	_shake.value = FXLibrary.get_screen_shake()
	_fullscreen.set_pressed_no_signal(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	_weather.set_pressed_no_signal(FXLibrary.is_weather_enabled())
	_tips.set_pressed_no_signal(TipCatalog.is_enabled() or BuildMode.enabled())
	_build_mode.set_pressed_no_signal(BuildMode.enabled())
	visible = true
	UiJuice.open_panel(self)
	_vol.grab_focus()


func close() -> void:
	if not visible:
		return
	_save()
	visible = false
	closed.emit()


## Erasing needs a second press, like overwriting a save slot.
func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset.text = "Erase every save and setting? Press again."
		_reset.add_theme_color_override("font_focus_color", DigTokens.DANGER.lightened(0.25))
		return
	DataReset.erase_and_restart(get_tree())


func _disarm_reset() -> void:
	_reset_armed = false
	_reset.text = RESET_TEXT
	_reset.remove_theme_color_override("font_focus_color")


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var vol := 0.0 if AudioServer.is_bus_mute(0) else db_to_linear(AudioServer.get_bus_volume_db(0))
	cfg.set_value("audio", "master", vol)
	cfg.set_value("display", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	cfg.set_value("display", "fx_intensity", FXLibrary.get_fx_intensity())
	cfg.set_value("display", "weather_enabled", FXLibrary.is_weather_enabled())
	cfg.set_value("display", "screen_shake", FXLibrary.get_screen_shake())
	cfg.save(SETTINGS_PATH)


static func _set_volume(v: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(v, 0.0001, 1.0)))
	AudioServer.set_bus_mute(0, v <= 0.001)


## Labelled slider; the label lights up while it has keyboard focus.
func _add_slider(parent: Node, text: String, max_value: float, cb: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", DigTokens.SPACE_MD)
	parent.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(240, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.max_value = max_value
	slider.step = 0.05
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_ALL
	row.add_child(slider)
	var value := Label.new()
	value.text = "0%"
	value.custom_minimum_size = Vector2(64, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(x: float) -> void:
		value.text = "%d%%" % roundi(x * 100.0)
		cb.call(x)
	)
	slider.focus_entered.connect(func() -> void: label.add_theme_color_override("font_color", DigTokens.BRASS_HOT))
	slider.focus_exited.connect(func() -> void: label.remove_theme_color_override("font_color"))
	return slider


func _add_check(parent: Node, text: String, cb: Callable) -> CheckButton:
	var check := CheckButton.new()
	check.text = text
	check.focus_mode = Control.FOCUS_ALL
	check.toggled.connect(cb)
	parent.add_child(check)
	return check
