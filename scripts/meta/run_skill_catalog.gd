extends Object
class_name RunSkillCatalog
## Run upgrades bought with skill points (SP, from ore; reset on rebirth). Three kinds:
##   tracks     tiered upgrades (I..V), each tier needs the one before; deeper tiers cost more
##   side-grades pairs that trade one stat for another; owning one locks its partner
##   wildcards  rare one-offs; each run (world seed) shows WILDCARD_OFFER of them at random
## Stats feed RigModCatalog.stat() (same keys as rig upgrade items). Ids are saved: keep them.

const ROOT := "root"
const KIND_TRACK := "track"
const KIND_SIDE := "side"
const KIND_WILD := "wild"
const WILDCARD_OFFER := 3

## Stats only these skills use (besides RigModCatalog keys).
const DRILL_DAMAGE := "drill_damage" ## extra hits per drill strike on creatures
const LODE_CHANCE := "lode_chance" ## mother lode chance, +fraction
const CACHE_ROLLS := "cache_rolls" ## extra loot rolls per relic cache
const DIG_RANGE := "dig_range" ## + cells of dig reach
const FLARE_TIME := "flare_time" ## + seconds of flare light

## Tracks: [id prefix, name, desc per tier (%s = amount), stat, amount per tier, tiers].
## Tier costs: TRACK_COSTS[tier - 1] SP. Legacy ids (reach_1, lamp_1, prospect_1...) keep working.
const TRACK_COSTS := [1, 1, 2, 2, 3]
const TRACKS := [
	["drill", "Drill Torque", "+%s%% dig speed", "dig_speed", 0.06, 5],
	["servo", "Servo Legs", "+%s%% move speed", "move_speed", 0.05, 5],
	["prospect", "Prospect", "+%s%% ore from digs", "ore_yield", 0.10, 5],
	["frame", "Hull Frame", "+%s max hull", "max_hp", 10.0, 5],
	["repair", "Self-Repair", "+%s%% hull regen", "regen", 0.25, 4],
	["scav", "Scavenger", "+%s%% loot luck", "loot_luck", 0.10, 4],
	["damp", "Shock Damping", "-%s%% fall damage", "fall_resist", 0.15, 3],
	["reach", "Reach", "+%s dig range", DIG_RANGE, 0.5, 3],
	["lamp", "Lamp", "+%s s flare light", FLARE_TIME, 4.0, 3],
	["thermal", "Thermal Skin", "-%s%% heat damage", "resist_heat", 0.25, 2],
	["insul", "Insulation", "-%s%% cold damage", "resist_cold", 0.25, 2],
	["filter", "Toxin Filter", "-%s%% toxic damage", "resist_toxic", 0.25, 2],
	["bit", "Serrated Bit", "+%s drill damage to creatures", DRILL_DAMAGE, 1.0, 3],
	["dowse", "Lode Dowsing", "+%s%% mother lode chance", LODE_CHANCE, 0.25, 3],
	["cache", "Relic Sense", "+%s loot roll per relic cache", CACHE_ROLLS, 1.0, 2],
]

## Side-grades: pairs share a group; owning one locks the other. Cost 2 SP.
const SIDE_COST := 2
const SIDEGRADES := [
	{"id": "side_glass_drill", "group": "core", "name": "Glass Drill", "desc": "+30% dig speed, -20 max hull",
		"stats": {"dig_speed": 0.30, "max_hp": -20.0}},
	{"id": "side_heavy_frame", "group": "core", "name": "Heavy Frame", "desc": "+35 max hull, -10% move speed",
		"stats": {"max_hp": 35.0, "move_speed": -0.10}},
	{"id": "side_greedy_sieve", "group": "intake", "name": "Greedy Sieve", "desc": "+25% ore, -20% loot luck",
		"stats": {"ore_yield": 0.25, "loot_luck": -0.20}},
	{"id": "side_scrap_core", "group": "intake", "name": "Scrap Core", "desc": "+40% loot luck, -10% ore",
		"stats": {"loot_luck": 0.40, "ore_yield": -0.10}},
	{"id": "side_overclock", "group": "power", "name": "Overclock", "desc": "+20% dig, +10% move, -50% regen",
		"stats": {"dig_speed": 0.20, "move_speed": 0.10, "regen": -0.50}},
	{"id": "side_steady_state", "group": "power", "name": "Steady State", "desc": "+80% regen, -10% dig speed",
		"stats": {"regen": 0.80, "dig_speed": -0.10}},
	{"id": "side_hot_core", "group": "skin", "name": "Hot Core", "desc": "-50% heat damage, +30% cold damage",
		"stats": {"resist_heat": 0.50, "resist_cold": -0.30}},
	{"id": "side_cold_core", "group": "skin", "name": "Cold Core", "desc": "-50% cold damage, +30% heat damage",
		"stats": {"resist_cold": 0.50, "resist_heat": -0.30}},
	{"id": "side_featherframe", "group": "legs", "name": "Featherframe", "desc": "-50% fall damage, -10 max hull",
		"stats": {"fall_resist": 0.50, "max_hp": -10.0}},
	{"id": "side_anchor_feet", "group": "legs", "name": "Anchor Feet", "desc": "+15 max hull, +25% fall damage",
		"stats": {"max_hp": 15.0, "fall_resist": -0.25}},
	{"id": "side_hunter", "group": "creed", "name": "Hunter Bit", "desc": "+2 drill damage to creatures, -10% ore",
		"stats": {DRILL_DAMAGE: 2.0, "ore_yield": -0.10}},
	{"id": "side_pacifist", "group": "creed", "name": "Quiet Servos", "desc": "+20% ore, creatures hit 1 less",
		"stats": {"ore_yield": 0.20, DRILL_DAMAGE: -1.0}},
]

