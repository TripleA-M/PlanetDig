extends Object
class_name WeatherCatalog
## Season + surface biome → precipitation / storm kind + autumn leaf stub.
## Uses season id strings (not SeasonCatalog class refs) to avoid parse-order cycles.


const CLEAR := "clear"
const RAIN := "rain"
const SNOW := "snow"
const SANDSTORM := "sandstorm"
const FOG := "fog" ## Low drifting mist (swamp in mild seasons).
const ASHFALL := "ashfall" ## Grey ash + rare embers (ember season, ashland heat).

const LEAF_FULL := "full"
const LEAF_SPARSE := "sparse"
const LEAF_FALLING := "falling"
const LEAF_BARE := "bare"

const _BLOOM := "bloom"
const _DROUGHT := "drought"
const _FROST := "frost"
const _STORM := "storm"
const _EMBER := "ember"


static func _norm_season(id: String) -> String:
	var s := id.strip_edges().to_lower()
	if s == _BLOOM or s == _DROUGHT or s == _FROST or s == _STORM or s == _EMBER:
		return s
	return _BLOOM


static func normalize_kind(kind: String) -> String:
	var s := kind.strip_edges().to_lower()
	if s == RAIN:
		return RAIN
	if s == SNOW:
		return SNOW
	if s == SANDSTORM:
		return SANDSTORM
	if s == FOG:
		return FOG
	if s == ASHFALL:
		return ASHFALL
	if s == CLEAR or s == "none" or s == "":
		return CLEAR
	return CLEAR


static func is_arid_biome(biome_id: String) -> bool:
	var b := biome_id.strip_edges().to_lower()
	if b == "snow":
		b = "tundra"
	return b == "desert" or b == "canyon" or b == "ashland"


static func is_cold_biome(biome_id: String) -> bool:
	var b := biome_id.strip_edges().to_lower()
	if b == "snow":
		b = "tundra"
	return b == "tundra"


## Forest / swamp only — crystal/void use tint FX; tundra uses snow.
static func is_rain_biome(biome_id: String) -> bool:
	var b := biome_id.strip_edges().to_lower()
	return b == "forest" or b == "swamp"


## Stub for future mineable trees — Storm ≈ autumn leaf-drop, Frost = bare.
static func leaf_state(season_id: String) -> String:
	var s := _norm_season(season_id)
	if s == _FROST:
		return LEAF_BARE
	if s == _STORM:
		return LEAF_FALLING
	if s == _DROUGHT or s == _EMBER:
		return LEAF_SPARSE
	return LEAF_FULL


## Resolve air weather from planetary season + current surface biome.
## Tundra → snow; forest/swamp → rain in storm (bloom clear); arid → sandstorm in hot seasons;
## crystal/void stay clear (ambient FX handles identity).
static func weather_for(season_id: String, biome_id: String) -> String:
	var season := _norm_season(season_id)
	var biome := biome_id.strip_edges().to_lower()
	if biome == "snow":
		biome = "tundra"
	if is_cold_biome(biome):
		return SNOW
	if season == _FROST:
		if is_arid_biome(biome):
			return CLEAR
		if is_rain_biome(biome):
			return SNOW
		return CLEAR
	if biome == "ashland" and (season == _EMBER or season == _DROUGHT):
		return ASHFALL
	if is_rain_biome(biome) and season == _EMBER:
		return ASHFALL
	if is_arid_biome(biome):
		if season == _DROUGHT or season == _EMBER or season == _STORM:
			return SANDSTORM
		## Mild arid heat seasons still show light sand haze via sandstorm at low dens — CLEAR;
		## biome ambient heat covers bloom.
		return CLEAR
	if is_rain_biome(biome):
		## Storm = rain. Bloom stays clear so crater spawn is not always wet
		## (default season is bloom + often forest crash).
		if season == _STORM:
			return RAIN
		## Swamp keeps a low mist in mild seasons; forest bloom stays clear (crash site).
		if biome == "swamp":
			return FOG
		return CLEAR
	return CLEAR


## Random weather spells: season + biome give the base weather, then a roll (0..1, rerolled
## every spell) breaks it up with clear gaps or brings an off-season shower, mist or dust.
const SPELL_MIN_SEC := 45.0
const SPELL_MAX_SEC := 140.0


static func weather_roll(season_id: String, biome_id: String, roll: float) -> String:
	var base := weather_for(season_id, biome_id)
	var biome := biome_id.strip_edges().to_lower()
	if base != CLEAR:
		## Snow in tundra never fully stops; everything else gets clear breaks.
		if roll < 0.22 and not is_cold_biome(biome):
			return CLEAR
		return base
	if roll > 0.84:
		if is_rain_biome(biome):
			return RAIN if roll > 0.93 else FOG
		if is_arid_biome(biome) and _norm_season(season_id) != _FROST:
			return SANDSTORM
	return CLEAR


## Event storm weather for a biome: sand in arid lands, snow in cold ones, rain elsewhere.
static func storm_kind(biome_id: String) -> String:
	var b := biome_id.strip_edges().to_lower()
	if is_arid_biome(b):
		return SANDSTORM
	if is_cold_biome(b):
		return SNOW
	return RAIN


## Rain on the surface always comes with the storm season, so it brings lightning.
static func has_lightning(kind: String) -> bool:
	return normalize_kind(kind) == RAIN


static func display_name(kind: String) -> String:
	var k := normalize_kind(kind)
	if k == RAIN:
		return "Rain"
	if k == SNOW:
		return "Snow"
	if k == SANDSTORM:
		return "Sandstorm"
	if k == FOG:
		return "Fog"
	if k == ASHFALL:
		return "Ashfall"
	return "Clear"
