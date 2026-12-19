extends Object
class_name MaterialDropCatalog
## Block-, layer- and weather-specific material drops. Each rule rolls once per fully dug tile.
## Filters (all optional, empty = any):
##   tiles: WorldTiles atlas ids     biomes: SurfaceBiomeCatalog ids (surface biome under the rig)
##   layers: StrataLayerCatalog ids (layer of the dug cell)     weather: WeatherCatalog kinds
## Weather is only non-clear near the surface, so weather rules are surface finds.
## Add a material: ItemCatalog entry, a rule here, and a recipe that uses it.

## Soft surface tiles weather can leave something on.
const SURFACE_SOFT: Array[int] = [
	WorldTiles.DIRT, WorldTiles.GRASS, WorldTiles.SAND, WorldTiles.SANDSTONE, WorldTiles.SNOW,
	WorldTiles.ICE, WorldTiles.ASH, WorldTiles.MUD, WorldTiles.PRISM_CRUST, WorldTiles.VOID_SOIL,
]

const RULES: Array[Dictionary] = [
	## Blocks
	{"id": ItemCatalog.QUARTZ, "chance": 0.08, "tiles": [WorldTiles.SAND, WorldTiles.SANDSTONE]},
	{"id": ItemCatalog.RIME, "chance": 0.08, "tiles": [WorldTiles.SNOW, WorldTiles.ICE]},
	{"id": ItemCatalog.PEAT, "chance": 0.10, "tiles": [WorldTiles.MUD]},
	{"id": ItemCatalog.SULFUR, "chance": 0.08, "tiles": [WorldTiles.ASH]},
	{"id": ItemCatalog.CLAY, "chance": 0.05, "tiles": [WorldTiles.DIRT]},
	{"id": ItemCatalog.GEODE, "chance": 0.025, "tiles": [WorldTiles.STONE, WorldTiles.DEEP_STONE]},
	{
		"id": ItemCatalog.RESIN, "chance": 0.07, "tiles": [WorldTiles.GRASS, WorldTiles.DIRT],
		"biomes": [SurfaceBiomeCatalog.FOREST, SurfaceBiomeCatalog.SWAMP],
	},
	## Layers
	{"id": ItemCatalog.OBSIDIAN, "chance": 0.07, "layers": [StrataLayerCatalog.MAGMA]},
	{"id": ItemCatalog.CRYO_GEL, "chance": 0.07, "layers": [StrataLayerCatalog.ICE]},
	{"id": ItemCatalog.SPORE_SAC, "chance": 0.07, "layers": [StrataLayerCatalog.TOXIC]},
	{"id": ItemCatalog.MAGNETITE, "chance": 0.07, "layers": [StrataLayerCatalog.IRON]},
	{"id": ItemCatalog.RELIC_CIRCUIT, "chance": 0.05, "layers": [StrataLayerCatalog.TBA]},
	## Weather (surface)
	{"id": ItemCatalog.FULGURITE, "chance": 0.08, "tiles": SURFACE_SOFT, "weather": [WeatherCatalog.RAIN]},
	{"id": ItemCatalog.HAILSTONE, "chance": 0.08, "tiles": SURFACE_SOFT, "weather": [WeatherCatalog.SNOW]},
	{"id": ItemCatalog.STORM_GLASS, "chance": 0.08, "tiles": SURFACE_SOFT, "weather": [WeatherCatalog.SANDSTORM]},
	{"id": ItemCatalog.DEW_MOSS, "chance": 0.10, "tiles": SURFACE_SOFT, "weather": [WeatherCatalog.FOG]},
	{"id": ItemCatalog.CINDER, "chance": 0.10, "tiles": SURFACE_SOFT, "weather": [WeatherCatalog.ASHFALL]},
]


static func matches(rule: Dictionary, atlas_x: int, biome_id: String, layer_id: String, weather: String) -> bool:
	var tiles: Array = rule.get("tiles", [])
	if not tiles.is_empty() and not tiles.has(atlas_x):
		return false
	var biomes: Array = rule.get("biomes", [])
	if not biomes.is_empty() and not biomes.has(SurfaceBiomeCatalog.normalize_id(biome_id)):
		return false
	var layers: Array = rule.get("layers", [])
	if not layers.is_empty() and not layers.has(StrataLayerCatalog.normalize_id(layer_id)):
		return false
	var kinds: Array = rule.get("weather", [])
	if not kinds.is_empty() and not kinds.has(WeatherCatalog.normalize_kind(weather)):
		return false
	return true


## Drops for one dug tile. luck: RigModCatalog loot_luck.
static func roll(atlas_x: int, biome_id: String, layer_id: String, weather: String, luck: float = 0.0) -> Array:
	var out: Array = []
	if atlas_x == WorldTiles.SCAFFOLD:
		return out
	var mult := 1.0 + maxf(luck, 0.0)
	var st := GameStateStore.get_state()
	var storm := st != null and st.weather_storm
	for rule in RULES:
		var m := mult * (EventCatalog.STORM_DROP_MULT if storm and rule.has("weather") else 1.0)
		if matches(rule, atlas_x, biome_id, layer_id, weather) and randf() < float(rule["chance"]) * BiomeResourceCatalog.RARE_SCALE * m:
			out.append({"id": str(rule["id"]), "amount": 1})
	return out


static func item_ids() -> Array[String]:
	var out: Array[String] = []
	for rule in RULES:
		out.append(str(rule["id"]))
	return out
