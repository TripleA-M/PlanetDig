extends Object
class_name EventCatalog
## Random world events (EventSystem): meteor strikes, surface storms, the trader drone.
## Numbers and text only; timing, carving and drawing live in EventSystem.

const METEOR := "meteor"
const STORM := "storm"
const TRADER := "trader"

## Seconds of play between event rolls; the first one waits FIRST_DELAY.
const FIRST_DELAY := 150.0
const GAP := Vector2(170.0, 320.0)
const WEIGHTS := {METEOR: 0.45, STORM: 0.35, TRADER: 0.20}

## --- Meteor -----------------------------------------------------------------
const METEOR_WARN_SEC := 7.0
## Impact column: this many cells left or right of the rig.
const METEOR_OFFSET := Vector2i(7, 26)
const METEOR_RADIUS := 4 ## crater half-width in cells
const METEOR_CORE_CELLS := Vector2i(3, 6) ## star iron (meteorite) blocks in the crater floor
const METEOR_RIM_CHANCE := 0.35 ## other floor cells that turn to scorched iron rock
const METEOR_HURT_RADIUS := 7.0 ## cells
const METEOR_DAMAGE := 40.0
const METEOR_TITLE := "METEOR INBOUND"
const METEOR_TEXT := "Object on descent. Clear the area."
const IMPACT_TITLE := "IMPACT LOGGED"
const IMPACT_TEXT := "Crater formed. Star iron detected."

## --- Storm ------------------------------------------------------------------
const STORM_WARN_SEC := 8.0
const STORM_SEC := 80.0
## Aimed bolts near the rig while it stands in the open on the surface.
const STORM_BOLT_GAP := Vector2(5.0, 9.0)
const STORM_BOLT_SPREAD := 4 ## cells from the rig
const STORM_BOLT_HURT := 1.6 ## cells from the bolt
const STORM_BOLT_DAMAGE := 16.0
const STORM_COVER_CELLS := 5 ## solid ground this close overhead shelters the rig
const STORM_DROP_MULT := 3.0 ## weather material drops (fulgurite, storm glass...)
const STORM_TITLE := "STORM FRONT"
const STORM_TEXT := "Charged weather. Stay under rock."
const STORM_END_TITLE := "STORM PASSED"
const STORM_END_TEXT := "Charge dispersed."

## --- Trader drone -----------------------------------------------------------
const TRADER_STAY_SEC := 110.0
const TRADER_REACH := 5.0 ## cells: close enough to trade
const TRADER_OFFERS := 3
const TRADER_TITLE := "TRADER DRONE"
const TRADER_TEXT := "Unknown drone. It wants to deal."
const TRADER_LEAVE_TITLE := "TRADER GONE"
const TRADER_LEAVE_TEXT := "Signal lost."
## give: items taken; get: items given (or "sp" skill points).
const TRADES := [
	{"id": "t_key", "give": {ItemCatalog.ORE: 30}, "get": {ItemCatalog.VAULT_KEY: 1}},
	{"id": "t_patch", "give": {ItemCatalog.ORE: 16}, "get": {ItemCatalog.PATCH_KIT: 2}},
	{"id": "t_star", "give": {ItemCatalog.FOSSIL: 3}, "get": {ItemCatalog.STAR_IRON: 1}},
	{"id": "t_sp", "give": {ItemCatalog.ORE: 45}, "get": {"sp": 2}},
	{"id": "t_blast", "give": {ItemCatalog.SCRAP: 8}, "get": {ItemCatalog.BLAST_CHARGE: 2}},
	{"id": "t_artifact", "give": {ItemCatalog.ARTIFACT: 1}, "get": {ItemCatalog.ORE: 30}},
	{"id": "t_plates", "give": {ItemCatalog.MINERAL: 6}, "get": {ItemCatalog.IRON_PLATE: 3}},
	{"id": "t_scaffold", "give": {ItemCatalog.ORE: 10}, "get": {ItemCatalog.SCAFFOLD: 8}},
	{"id": "t_star_sell", "give": {ItemCatalog.STAR_IRON: 1}, "get": {ItemCatalog.ORE: 40}},
]


static func pick(rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in WEIGHTS:
		total += float(WEIGHTS[k])
	var r := rng.randf() * total
	for k in WEIGHTS:
		r -= float(WEIGHTS[k])
		if r <= 0.0:
			return str(k)
	return METEOR


## TRADER_OFFERS different trades for one visit.
static func roll_trades(rng: RandomNumberGenerator) -> Array:
	var pool := TRADES.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool.slice(0, TRADER_OFFERS)


static func can_afford(state: GameStateStore, trade: Dictionary) -> bool:
	var give: Dictionary = trade.get("give", {})
	for id in give:
		if state.item_count(str(id)) < int(give[id]):
			return false
	return true


## Make the trade. Returns false (and changes nothing) when the rig cannot pay.
static func do_trade(state: GameStateStore, trade: Dictionary) -> bool:
	if state == null or not can_afford(state, trade):
		return false
	if not state.spend_items(trade.get("give", {})):
		return false
	var got: Dictionary = trade.get("get", {})
	for id in got:
		if str(id) == "sp":
			state.skill_points += int(got[id])
		else:
			state.add_item(str(id), int(got[id]))
	return true


static func trade_text(trade: Dictionary) -> String:
	return "%s  ->  %s" % [_items_text(trade.get("give", {})), _items_text(trade.get("get", {}))]


static func _items_text(d: Dictionary) -> String:
	var parts := PackedStringArray()
	for id in d:
		var name := "Skill points" if str(id) == "sp" else ItemCatalog.display_name(str(id))
		parts.append("%d %s" % [int(d[id]), name])
	return ", ".join(parts)
