extends Object
class_name RecipeCatalog
## Every craft recipe (data only). Crafting owns the rules (gating, discovery, costs, effects).
## Recipe keys:
##   id, name, desc, costs {item: n}, effect, tab (optional; Crafting.recipe_tab picks a default)
##   effect "tool" (tool_level, need_tool), "give_item" (item, amount, max_owned),
##   "make" / "smelt" (gives {item: n}), "minimap", "drone", "bench_upgrade",
##   "ration" / "flare" / "resonance_charge" / "blast_charge" / "line_charge" (one of that item)
##   need_unlock: WorldUnlockCatalog id     cost_growth: extra cost fraction per owned stack
## A recipe stays hidden until the player has discovered at least one of its cost items.

const TAB_ALL := "all"
const TAB_TOOLS := "tools"
const TAB_GEAR := "gear"
const TAB_PARTS := "parts"
const TAB_CONSUMABLES := "consumables"
const TAB_SMELT := "smelt"
const TAB_UPGRADES := "upgrades"

static var _cache: Array[Dictionary] = []


static func all() -> Array[Dictionary]:
	if _cache.is_empty():
		_cache = _build()
	return _cache


static func _build() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	list.append_array(_tools())
	list.append_array(_parts())
	list.append_array(_gear())
	list.append_array(_upgrades())
	list.append_array(_consumables())
	list.append_array(_smelts())
	list.append_array(_materials())
	return list


static func _tools() -> Array[Dictionary]:
	return [
		{
			"id": "pickaxe",
			"name": "Pickaxe",
			"desc": "Tool tier 1. Breaks rock.",
			"costs": {ItemCatalog.ORE: 8, ItemCatalog.SCRAP: 2},
			"effect": "tool",
			"tool_level": 1,
		},
		{
			"id": "drill",
			"name": "Drill",
			"desc": "Tool tier 2. Deep stone.",
			"costs": {ItemCatalog.ORE: 18, ItemCatalog.MINERAL: 4, ItemCatalog.SCRAP: 3},
			"effect": "tool",
			"tool_level": 2,
			"need_tool": 1,
		},
		{
			"id": "plasma",
			"name": "Plasma Bit",
			"desc": "Tool tier 3. Crystal. Needs Crystal Strata.",
			"costs": {ItemCatalog.ORE: 30, ItemCatalog.CRYSTAL: 4, ItemCatalog.MINERAL: 6},
			"effect": "tool",
			"tool_level": 3,
			"need_tool": 2,
			"need_unlock": WorldUnlockCatalog.CRYSTAL_STRATA,
		},
		{
			"id": "resonance",
			"name": "Resonance Bit",
			"desc": "Tool tier 4. Deep power. Needs Crystal Strata.",
			"costs": {ItemCatalog.CRYSTAL: 8, ItemCatalog.MINERAL: 10, ItemCatalog.ORE: 40},
			"effect": "tool",
			"tool_level": 4,
			"need_tool": 3,
			"need_unlock": WorldUnlockCatalog.CRYSTAL_STRATA,
		},
		{
			"id": "singularity",
			"name": "Singularity Drill",
			"desc": "Tool tier 5. Cuts the Void Stratum.",
			"costs": {
				ItemCatalog.VOID_FRAGMENT: 3,
				ItemCatalog.CRYSTAL: 6,
				ItemCatalog.MINERAL: 12,
				ItemCatalog.ORE: 50,
			},
			"effect": "tool",
			"tool_level": 5,
			"need_tool": 4,
			"need_unlock": WorldUnlockCatalog.VOID_STRATUM,
		},
		{
			"id": "blast_charge",
			"name": "Blast Charge",
			"desc": "Area dig, key B. Needs Blast Digging.",
			"costs": {ItemCatalog.ORE: 6, ItemCatalog.SCRAP: 2},
			"effect": "blast_charge",
			"need_unlock": WorldUnlockCatalog.DIG_BLAST,
		},
		{
			"id": "line_charge",
			"name": "Line Charge",
			"desc": "Tunnel dig, key V. Needs Line Digging.",
			"costs": {ItemCatalog.ORE: 5, ItemCatalog.SCRAP: 2, ItemCatalog.MINERAL: 1},
			"effect": "line_charge",
			"need_unlock": WorldUnlockCatalog.DIG_LINE,
		},
		{
			"id": "recall_beacon",
			"name": "Recall Beacon",
			"desc": "Hold R. Return to crash site.",
			"costs": {ItemCatalog.ORE: 6, ItemCatalog.SCRAP: 3, ItemCatalog.MINERAL: 1},
			"effect": "give_item",
			"item": ItemCatalog.RECALL_BEACON,
			"amount": 1,
		},
		{
			"id": "recall_beacon_circuit",
			"name": "Recall Beacon (circuit)",
			"desc": "Hold R. Return to crash site. Two units.",
			"costs": {ItemCatalog.CIRCUIT: 1, ItemCatalog.ORE: 3},
			"effect": "give_item",
			"item": ItemCatalog.RECALL_BEACON,
			"amount": 2,
		},
		{
			"id": "scaffold",
			"name": "Scaffold x4",
			"desc": "Key F places a platform. Climb out of shafts.",
			"costs": {ItemCatalog.ORE: 2, ItemCatalog.SCRAP: 1},
			"effect": "give_item",
			"item": ItemCatalog.SCAFFOLD,
			"amount": 4,
		},
		{
			"id": "scaffold_wood",
			"name": "Timber Scaffold x6",
			"desc": "Key F places a platform. Wood frame.",
			"costs": {ItemCatalog.WOOD: 2, ItemCatalog.FIBER: 1},
			"effect": "give_item",
			"item": ItemCatalog.SCAFFOLD,
			"amount": 6,
		},
	]


