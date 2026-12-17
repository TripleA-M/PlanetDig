extends Object
class_name SurfaceBiomeCatalog
## Runtime surface biomes ↔ backdrop keys ↔ kits ↔ prestige unlocks (m2).


const FOREST := "forest"
const DESERT := "desert"
const TUNDRA := "tundra"
const SWAMP := "swamp"
const CANYON := "canyon"
const ASHLAND := "ashland"
const CRYSTAL_WASTE := "crystal_waste"
const VOIDSCAR := "voidscar"
## Legacy alias — normalize to TUNDRA.
const SNOW := "snow"


const ALL: Array[String] = [
	FOREST, DESERT, TUNDRA, SWAMP, CANYON, ASHLAND, CRYSTAL_WASTE, VOIDSCAR
]
## Always present in climate pool at world_level 0 (min 3 biomes).
const STARTER_BAND: Array[String] = [FOREST, DESERT, TUNDRA]


## Climate axes are [0,1] after remapping FastNoiseLite from [-1,1].
## Catalog owns thresholds; SurfaceBiomeMap samples + picks among unlocked pool.
## Closest-diff: among presets with moisture/heat ≥ mins, smallest (m-min_m)+(h-min_h) wins.
static func climate_mins(biome_id: String) -> Vector2:
	## Vector2(min_moisture, min_heat).
	match normalize_id(biome_id):
		TUNDRA:
			return Vector2(0.15, 0.0)
		DESERT:
			return Vector2(0.0, 0.55)
		SWAMP:
			return Vector2(0.55, 0.25)
		CANYON:
			return Vector2(0.05, 0.40)
		ASHLAND:
			return Vector2(0.0, 0.72)
		CRYSTAL_WASTE:
			return Vector2(0.35, 0.15)
		VOIDSCAR:
			return Vector2(0.0, 0.05)
		FOREST:
			return Vector2(0.30, 0.30)
		_:
			return Vector2(0.30, 0.30)


## Lower is better. Values below mins get a large soft-fail score.
static func climate_diff(biome_id: String, moisture: float, heat: float) -> float:
	var mins: Vector2 = climate_mins(biome_id)
	var dm: float = moisture - mins.x
	var dh: float = heat - mins.y
	if dm < 0.0 or dh < 0.0:
		return 10.0 + absf(minf(0.0, dm)) + absf(minf(0.0, dh))
	return dm + dh


## Best unlocked preset for a climate sample (empty pool → forest).
static func pick_climate_biome(moisture: float, heat: float, pool: Array) -> String:
	if pool.is_empty():
		return FOREST
	var best: String = normalize_id(str(pool[0]))
	var best_d: float = climate_diff(best, moisture, heat)
	for i in range(1, pool.size()):
		var id: String = normalize_id(str(pool[i]))
		if id == "":
			continue
		var d: float = climate_diff(id, moisture, heat)
		if d < best_d:
			best_d = d
			best = id
	return best if best != "" else FOREST


## Topsoil column per biome. The dirt stratum (and grass cap) is replaced top→down by
## `top`, then `sub`, then the normal stone stratum. Hits stay fair across biomes:
## dig_hp(top) + dig_hp(sub) == dig_hp(DIRT) (e.g. sand 2 + sandstone 2 = dirt 4);
## single-layer biomes use top == sub with DIRT's HP. `top_frac` is the share of the
## topsoil depth that uses `top` (0 = only the surface row). Forest → {} (grass + dirt).
static func ground_layers(biome_id: String) -> Dictionary:
	match normalize_id(biome_id):
		DESERT:
			return {"top": WorldTiles.SAND, "sub": WorldTiles.SANDSTONE, "top_frac": 0.53}
		TUNDRA:
			return {"top": WorldTiles.SNOW, "sub": WorldTiles.ICE, "top_frac": 0.53}
		CANYON:
			return {"top": WorldTiles.SAND, "sub": WorldTiles.SANDSTONE, "top_frac": 0.0}
		ASHLAND:
			return {"top": WorldTiles.ASH, "sub": WorldTiles.SANDSTONE, "top_frac": 0.53}
		SWAMP:
			return {"top": WorldTiles.MUD, "sub": WorldTiles.MUD, "top_frac": 1.0}
		CRYSTAL_WASTE:
			return {"top": WorldTiles.PRISM_CRUST, "sub": WorldTiles.PRISM_CRUST, "top_frac": 1.0}
		VOIDSCAR:
			return {"top": WorldTiles.VOID_SOIL, "sub": WorldTiles.VOID_SOIL, "top_frac": 1.0}
		_:
			return {}


