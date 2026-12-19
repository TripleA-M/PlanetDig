extends Object
class_name SurfaceVeinCatalog
## Starter ore outcrops: big rocks standing on the surface (VeinPlanner stamps them at world
## creation). The rig walks through them and can aim at one and dig it by hand. Each rock pays
## ore plus its biome's material and never comes back: enough for the first gear without changing
## later progression. Rare "rich" outcrops are piles two rocks high. The old buried veins
## (COPPER_VEIN...) only exist in saves from before 0.8.2. Fused glass is the storm event's
## rare spawn (EventSystem).

const VEINS_PER_100_COLUMNS := 7
const SIZE := Vector2i(2, 4) ## rocks side by side per outcrop
const RICH_CHANCE := 0.12
const RICH_SIZE_MULT := 2
## Guaranteed veins near the crash site, each side: column offset range.
const START_VEINS := 2
const START_OFFSET := Vector2i(5, 22)
## Storm bolts that hit open ground fuse it to glass this often.
const FUSE_CHANCE := 0.45

const TILES := [WorldTiles.ROCK_COPPER, WorldTiles.ROCK_SCRAP, WorldTiles.ROCK_FROST,
	WorldTiles.ROCK_EMBER, WorldTiles.ROCK_SAND, WorldTiles.ROCK_BOG, WorldTiles.ROCK_CRYSTAL,
	WorldTiles.ROCK_VOID, WorldTiles.COPPER_VEIN, WorldTiles.SCRAP_VEIN, WorldTiles.FROST_VEIN,
	WorldTiles.EMBER_VEIN, WorldTiles.FUSED_GLASS]

## Biome -> boulder tile (one boulder per biome since 0.8.6).
const BIOME_TILE := {
	SurfaceBiomeCatalog.FOREST: WorldTiles.ROCK_COPPER,
	SurfaceBiomeCatalog.SWAMP: WorldTiles.ROCK_BOG,
	SurfaceBiomeCatalog.DESERT: WorldTiles.ROCK_SAND,
	SurfaceBiomeCatalog.CANYON: WorldTiles.ROCK_SCRAP,
	SurfaceBiomeCatalog.TUNDRA: WorldTiles.ROCK_FROST,
	SurfaceBiomeCatalog.CRYSTAL_WASTE: WorldTiles.ROCK_CRYSTAL,
	SurfaceBiomeCatalog.ASHLAND: WorldTiles.ROCK_EMBER,
	SurfaceBiomeCatalog.VOIDSCAR: WorldTiles.ROCK_VOID,
}