static func _parts() -> Array[Dictionary]:
	return [
		{
			"id": "iron_plate",
			"name": "Iron Plate",
			"desc": "Press ore into plate.",
			"costs": {ItemCatalog.ORE: 3, ItemCatalog.MINERAL: 1},
			"effect": "make",
			"gives": {ItemCatalog.IRON_PLATE: 1},
		},
		{
			"id": "iron_plate_frost",
			"name": "Iron Plate (frost iron)",
			"desc": "Frost iron presses clean. Two plates.",
			"costs": {ItemCatalog.FROST_IRON: 1},
			"effect": "make",
			"gives": {ItemCatalog.IRON_PLATE: 2},
		},
		{
			"id": "vault_key",
			"name": "Vault Key",
			"desc": "Bone, relic and plate. Opens a sealed vault.",
			"costs": {ItemCatalog.FOSSIL: 2, ItemCatalog.ARTIFACT: 1, ItemCatalog.IRON_PLATE: 1},
			"effect": "make",
			"gives": {ItemCatalog.VAULT_KEY: 1},
		},
		{
			"id": "star_key",
			"name": "Vault Key (star iron)",
			"desc": "Star iron cut to a rune key.",
			"costs": {ItemCatalog.STAR_IRON: 2, ItemCatalog.ORE: 6},
			"effect": "make",
			"gives": {ItemCatalog.VAULT_KEY: 1},
		},
		{
			"id": "iron_plate_bog",
			"name": "Iron Plate (bog iron)",
			"desc": "Bog iron, hammered flat.",
			"costs": {ItemCatalog.BOG_IRON: 1, ItemCatalog.ORE: 1},
			"effect": "make",
			"gives": {ItemCatalog.IRON_PLATE: 2},
		},
		{
			"id": "wire_coil",
			"name": "Wire Coil x2",
			"desc": "Draw ore into wire.",
			"costs": {ItemCatalog.ORE: 2, ItemCatalog.SCRAP: 1},
			"effect": "make",
			"gives": {ItemCatalog.WIRE_COIL: 2},
		},
		{
			"id": "circuit",
			"name": "Circuit",
			"desc": "Solder wire to a mineral board.",
			"costs": {ItemCatalog.WIRE_COIL: 2, ItemCatalog.SCRAP: 1, ItemCatalog.MINERAL: 1},
			"effect": "make",
			"gives": {ItemCatalog.CIRCUIT: 1},
		},
		{
			"id": "decode_artifact",
			"name": "Decode Artifact",
			"desc": "Strip the artifact. Circuits inside.",
			"costs": {ItemCatalog.ARTIFACT: 1},
			"effect": "make",
			"gives": {ItemCatalog.CIRCUIT: 2, ItemCatalog.MINERAL: 2},
		},
		{
			"id": "lens",
			"name": "Lens",
			"desc": "Grind mineral to a clear lens.",
			"costs": {ItemCatalog.MINERAL: 3, ItemCatalog.ORE: 1},
			"effect": "make",
			"gives": {ItemCatalog.LENS: 1},
		},
		{
			"id": "lens_glass",
			"name": "Lens (wind glass)",
			"desc": "Wind glass, cut twice.",
			"costs": {ItemCatalog.WIND_GLASS: 1},
			"effect": "make",
			"gives": {ItemCatalog.LENS: 2},
		},
		{
			"id": "charcoal",
			"name": "Charcoal x2",
			"desc": "Char wood. Fuel.",
			"costs": {ItemCatalog.WOOD: 2},
			"effect": "make",
			"gives": {ItemCatalog.CHARCOAL: 2},
		},
		{
			"id": "charcoal_fiber",
			"name": "Charcoal (fiber)",
			"desc": "Packed fiber, charred.",
			"costs": {ItemCatalog.FIBER: 3},
			"effect": "make",
			"gives": {ItemCatalog.CHARCOAL: 1},
		},
	]


