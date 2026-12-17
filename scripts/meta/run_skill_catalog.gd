extends Object
class_name RunSkillCatalog
## Run skills bought with skill points (reset on rebirth). Ids stay stable for saves.


const ROOT := "root"

## Each skill needs its `requires` skill first (ROOT is always owned).
const ENTRIES: Array[Dictionary] = [
	{"id": "reach_1", "name": "Reach I", "desc": "+0.5 dig range", "requires": ROOT},
	{"id": "reach_2", "name": "Reach II", "desc": "+0.5 more dig range", "requires": "reach_1"},
	{"id": "lamp_1", "name": "Lamp I", "desc": "+4 s flare light, dim lamp without flares", "requires": ROOT},
	{"id": "lamp_2", "name": "Lamp II", "desc": "+6 s more flare light", "requires": "lamp_1"},
	{"id": "prospect_1", "name": "Prospect I", "desc": "+10% ore from digs", "requires": ROOT},
	{"id": "prospect_2", "name": "Prospect II", "desc": "+15% more ore from digs", "requires": "prospect_1"},
	{"id": "heat_stub", "name": "Heat Tolerance", "desc": "No heat penalty in the magma depths", "requires": ROOT},
]


static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if str(e["id"]) == id:
			return e
	return {}


static func is_owned(state: GameStateStore, id: String) -> bool:
	return id == ROOT or state.skill_allocated.has(id)


static func is_unlocked(state: GameStateStore, id: String) -> bool:
	var e := entry(id)
	return not e.is_empty() and is_owned(state, str(e.get("requires", ROOT)))


## Spend one skill point on `id`. Returns true on success.
static func try_take(state: GameStateStore, id: String) -> bool:
	if state == null or is_owned(state, id) or not is_unlocked(state, id):
		return false
	if not state.try_spend_skill_point():
		return false
	var ids := state.skill_allocated.duplicate()
	if not ids.has(ROOT):
		ids.append(ROOT)
	ids.append(id)
	state.set_skill_allocated(ids)
	return true


static func clear_bonuses(state: GameStateStore) -> void:
	state.skill_dig_range_bonus = 0.0
	state.skill_ore_mult = 1.0
	state.skill_flare_bonus = 0.0
	state.skill_heat_stub = false


static func apply(state: GameStateStore, ids: PackedStringArray) -> void:
	clear_bonuses(state)
	for id in ids:
		match str(id):
			"reach_1", "reach_2":
				state.skill_dig_range_bonus += 0.5
			"lamp_1":
				state.skill_flare_bonus += 4.0
			"lamp_2":
				state.skill_flare_bonus += 6.0
			"prospect_1":
				state.skill_ore_mult += 0.10
			"prospect_2":
				state.skill_ore_mult += 0.15
			"heat_stub":
				state.skill_heat_stub = true
	state.refresh_heat_resist()
	state.skill_changed.emit()
