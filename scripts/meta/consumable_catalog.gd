extends Object
class_name ConsumableCatalog
## Hotbar consumables beyond Ration / Flare: instant hull repair and/or a timed buff
## (buff stats live in RigModCatalog.BUFFS). GameState.use_consumable applies them.
## Add one: ItemCatalog entry, a row here, and a recipe.

## id -> {"heal": hull points, "buff": RigModCatalog.BUFFS id, "sec": buff seconds}
const DEFS := {
	ItemCatalog.PATCH_KIT: {"heal": 50.0},
	ItemCatalog.COOLANT_CELL: {"buff": "coolant", "sec": 40.0},
	ItemCatalog.BIO_GEL: {"heal": 30.0, "buff": "bio", "sec": 30.0},
	ItemCatalog.OVERCHARGE_CELL: {"buff": "overcharge", "sec": 30.0},
}


static func has(id: String) -> bool:
	return DEFS.has(id)


static func heal(id: String) -> float:
	return float((DEFS.get(id, {}) as Dictionary).get("heal", 0.0))


static func buff(id: String) -> String:
	return str((DEFS.get(id, {}) as Dictionary).get("buff", ""))


static func seconds(id: String) -> float:
	return float((DEFS.get(id, {}) as Dictionary).get("sec", 0.0))


static func ids() -> Array[String]:
	var out: Array[String] = []
	for k in DEFS.keys():
		out.append(str(k))
	return out
