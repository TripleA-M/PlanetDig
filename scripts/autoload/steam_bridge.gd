extends Node
## Safe GodotSteam wrapper — no-ops when Steamworks / Steam client is absent.


var available: bool = false
var initialized: bool = false
var _steam: Object = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	## Headless / CI: never block on Steamworks.
	if DisplayServer.get_name() == "headless":
		available = false
		initialized = false
		return
	call_deferred("_try_init")


func _try_init() -> void:
	## Only attempt real init when a steam_appid.txt is present (partner builds).
	if not FileAccess.file_exists("res://steam_appid.txt") and not FileAccess.file_exists("user://steam_appid.txt"):
		available = ClassDB.class_exists("Steam") or Engine.has_singleton("Steam")
		initialized = false
		return
	if Engine.has_singleton("Steam"):
		_steam = Engine.get_singleton("Steam")
	elif ClassDB.class_exists("Steam"):
		if ClassDB.can_instantiate("Steam"):
			_steam = ClassDB.instantiate("Steam")
	if _steam == null:
		available = false
		return
	available = true
	if _steam.has_method("steamInit"):
		var res: Variant = _steam.call("steamInit")
		if typeof(res) == TYPE_DICTIONARY:
			initialized = int((res as Dictionary).get("status", 1)) == 0
		else:
			initialized = bool(res)
	elif _steam.has_method("steamInitEx"):
		var res2: Variant = _steam.call("steamInitEx")
		if typeof(res2) == TYPE_DICTIONARY:
			initialized = int((res2 as Dictionary).get("status", 1)) == 0
		else:
			initialized = int(res2) == 0
	if initialized:
		print("SteamBridge: Steamworks ready")
	elif available:
		print("SteamBridge: Steam API present, init skipped/failed (offline ok)")


func _process(_delta: float) -> void:
	if not initialized or _steam == null:
		return
	if _steam.has_method("run_callbacks"):
		_steam.call("run_callbacks")


func set_achievement(api_name: String) -> bool:
	if api_name == "" or not initialized or _steam == null:
		return false
	if _steam.has_method("setAchievement"):
		_steam.call("setAchievement", api_name)
	if _steam.has_method("storeStats"):
		_steam.call("storeStats")
	return true


func status_line() -> String:
	if initialized:
		return "Steam: connected"
	if available:
		return "Steam: offline"
	return "Steam: n/a"
