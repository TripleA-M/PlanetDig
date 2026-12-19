extends Object
class_name CargoCatalog
## Rig cargo hold: how much dug material fits before the rig must return to the depot.
## Cargo Racks bought at HowToDig (ShopCatalog) raise the level; GameState owns the contents.

const BASE_CAPACITY := 24


## Fodder is bulky only in bulk: this many blocks share one unit of the hold.
const GROUND_PER_UNIT := 4


static func ground_units(blocks: int) -> int:
	return (maxi(blocks, 0) + GROUND_PER_UNIT - 1) / GROUND_PER_UNIT


static func capacity(level: int) -> int:
	return BASE_CAPACITY + ShopCatalog.rack_bonus(level)


## Terse readout for the HUD and bag: "CARGO 12/24".
static func readout(used: int, cap: int) -> String:
	return "CARGO %d/%d" % [used, cap]
