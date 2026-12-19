extends Object
class_name VeinPlanner
## World creation: stamps SurfaceVeinCatalog starter veins into the surface (as world changes,
## so a mined vein stays mined). A few always sit near the crash site.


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
		if _vein(grid, state, rng, x, SurfaceVeinCatalog.tile_for_biome(biome), rich) > 0:
			placed += 1
	return placed


## Random walk from the surface row down and sideways. Returns cells placed.
static func _vein(grid: WorldGrid, state: GameStateStore, rng: RandomNumberGenerator, x: int, tile: int,
		rich: bool) -> int:
	var surf := DiscoveryPlanner._surface(state, x)
	var n := rng.randi_range(SurfaceVeinCatalog.SIZE.x, SurfaceVeinCatalog.SIZE.y)
	if rich:
		n *= SurfaceVeinCatalog.RICH_SIZE_MULT
	var c := Vector2i(x, surf)
	var done := 0
	var art_at := rng.randi_range(1, maxi(n - 1, 1)) if rich else -1
	for i in n:
		var cell := Vector2i(posmod(c.x, grid.width), c.y)
		if not grid.chunks.changes.has(cell):
			DiscoveryPlanner._put(grid, c.x, c.y, WorldTiles.ARTIFACT if i == art_at else tile)
			done += 1
		var step := rng.randi_range(0, 3)
		c += [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 1)][step]
		var s2 := DiscoveryPlanner._surface(state, c.x)
		c.y = clampi(c.y, s2, s2 + SurfaceVeinCatalog.DEPTH)
	return done
