extends Object
class_name WorldTiles
## Logical tile ids; paint via dig_tileset.tres (source 0 = dig_atlas_main; 1+ = biome singles).

const SOURCE_ID := 0
## Tile art is ART_PX square (2x pixel density); the Ground layer is scaled by ART_SCALE so one
## cell stays GameStateStore.TILE_SIZE (16) world units. See docs/ART_STYLE.md.
const ART_PX := 32
const ART_SCALE := 0.5
const AIR := -1
const DIRT := 0
const STONE := 1
const MINERAL := 2
const GRASS := 3
const DEEP_STONE := 4
const ARTIFACT := 5
const CRYSTAL := 6
const LAKE := 7
const MAGMA_ROCK := 8 ## Indestructible crash-crater magma-rock.
const VOID := 9 ## Logical void matter (paints as CRYSTAL — no dedicated atlas art).
const SAND := 10 ## Desert surface — TileSet source 1.
const SANDSTONE := 11 ## Desert / canyon — TileSet source 2.
const SNOW := 12 ## Tundra surface — TileSet source 3.
const ICE := 13 ## Tundra frost crust — TileSet source 4.
const ASH := 14 ## Ashland cinder — TileSet source 5.
const MUD := 15 ## Swamp surface — TileSet source 6.
const PRISM_CRUST := 16 ## Crystal waste shallow — TileSet source 7.
const VOID_SOIL := 17 ## Voidscar shallow — TileSet source 8.
## Prestige strata tiles (dedicated TileSet singles 9–13; crystal/ice refresh atlas / source 4).
const DIAMOND := 18 ## TileSet source 9.
const IRON_ROCK := 19 ## TileSet source 10.
const SCRAP_SEAM := 20 ## TileSet source 11.
const TOXIC_ROCK := 21 ## TileSet source 12.
const MAGMA_SEAM := 22 ## Diggable magma band; TileSet source 13.
const SCAFFOLD := 23 ## Player-placed platform block (Scaffold item); TileSet source 14.
## 0.7.59 discoveries (DiscoveryCatalog / DiscoveryPlanner). TileSet sources 15–18.
const RUIN_BRICK := 24 ## Ancient brick: ruin walls and landmarks.
const RELIC_CACHE := 25 ## Sealed cache inside ruins: breaking it rolls DiscoveryCatalog loot.
const VAULT_SEAL := 26 ## Vault plating: no tool breaks it; a Vault Key opens the whole vault.
const FOSSIL := 27 ## Bones in stone: drops a fossil.
const METEORITE := 28 ## Fallen star rock from a meteor strike: drops star iron.
## Starter surface veins (SurfaceVeinCatalog): hands can mine them; they never regrow.
const COPPER_VEIN := 29
const SCRAP_VEIN := 30
const FROST_VEIN := 31
const EMBER_VEIN := 32
const FUSED_GLASS := 33 ## Storm bolt fused the ground: rare storm-event spawn.
## Surface outcrops (SurfaceVeinCatalog): big ore rocks standing ON the ground. The rig walks
## through them, and can aim at them and dig them. The four vein ids above are the older buried
## form, kept so old saves still load.
const ROCK_COPPER := 34
const ROCK_SCRAP := 35
const ROCK_FROST := 36
const ROCK_EMBER := 37
## One boulder per biome since 0.8.6 (desert, swamp, crystal waste, voidscar got their own).
const ROCK_SAND := 38
const ROCK_BOG := 39
const ROCK_CRYSTAL := 40
const ROCK_VOID := 41
const HULL := MAGMA_ROCK ## Legacy alias (old hull / fused earth).

