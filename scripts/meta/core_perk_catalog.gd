extends Object
class_name CorePerkCatalog
## Extra Core (rebirth) perks: permanent for the whole save, offered at random, never twice
## (GameState.rebirth_offer / rebirth_picks). The first eight perks live in GameState;
## these are data only: stat bonuses (summed by RigModCatalog.stat) and items every run starts with.

const PERKS := [
	{"id": "perk_tough_shell", "name": "Tough Shell", "desc": "+20 max hull every run", "stats": {"max_hp": 20.0}},
	{"id": "perk_quick_step", "name": "Quick Step", "desc": "+10% move speed every run", "stats": {"move_speed": 0.10}},
	{"id": "perk_mender", "name": "Mender", "desc": "+50% hull regen every run", "stats": {"regen": 0.50}},
	{"id": "perk_lucky_core", "name": "Lucky Core", "desc": "+20% loot luck every run", "stats": {"loot_luck": 0.20}},
	{"id": "perk_soft_landing", "name": "Soft Landing", "desc": "-30% fall damage every run", "stats": {"fall_resist": 0.30}},
	{"id": "perk_lode_memory", "name": "Lode Memory", "desc": "Mother lodes 50% more common", "stats": {"lode_chance": 0.50}},
	{"id": "perk_hunter_core", "name": "Predator Code", "desc": "+1 drill damage to creatures", "stats": {"drill_damage": 1.0}},
	{"id": "perk_archivist", "name": "Archivist", "desc": "+1 loot roll per relic cache", "stats": {"cache_rolls": 1.0}},
	{"id": "perk_head_start", "name": "Head Start", "desc": "Each run starts with 3 skill points", "start_sp": 3},
	{"id": "perk_builder", "name": "Builder Kit", "desc": "Each run starts with 12 scaffold", "items": {"scaffold": 12}},
	{"id": "perk_keyring", "name": "Keyring", "desc": "Each run starts with a Vault Key", "items": {"vault_key": 1}},
	{"id": "perk_medic", "name": "Field Medic", "desc": "Each run starts with 3 patch kits", "items": {"patch_kit": 3}},
]


static func perk(id: String) -> Dictionary:
	for p in PERKS:
		if str(p["id"]) == id:
			return p
	return {}


## Offer rows for GameState.rebirth_options().
static func options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in PERKS:
		out.append({"id": str(p["id"]), "name": str(p["name"]), "desc": str(p["desc"])})
	return out


static func stat(state: GameStateStore, key: String) -> float:
	if state == null:
		return 0.0
	var total := 0.0
	for id in state.rebirth_picks:
		var p := perk(str(id))
		if not p.is_empty():
			total += float((p.get("stats", {}) as Dictionary).get(key, 0.0))
	return total


## Give every run-start item and SP the taken perks grant (called after a run reset).
static func grant_run_start(state: GameStateStore) -> void:
	for id in state.rebirth_picks:
		var p := perk(str(id))
		if p.is_empty():
			continue
		var items: Dictionary = p.get("items", {})
		for it in items:
			state.add_item(str(it), int(items[it]))
		if int(p.get("start_sp", 0)) > 0:
			state.skill_points += int(p["start_sp"])