static func _gear() -> Array[Dictionary]:
	return [
		{
			"id": "minimap",
			"name": "Minimap Kit",
			"desc": "Dig overview and seed readout.",
			"costs": {ItemCatalog.ORE: 12, ItemCatalog.SCRAP: 4, ItemCatalog.ARTIFACT: 1},
			"effect": "minimap",
		},
		{
			"id": "minimap_circuit",
			"name": "Minimap Kit (circuit)",
			"desc": "Dig overview and seed readout. No artifact needed.",
			"costs": {ItemCatalog.CIRCUIT: 2, ItemCatalog.LENS: 1, ItemCatalog.ORE: 6},
			"effect": "minimap",
		},
		{
			"id": "drone",
			"name": "Dig Drone",
			"desc": "Companion. Digs toward aim.",
			"costs": {ItemCatalog.ORE: 20, ItemCatalog.MINERAL: 5, ItemCatalog.SCRAP: 6},
			"effect": "drone",
		},
		{
			"id": "jump_jets",
			"name": "Jump Jets",
			"desc": "Rig upgrade. Press W in the air to jump again.",
			"costs": {ItemCatalog.ORE: 16, ItemCatalog.SCRAP: 6, ItemCatalog.MINERAL: 3},
			"effect": "give_item",
			"item": ItemCatalog.JUMP_JETS,
			"amount": 1,
			"max_owned": 1,
			"tab": TAB_GEAR,
		},
		{
			"id": "hull_plating",
			"name": "Hull Plating",
			"desc": "Rig upgrade. Max hull +25. Stacks to 3.",
			"costs": {ItemCatalog.ORE: 12, ItemCatalog.SCRAP: 8, ItemCatalog.MINERAL: 2},
			"effect": "give_item",
			"item": ItemCatalog.HULL_PLATING,
			"amount": 1,
			"max_owned": 3,
			"tab": TAB_GEAR,
		},
		{
			"id": "thermal_liner",
			"name": "Thermal Liner",
			"desc": "Rig gear. Ice layer cold: no damage.",
			"costs": {ItemCatalog.ORE: 10, ItemCatalog.SCRAP: 5, ItemCatalog.MINERAL: 2},
			"effect": "give_item",
			"item": ItemCatalog.THERMAL_LINER,
			"amount": 1,
			"max_owned": 1,
			"tab": TAB_GEAR,
		},
		{
			"id": "filter_mask",
			"name": "Filter Mask",
			"desc": "Rig gear. Toxic layer gas: no damage.",
			"costs": {ItemCatalog.ORE: 8, ItemCatalog.SCRAP: 4, ItemCatalog.MINERAL: 3},
			"effect": "give_item",
			"item": ItemCatalog.FILTER_MASK,
			"amount": 1,
			"max_owned": 1,
			"tab": TAB_GEAR,
		},
		{
			"id": "headlamp",
			"name": "Headlamp",
			"desc": "Rig gear. Steady light. Diamond / Ancient Ruins dark: no effect.",
			"costs": {ItemCatalog.ORE: 10, ItemCatalog.SCRAP: 4, ItemCatalog.MINERAL: 2, ItemCatalog.FLARE: 2},
			"effect": "give_item",
			"item": ItemCatalog.HEADLAMP,
			"amount": 1,
			"max_owned": 1,
			"tab": TAB_GEAR,
		},
		{
			"id": "headlamp_lens",
			"name": "Headlamp (lens)",
			"desc": "Rig gear. Steady light. Lens-focused build.",
			"costs": {ItemCatalog.LENS: 1, ItemCatalog.WIRE_COIL: 2, ItemCatalog.SCRAP: 2},
			"effect": "give_item",
			"item": ItemCatalog.HEADLAMP,
			"amount": 1,
			"max_owned": 1,
			"tab": TAB_GEAR,
		},
		{
			"id": "bench_upgrade",
			"name": "Bench Upgrade",
			"desc": "Bench tier up. Charges cost less.",
			"costs": {ItemCatalog.MINERAL: 4, ItemCatalog.SCRAP: 6, ItemCatalog.ORE: 10},
			"effect": "bench_upgrade",
			"need_unlock": WorldUnlockCatalog.MACHINES,
		},
	]