## Wildcards: 3 per run at random (seeded by the world), cost 3 SP.
const WILD_COST := 3
const WILDCARDS := [
	{"id": "wild_lucky_strike", "name": "Lucky Strike", "desc": "Mother lodes twice as common",
		"stats": {LODE_CHANCE: 1.0}},
	{"id": "wild_vault_sense", "name": "Vault Sense", "desc": "+2 loot rolls per relic cache",
		"stats": {CACHE_ROLLS: 2.0}},
	{"id": "wild_berserker", "name": "Berserker", "desc": "+3 drill damage, +25% dig speed, -25 max hull",
		"stats": {DRILL_DAMAGE: 3.0, "dig_speed": 0.25, "max_hp": -25.0}},
	{"id": "wild_tank", "name": "Bulwark", "desc": "+60 max hull, -15% dig speed",
		"stats": {"max_hp": 60.0, "dig_speed": -0.15}},
	{"id": "wild_sprinter", "name": "Sprinter", "desc": "+30% move speed",
		"stats": {"move_speed": 0.30}},
	{"id": "wild_miser", "name": "Miser", "desc": "+40% ore, -30% loot luck",
		"stats": {"ore_yield": 0.40, "loot_luck": -0.30}},
	{"id": "wild_nanites", "name": "Nanite Bloom", "desc": "+150% hull regen",
		"stats": {"regen": 1.5}},
	{"id": "wild_long_arm", "name": "Long Arm", "desc": "+1.5 dig range",
		"stats": {DIG_RANGE: 1.5}},
	{"id": "wild_salvager", "name": "Salvager", "desc": "+60% loot luck, +1 cache roll",
		"stats": {"loot_luck": 0.60, CACHE_ROLLS: 1.0}},
	{"id": "wild_thick_plates", "name": "Thick Plates", "desc": "-40% fall, heat, cold and toxic damage",
		"stats": {"fall_resist": 0.40, "resist_heat": 0.40, "resist_cold": 0.40, "resist_toxic": 0.40}},
	{"id": "wild_flare_bank", "name": "Flare Bank", "desc": "+15 s flare light",
		"stats": {FLARE_TIME: 15.0}},
	{"id": "wild_glass_cannon", "name": "Glass Cannon", "desc": "+50% dig speed, +20% ore, -40 max hull",
		"stats": {"dig_speed": 0.50, "ore_yield": 0.20, "max_hp": -40.0}},
]

## Standalone legacy skill (kept for saves).
const HEAT_STUB := {"id": "heat_stub", "name": "Heat Tolerance", "desc": "No heat penalty in the magma depths",
	"requires": ROOT, "kind": KIND_TRACK, "cost": 2, "stats": {}}

static var _entries: Array[Dictionary] = []
static var _by_id: Dictionary = {}


## Every run upgrade, built once from the tables above.
static func entries() -> Array[Dictionary]:
	if _entries.is_empty():
		_build()
	return _entries


