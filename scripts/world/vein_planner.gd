extends Object
class_name VeinPlanner
## World creation: stamps SurfaceVeinCatalog outcrops onto the ground (as world changes, so a
## mined rock stays mined). Rocks stand in the air row above the surface: the rig walks through
## them and digs them by hand. A few always sit near the crash site.


static func stamp(grid: WorldGrid, state: GameStateStore, spawn_x: int) -> int:
	var w: int = state.world_width_tiles
	var rng := RandomNumberGenerator.new()
	rng.seed = state.world_seed ^ 0x7E17
	var pool: Array = state.surface_biome_pool()
	var placed := 0
	var columns: Array[int] = []
	for side in [-1, 1]:
		for i in SurfaceVeinCatalog.START_VEINS:
			columns.append(spawn_x + side * rng.randi_range(SurfaceVeinCatalog.START_OFFSET.x, SurfaceVeinCatalog.START_OFFSET.y))
	for _i in w * SurfaceVeinCatalog.VEINS_PER_100_COLUMNS / 100:
		columns.append(rng.randi_range(0, w - 1))
	for x in columns:
		if DiscoveryPlanner._near_spawn(x, spawn_x, w, 4):
			continue
		var biome := SurfaceBiomeMap.biome_at_x(state.world_seed, posmod(x, w), w, pool, state.world_level)
		var rich := rng.randf() < SurfaceVeinCatalog.RICH_CHANCE
		if _outcrop(grid, state, rng, x, SurfaceVeinCatalog.tile_for_biome(biome), rich) > 0:
			placed += 1
	return placed


## A row of rocks along the ground from column x (a second tier on top of the middle ones when
## rich). Returns rocks placed.
static func _outcrop(grid: WorldGrid, state: GameStateStore, rng: RandomNumberGenerator, x: int, tile: int,
		rich: bool) -> int:
	var n := rng.randi_range(SurfaceVeinCatalog.SIZE.x, SurfaceVeinCatalog.SIZE.y)
	var done := 0
	for i in n:
		var cx := x + i
		var surf := DiscoveryPlanner._surface(state, cx)
		if not _open_ground(grid, cx, surf):
			continue
		DiscoveryPlanner._put(grid, cx, surf - 1, tile)
		done += 1
		if rich and i > 0 and i < n - 1 and grid.get_effective(posmod(cx, grid.width), surf - 2) == WorldTiles.AIR:
			DiscoveryPlanner._put(grid, cx, surf - 2, tile)
			done += 1
	return done


## Solid ground at `surf` with open air straight above it.
static func _open_ground(grid: WorldGrid, x: int, surf: int) -> bool:
	var cx := posmod(x, grid.width)
	var below := grid.get_effective(cx, surf)
	var above := grid.get_effective(cx, surf - 1)
	return WorldTiles.is_solid(below) and not WorldTiles.is_hull(below) and above == WorldTiles.AIR
