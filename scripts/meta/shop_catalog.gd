extends Object
class_name ShopCatalog
## HowToDig shop stock (key Y): credits buy the next drill tier and stacking incremental upgrades.
## Data only. GameState keeps the levels (shop_levels, dig_level); buy() applies a purchase.

const CARGO_RACK := "cargo_rack"
const DRILL_SPEED := "drill_speed"
const LEGS := "legs"
const SELL_PRICE := "sell_price"

## Drill tiers, bought in order. Higher tiers also need stock and a prestige unlock.
const DRILLS: Array[Dictionary] = [
	{"level": 1, "credits": 60, "items": {ItemCatalog.ORE: 6, ItemCatalog.SCRAP: 2}, "desc": "Breaks rock."},
	{"level": 2, "credits": 200, "items": {ItemCatalog.ORE: 14, ItemCatalog.MINERAL: 4, ItemCatalog.SCRAP: 3}, "desc": "Deep stone."},
	{
		"level": 3, "credits": 600, "desc": "Crystal. Needs Crystal Strata.",
		"items": {ItemCatalog.ORE: 30, ItemCatalog.CRYSTAL: 4, ItemCatalog.MINERAL: 6},
		"need_unlock": WorldUnlockCatalog.CRYSTAL_STRATA,
	},
	{
		"level": 4, "credits": 1500, "desc": "Deep power. Needs Crystal Strata.",
		"items": {ItemCatalog.CRYSTAL: 8, ItemCatalog.MINERAL: 10, ItemCatalog.ORE: 40},
		"need_unlock": WorldUnlockCatalog.CRYSTAL_STRATA,
	},
	{
		"level": 5, "credits": 4000, "desc": "Cuts the Void Stratum.",
		"items": {ItemCatalog.VOID_FRAGMENT: 3, ItemCatalog.CRYSTAL: 6, ItemCatalog.MINERAL: 12, ItemCatalog.ORE: 50},
		"need_unlock": WorldUnlockCatalog.VOID_STRATUM,
	},
]

## Stacking upgrades: cost = base * growth^level (credits), `step` per level.
const LEVELS := {
	CARGO_RACK: {"name": "Cargo Rack", "desc": "Hold +12 units.", "base": 100.0, "growth": 1.9, "max": 5, "step": 12.0},
	DRILL_SPEED: {"name": "Drill Torque", "desc": "Dig speed +8%.", "base": 60.0, "growth": 1.5, "max": 10, "step": 0.08},
	LEGS: {"name": "Leg Servos", "desc": "Move speed +4%.", "base": 100.0, "growth": 1.55, "max": 8, "step": 0.04},
	SELL_PRICE: {"name": "Incinerator Yield", "desc": "Ground pays +10% at the incinerator.", "base": 150.0, "growth": 1.7, "max": 10, "step": 0.10},
}


static func has_level_item(id: String) -> bool:
	return LEVELS.has(id)


static func max_level(id: String) -> int:
	return int((LEVELS.get(id, {}) as Dictionary).get("max", 0))


static func step(id: String) -> float:
	return float((LEVELS.get(id, {}) as Dictionary).get("step", 0.0))


static func dig_speed_mult(state: GameStateStore) -> float:
	return 1.0 + step(DRILL_SPEED) * float(state.shop_level(DRILL_SPEED))


static func move_speed_mult(state: GameStateStore) -> float:
	return 1.0 + step(LEGS) * float(state.shop_level(LEGS))


static func sell_mult(state: GameStateStore) -> float:
	return 1.0 + step(SELL_PRICE) * float(state.shop_level(SELL_PRICE))


static func rack_bonus(level: int) -> int:
	return int(step(CARGO_RACK)) * clampi(level, 0, max_level(CARGO_RACK))


static func drill_def(level: int) -> Dictionary:
	for d in DRILLS:
		if int(d["level"]) == level:
			return d
	return {}


## Drill tiers for upgrade-path displays (Stub Drill first).
static func drill_path() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"id": "drill_0", "name": WorldTiles.tool_tier_name(0), "tool_level": 0}]
	for d in DRILLS:
		var lv := int(d["level"])
		out.append({"id": "drill_%d" % lv, "name": WorldTiles.tool_tier_name(lv), "tool_level": lv})
	return out


## Rows the shop lists: the next drill (if any), then every stacking upgrade.
## Row: id, name, desc, cost {item: n}, status ("" buyable / reason), level, max, kind.
static func rows(state: GameStateStore) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var next := drill_def(state.dig_level + 1)
	if not next.is_empty():
		var cost: Dictionary = {ItemCatalog.CREDITS: int(next["credits"])}
		cost.merge(next.get("items", {}) as Dictionary)
		var row := {
			"id": "drill_%d" % int(next["level"]), "kind": "drill",
			"name": WorldTiles.tool_tier_name(int(next["level"])), "desc": str(next["desc"]),
			"cost": cost, "level": state.dig_level, "max": 5, "tier": int(next["level"]),
		}
		var need := str(next.get("need_unlock", ""))
		row["status"] = "LOCKED" if need != "" and not state.has_unlock(need) else _afford(state, cost)
		out.append(row)
	for id in LEVELS.keys():
		var def: Dictionary = LEVELS[id]
		var lv := state.shop_level(str(id))
		var row := {
			"id": str(id), "kind": "level", "name": str(def["name"]), "desc": str(def["desc"]),
			"level": lv, "max": int(def["max"]), "cost": {},
		}
		if lv >= int(def["max"]):
			row["status"] = "MAX"
		else:
			var cost := {ItemCatalog.CREDITS: int(round(float(def["base"]) * pow(float(def["growth"]), float(lv))))}
			row["cost"] = cost
			row["status"] = _afford(state, cost)
		out.append(row)
	return out


static func _afford(state: GameStateStore, cost: Dictionary) -> String:
	return "" if state.can_afford(cost) else "NEED MORE"


static func row_by_id(state: GameStateStore, id: String) -> Dictionary:
	for r in rows(state):
		if str(r["id"]) == id:
			return r
	return {}


## Spend and apply. Returns true when bought.
static func buy(state: GameStateStore, id: String) -> bool:
	var row := row_by_id(state, id)
	if row.is_empty() or str(row.get("status", "x")) != "":
		return false
	if not state.spend_items(row["cost"] as Dictionary):
		return false
	if str(row["kind"]) == "drill":
		state.dig_level = maxi(state.dig_level, int(row["tier"]))
	else:
		state.shop_levels[id] = state.shop_level(id) + 1
		if id == CARGO_RACK:
			state.cargo_changed.emit()
	state.shop_changed.emit()
	state.request_save("shop", false)
	return true
