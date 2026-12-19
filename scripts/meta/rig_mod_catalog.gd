extends Object
class_name RigModCatalog
## Rig stat modifiers: owned upgrade items (PASSIVE, per stack) plus active timed buffs (BUFFS).
## Systems ask stat(state, key) instead of checking item ids. Stats:
##   dig_speed / move_speed / ore_yield / regen / loot_luck : +fraction
##   max_hp : +flat hull     fall_resist : fraction of fall damage removed
##   resist_heat / resist_cold / resist_toxic : fraction of threat damage removed (1.0 = immune)

const DIG_SPEED := "dig_speed"
const MOVE_SPEED := "move_speed"
const ORE_YIELD := "ore_yield"
const REGEN := "regen"
const LOOT_LUCK := "loot_luck"
const MAX_HP := "max_hp"
const FALL_RESIST := "fall_resist"

## item id -> {stat: value per owned stack}
const PASSIVE := {
	ItemCatalog.SERVO_MOTOR: {MOVE_SPEED: 0.08},
	ItemCatalog.BIT_COOLER: {DIG_SPEED: 0.12},
	ItemCatalog.ORE_SIEVE: {ORE_YIELD: 0.15},
	ItemCatalog.SHOCK_STRUTS: {FALL_RESIST: 0.35},
	ItemCatalog.NANITE_WEAVE: {REGEN: 0.6},
	ItemCatalog.HEAT_SINK: {"resist_heat": 0.34},
	ItemCatalog.PROSPECTOR_LENS: {LOOT_LUCK: 0.25},
}

## buff id -> {stat: value while active}
const BUFFS := {
	"coolant": {"resist_heat": 1.0},
	"bio": {REGEN: 2.0},
	"overcharge": {DIG_SPEED: 0.4, MOVE_SPEED: 0.2},
}


static func resist_key(threat_kind: String) -> String:
	return "resist_" + threat_kind


static func is_mod_item(id: String) -> bool:
	return PASSIVE.has(id)


## Total of one stat: rig upgrade items, active buffs, run upgrades (RunSkillCatalog) and
## Core perks (CorePerkCatalog).
static func stat(state: GameStateStore, key: String) -> float:
	if state == null:
		return 0.0
	var total := RunSkillCatalog.stat(state, key) + CorePerkCatalog.stat(state, key)
	for id in PASSIVE.keys():
		var n := state.item_count(str(id))
		if n > 0:
			total += float((PASSIVE[id] as Dictionary).get(key, 0.0)) * float(n)
	for b in state.buffs.keys():
		if float(state.buffs[b]) > 0.0:
			total += float((BUFFS.get(b, {}) as Dictionary).get(key, 0.0))
	return total


## Fraction of a threat's damage that still gets through (0 = immune).
static func threat_damage_factor(state: GameStateStore, threat_kind: String) -> float:
	return clampf(1.0 - stat(state, resist_key(threat_kind)), 0.0, 2.0)