## Surface hill amplitude in tiles (SurfaceBiomeMap crossfades it across borders).
static func surface_amp(biome_id: String) -> float:
	match normalize_id(biome_id):
		TUNDRA:
			return 7.0
		DESERT:
			return 3.0
		SWAMP:
			return 2.5
		VOIDSCAR:
			return 5.5
		_:
			return 4.0


static func normalize_id(biome_id: String) -> String:
	if biome_id == SNOW:
		return TUNDRA
	if biome_id == "":
		return FOREST
	return biome_id


static func display_name(biome_id: String) -> String:
	match normalize_id(biome_id):
		FOREST:
			return "Verdant Forest"
		DESERT:
			return "Scorched Dunes"
		TUNDRA:
			return "Frostreach Tundra"
		SWAMP:
			return "Mirewood Swamp"
		CANYON:
			return "Rust Canyon"
		ASHLAND:
			return "Cinder Wastes"
		CRYSTAL_WASTE:
			return "Prism Wastes"
		VOIDSCAR:
			return "Voidscar Expanse"
		_:
			return biome_id.capitalize()


static func unlock_id_for(biome_id: String) -> String:
	match normalize_id(biome_id):
		DESERT:
			return WorldUnlockCatalog.BIOME_DESERT
		TUNDRA:
			return WorldUnlockCatalog.BIOME_SNOW ## legacy unlock id
		SWAMP:
			return WorldUnlockCatalog.BIOME_SWAMP
		CANYON:
			return WorldUnlockCatalog.BIOME_CANYON
		ASHLAND:
			return WorldUnlockCatalog.BIOME_ASHLAND
		CRYSTAL_WASTE:
			return WorldUnlockCatalog.BIOME_CRYSTAL_WASTE
		VOIDSCAR:
			return WorldUnlockCatalog.BIOME_VOIDSCAR
		_:
			return ""


## Backdrop theme keys for DepthBackground (tint/parallax — no new mountain art).
## verdant | arid | frost | swamp | ash | prism | void
static func backdrop_key(biome_id: String) -> String:
	match normalize_id(biome_id):
		DESERT, CANYON:
			return "arid"
		TUNDRA:
			return "frost"
		SWAMP:
			return "swamp"
		ASHLAND:
			return "ash"
		CRYSTAL_WASTE:
			return "prism"
		VOIDSCAR:
			return "void"
		_:
			return "verdant"


## Representative biome id for weather/ambient from a locked backdrop key (lossy for arid).
static func id_from_backdrop_key(key: String) -> String:
	match str(key).strip_edges().to_lower():
		"arid":
			return DESERT
		"frost":
			return TUNDRA
		"swamp":
			return SWAMP
		"ash":
			return ASHLAND
		"prism":
			return CRYSTAL_WASTE
		"void":
			return VOIDSCAR
		"verdant":
			return FOREST
		_:
			return ""


## Always-on near-surface air FX kind → FXLibrary.apply_biome_ambient.
const AMBIENT_NONE := "none"
const AMBIENT_HEAT := "heat"
const AMBIENT_COLD := "cold"
const AMBIENT_TOXIC := "toxic"
const AMBIENT_ASH := "ash"
const AMBIENT_PRISM := "prism"
const AMBIENT_VOID := "void"


static func ambient_fx(biome_id: String) -> String:
	match normalize_id(biome_id):
		DESERT, CANYON:
			return AMBIENT_HEAT
		TUNDRA:
			return AMBIENT_COLD
		SWAMP:
			return AMBIENT_TOXIC
		ASHLAND:
			return AMBIENT_ASH
		CRYSTAL_WASTE:
			return AMBIENT_PRISM
		VOIDSCAR:
			return AMBIENT_VOID
		_:
			return AMBIENT_NONE


## Soft TileMapLayer modulate near surface (dedicated biome tiles carry most identity).
static func tile_modulate(biome_id: String) -> Color:
	match normalize_id(biome_id):
		DESERT, CANYON:
			return Color(1.04, 0.98, 0.88)
		TUNDRA:
			## Light frost cast — snow/ice tiles carry ground identity.
			return Color(0.92, 0.96, 1.06)
		SWAMP:
			return Color(0.88, 0.96, 0.86)
		ASHLAND:
			return Color(0.9, 0.86, 0.82)
		CRYSTAL_WASTE:
			return Color(0.96, 0.92, 1.06)
		VOIDSCAR:
			return Color(0.88, 0.84, 0.98)
		_:
			return Color.WHITE