## Stacking rig upgrades: each unit costs `cost_growth` more per unit already owned.
static func _upgrade(id: String, item: String, name: String, desc: String, costs: Dictionary, cap: int, growth: float) -> Dictionary:
	return {
		"id": id, "name": name, "desc": desc, "costs": costs, "effect": "give_item",
		"item": item, "amount": 1, "max_owned": cap, "cost_growth": growth, "tab": TAB_UPGRADES,
	}


static func _upgrades() -> Array[Dictionary]:
	return [
		_upgrade("servo_motor", ItemCatalog.SERVO_MOTOR, "Servo Motor",
			"Move speed +8%. Stacks to 3. Each costs more.",
			{ItemCatalog.IRON_PLATE: 2, ItemCatalog.WIRE_COIL: 2, ItemCatalog.SCRAP: 3}, 3, 0.5),
		_upgrade("bit_cooler", ItemCatalog.BIT_COOLER, "Bit Cooler",
			"Dig speed +12%. Stacks to 3. Each costs more.",
			{ItemCatalog.IRON_PLATE: 1, ItemCatalog.COOLANT_CELL: 1, ItemCatalog.MINERAL: 3}, 3, 0.6),
		_upgrade("ore_sieve", ItemCatalog.ORE_SIEVE, "Ore Sieve",
			"Ore yield +15%. Stacks to 3. Each costs more.",
			{ItemCatalog.IRON_PLATE: 2, ItemCatalog.MINERAL: 4, ItemCatalog.SCRAP: 2}, 3, 0.6),
		_upgrade("shock_struts", ItemCatalog.SHOCK_STRUTS, "Shock Struts",
			"Fall damage -35%. Stacks to 2.",
			{ItemCatalog.IRON_PLATE: 2, ItemCatalog.WIRE_COIL: 1, ItemCatalog.ORE: 4}, 2, 0.5),
		_upgrade("nanite_weave", ItemCatalog.NANITE_WEAVE, "Nanite Weave",
			"Hull regen +60%. Stacks to 2.",
			{ItemCatalog.CIRCUIT: 1, ItemCatalog.WIRE_COIL: 2, ItemCatalog.MINERAL: 2}, 2, 0.75),
		_upgrade("heat_sink", ItemCatalog.HEAT_SINK, "Heat Sink",
			"Heat damage -34%. Three units: immune to heat.",
			{ItemCatalog.IRON_PLATE: 2, ItemCatalog.COOLANT_CELL: 1, ItemCatalog.MINERAL: 2}, 3, 0.5),
		_upgrade("prospector_lens", ItemCatalog.PROSPECTOR_LENS, "Prospector Lens",
			"Biome material finds +25%. Stacks to 2.",
			{ItemCatalog.LENS: 1, ItemCatalog.CIRCUIT: 1, ItemCatalog.CRYSTAL: 1}, 2, 1.0),
		_upgrade("prospector_lens_shard", ItemCatalog.PROSPECTOR_LENS, "Prospector Lens (core shard)",
			"Biome material finds +25%. Core-shard optics.",
			{ItemCatalog.LENS: 1, ItemCatalog.CORE_SHARD: 1}, 2, 1.0),
	]