const SAND_SOURCE_ID := 1
const SANDSTONE_SOURCE_ID := 2
const SNOW_SOURCE_ID := 3
const ICE_SOURCE_ID := 4
const ASH_SOURCE_ID := 5
const MUD_SOURCE_ID := 6
const PRISM_SOURCE_ID := 7
const VOID_SOIL_SOURCE_ID := 8
const DIAMOND_SOURCE_ID := 9
const IRON_SOURCE_ID := 10
const SCRAP_SOURCE_ID := 11
const TOXIC_SOURCE_ID := 12
const MAGMA_SEAM_SOURCE_ID := 13
const SCAFFOLD_SOURCE_ID := 14
const RUIN_BRICK_SOURCE_ID := 15
const RELIC_CACHE_SOURCE_ID := 16
const VAULT_SEAL_SOURCE_ID := 17
const FOSSIL_SOURCE_ID := 18
const METEORITE_SOURCE_ID := 19
const COPPER_VEIN_SOURCE_ID := 20
const SCRAP_VEIN_SOURCE_ID := 21
const FROST_VEIN_SOURCE_ID := 22
const EMBER_VEIN_SOURCE_ID := 23
const FUSED_GLASS_SOURCE_ID := 24
const ROCK_COPPER_SOURCE_ID := 25
const ROCK_SCRAP_SOURCE_ID := 26
const ROCK_FROST_SOURCE_ID := 27
const ROCK_EMBER_SOURCE_ID := 28
const ROCK_SAND_SOURCE_ID := 29
const ROCK_BOG_SOURCE_ID := 30
const ROCK_CRYSTAL_SOURCE_ID := 31
const ROCK_VOID_SOURCE_ID := 32

## Legacy alias used by older dig sites.
const ORE := MINERAL
const HARD_STONE := DEEP_STONE


## True when atlas uses a single-tile biome/strata source (atlas coord always 0,0).
static func is_biome_single(atlas_x: int) -> bool:
	return (
		(atlas_x >= SAND and atlas_x <= VOID_SOIL)
		or atlas_x == DIAMOND
		or atlas_x == IRON_ROCK
		or atlas_x == SCRAP_SEAM
		or atlas_x == TOXIC_ROCK
		or atlas_x == MAGMA_SEAM
		or atlas_x == SCAFFOLD
		or (atlas_x >= RUIN_BRICK and atlas_x <= FUSED_GLASS)
		or is_prop(atlas_x)
	)


## TileSetAtlasSource id for TileMap painting.
static func paint_source_id(atlas_x: int) -> int:
	match atlas_x:
		SAND:
			return SAND_SOURCE_ID
		SANDSTONE:
			return SANDSTONE_SOURCE_ID
		SNOW:
			return SNOW_SOURCE_ID
		ICE:
			return ICE_SOURCE_ID
		ASH:
			return ASH_SOURCE_ID
		MUD:
			return MUD_SOURCE_ID
		PRISM_CRUST:
			return PRISM_SOURCE_ID
		VOID_SOIL:
			return VOID_SOIL_SOURCE_ID
		DIAMOND:
			return DIAMOND_SOURCE_ID
		IRON_ROCK:
			return IRON_SOURCE_ID
		SCRAP_SEAM:
			return SCRAP_SOURCE_ID
		TOXIC_ROCK:
			return TOXIC_SOURCE_ID
		MAGMA_SEAM:
			return MAGMA_SEAM_SOURCE_ID
		SCAFFOLD:
			return SCAFFOLD_SOURCE_ID
		RUIN_BRICK:
			return RUIN_BRICK_SOURCE_ID
		RELIC_CACHE:
			return RELIC_CACHE_SOURCE_ID
		VAULT_SEAL:
			return VAULT_SEAL_SOURCE_ID
		FOSSIL:
			return FOSSIL_SOURCE_ID
		METEORITE:
			return METEORITE_SOURCE_ID
		COPPER_VEIN:
			return COPPER_VEIN_SOURCE_ID
		SCRAP_VEIN:
			return SCRAP_VEIN_SOURCE_ID
		FROST_VEIN:
			return FROST_VEIN_SOURCE_ID
		EMBER_VEIN:
			return EMBER_VEIN_SOURCE_ID
		FUSED_GLASS:
			return FUSED_GLASS_SOURCE_ID
		ROCK_COPPER:
			return ROCK_COPPER_SOURCE_ID
		ROCK_SCRAP:
			return ROCK_SCRAP_SOURCE_ID
		ROCK_FROST:
			return ROCK_FROST_SOURCE_ID
		ROCK_EMBER:
			return ROCK_EMBER_SOURCE_ID
		ROCK_SAND:
			return ROCK_SAND_SOURCE_ID
		ROCK_BOG:
			return ROCK_BOG_SOURCE_ID
		ROCK_CRYSTAL:
			return ROCK_CRYSTAL_SOURCE_ID
		ROCK_VOID:
			return ROCK_VOID_SOURCE_ID
		_:
			return SOURCE_ID