## Bottom-band ground veil (ColorRect). a≈0 means none.
static func ground_veil_color(biome_id: String) -> Color:
	match normalize_id(biome_id):
		DESERT, CANYON:
			return Color(0.85, 0.72, 0.42, 0.14)
		TUNDRA:
			return Color(0.86, 0.92, 1.0, 0.24)
		SWAMP:
			return Color(0.35, 0.55, 0.32, 0.16)
		ASHLAND:
			return Color(0.28, 0.22, 0.18, 0.20)
		CRYSTAL_WASTE:
			return Color(0.55, 0.40, 0.85, 0.12)
		VOIDSCAR:
			return Color(0.18, 0.08, 0.28, 0.22)
		_:
			return Color(1, 1, 1, 0)


## Title-card / entry sparkle tint.
static func entry_tint(biome_id: String) -> Color:
	match normalize_id(biome_id):
		DESERT, CANYON, ASHLAND:
			return Color(1.0, 0.72, 0.35, 1.0)
		TUNDRA:
			return Color(0.65, 0.85, 1.0, 1.0)
		SWAMP:
			return Color(0.45, 0.78, 0.40, 1.0)
		CRYSTAL_WASTE:
			return Color(0.75, 0.55, 1.0, 1.0)
		VOIDSCAR:
			return Color(0.55, 0.35, 0.85, 1.0)
		_:
			return Color(0.55, 0.82, 0.85, 1.0)


## Climate family of a surface biome (weather / look).
static func climate_kind(biome_id: String) -> String:
	match normalize_id(biome_id):
		DESERT:
			return "heat"
		TUNDRA:
			return "cold"
		SWAMP:
			return "toxic"
		CANYON:
			return "cold" ## Wind / debris rides cold meter
		ASHLAND:
			return "heat"
		CRYSTAL_WASTE:
			return "toxic" ## Blind flashes / shrapnel ride toxic meter
		VOIDSCAR:
			return "toxic" ## Displacement pressure rides toxic meter
		_:
			return "none"


## Unique dig drop for this surface biome (empty = none).
## Forest uses BiomeResourceCatalog secondary table (wood/fiber/copper) instead of one unique.
static func unique_resource(biome_id: String) -> String:
	match normalize_id(biome_id):
		DESERT:
			return ItemCatalog.SUNSTONE
		TUNDRA:
			return ItemCatalog.FROST_IRON
		SWAMP:
			return ItemCatalog.BOG_IRON
		CANYON:
			return ItemCatalog.WIND_GLASS
		ASHLAND:
			return ItemCatalog.EMBER_CRYSTAL
		CRYSTAL_WASTE:
			return ItemCatalog.RESONANCE_ORE
		VOIDSCAR:
			return ItemCatalog.VOID_FRAGMENT
		_:
			return ""


## Multiplier on chamber / guarantee lake spawn chance (fishing density by biome).
static func lake_chance_mult(biome_id: String) -> float:
	match normalize_id(biome_id):
		SWAMP:
			return 1.75
		FOREST:
			return 1.25
		TUNDRA:
			return 0.95
		CRYSTAL_WASTE:
			return 0.70
		DESERT:
			return 0.55
		VOIDSCAR:
			return 0.50
		CANYON:
			return 0.45
		ASHLAND:
			return 0.40
		_:
			return 1.0


## Half-width (tiles) for the world-gen lake guarantee strip.
static func lake_guarantee_half_width(biome_id: String) -> int:
	var m := lake_chance_mult(biome_id)
	if m >= 1.4:
		return 4
	if m >= 1.0:
		return 3
	if m >= 0.65:
		return 2
	return 1


static func is_unlocked(state: Object, biome_id: String) -> bool:
	var id := normalize_id(biome_id)
	if STARTER_BAND.has(id):
		## Starter trio always available for climate layout / visitation.
		return true
	var unlock := unlock_id_for(id)
	if unlock == "":
		return true
	if state == null:
		return false
	return state.has_unlock(unlock)


static func unlocked_pool(state: Object) -> Array[String]:
	## Climate pool: starter trio + prestige-unlocked extras (swamp…).
	var pool: Array[String] = []
	for id in STARTER_BAND:
		pool.append(id)
	for id in ALL:
		if STARTER_BAND.has(id):
			continue
		if is_unlocked(state, id):
			pool.append(id)
	return pool