static func _consumables() -> Array[Dictionary]:
	return [
		{
			"id": "craft_ration",
			"name": "Ration Pack",
			"desc": "Hull repair, dig rate up. Hotbar.",
			"costs": {ItemCatalog.ORE: 4, ItemCatalog.SCRAP: 1},
			"effect": "ration",
		},
		{
			"id": "sunstone_ration",
			"name": "Sunstone Ration",
			"desc": "Sunstone, packed as a ration.",
			"costs": {ItemCatalog.SUNSTONE: 1, ItemCatalog.SCRAP: 1},
			"effect": "ration",
		},
		{
			"id": "craft_flare",
			"name": "Flare",
			"desc": "Short light. Hotbar.",
			"costs": {ItemCatalog.ORE: 3, ItemCatalog.SCRAP: 1},
			"effect": "flare",
		},
		{
			"id": "wood_flare",
			"name": "Wood Flare",
			"desc": "Torch from forest stock.",
			"costs": {ItemCatalog.WOOD: 2, ItemCatalog.FIBER: 1},
			"effect": "flare",
		},
		{
			"id": "ember_flare",
			"name": "Ember Flares x3",
			"desc": "Ember crystal burns long.",
			"costs": {ItemCatalog.EMBER_CRYSTAL: 1, ItemCatalog.SCRAP: 1},
			"effect": "make",
			"gives": {ItemCatalog.FLARE: 3},
			"tab": TAB_CONSUMABLES,
		},
		{
			"id": "patch_kit",
			"name": "Patch Kit",
			"desc": "Hull +50. Assign to hotbar, press to use.",
			"costs": {ItemCatalog.IRON_PLATE: 1, ItemCatalog.WIRE_COIL: 1},
			"effect": "make",
			"gives": {ItemCatalog.PATCH_KIT: 1},
			"tab": TAB_CONSUMABLES,
		},
		{
			"id": "patch_kit_fiber",
			"name": "Patch Kit (fiber)",
			"desc": "Fiber wrap and scrap. Hull +50.",
			"costs": {ItemCatalog.FIBER: 3, ItemCatalog.SCRAP: 2},
			"effect": "make",
			"gives": {ItemCatalog.PATCH_KIT: 1},
			"tab": TAB_CONSUMABLES,
		},
		{
			"id": "coolant_cell",
			"name": "Coolant Cell",
			"desc": "Heat: no damage for 40 s. Hotbar.",
			"costs": {ItemCatalog.MINERAL: 2, ItemCatalog.SCRAP: 2, ItemCatalog.ORE: 2},
			"effect": "make",
			"gives": {ItemCatalog.COOLANT_CELL: 1},
			"tab": TAB_CONSUMABLES,
		},
		{
			"id": "coolant_cell_frost",
			"name": "Coolant Cell x2 (frost iron)",
			"desc": "Frost iron core. Two cells.",
			"costs": {ItemCatalog.FROST_IRON: 1, ItemCatalog.SCRAP: 1},
			"effect": "make",
			"gives": {ItemCatalog.COOLANT_CELL: 2},
			"tab": TAB_CONSUMABLES,
		},
		{
			"id": "resonance_charge",
			"name": "Resonance Charge",
			"desc": "Stabilizes Core Heart phase 2. Use at the core.",
			"costs": {ItemCatalog.MINERAL: 2, ItemCatalog.ORE: 4},
			"effect": "resonance_charge",
		},
	]