## Atlas column used for TileMap painting (logical remaps + biome/strata singles use 0,0).
static func paint_atlas(atlas_x: int) -> int:
	match atlas_x:
		VOID:
			return CRYSTAL
		_:
			if is_biome_single(atlas_x):
				return 0
			return atlas_x


## Art variants per tile (rows in each atlas / single texture; tools/gen_terrain_tiles_v2.py).
const PAINT_VARIANTS := 4


## Shaped-edge groups per texture (tools/gen_tile_edges.py): row = mask * PAINT_VARIANTS + variant.
## Mask bits: which sides border air. Lake water always paints square (mask 0).
const EDGE_UP := 1
const EDGE_RIGHT := 2
const EDGE_DOWN := 4
const EDGE_LEFT := 8
const EDGE_MASKS := 16


## Atlas coords for painting a cell: column from the logical id, row = stable per-cell variant
## inside the edge group for `edge_mask` (0 = no side open: the plain hand-made rows).
static func paint_coords(atlas_x: int, cell: Vector2i, edge_mask: int = 0) -> Vector2i:
	var h: int = cell.x * 73856093 ^ cell.y * 19349663
	var m := 0 if (atlas_x == LAKE or is_prop(atlas_x)) else clampi(edge_mask, 0, EDGE_MASKS - 1)
	return Vector2i(paint_atlas(atlas_x), m * PAINT_VARIANTS + posmod(h, PAINT_VARIANTS))


## Which sides of a block border air (neighbour atlases up, right, down, left).
static func edge_mask_from(up: int, right: int, down: int, left: int) -> int:
	var m := 0
	## Outcrops sit on the ground without hiding its open edge.
	if up < 0 or is_prop(up):
		m |= EDGE_UP
	if right < 0 or is_prop(right):
		m |= EDGE_RIGHT
	if down < 0 or is_prop(down):
		m |= EDGE_DOWN
	if left < 0 or is_prop(left):
		m |= EDGE_LEFT
	return m


## Loose ground that falls when unsupported (FallingBlockSystem).
static func is_loose(atlas_x: int) -> bool:
	return atlas_x == SAND or atlas_x == SNOW or atlas_x == ASH


static func is_solid(atlas_x: int) -> bool:
	return atlas_x >= 0 and atlas_x != LAKE and not is_prop(atlas_x)


## Pass-through scenery that can still be selected and dug (surface outcrops).
static func is_prop(atlas_x: int) -> bool:
	return atlas_x >= ROCK_COPPER and atlas_x <= ROCK_VOID


static func is_magma_rock(atlas_x: int) -> bool:
	return atlas_x == MAGMA_ROCK


static func is_hull(atlas_x: int) -> bool:
	return is_magma_rock(atlas_x)


static func has_collision(atlas_x: int) -> bool:
	return is_solid(atlas_x)


static func is_artifact(atlas_x: int) -> bool:
	return atlas_x == ARTIFACT


static func is_mineral(atlas_x: int) -> bool:
	return atlas_x == MINERAL


static func is_lake(atlas_x: int) -> bool:
	return atlas_x == LAKE


static func is_crystal(atlas_x: int) -> bool:
	return atlas_x == CRYSTAL or atlas_x == DIAMOND


static func is_void(atlas_x: int) -> bool:
	return atlas_x == VOID


