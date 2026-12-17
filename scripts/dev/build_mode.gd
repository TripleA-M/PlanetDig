extends Object
class_name BuildMode
## Build mode (was DebugFeatures): a saved switch for building and testing the game.
## On: skip non-essential intros (crash cutscene, boot splash), harness cheat keys (F1 panel),
## cave overlay (F11), Core break (F10), save-path diagnostics. Debug builds only.
## Toggle: Pause → Settings → Build mode (user://settings.cfg [dev] build_mode).

const SETTINGS_PATH := "user://settings.cfg"

static var _loaded: bool = false
static var _on: bool = false


static func enabled() -> bool:
	if not OS.is_debug_build():
		return false
	if not _loaded:
		_loaded = true
		var cfg := ConfigFile.new()
		if cfg.load(SETTINGS_PATH) == OK:
			_on = bool(cfg.get_value("dev", "build_mode", false))
	return _on


static func set_enabled(on: bool) -> void:
	_loaded = true
	_on = on
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("dev", "build_mode", on)
	cfg.save(SETTINGS_PATH)
