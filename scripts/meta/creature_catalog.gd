extends Object
class_name CreatureCatalog
## Underground creatures: stats, spawn rules and drops. CreatureSystem spawns and resolves
## hits; Creature (scripts/world/creature.gd) moves and animates one of them.
##   borer   — rock worm: swims through solid rock toward the rig, lunges out of walls.
##   mite    — cave crawler: walks floors, turns at walls and ledges, charges when close.
##   flitter — cave flyer: erratic flight in open caves, dives at the rig.

const BORER := "borer"
const MITE := "mite"
const FLITTER := "flitter"
const ALL: Array[String] = [BORER, MITE, FLITTER]

const DEFS := {
	BORER: {
		"name": "Borer", "row": 0, "hp": 3, "damage": 8.0, "speed": 26.0, "sense": 9.0,
		"min_depth": 0.18, "weight": 1.0,
		"ore": [3, 6], "drop": ItemCatalog.FIBER, "drop_chance": 0.5,
	},
	MITE: {
		"name": "Mite", "row": 1, "hp": 2, "damage": 5.0, "speed": 34.0, "sense": 7.0,
		"min_depth": 0.06, "weight": 2.0,
		"ore": [1, 3], "drop": ItemCatalog.SCRAP, "drop_chance": 0.6,
	},
	FLITTER: {
		"name": "Flitter", "row": 2, "hp": 1, "damage": 4.0, "speed": 52.0, "sense": 8.0,
		"min_depth": 0.10, "weight": 1.5,
		"ore": [1, 2], "drop": ItemCatalog.MINERAL, "drop_chance": 0.5,
	},
}

## Live creatures allowed around the rig: 0 at the surface layer, up to MAX_ALIVE at the floor.
const MAX_ALIVE := 7
## No spawns shallower than this many rows under the local surface (never on the surface base).
const MIN_ROWS_UNDERGROUND := 12
const SPAWN_INTERVAL := 3.5
const SPAWN_MIN_CELLS := 9
const SPAWN_MAX_CELLS := 18
const DESPAWN_CELLS := 36
## Drill reach for hitting creatures (px from the rig) and the hit cooldown.
const DRILL_REACH := 26.0
const DRILL_COOLDOWN := 0.28
## After a creature touches the rig it backs off for this long.
const CONTACT_COOLDOWN := 1.0


static func def(kind: String) -> Dictionary:
	return DEFS.get(kind, {})


static func max_alive(depth: float) -> int:
	if depth <= 0.04:
		return 0
	return clampi(1 + int(floor(depth * float(MAX_ALIVE))), 1, MAX_ALIVE)


## Kinds allowed at this depth, weighted.
static func pick_kind(depth: float, rng: float) -> String:
	var total := 0.0
	for k in ALL:
		if depth >= float(DEFS[k]["min_depth"]):
			total += float(DEFS[k]["weight"])
	if total <= 0.0:
		return ""
	var t := rng * total
	for k in ALL:
		if depth >= float(DEFS[k]["min_depth"]):
			t -= float(DEFS[k]["weight"])
			if t <= 0.0:
				return k
	return ALL[ALL.size() - 1]


## Drops for a kill: {item_id: amount}. Ore scales with depth like dug ore.
static func roll_drops(kind: String, depth: float) -> Dictionary:
	var d := def(kind)
	var out := {}
	var ore_range: Array = d.get("ore", [1, 1])
	var ore := int(round(float(randi_range(int(ore_range[0]), int(ore_range[1]))) * HazardCatalog.ore_mult(depth)))
	if ore > 0:
		out[ItemCatalog.ORE] = ore
	if randf() < float(d.get("drop_chance", 0.0)):
		out[str(d["drop"])] = 1
	return out