## Tool tier required (separate from dig_hp): 0=Hands … 5=Singularity.
static func dig_hardness(atlas_x: int) -> int:
	match atlas_x:
		DIRT, GRASS, SAND, SNOW, ASH, MUD, VOID_SOIL, TOXIC_ROCK, ARTIFACT, MINERAL, SCAFFOLD, RELIC_CACHE:
			return 0 ## Hands can break soft ground / surface loot
		COPPER_VEIN, SCRAP_VEIN, FROST_VEIN, EMBER_VEIN, FUSED_GLASS, ROCK_COPPER, ROCK_SCRAP, ROCK_FROST, ROCK_EMBER, ROCK_SAND, ROCK_BOG, ROCK_CRYSTAL, ROCK_VOID:
			return 0 ## Starter veins: hands can mine them
		SANDSTONE, PRISM_CRUST:
			return 0 ## Biome topsoil (dirt-equivalent ground)
		STONE, ICE, IRON_ROCK, RUIN_BRICK, FOSSIL, METEORITE:
			return 1 ## Drill Mk I (topsoil ICE is softened per cell, see cell_dig_hardness)
		DEEP_STONE, SCRAP_SEAM, MAGMA_SEAM:
			return 2 ## Drill Mk II
		CRYSTAL, DIAMOND:
			return 3 ## Plasma drill
		VOID:
			return 5 ## Singularity drill
		LAKE, MAGMA_ROCK, VAULT_SEAL:
			return 99 ## Not diggable (vault seals open with a Vault Key)
		_:
			return 99


## Biome topsoil hits: top layer + sub layer == one dirt block (SurfaceBiomeCatalog.ground_layers).
const DIRT_HP := 4
const BIOME_TOP_HP := 2
const BIOME_SUB_HP := DIRT_HP - BIOME_TOP_HP


## Hits to destroy once the tool tier is high enough.
static func dig_hp(atlas_x: int) -> int:
	match atlas_x:
		SCAFFOLD:
			return 1
		GRASS:
			return 3
		SAND, SNOW, ASH:
			return BIOME_TOP_HP
		SANDSTONE:
			return BIOME_SUB_HP
		DIRT, MUD, VOID_SOIL, PRISM_CRUST, TOXIC_ROCK:
			return DIRT_HP
		ARTIFACT, RELIC_CACHE:
			return 6
		RUIN_BRICK, FOSSIL:
			return 7
		METEORITE:
			return 9
		COPPER_VEIN, SCRAP_VEIN, FROST_VEIN, EMBER_VEIN, ROCK_COPPER, ROCK_SCRAP, ROCK_FROST, ROCK_EMBER, ROCK_SAND, ROCK_BOG, ROCK_CRYSTAL, ROCK_VOID:
			return 5
		FUSED_GLASS:
			return 4
		MINERAL:
			return 8 ## Ore pocket in soft ground — more taps
		STONE, ICE, IRON_ROCK:
			return 6
		DEEP_STONE, SCRAP_SEAM:
			return 10
		MAGMA_SEAM:
			return 11
		CRYSTAL:
			return 12
		DIAMOND:
			return 14
		VOID:
			return 18
		_:
			return 1


## Per-cell HP: ICE in tundra topsoil is ground (BIOME_SUB_HP); the Ice stratum keeps 6.
static func cell_dig_hp(atlas_x: int, cell: Vector2i) -> int:
	if atlas_x == ICE and is_topsoil_cell(cell):
		return BIOME_SUB_HP
	return dig_hp(atlas_x)


static func cell_dig_hardness(atlas_x: int, cell: Vector2i) -> int:
	if atlas_x == ICE and is_topsoil_cell(cell):
		return 0
	return dig_hardness(atlas_x)


## True when the cell lies in its column's topsoil (surface row through the dirt stratum).
static func is_topsoil_cell(cell: Vector2i) -> bool:
	var state := GameStateStore.get_state()
	if state == null or state.world_width_tiles <= 0:
		return false
	var surface: int = state.local_surface_y_at(posmod(cell.x, state.world_width_tiles))
	var d: int = cell.y - surface
	return d >= 0 and d <= ChunkGenerator.topsoil_end(surface)


