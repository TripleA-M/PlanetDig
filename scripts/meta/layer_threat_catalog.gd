extends Object
class_name LayerThreatCatalog
## Per-layer dangers on the way to the Core. Each threat builds up while the rig stays in its
## layer, then hurts (HealthCatalog.DPS) and slows the rig until it leaves or is protected.
## Add a threat: add the kind to ALL, map a layer to it here, give it a counter, a label,
## slow factors and (optionally) a HealthCatalog.DPS entry.

const HEAT := "heat"
const COLD := "cold"
const TOXIC := "toxic"
## Pitch dark: no damage, but vision collapses and the rig crawls until it has a light.
const DARK := "dark"

const ALL: Array[String] = [HEAT, COLD, TOXIC, DARK]

## Dig / move speed factors while a threat is active.
const DIG_MULT := {HEAT: 0.85, COLD: 0.75, TOXIC: 0.75, DARK: 0.7}
const MOVE_MULT := {HEAT: 0.85, COLD: 0.65, TOXIC: 0.85, DARK: 0.75}
## Extra ambient light factor while pitch dark is active (VisionCatalog).
const DARK_VISION_MULT := 0.45

## Seconds inside a threat layer before it starts to hurt (HUD shows it rising meanwhile).
const BUILDUP_SEC := 6.0
## Exposure drains this many times faster once the rig is out of the layer.
const DECAY_MULT := 2.0
## The deepest part of the world (fraction of height) is Core heat, whatever the layer.
const CORE_HEAT_FRACTION := 0.9


## Threat kind for a strata layer id ("" = safe).
static func kind_for_layer(layer_id: String) -> String:
	match StrataLayerCatalog.normalize_id(layer_id):
		StrataLayerCatalog.TOXIC:
			return TOXIC
		StrataLayerCatalog.ICE:
			return COLD
		StrataLayerCatalog.MAGMA:
			return HEAT
		StrataLayerCatalog.DIAMOND, StrataLayerCatalog.TBA:
			return DARK
		_:
			return ""


## Threat at a cell row: Core heat near the bottom, otherwise the layer's own threat.
static func kind_at(cell_y: int, surface_y: int, world_height: int) -> String:
	if cell_y >= int(float(world_height) * CORE_HEAT_FRACTION):
		return HEAT
	return kind_for_layer(WorldTiles.layer_id_for_cell_y(cell_y, surface_y))


## Gear that cancels a threat (owned item id, or "" if none).
static func counter_item(kind: String) -> String:
	match kind:
		COLD:
			return ItemCatalog.THERMAL_LINER
		TOXIC:
			return ItemCatalog.FILTER_MASK
		DARK:
			return ItemCatalog.HEADLAMP
		_:
			return ""


static func is_protected(state: GameStateStore, kind: String) -> bool:
	## Full resist from upgrades or a buff (Coolant Cell, Heat Sinks…).
	if RigModCatalog.stat(state, RigModCatalog.resist_key(kind)) >= 1.0:
		return true
	if kind == HEAT:
		## Heat Tolerance skill, Heat Tolerance unlock or Heat Mastery perk.
		return state.heat_resist >= 1.0
	if kind == DARK:
		## Headlamp, a lit flare or Lamp skills.
		return VisionCatalog.has_active_light(state)
	var item := counter_item(kind)
	return item != "" and state.item_count(item) > 0


static func label(kind: String) -> String:
	match kind:
		HEAT:
			return "Heat"
		COLD:
			return "Cold"
		TOXIC:
			return "Toxic gas"
		DARK:
			return "Pitch dark"
		_:
			return ""


## How to beat a threat, for HUD hints.
static func counter_hint(kind: String) -> String:
	match kind:
		HEAT:
			return "Heat Tolerance (K)"
		COLD:
			return "craft a Thermal Liner"
		TOXIC:
			return "craft a Filter Mask"
		DARK:
			return "craft a Headlamp or light a flare"
		_:
			return ""


static func deals_damage(kind: String) -> bool:
	return float(HealthCatalog.DPS.get(kind, 0.0)) > 0.0


## Product of dig speed factors for the active threats.
static func dig_factor(active: PackedStringArray) -> float:
	var m := 1.0
	for k in active:
		m *= float(DIG_MULT.get(k, 1.0))
	return m


static func move_factor(active: PackedStringArray) -> float:
	var m := 1.0
	for k in active:
		m *= float(MOVE_MULT.get(k, 1.0))
	return m
