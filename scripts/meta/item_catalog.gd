extends Object
class_name ItemCatalog
## Stackable item ids for inventory + crafting. Name, bag category and the terse rig readout
## for every item live in DEFS. Add an item: const id, ALL entry, DEFS row, an icon
## (tools/gen_item_icons.py) and either a use (ConsumableCatalog / RigModCatalog / SYSTEM_USE)
## or a recipe that turns it into something useful (tests/verify_items.gd checks this).

const ORE := "ore"
## Money: fodder blocks pay it as they break (MoneyCatalog); spent on drills and rig upgrades.
const CREDITS := "credits"
const SCRAP := "scrap"
const MINERAL := "mineral"
const ARTIFACT := "artifact"
const CRYSTAL := "crystal"
const RATION := "ration"
const FLARE := "flare"
const WIND_GLASS := "wind_glass"
const EMBER_CRYSTAL := "ember_crystal"
const RESONANCE_ORE := "resonance_ore"
## Starter-biome mats (DESIGN_PROGRESSION unique / secondary tables).
const WOOD := "wood"
const FIBER := "fiber"
const SUNSTONE := "sunstone"
const FROST_IRON := "frost_iron"
const BOG_IRON := "bog_iron"
const RESONANCE_CHARGE := "resonance_charge"
const CORE_SHARD := "core_shard"
const BLAST_CHARGE := "blast_charge"
const LINE_CHARGE := "line_charge"
const VOID_FRAGMENT := "void_fragment"
## 0.6.67 rig gear + tools.
const RECALL_BEACON := "recall_beacon" ## R: channel, then teleport to the crash site
const SCAFFOLD := "scaffold" ## F: place a platform block
const JUMP_JETS := "jump_jets" ## Run upgrade: double jump
const HULL_PLATING := "hull_plating" ## Run upgrade (stacks to 3): +max HP
## 0.6.73 layer threat gear (LayerThreatCatalog counters).
const THERMAL_LINER := "thermal_liner" ## Blocks Ice layer cold
const FILTER_MASK := "filter_mask" ## Blocks Toxic layer gas
const HEADLAMP := "headlamp" ## Steady light: blocks Diamond / Ancient Ruins pitch dark
## 0.7.14 parts (crafted from basics, feed gear and upgrades).
const IRON_PLATE := "iron_plate"
const WIRE_COIL := "wire_coil"
const CIRCUIT := "circuit"
const LENS := "lens"
const CHARCOAL := "charcoal"
## 0.7.14 consumables (ConsumableCatalog).
const PATCH_KIT := "patch_kit"
const COOLANT_CELL := "coolant_cell"
## 0.7.15 stacking rig upgrades (RigModCatalog.PASSIVE).
const SERVO_MOTOR := "servo_motor"
const BIT_COOLER := "bit_cooler"
const ORE_SIEVE := "ore_sieve"
const SHOCK_STRUTS := "shock_struts"
const NANITE_WEAVE := "nanite_weave"
const HEAT_SINK := "heat_sink"
const PROSPECTOR_LENS := "prospector_lens"
## 0.7.16 block / layer / weather materials (MaterialDropCatalog).
const QUARTZ := "quartz"
const RIME := "rime"
const PEAT := "peat"
const SULFUR := "sulfur"
const CLAY := "clay"
const GEODE := "geode"
const RESIN := "resin"
const OBSIDIAN := "obsidian"
const CRYO_GEL := "cryo_gel"
const SPORE_SAC := "spore_sac"
const MAGNETITE := "magnetite"
const RELIC_CIRCUIT := "relic_circuit"
const FULGURITE := "fulgurite"
const HAILSTONE := "hailstone"
const STORM_GLASS := "storm_glass"
const DEW_MOSS := "dew_moss"
const CINDER := "cinder"
## 0.7.16 consumables from those materials.
const BIO_GEL := "bio_gel"
const OVERCHARGE_CELL := "overcharge_cell"
## 0.7.59 discoveries (DiscoveryCatalog).
const FOSSIL := "fossil"
const VAULT_KEY := "vault_key"
const STAR_IRON := "star_iron"