static func tool_tier_name(tier: int) -> String:
	match tier:
		0:
			return "Stub Drill"
		1:
			return "Drill Mk I"
		2:
			return "Drill Mk II"
		3:
			return "Plasma Drill"
		4:
			return "Resonance Drill"
		5:
			return "Singularity Drill"
		_:
			return "Tool+%d" % (tier - 3)


static func ore_yield(atlas_x: int) -> int:
	match atlas_x:
		MINERAL, IRON_ROCK:
			return 2
		ARTIFACT:
			return 3
		FOSSIL:
			return 1
		METEORITE:
			return 3
		COPPER_VEIN, SCRAP_VEIN, FROST_VEIN, EMBER_VEIN, ROCK_COPPER, ROCK_SCRAP, ROCK_FROST, ROCK_EMBER, ROCK_SAND, ROCK_BOG, ROCK_CRYSTAL, ROCK_VOID:
			return 3
		CRYSTAL, DIAMOND:
			return 1
		SCRAP_SEAM:
			return 1
		VOID:
			return 0 ## Void fragment granted separately
		_:
			return 0


static func debris_color(atlas_x: int) -> Color:
	match atlas_x:
		DIRT, GRASS, ARTIFACT:
			return Color(0.55, 0.35, 0.18)
		SAND:
			return Color(0.82, 0.68, 0.42)
		SANDSTONE:
			return Color(0.62, 0.48, 0.32)
		SNOW:
			return Color(0.88, 0.92, 0.98)
		ICE:
			return Color(0.55, 0.75, 0.92)
		ASH:
			return Color(0.35, 0.28, 0.24)
		TOXIC_ROCK:
			return Color(0.45, 0.75, 0.22)
		MUD:
			return Color(0.35, 0.45, 0.28)
		PRISM_CRUST:
			return Color(0.55, 0.4, 0.85)
		VOID_SOIL:
			return Color(0.28, 0.18, 0.4)
		STONE, IRON_ROCK:
			return Color(0.55, 0.55, 0.6)
		DEEP_STONE, SCRAP_SEAM:
			return Color(0.28, 0.28, 0.34)
		MINERAL:
			return Color(0.9, 0.75, 0.3)
		CRYSTAL:
			return Color(0.55, 0.4, 0.9)
		DIAMOND:
			return Color(0.75, 0.85, 1.0)
		VOID:
			return Color(0.35, 0.15, 0.55)
		LAKE:
			return Color(0.3, 0.55, 0.9)
		MAGMA_ROCK, MAGMA_SEAM:
			return Color(0.85, 0.28, 0.12)
		RUIN_BRICK, FOSSIL:
			return Color(0.72, 0.66, 0.54)
		RELIC_CACHE:
			return Color(0.6, 0.42, 0.22)
		VAULT_SEAL:
			return Color(0.42, 0.3, 0.66)
		METEORITE:
			return Color(0.95, 0.45, 0.15)
		COPPER_VEIN, ROCK_COPPER:
			return Color(0.85, 0.5, 0.25)
		SCRAP_VEIN, ROCK_SCRAP:
			return Color(0.6, 0.62, 0.68)
		FROST_VEIN, ROCK_FROST:
			return Color(0.65, 0.85, 0.95)
		EMBER_VEIN, ROCK_EMBER:
			return Color(0.95, 0.5, 0.15)
		FUSED_GLASS:
			return Color(0.55, 0.9, 1.0)
		_:
			return Color(0.5, 0.5, 0.5)


const SURFACE_Y := 16
## Legacy reference ends (weights / harness midpoints). Live spans come from strata stack.
const BAND_DIRT_END := 24
const BAND_STONE_END := 90
const BAND_DEEP_END := 200
## Backdrop sky hold below local dig-line. Open digs/crater often sit at depth 6–14;
## leave sky only past this so biome hills do not wash into dirt while exploring.
const BG_SURFACE_HOLD := 20

