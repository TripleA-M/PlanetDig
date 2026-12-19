extends Object
class_name BiomeResourceCatalog
## Per-biome soft-dig mat tables (DESIGN_PROGRESSION). Catalog-owned; DigLoot rolls.


## Chance to grant SurfaceBiomeCatalog.unique_resource on eligible soft tiles.
const UNIQUE_CHANCE := 0.10
## Global brake on every soft-tile bonus drop (unique, secondary, material). Rare means rare.
const RARE_SCALE := 0.25


static func is_mat_tile(atlas_x: int) -> bool:
	match atlas_x:
		WorldTiles.DIRT, WorldTiles.GRASS, WorldTiles.STONE, WorldTiles.SAND, WorldTiles.SANDSTONE:
			return true
		WorldTiles.SNOW, WorldTiles.ICE, WorldTiles.ASH, WorldTiles.MUD, WorldTiles.PRISM_CRUST:
			return true
		WorldTiles.VOID_SOIL, WorldTiles.TOXIC_ROCK, WorldTiles.IRON_ROCK:
			return true
		_:
			return false


## Secondary mats beyond the prestige unique. Each: { "id": String, "chance": float, "amount": int }.
static func secondary_entries(biome_id: String) -> Array:
	var biome := SurfaceBiomeCatalog.normalize_id(biome_id)
	match biome:
		SurfaceBiomeCatalog.FOREST:
			## Bible: wood / fiber / copper (mineral = copper stand-in).
			return [
				{"id": ItemCatalog.WOOD, "chance": 0.14, "amount": 1},
				{"id": ItemCatalog.FIBER, "chance": 0.10, "amount": 1},
				{"id": ItemCatalog.MINERAL, "chance": 0.06, "amount": 1},
			]
		SurfaceBiomeCatalog.DESERT:
			return [
				{"id": ItemCatalog.SCRAP, "chance": 0.08, "amount": 1},
				{"id": ItemCatalog.MINERAL, "chance": 0.05, "amount": 1},
			]
		SurfaceBiomeCatalog.TUNDRA:
			return [
				{"id": ItemCatalog.SCRAP, "chance": 0.06, "amount": 1},
				{"id": ItemCatalog.MINERAL, "chance": 0.09, "amount": 1},
				{"id": ItemCatalog.CRYSTAL, "chance": 0.03, "amount": 1},
			]
		SurfaceBiomeCatalog.SWAMP:
			return [
				{"id": ItemCatalog.SCRAP, "chance": 0.07, "amount": 1},
				{"id": ItemCatalog.FIBER, "chance": 0.08, "amount": 1},
				{"id": ItemCatalog.MINERAL, "chance": 0.05, "amount": 1},
			]
		SurfaceBiomeCatalog.CANYON:
			return [
				{"id": ItemCatalog.SCRAP, "chance": 0.06, "amount": 1},
				{"id": ItemCatalog.MINERAL, "chance": 0.05, "amount": 1},
			]
		SurfaceBiomeCatalog.ASHLAND:
			return [
				{"id": ItemCatalog.SCRAP, "chance": 0.05, "amount": 1},
				{"id": ItemCatalog.MINERAL, "chance": 0.04, "amount": 1},
			]
		SurfaceBiomeCatalog.CRYSTAL_WASTE:
			return [
				{"id": ItemCatalog.SCRAP, "chance": 0.06, "amount": 1},
				{"id": ItemCatalog.CRYSTAL, "chance": 0.07, "amount": 1},
				{"id": ItemCatalog.MINERAL, "chance": 0.04, "amount": 1},
			]
		SurfaceBiomeCatalog.VOIDSCAR:
			## Unique void_fragment stays on VOID tile path; soft soil gets scrap/mineral only.
			return [
				{"id": ItemCatalog.SCRAP, "chance": 0.05, "amount": 1},
				{"id": ItemCatalog.MINERAL, "chance": 0.04, "amount": 1},
			]
		_:
			return []


## Roll unique + secondary soft drops. Empty when tile is not a surface mat.
## luck: RigModCatalog loot_luck (+fraction on every chance).
static func roll_soft_drops(biome_id: String, atlas_x: int, luck: float = 0.0) -> Array:
	var out: Array = []
	if not is_mat_tile(atlas_x):
		return out
	var uniq := SurfaceBiomeCatalog.unique_resource(biome_id)
	var mult := 1.0 + maxf(luck, 0.0)
	if uniq != "" and uniq != ItemCatalog.VOID_FRAGMENT and randf() < UNIQUE_CHANCE * RARE_SCALE * mult:
		out.append({"id": uniq, "amount": 1})
	for e in secondary_entries(biome_id):
		var chance := float(e.get("chance", 0.0)) * RARE_SCALE * mult
		if chance <= 0.0 or randf() >= chance:
			continue
		var id := str(e.get("id", "")).strip_edges()
		var amount := int(e.get("amount", 1))
		if id == "" or amount <= 0:
			continue
		out.append({"id": id, "amount": amount})
	return out