## Inventory UI categories (Phase 5). Dig tools are dig_level, not bag items.
const CAT_TOOLS := "tools"
const CAT_RESOURCES := "resources"
const CAT_PARTS := "parts"
const CAT_CONSUMABLES := "consumables"
const CAT_MACHINES := "machines"
const CAT_QUEST := "quest"
const CAT_ALL := "all"

const CATEGORY_LABELS := {
	CAT_ALL: "All",
	CAT_TOOLS: "Tools",
	CAT_RESOURCES: "Resources",
	CAT_PARTS: "Parts",
	CAT_CONSUMABLES: "Consumables",
	CAT_MACHINES: "Rig upgrades",
	CAT_QUEST: "Quest/Key",
}

## Bag order.
const ALL: Array[String] = [
	CREDITS,
	ORE,
	SCRAP,
	MINERAL,
	ARTIFACT,
	CRYSTAL,
	RATION,
	FLARE,
	WIND_GLASS,
	EMBER_CRYSTAL,
	RESONANCE_ORE,
	WOOD,
	FIBER,
	SUNSTONE,
	FROST_IRON,
	BOG_IRON,
	RESONANCE_CHARGE,
	CORE_SHARD,
	BLAST_CHARGE,
	LINE_CHARGE,
	VOID_FRAGMENT,
	RECALL_BEACON,
	SCAFFOLD,
	JUMP_JETS,
	HULL_PLATING,
	THERMAL_LINER,
	FILTER_MASK,
	HEADLAMP,
	IRON_PLATE,
	WIRE_COIL,
	CIRCUIT,
	LENS,
	CHARCOAL,
	PATCH_KIT,
	COOLANT_CELL,
	SERVO_MOTOR,
	BIT_COOLER,
	ORE_SIEVE,
	SHOCK_STRUTS,
	NANITE_WEAVE,
	HEAT_SINK,
	PROSPECTOR_LENS,
	QUARTZ,
	RIME,
	PEAT,
	SULFUR,
	CLAY,
	GEODE,
	RESIN,
	OBSIDIAN,
	CRYO_GEL,
	SPORE_SAC,
	MAGNETITE,
	RELIC_CIRCUIT,
	FULGURITE,
	HAILSTONE,
	STORM_GLASS,
	DEW_MOSS,
	CINDER,
	BIO_GEL,
	OVERCHARGE_CELL,
	FOSSIL,
	VAULT_KEY,
	STAR_IRON,
]