enum DepthBand { SURFACE, DIRT, STONE, DEEP, CRYSTAL }


static func active_strata_layers() -> PackedStringArray:
	var state := GameStateStore.get_state()
	if state != null and state.strata_layers.size() >= 2:
		return StrataLayerCatalog.sanitize(state.strata_layers)
	return StrataLayerCatalog.default_layers()


static func active_world_height() -> int:
	var state := GameStateStore.get_state()
	if state != null and state.world_height_tiles > 0:
		return state.world_height_tiles
	return 192


static func layer_id_for_cell_y(y: int, surface_y: int = SURFACE_Y) -> String:
	var d := y - surface_y
	if d <= 0:
		return ""
	## Raw stack on purpose: layer_at_depth sanitises once per distinct stack.
	var state := GameStateStore.get_state()
	var layers: PackedStringArray = (
		state.strata_layers
		if state != null and state.strata_layers.size() >= 2
		else StrataLayerCatalog.default_layers()
	)
	return StrataLayerCatalog.layer_at_depth(d, layers, active_world_height(), surface_y)


static func stratum_for_y(y: int, surface_y: int = SURFACE_Y) -> int:
	## Returns primary solid tile for the active prestige stack (not rares).
	var d := y - surface_y
	if d < 0:
		return AIR
	if d == 0:
		return GRASS
	var layer := layer_id_for_cell_y(y, surface_y)
	if layer == "":
		return DIRT
	return StrataLayerCatalog.primary_tile(layer)


static func depth_band_for_cell_y(y: int, surface_y: int = SURFACE_Y) -> DepthBand:
	var d := y - surface_y
	if d <= 0:
		return DepthBand.SURFACE
	var layer := layer_id_for_cell_y(y, surface_y)
	if layer == "":
		return DepthBand.DIRT
	return StrataLayerCatalog.depth_band(layer)


static func depth_band_for_world_y(world_y: float, surface_y: int = SURFACE_Y) -> DepthBand:
	return depth_band_for_cell_y(int(floor(world_y / float(GameStateStore.TILE_SIZE))), surface_y)


static func depth_blend_for_world_y(world_y: float, surface_y: int = SURFACE_Y) -> Dictionary:
	## Returns { band: DepthBand, next: DepthBand, t: float 0..1 } for smooth BG crossfades.
	## Uses floored cell Y (stable vs foot bob). Tile strata still use depth_band_for_cell_y.
	var cell_y := int(floor(world_y / float(GameStateStore.TILE_SIZE)))
	var d := cell_y - surface_y
	if d < BG_SURFACE_HOLD:
		var t_surface := 0.0
		if d > 0:
			t_surface = clampf(float(d) / float(BG_SURFACE_HOLD), 0.0, 1.0) * 0.4
		return {"band": DepthBand.SURFACE, "next": DepthBand.DIRT, "t": t_surface}
	var layers := active_strata_layers()
	var ends := StrataLayerCatalog.end_depths(layers, active_world_height(), surface_y)
	var prev_end := BG_SURFACE_HOLD
	for i in layers.size():
		var end_d: int = int(ends[i])
		var band: DepthBand = StrataLayerCatalog.depth_band(layers[i])
		var next_band: DepthBand = band
		if i + 1 < layers.size():
			next_band = StrataLayerCatalog.depth_band(layers[i + 1])
		if d <= end_d:
			var span := float(maxi(1, end_d - prev_end))
			var local := float(d - prev_end)
			var edge := span * 0.4
			var into := clampf(local - (span - edge), 0.0, edge)
			return {"band": band, "next": next_band, "t": into / edge if edge > 0.0 else 0.0}
		prev_end = end_d
	var last: DepthBand = StrataLayerCatalog.depth_band(layers[layers.size() - 1])
	return {"band": last, "next": last, "t": 0.0}
