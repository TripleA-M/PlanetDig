extends Object
class_name TipCatalog
## First-time tips: shown once each (seen ids saved in user://settings.cfg [tips]), never in
## Build mode, and off entirely with Settings → "First-time tips". TipToast shows them.
## {key:action} in text becomes the key bound to that input action.

const SETTINGS_PATH := "user://settings.cfg"

const TIPS := {
	"inventory": "Salvage acquired. {key:inventory}: cargo and fabrication.",
	"upgrades": "Upgrade point available. {key:skill_tree}: upgrades.",
	"base": "Crash site confirmed. Hull repair active while present.",
	"threat": "Hazard detected. Read the warning. Equip protection.",
	"hurt": "Hull damaged. Disengage from danger. Repair follows.",
}

static func is_enabled() -> bool:
	if BuildMode.enabled():
		return false
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	return bool(cfg.get_value("tips", "enabled", true))


static func set_enabled(on: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("tips", "enabled", on)
	if on:
		cfg.set_value("tips", "seen", PackedStringArray()) ## Re-enabling replays every tip.
	cfg.save(SETTINGS_PATH)


static func is_seen(id: String) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	return PackedStringArray(cfg.get_value("tips", "seen", PackedStringArray())).has(id)


static func mark_seen(id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var seen := PackedStringArray(cfg.get_value("tips", "seen", PackedStringArray()))
	if not seen.has(id):
		seen.append(id)
	cfg.set_value("tips", "seen", seen)
	cfg.save(SETTINGS_PATH)


## Tip text with {key:action} replaced by the bound key name.
static func text(id: String) -> String:
	var t := str(TIPS.get(id, ""))
	var rx := RegEx.create_from_string("\\{key:([a-z_]+)\\}")
	for m in rx.search_all(t):
		t = t.replace(m.get_string(), "[%s]" % key_name(m.get_string(1)))
	return t


static func key_name(action: String) -> String:
	if not InputMap.has_action(action):
		return action
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k := ev as InputEventKey
			var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
			return OS.get_keycode_string(code)
	return action
