extends Object
class_name DigLootCatalog
## Tunable bonus dig drops (beyond primary ore / tile item yield).

## Chance to grant 1 scrap when a grass tile is fully dug (15% — mid 10–25% feel).
const GRASS_SCRAP_CHANCE := 0.15

## Item every fully dug tile of this kind always gives (beyond ore yield).
const TILE_ITEMS := {
	WorldTiles.MINERAL: ItemCatalog.MINERAL,
	WorldTiles.IRON_ROCK: ItemCatalog.MINERAL,
	WorldTiles.ARTIFACT: ItemCatalog.ARTIFACT,
	WorldTiles.CRYSTAL: ItemCatalog.CRYSTAL,
	WorldTiles.DIAMOND: ItemCatalog.CRYSTAL,
	WorldTiles.SCRAP_SEAM: ItemCatalog.SCRAP,
	WorldTiles.MAGMA_SEAM: ItemCatalog.EMBER_CRYSTAL,
	WorldTiles.VOID: ItemCatalog.VOID_FRAGMENT,
	WorldTiles.SCAFFOLD: ItemCatalog.SCAFFOLD,
	WorldTiles.FOSSIL: ItemCatalog.FOSSIL,
	WorldTiles.METEORITE: ItemCatalog.STAR_IRON,
	WorldTiles.FUSED_GLASS: ItemCatalog.FULGURITE,
}

## Items granted outside digging (Core Heart break rewards).
const EVENT_ITEMS: Array[String] = [ItemCatalog.CORE_SHARD]


static func tile_item(atlas_x: int) -> String:
	return str(TILE_ITEMS.get(atlas_x, ""))


## Every item id the world can hand out without crafting (verify_items reachability).
static func source_items() -> Array[String]:
	var out: Array[String] = [ItemCatalog.ORE, ItemCatalog.SCRAP, ItemCatalog.CREDITS]
	for id in TILE_ITEMS.values():
		out.append(str(id))
	out.append_array(EVENT_ITEMS)
	for id in SurfaceVeinCatalog.loot_items():
		out.append(id)
	for biome in SurfaceBiomeCatalog.ALL:
		var uniq := SurfaceBiomeCatalog.unique_resource(biome)
		if uniq != "":
			out.append(uniq)
		for e in BiomeResourceCatalog.secondary_entries(biome):
			out.append(str(e.get("id", "")))
	out.append_array(MaterialDropCatalog.item_ids())
	out.append_array(DiscoveryCatalog.loot_items())
	return out


## Extra stack grants for this dig. Each entry: { "id": String, "amount": int }.
static func roll_bonus_drops(atlas_x: int) -> Array:
	var out: Array = []
	if atlas_x == WorldTiles.GRASS and randf() < GRASS_SCRAP_CHANCE:
		out.append({"id": ItemCatalog.SCRAP, "amount": 1})
	return out


## Soft-tile biome mats (unique + secondary tables). See BiomeResourceCatalog.
static func roll_biome_drops(biome_id: String, atlas_x: int, luck: float = 0.0) -> Array:
	return BiomeResourceCatalog.roll_soft_drops(biome_id, atlas_x, luck)