static func _build() -> void:
	_entries.clear()
	_by_id.clear()
	for t in TRACKS:
		var prefix := str(t[0])
		var prev := ROOT
		for tier in range(1, int(t[5]) + 1):
			var amt := float(t[4])
			var shown := amt * 100.0 if amt < 1.0 and str(t[3]) != DIG_RANGE else amt
			var e := {
				"id": "%s_%d" % [prefix, tier],
				"name": "%s %s" % [str(t[1]), _roman(tier)],
				"desc": str(t[2]) % _num(shown),
				"requires": prev,
				"kind": KIND_TRACK,
				"track": prefix,
				"tier": tier,
				"tiers": int(t[5]),
				"cost": int(TRACK_COSTS[mini(tier, TRACK_COSTS.size()) - 1]),
				"stats": {str(t[3]): amt},
			}
			_add(e)
			prev = str(e["id"])
	_add(HEAT_STUB.duplicate(true))
	for s in SIDEGRADES:
		var e2: Dictionary = s.duplicate(true)
		e2["requires"] = ROOT
		e2["kind"] = KIND_SIDE
		e2["cost"] = SIDE_COST
		_add(e2)
	for w in WILDCARDS:
		var e3: Dictionary = w.duplicate(true)
		e3["requires"] = ROOT
		e3["kind"] = KIND_WILD
		e3["cost"] = WILD_COST
		_add(e3)


static func _add(e: Dictionary) -> void:
	_entries.append(e)
	_by_id[str(e["id"])] = e


static func _roman(n: int) -> String:
	return ["I", "II", "III", "IV", "V", "VI"][clampi(n - 1, 0, 5)]


static func _num(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, round(v)) else "%.1f" % v


static func entry(id: String) -> Dictionary:
	if _entries.is_empty():
		_build()
	return _by_id.get(id, {})


static func is_owned(state: GameStateStore, id: String) -> bool:
	return id == ROOT or state.skill_allocated.has(id)


## Wildcards on offer this run: WILDCARD_OFFER picks, stable for one world seed.
static func wildcard_offer(state: GameStateStore) -> PackedStringArray:
	var ids := PackedStringArray()
	for w in WILDCARDS:
		ids.append(str(w["id"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([state.world_seed, state.rebirth_count, "wildcards"])
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := ids[i]
		ids[i] = ids[j]
		ids[j] = tmp
	return ids.slice(0, WILDCARD_OFFER)


## Side-grade partner already owned (locks this one), or "".
static func blocked_by(state: GameStateStore, id: String) -> String:
	var e := entry(id)
	if str(e.get("kind", "")) != KIND_SIDE:
		return ""
	for s in SIDEGRADES:
		var sid := str(s["id"])
		if sid != id and str(s["group"]) == str(e["group"]) and state.skill_allocated.has(sid):
			return sid
	return ""


static func is_unlocked(state: GameStateStore, id: String) -> bool:
	var e := entry(id)
	if e.is_empty() or not is_owned(state, str(e.get("requires", ROOT))):
		return false
	if blocked_by(state, id) != "":
		return false
	if str(e.get("kind", "")) == KIND_WILD and not wildcard_offer(state).has(id):
		return false
	return true


static func cost(id: String) -> int:
	return int(entry(id).get("cost", 1))


## Spend `cost` skill points on `id`. Returns true on success.
static func try_take(state: GameStateStore, id: String) -> bool:
	if state == null or is_owned(state, id) or not is_unlocked(state, id):
		return false
	if not state.try_spend_skill_points(cost(id)):
		return false
	var ids := state.skill_allocated.duplicate()
	if not ids.has(ROOT):
		ids.append(ROOT)
	ids.append(id)
	state.set_skill_allocated(ids)
	return true


## Sum of one stat over the owned run upgrades.
static func stat(state: GameStateStore, key: String) -> float:
	if state == null:
		return 0.0
	return float(state.skill_stats.get(key, 0.0))


static func clear_bonuses(state: GameStateStore) -> void:
	state.skill_dig_range_bonus = 0.0
	state.skill_ore_mult = 1.0
	state.skill_flare_bonus = 0.0
	state.skill_heat_stub = false
	state.skill_stats = {}


## Recompute every bonus from the owned ids (called on take, load and rebirth).
static func apply(state: GameStateStore, ids: PackedStringArray) -> void:
	clear_bonuses(state)
	var totals := {}
	for id in ids:
		var e := entry(str(id))
		if e.is_empty():
			continue
		if str(id) == "heat_stub":
			state.skill_heat_stub = true
		var stats: Dictionary = e.get("stats", {})
		for k in stats:
			totals[k] = float(totals.get(k, 0.0)) + float(stats[k])
	## Legacy fields still read by older systems.
	state.skill_dig_range_bonus = float(totals.get(DIG_RANGE, 0.0))
	state.skill_flare_bonus = float(totals.get(FLARE_TIME, 0.0))
	state.skill_ore_mult = 1.0 + float(totals.get("ore_yield", 0.0))
	totals.erase("ore_yield") ## applied through skill_ore_mult, not twice
	state.skill_stats = totals
	state.refresh_heat_resist()
	state.skill_changed.emit()