## id -> [display name, bag category, rig readout].
const DEFS := {
	CREDITS: ["Credits", CAT_RESOURCES, "Ground sold as it breaks. Deeper pays more. Buys drills and racks."],
	ORE: ["Ore", CAT_RESOURCES, "Raw ore. Base input for most fabrication."],
	SCRAP: ["Scrap", CAT_RESOURCES, "Hull debris. Salvage for parts."],
	MINERAL: ["Mineral", CAT_RESOURCES, "Refined mineral. Structural input."],
	ARTIFACT: ["Artifact", CAT_QUEST, "Origin unknown. Data inside. Decode, or build a map."],
	CRYSTAL: ["Crystal", CAT_RESOURCES, "Resonant lattice. Required for high-tier bits."],
	RATION: ["Ration", CAT_CONSUMABLES, "Energy pack. Repairs hull. Dig rate up, 12 s."],
	FLARE: ["Flare", CAT_CONSUMABLES, "Chemical light. Short burn."],
	WIND_GLASS: ["Wind Glass", CAT_RESOURCES, "Sand fused by wind. Grind to lenses."],
	EMBER_CRYSTAL: ["Ember Crystal", CAT_RESOURCES, "Holds heat. Smelt for ore and mineral."],
	RESONANCE_ORE: ["Resonance Ore", CAT_RESOURCES, "Vibrates. Smelt to resonance charge."],
	WOOD: ["Wood", CAT_RESOURCES, "Dead organic mass. Burns."],
	FIBER: ["Fiber", CAT_RESOURCES, "Plant strands. Binds."],
	SUNSTONE: ["Sunstone", CAT_RESOURCES, "Stored daylight. Converts to energy."],
	FROST_IRON: ["Frost Iron", CAT_RESOURCES, "Cold-set iron. Still cold."],
	BOG_IRON: ["Bog Iron", CAT_RESOURCES, "Wetland iron. Impure."],
	RESONANCE_CHARGE: ["Resonance Charge", CAT_CONSUMABLES, "Stabilizes the Core Heart. Use at the core."],
	CORE_SHARD: ["Core Shard", CAT_QUEST, "Piece of a broken core. Refines to crystal."],
	BLAST_CHARGE: ["Blast Charge", CAT_TOOLS, "Area dig. Key B."],
	LINE_CHARGE: ["Line Charge", CAT_TOOLS, "Tunnel dig. Key V."],
	VOID_FRAGMENT: ["Void Fragment", CAT_RESOURCES, "Matter that should not exist."],
	RECALL_BEACON: ["Recall Beacon", CAT_TOOLS, "Hold R. Return to crash site."],
	SCAFFOLD: ["Scaffold", CAT_TOOLS, "Key F. Places a platform."],
	JUMP_JETS: ["Jump Jets", CAT_MACHINES, "Second jump in the air."],
	HULL_PLATING: ["Hull Plating", CAT_MACHINES, "Max hull +25. Stacks to 3."],
	THERMAL_LINER: ["Thermal Liner", CAT_MACHINES, "Cold layer: no damage."],
	FILTER_MASK: ["Filter Mask", CAT_MACHINES, "Toxic layer: no damage."],
	HEADLAMP: ["Headlamp", CAT_MACHINES, "Steady light. Pitch dark: no effect."],
	IRON_PLATE: ["Iron Plate", CAT_PARTS, "Pressed plate. Structural part."],
	WIRE_COIL: ["Wire Coil", CAT_PARTS, "Conductive coil. Electrical part."],
	CIRCUIT: ["Circuit", CAT_PARTS, "Logic board. Control part."],
	LENS: ["Lens", CAT_PARTS, "Ground glass. Optical part."],
	CHARCOAL: ["Charcoal", CAT_PARTS, "Dense fuel. Smelts without a bench."],
	PATCH_KIT: ["Patch Kit", CAT_CONSUMABLES, "Seals breaches. Hull +50."],
	COOLANT_CELL: ["Coolant Cell", CAT_CONSUMABLES, "Heat: no damage, 40 s."],
	SERVO_MOTOR: ["Servo Motor", CAT_MACHINES, "Move speed +8% per unit. Max 3."],
	BIT_COOLER: ["Bit Cooler", CAT_MACHINES, "Dig speed +12% per unit. Max 3."],
	ORE_SIEVE: ["Ore Sieve", CAT_MACHINES, "Ore yield +15% per unit. Max 3."],
	SHOCK_STRUTS: ["Shock Struts", CAT_MACHINES, "Fall damage -35% per unit. Max 2."],
	NANITE_WEAVE: ["Nanite Weave", CAT_MACHINES, "Hull regen +60% per unit. Max 2."],
	HEAT_SINK: ["Heat Sink", CAT_MACHINES, "Heat damage -34% per unit. Three: immune."],
	PROSPECTOR_LENS: ["Prospector Lens", CAT_MACHINES, "Biome material finds +25% per unit. Max 2."],
	QUARTZ: ["Quartz Grit", CAT_RESOURCES, "Sand-borne silica. Grinds to lenses."],
	RIME: ["Rime Shard", CAT_RESOURCES, "Frozen crust. Cools."],
	PEAT: ["Peat", CAT_RESOURCES, "Wet carbon mass. Burns slow."],
	SULFUR: ["Sulfur", CAT_RESOURCES, "Volcanic yellow. Reactive."],
	CLAY: ["Clay", CAT_RESOURCES, "Fine earth. Fires to ceramic."],
	GEODE: ["Geode", CAT_RESOURCES, "Hollow stone. Something inside."],
	RESIN: ["Resin", CAT_RESOURCES, "Tree sap. Seals and binds."],
	OBSIDIAN: ["Obsidian", CAT_RESOURCES, "Magma glass. Sheds heat."],
	CRYO_GEL: ["Cryo Gel", CAT_RESOURCES, "Supercooled gel from the ice layer."],
	SPORE_SAC: ["Spore Sac", CAT_RESOURCES, "Toxic-layer growth. Living repair matter."],
	MAGNETITE: ["Magnetite", CAT_RESOURCES, "Lodestone. Pulls on wire."],
	RELIC_CIRCUIT: ["Relic Circuit", CAT_RESOURCES, "Old logic. Not ours. Still runs."],
	FULGURITE: ["Fulgurite", CAT_RESOURCES, "Lightning-fused earth. Holds charge."],
	HAILSTONE: ["Hailstone", CAT_RESOURCES, "Storm ice. Dense cold."],
	STORM_GLASS: ["Storm Glass", CAT_RESOURCES, "Sand fused in a storm. Optical grade."],
	DEW_MOSS: ["Dew Moss", CAT_RESOURCES, "Grows in fog. Soft. Healing."],
	CINDER: ["Cinder", CAT_RESOURCES, "Ash-fall ember. Still warm."],
	BIO_GEL: ["Bio Gel", CAT_CONSUMABLES, "Hull +30. Regen up, 30 s."],
	OVERCHARGE_CELL: ["Overcharge Cell", CAT_CONSUMABLES, "Dig +40%, move +20%, 30 s."],
	FOSSIL: ["Fossil", CAT_RESOURCES, "Something lived here. Long ago."],
	VAULT_KEY: ["Vault Key", CAT_QUEST, "Rune key. Dig at a vault seal to open it."],
	STAR_IRON: ["Star Iron", CAT_RESOURCES, "Fell from the sky. Dense. Still warm."],
}