static func _smelts() -> Array[Dictionary]:
	return [
		{
			"id": "ore_smelt",
			"name": "Smelt Ore",
			"desc": "Bench smelter. Ore and scrap to mineral.",
			"costs": {ItemCatalog.ORE: 4, ItemCatalog.SCRAP: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.MINERAL: 2},
			"need_unlock": WorldUnlockCatalog.MACHINES,
		},
		{
			"id": "fossil_smelt",
			"name": "Grind Fossil",
			"desc": "Old bone, ground down. Mineral.",
			"costs": {ItemCatalog.FOSSIL: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.MINERAL: 2},
		},
		{
			"id": "star_smelt",
			"name": "Smelt Star Iron",
			"desc": "Sky metal. Many plates from one lump.",
			"costs": {ItemCatalog.STAR_IRON: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.IRON_PLATE: 3, ItemCatalog.MINERAL: 1},
		},
		{
			"id": "charcoal_smelt",
			"name": "Charcoal Smelt",
			"desc": "Charcoal fire. Ore to mineral, no bench.",
			"costs": {ItemCatalog.ORE: 4, ItemCatalog.CHARCOAL: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.MINERAL: 3},
		},
		{
			"id": "frost_repair",
			"name": "Frost Smelt",
			"desc": "Frost iron to ore and scrap.",
			"costs": {ItemCatalog.FROST_IRON: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.ORE: 3, ItemCatalog.SCRAP: 1},
		},
		{
			"id": "bog_scrap",
			"name": "Bog Smelt",
			"desc": "Bog iron to scrap and mineral.",
			"costs": {ItemCatalog.BOG_IRON: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.SCRAP: 2, ItemCatalog.MINERAL: 1},
		},
		{
			"id": "glass_smelt",
			"name": "Glass Smelt",
			"desc": "Wind glass to mineral.",
			"costs": {ItemCatalog.WIND_GLASS: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.MINERAL: 3},
		},
		{
			"id": "ember_smelt",
			"name": "Ember Smelt",
			"desc": "Ember crystal to ore and mineral.",
			"costs": {ItemCatalog.EMBER_CRYSTAL: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.ORE: 4, ItemCatalog.MINERAL: 2},
		},
		{
			"id": "prism_smelt",
			"name": "Prism Smelt",
			"desc": "Resonance ore to resonance charge.",
			"costs": {ItemCatalog.RESONANCE_ORE: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.RESONANCE_CHARGE: 1, ItemCatalog.MINERAL: 1},
		},
		{
			"id": "shard_refine",
			"name": "Refine Core Shard",
			"desc": "Core shard to crystal and mineral.",
			"costs": {ItemCatalog.CORE_SHARD: 1},
			"effect": "smelt",
			"gives": {ItemCatalog.CRYSTAL: 3, ItemCatalog.MINERAL: 4},
		},
		{
			"id": "void_refine",
			"name": "Void Refine",
			"desc": "Void fragment folds into crystal.",
			"costs": {ItemCatalog.VOID_FRAGMENT: 1, ItemCatalog.MINERAL: 2},
			"effect": "smelt",
			"gives": {ItemCatalog.CRYSTAL: 2},
		},
	]