## Biome -> drops per boulder cell: [id, amount, chance]. A guaranteed staple, then the biome's
## own materials; chances under 1 are scaled by BiomeResourceCatalog.RARE_SCALE (rare is rare).
const BIOME_DROPS := {
	SurfaceBiomeCatalog.FOREST: [[ItemCatalog.MINERAL, 1, 1.0], [ItemCatalog.CLAY, 1, 0.4], [ItemCatalog.QUARTZ, 1, 0.15], [ItemCatalog.RESIN, 1, 0.1]],
	SurfaceBiomeCatalog.SWAMP: [[ItemCatalog.BOG_IRON, 1, 1.0], [ItemCatalog.PEAT, 1, 0.4], [ItemCatalog.SPORE_SAC, 1, 0.12]],
	SurfaceBiomeCatalog.DESERT: [[ItemCatalog.SCRAP, 2, 1.0], [ItemCatalog.QUARTZ, 1, 0.3], [ItemCatalog.CLAY, 1, 0.2], [ItemCatalog.SUNSTONE, 1, 0.12]],
	SurfaceBiomeCatalog.CANYON: [[ItemCatalog.SCRAP, 1, 1.0], [ItemCatalog.MINERAL, 1, 1.0], [ItemCatalog.CLAY, 1, 0.3], [ItemCatalog.WIND_GLASS, 1, 0.12]],
	SurfaceBiomeCatalog.TUNDRA: [[ItemCatalog.FROST_IRON, 1, 1.0], [ItemCatalog.RIME, 1, 0.4], [ItemCatalog.HAILSTONE, 1, 0.12]],
	SurfaceBiomeCatalog.CRYSTAL_WASTE: [[ItemCatalog.QUARTZ, 1, 1.0], [ItemCatalog.CRYSTAL, 1, 0.2], [ItemCatalog.GEODE, 1, 0.12], [ItemCatalog.RESONANCE_ORE, 1, 0.08]],
	SurfaceBiomeCatalog.ASHLAND: [[ItemCatalog.SULFUR, 1, 1.0], [ItemCatalog.CINDER, 1, 0.3], [ItemCatalog.OBSIDIAN, 1, 0.15], [ItemCatalog.EMBER_CRYSTAL, 1, 0.08]],
	SurfaceBiomeCatalog.VOIDSCAR: [[ItemCatalog.MAGNETITE, 1, 1.0], [ItemCatalog.OBSIDIAN, 1, 0.2], [ItemCatalog.VOID_FRAGMENT, 1, 0.1]],
}
## Vein tile -> drops when the biome has no table (e.g. dug from another biome's column).
const TILE_DROPS := {
	WorldTiles.ROCK_COPPER: [[ItemCatalog.MINERAL, 1, 1.0]],
	WorldTiles.ROCK_SCRAP: [[ItemCatalog.SCRAP, 2, 1.0]],
	WorldTiles.ROCK_FROST: [[ItemCatalog.FROST_IRON, 1, 1.0]],
	WorldTiles.ROCK_EMBER: [[ItemCatalog.SULFUR, 1, 1.0]],
	WorldTiles.ROCK_SAND: [[ItemCatalog.SCRAP, 2, 1.0]],
	WorldTiles.ROCK_BOG: [[ItemCatalog.BOG_IRON, 1, 1.0]],
	WorldTiles.ROCK_CRYSTAL: [[ItemCatalog.QUARTZ, 1, 1.0]],
	WorldTiles.ROCK_VOID: [[ItemCatalog.MAGNETITE, 1, 1.0]],
	WorldTiles.COPPER_VEIN: [[ItemCatalog.MINERAL, 1, 1.0]],
	WorldTiles.SCRAP_VEIN: [[ItemCatalog.SCRAP, 2, 1.0]],
	WorldTiles.FROST_VEIN: [[ItemCatalog.FROST_IRON, 1, 1.0]],
	WorldTiles.EMBER_VEIN: [[ItemCatalog.SULFUR, 1, 1.0]],
	WorldTiles.FUSED_GLASS: [[ItemCatalog.STORM_GLASS, 1, 0.35]],
}


static func is_vein(atlas_x: int) -> bool:
	return TILES.has(atlas_x)


static func tile_for_biome(biome_id: String) -> int:
	return int(BIOME_TILE.get(SurfaceBiomeCatalog.normalize_id(biome_id), WorldTiles.ROCK_COPPER))


## Drops for one mined vein cell. `biome_id`: biome the rig stands in.
static func roll(atlas_x: int, biome_id: String, luck: float = 0.0) -> Array:
	var out: Array = []
	if not is_vein(atlas_x):
		return out
	var table: Array = TILE_DROPS.get(atlas_x, [])
	var b := SurfaceBiomeCatalog.normalize_id(biome_id)
	if atlas_x != WorldTiles.FUSED_GLASS and BIOME_DROPS.has(b) and int(BIOME_TILE.get(b, -1)) == atlas_x:
		table = BIOME_DROPS[b]
	for d in table:
		var chance := float(d[2])
		if chance >= 1.0 or randf() < chance * BiomeResourceCatalog.RARE_SCALE * (1.0 + maxf(luck, 0.0)):
			out.append({"id": str(d[0]), "amount": int(d[1])})
	return out


## Every item a vein can drop (DigLoot source list, so verify_items sees them as obtainable).
static func loot_items() -> PackedStringArray:
	var out := PackedStringArray()
	for t in [BIOME_DROPS.values(), TILE_DROPS.values()]:
		for table in t:
			for d in table:
				if not out.has(str(d[0])):
					out.append(str(d[0]))
	return out