## Items whose use lives in a system (hotbar, keys, threat counters, core) rather than a
## data catalog. ConsumableCatalog and RigModCatalog items count as used too.
const SYSTEM_USE: Array[String] = [
	CREDITS, ## Spent at HowToDig (ShopCatalog).
	VAULT_KEY,
	RATION,
	FLARE,
	RESONANCE_CHARGE,
	BLAST_CHARGE,
	LINE_CHARGE,
	RECALL_BEACON,
	SCAFFOLD,
	JUMP_JETS,
	HULL_PLATING,
	THERMAL_LINER,
	FILTER_MASK,
	HEADLAMP,
]


static func display_name(id: String) -> String:
	var d: Array = DEFS.get(id, [])
	return str(d[0]) if d.size() > 0 else id.capitalize()


static func category(id: String) -> String:
	var d: Array = DEFS.get(id, [])
	return str(d[1]) if d.size() > 1 else CAT_RESOURCES


static func description(id: String) -> String:
	var d: Array = DEFS.get(id, [])
	return str(d[2]) if d.size() > 2 else ""


## True when the item does something by itself (not only as a crafting input).
static func has_direct_use(id: String) -> bool:
	return SYSTEM_USE.has(id) or ConsumableCatalog.has(id) or RigModCatalog.is_mod_item(id)


## Recipe-discovery rarity: 0 ore / scrap, 1 mineral and basic crafts, 2 parts, 3 the rest.
static func rarity(id: String) -> int:
	if id == ORE or id == SCRAP or id == CREDITS:
		return 0
	if id == MINERAL or id == FLARE or id == RATION:
		return 1
	if category(id) == CAT_PARTS:
		return 2
	return 3


static func matches_category(id: String, cat: String) -> bool:
	if cat == "" or cat == CAT_ALL:
		return true
	return category(id) == cat