## 0.7.16: recipes for block / layer / weather materials (MaterialDropCatalog).
static func _materials() -> Array[Dictionary]:
	return [
		{
			"id": "quartz_lens", "name": "Lens (quartz)", "desc": "Quartz grit, fused and ground.",
			"costs": {ItemCatalog.QUARTZ: 3},
			"effect": "make", "gives": {ItemCatalog.LENS: 1}, "tab": TAB_PARTS,
		},
		{
			"id": "storm_glass_lens", "name": "Lens x3 (storm glass)", "desc": "Storm glass cuts clean.",
			"costs": {ItemCatalog.STORM_GLASS: 1},
			"effect": "make", "gives": {ItemCatalog.LENS: 3}, "tab": TAB_PARTS,
		},
		{
			"id": "peat_charcoal", "name": "Charcoal (peat)", "desc": "Dried peat, charred.",
			"costs": {ItemCatalog.PEAT: 2},
			"effect": "make", "gives": {ItemCatalog.CHARCOAL: 1}, "tab": TAB_PARTS,
		},
		{
			"id": "cinder_charcoal", "name": "Charcoal x2 (cinder)", "desc": "Cinder packs into fuel.",
			"costs": {ItemCatalog.CINDER: 2},
			"effect": "make", "gives": {ItemCatalog.CHARCOAL: 2}, "tab": TAB_PARTS,
		},
		{
			"id": "magnetite_wire", "name": "Wire Coil x4 (magnetite)", "desc": "Lodestone draws fine wire.",
			"costs": {ItemCatalog.MAGNETITE: 1},
			"effect": "make", "gives": {ItemCatalog.WIRE_COIL: 4}, "tab": TAB_PARTS,
		},
		{
			"id": "relic_circuits", "name": "Circuit x3 (relic)", "desc": "Salvage the relic board.",
			"costs": {ItemCatalog.RELIC_CIRCUIT: 1},
			"effect": "make", "gives": {ItemCatalog.CIRCUIT: 3}, "tab": TAB_PARTS,
		},
		{
			"id": "rime_coolant", "name": "Coolant Cell (rime)", "desc": "Rime packed in a cell.",
			"costs": {ItemCatalog.RIME: 2, ItemCatalog.SCRAP: 1},
			"effect": "make", "gives": {ItemCatalog.COOLANT_CELL: 1}, "tab": TAB_CONSUMABLES,
		},
		{
			"id": "hail_coolant", "name": "Coolant Cell x2 (hailstone)", "desc": "Hail core. Two cells.",
			"costs": {ItemCatalog.HAILSTONE: 1},
			"effect": "make", "gives": {ItemCatalog.COOLANT_CELL: 2}, "tab": TAB_CONSUMABLES,
		},
		{
			"id": "cryo_coolant", "name": "Coolant Cell x3 (cryo gel)", "desc": "Cryo gel. Three cells.",
			"costs": {ItemCatalog.CRYO_GEL: 1, ItemCatalog.SCRAP: 1},
			"effect": "make", "gives": {ItemCatalog.COOLANT_CELL: 3}, "tab": TAB_CONSUMABLES,
		},
		{
			"id": "sulfur_flare", "name": "Flare x2 (sulfur)", "desc": "Sulfur burns bright.",
			"costs": {ItemCatalog.SULFUR: 1, ItemCatalog.SCRAP: 1},
			"effect": "make", "gives": {ItemCatalog.FLARE: 2}, "tab": TAB_CONSUMABLES,
		},
		{
			"id": "cinder_flare", "name": "Flare x2 (cinder)", "desc": "Cinder, rekindled.",
			"costs": {ItemCatalog.CINDER: 2, ItemCatalog.SCRAP: 1},
			"effect": "make", "gives": {ItemCatalog.FLARE: 2}, "tab": TAB_CONSUMABLES,
		},
		{
			"id": "resin_patch", "name": "Patch Kit (resin)", "desc": "Resin seal. Hull +50.",
			"costs": {ItemCatalog.RESIN: 2, ItemCatalog.FIBER: 1},
			"effect": "make", "gives": {ItemCatalog.PATCH_KIT: 1}, "tab": TAB_CONSUMABLES,
		},
		{
			"id": "spore_bio_gel", "name": "Bio Gel x2 (spore)", "desc": "Spore matter, stabilized. Hull +30, regen up.",
			"costs": {ItemCatalog.SPORE_SAC: 1, ItemCatalog.SCRAP: 1},
			"effect": "make", "gives": {ItemCatalog.BIO_GEL: 2}, "tab": TAB_CONSUMABLES,
		},
		{
			"id": "dew_bio_gel", "name": "Bio Gel (dew moss)", "desc": "Moss pulp. Hull +30, regen up.",
			"costs": {ItemCatalog.DEW_MOSS: 2},
			"effect": "make", "gives": {ItemCatalog.BIO_GEL: 1}, "tab": TAB_CONSUMABLES,
		},
		{
			"id": "overcharge_cell", "name": "Overcharge Cell", "desc": "Fulgurite charge. Dig +40%, move +20%, 30 s.",
			"costs": {ItemCatalog.FULGURITE: 1, ItemCatalog.WIRE_COIL: 1},
			"effect": "make", "gives": {ItemCatalog.OVERCHARGE_CELL: 1}, "tab": TAB_CONSUMABLES,
		},
		{
			"id": "crack_geode", "name": "Crack Geode", "desc": "Split it. Crystal inside.",
			"costs": {ItemCatalog.GEODE: 1},
			"effect": "make", "gives": {ItemCatalog.CRYSTAL: 1, ItemCatalog.MINERAL: 2}, "tab": TAB_SMELT,
		},
		{
			"id": "peat_smelt", "name": "Peat Smelt", "desc": "Peat fire. Ore to mineral, no bench.",
			"costs": {ItemCatalog.ORE: 3, ItemCatalog.PEAT: 1},
			"effect": "make", "gives": {ItemCatalog.MINERAL: 2}, "tab": TAB_SMELT,
		},
		{
			"id": "resin_mask", "name": "Filter Mask (resin)", "desc": "Rig gear. Resin-sealed. Toxic gas: no damage.",
			"costs": {ItemCatalog.RESIN: 2, ItemCatalog.FIBER: 1, ItemCatalog.SCRAP: 2},
			"effect": "give_item", "item": ItemCatalog.FILTER_MASK, "amount": 1, "max_owned": 1, "tab": TAB_GEAR,
		},
		{
			"id": "sulfur_blast", "name": "Blast Charge (sulfur)", "desc": "Area dig, key B. Sulfur fill. Needs Blast Digging.",
			"costs": {ItemCatalog.SULFUR: 1, ItemCatalog.ORE: 2, ItemCatalog.SCRAP: 1},
			"effect": "blast_charge", "need_unlock": WorldUnlockCatalog.DIG_BLAST,
		},
		_upgrade("cryo_bit_cooler", ItemCatalog.BIT_COOLER, "Bit Cooler (cryo gel)",
			"Dig speed +12%. Gel-cooled.",
			{ItemCatalog.CRYO_GEL: 2, ItemCatalog.IRON_PLATE: 1}, 3, 0.6),
		_upgrade("clay_heat_sink", ItemCatalog.HEAT_SINK, "Heat Sink (ceramic)",
			"Heat damage -34%. Fired clay fins.",
			{ItemCatalog.CLAY: 4, ItemCatalog.IRON_PLATE: 2, ItemCatalog.MINERAL: 1}, 3, 0.5),
		_upgrade("obsidian_heat_sink", ItemCatalog.HEAT_SINK, "Heat Sink (obsidian)",
			"Heat damage -34%. Obsidian core.",
			{ItemCatalog.OBSIDIAN: 2, ItemCatalog.IRON_PLATE: 1}, 3, 0.5),
		_upgrade("magnetite_servo", ItemCatalog.SERVO_MOTOR, "Servo Motor (magnetite)",
			"Move speed +8%. Lodestone rotor.",
			{ItemCatalog.MAGNETITE: 2, ItemCatalog.IRON_PLATE: 1, ItemCatalog.WIRE_COIL: 1}, 3, 0.5),
		_upgrade("relic_nanite", ItemCatalog.NANITE_WEAVE, "Nanite Weave (relic)",
			"Hull regen +60%. Relic code.",
			{ItemCatalog.RELIC_CIRCUIT: 1, ItemCatalog.WIRE_COIL: 1, ItemCatalog.MINERAL: 1}, 2, 0.75),
	]
