extends Object
class_name WorldUnlockCatalog
## Prestige unlock ids. Gen queries GameState.has_unlock(id).


const CRYSTAL_STRATA := "crystal_strata"
## Legacy id — treated as CRYSTAL_STRATA on load / ownership checks.
const CRYSTAL := "resource_crystal"
const MINERAL := "resource_mineral"
const ARTIFACT := "resource_artifact"
const DEEP_STONE := "band_deep_stone"
const LAKES := "feature_lakes"
const BIOME_SNOW := "biome_snow"
const BIOME_DESERT := "biome_desert"
const BIOME_SWAMP := "biome_swamp"
const BIOME_CANYON := "biome_canyon"
const BIOME_ASHLAND := "biome_ashland"
const BIOME_CRYSTAL_WASTE := "biome_crystal_waste"
const DIG_BLAST := "dig_mode_blast"
const DIG_LINE := "dig_mode_line"
const MACHINES := "machines_1"
const MACHINES_2 := "machines_2" ## Bench tier 2 gate (craft unlock)
const TREE_HEAT := "tree_heat"
const MAGMA := "feature_magma"
const VOID_STRATUM := "feature_void_stratum"
const BIOME_VOIDSCAR := "biome_voidscar"
const INVENTION_DRONE := "invention_drone_bay"
const PERM_CARTOGRAPHER := "perm_cartographer"

const ALL: Array[String] = [
	CRYSTAL_STRATA,
	MINERAL,
	ARTIFACT,
	DEEP_STONE,
	LAKES,
	BIOME_SNOW,
	BIOME_DESERT,
	BIOME_SWAMP,
	BIOME_CANYON,
	BIOME_ASHLAND,
	BIOME_CRYSTAL_WASTE,
	DIG_BLAST,
	DIG_LINE,
	MACHINES,
	MACHINES_2,
	TREE_HEAT,
	MAGMA,
	VOID_STRATUM,
	BIOME_VOIDSCAR,
	INVENTION_DRONE,
	PERM_CARTOGRAPHER,
]


static func entries() -> Array[Dictionary]:
	return [
		{
			"id": CRYSTAL_STRATA,
			"name": "Crystal Strata",
			"desc": "A deep crystal layer appears below the stone bands.",
		},
		{
			"id": MINERAL,
			"name": "Mineral Veins",
			"desc": "Richer dirt metal pockets and stone-shelf mineral veins.",
		},
		{
			"id": ARTIFACT,
			"name": "Buried Relics",
			"desc": "More buried artifacts in soft ground (near-spawn relics).",
		},
		{"id": DEEP_STONE, "name": "Deep Strata", "desc": "Deep stone band and a deeper world."},
		{"id": LAKES, "name": "Subterranean Lakes", "desc": "Underground water chambers."},
		{"id": BIOME_SNOW, "name": "Frostreach Tundra", "desc": "Cold surface bands (tundra) join the wrap map."},
		{"id": BIOME_DESERT, "name": "Scorched Dunes", "desc": "Hot desert bands join the wrap map."},
		{"id": BIOME_SWAMP, "name": "Mirewood Swamp", "desc": "Toxic swamp bands join the wrap map."},
		{
			"id": BIOME_CANYON,
			"name": "Rust Canyon",
			"desc": "Windy canyon bands join the wrap map (wind glass).",
		},
		{
			"id": BIOME_ASHLAND,
			"name": "Cinder Wastes",
			"desc": "Ashland heat bands join the wrap map (ember crystal).",
		},
		{
			"id": BIOME_CRYSTAL_WASTE,
			"name": "Prism Wastes",
			"desc": "Crystal-waste bands join the wrap map (resonance ore).",
		},
		{
			"id": DIG_BLAST,
			"name": "Blast Digging",
			"desc": "Craft blast charges; press B to clear a 3×3 dig radius.",
		},
		{
			"id": DIG_LINE,
			"name": "Line Digging",
			"desc": "Craft line charges; press V to dig a 5-tile tunnel along aim.",
		},
		{
			"id": MACHINES,
			"name": "Bench Smelter",
			"desc": "Smelt ore + scrap into minerals at the bench.",
		},
		{
			"id": MACHINES_2,
			"name": "Reinforced Bench",
			"desc": "Bench tier 2 — cheaper blast and line charges.",
		},
		{"id": TREE_HEAT, "name": "Heat Tolerance", "desc": "Resist deep magma heat damage and slow."},
		{
			"id": MAGMA,
			"name": "Magma Mantle",
			"desc": "Dense magma rock and lava pockets appear in the deep heat belt.",
		},
		{
			"id": VOID_STRATUM,
			"name": "Void Stratum",
			"desc": "Null-matter pockets at the planet root. Needs Singularity Drill.",
		},
		{
			"id": BIOME_VOIDSCAR,
			"name": "Voidscar Expanse",
			"desc": "Surface void bands (void fragments).",
		},
		{"id": INVENTION_DRONE, "name": "Drone Schematics", "desc": "Schematic recovered. Purpose unknown."},
		{"id": PERM_CARTOGRAPHER, "name": "Cartographer's Eye", "desc": "Survey optic recovered. Purpose unknown."},
	]


static func entry_by_id(id: String) -> Dictionary:
	var normalized := normalize_id(id)
	for e in entries():
		if str(e.get("id", "")) == normalized:
			return e
	return {}


static func normalize_id(id: String) -> String:
	if id == CRYSTAL:
		return CRYSTAL_STRATA
	return id


static func owns(owned: PackedStringArray, id: String) -> bool:
	var want := normalize_id(id)
	for o in owned:
		if normalize_id(str(o)) == want:
			return true
	return false


## Feature/biome/machine catalog rolls. Dig strata growth is separate:
## StrataLayerCatalog.roll_new → append before Core (DESIGN.md § World layer progression).
## Crystal Strata unlock is granted when the crystal layer is appended to the stack.
static func roll_new(owned: PackedStringArray, rng_seed: int) -> String:
	var pool: Array[String] = []
	for id in ALL:
		## Strata-linked ids are granted via the layer stack, not this feature roll.
		if id == CRYSTAL_STRATA or id == DEEP_STONE:
			continue
		if not owns(owned, id):
			pool.append(id)
	if pool.is_empty():
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed if rng_seed != 0 else 1
	return pool[rng.randi_range(0, pool.size() - 1)]


static func is_biome(id: String) -> bool:
	return id.begins_with("biome_")
