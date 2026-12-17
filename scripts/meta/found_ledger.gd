extends Object
class_name FoundLedger
## Every item the player has ever found, on any save: kept in user://settings.cfg so it
## outlives a slot being overwritten. The title screen only shows finds from this list.

const SETTINGS_PATH := "user://settings.cfg"


static func record(id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var found := PackedStringArray(cfg.get_value("progress", "found_items", PackedStringArray()))
	if found.has(id):
		return
	found.append(id)
	cfg.set_value("progress", "found_items", found)
	cfg.save(SETTINGS_PATH)


## The ledger plus whatever the save slots already hold (saves from before the ledger).
static func all() -> Array[String]:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var ids: Array = Array(PackedStringArray(cfg.get_value("progress", "found_items", PackedStringArray())))
	var state := GameStateStore.get_state()
	for slot in GameStateStore.SLOT_COUNT:
		if state == null or not state.slot_exists(slot):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(state.slot_path(slot)))
		if typeof(data) != TYPE_DICTIONARY:
			continue
		var seen: Variant = data.get("discovered_items", [])
		if typeof(seen) == TYPE_ARRAY:
			ids.append_array(seen)
		var run: Variant = data.get("run", {})
		if typeof(run) == TYPE_DICTIONARY and typeof(run.get("inventory")) == TYPE_DICTIONARY:
			## The inventory lists every item, most at zero.
			var inv: Dictionary = run["inventory"]
			for id in inv:
				if int(inv[id]) > 0:
					ids.append(id)
	var out: Array[String] = []
	for id in ids:
		var sid := str(id)
		if ItemCatalog.DEFS.has(sid) and not out.has(sid):
			out.append(sid)
	return out
