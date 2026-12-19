extends Object
class_name MoneyCatalog
## Credits from fodder blocks (dirt, stone, snow and the like). Nothing is carried: the rig sells
## the ground as it breaks it. A full block is worth more the deeper its layer sits in the strata
## stack (dirt first, then stone, then each prestige layer). Blocks lighter than a dirt block
## (half-layer topsoil: sand, snow, ash, sandstone...) pay in proportion to their hit points,
## the same split WorldTiles.dig_hp uses for health.

const BASE_VALUE := 0.5 ## Credits per full dirt block: fodder is plentiful, so it pays little.
const LAYER_GROWTH := 1.5

const FODDER: Array[int] = [
	WorldTiles.DIRT, WorldTiles.GRASS, WorldTiles.STONE, WorldTiles.DEEP_STONE,
	WorldTiles.SAND, WorldTiles.SANDSTONE, WorldTiles.SNOW, WorldTiles.ICE, WorldTiles.ASH,
	WorldTiles.MUD, WorldTiles.PRISM_CRUST, WorldTiles.VOID_SOIL, WorldTiles.TOXIC_ROCK,
]


static func is_fodder(atlas_x: int) -> bool:
	return FODDER.has(atlas_x)


## Position of the layer in the run's strata stack (dirt 0, stone 1, then prestige layers).
static func layer_rank(state: GameStateStore, cell_y: int) -> int:
	if state == null or cell_y < 0:
		return 0
	var id := WorldTiles.layer_id_for_cell_y(cell_y, state.surface_y_tiles)
	if id == "":
		return 0
	return maxi(0, state.strata_layers.find(id))


## Credits a full block of that layer rank pays (fractions add up in the hold).
static func layer_value(rank: int) -> float:
	return BASE_VALUE * pow(LAYER_GROWTH, float(maxi(rank, 0)))


## Credits for one fully dug block; 0 when it is not fodder.
static func block_value(state: GameStateStore, atlas_x: int, cell: Vector2i) -> float:
	if not is_fodder(atlas_x):
		return 0.0
	var full := layer_value(layer_rank(state, cell.y))
	var hp := WorldTiles.cell_dig_hp(atlas_x, cell)
	if hp >= WorldTiles.DIRT_HP:
		return full
	return full * float(hp) / float(WorldTiles.DIRT_HP)
