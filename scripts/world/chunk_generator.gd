extends RefCounted
class_name ChunkGenerator
## Deterministic per-chunk terrain from master seed + canonical chunk coordinates.
## CHUNK_SIZE kept local to avoid class_name load cycles with ChunkWorld.

const CHUNK_SIZE := 16


static func generate(
	map_seed: int,
	chunk: Vector2i,
	circumference: int,
	height: int,
	surface_y: int
) -> PackedInt32Array:
	var S: int = CHUNK_SIZE
	var out := PackedInt32Array()
	out.resize(S * S)
	out.fill(WorldTiles.AIR)

	var surf_n := FastNoiseLite.new()
	surf_n.seed = map_seed ^ 0x5C5C
	surf_n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	surf_n.frequency = 0.018

	var dirt_ore_n := FastNoiseLite.new()
	dirt_ore_n.seed = map_seed ^ 0xA5A5
	dirt_ore_n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	dirt_ore_n.frequency = 0.09

	var stone_ore_n := FastNoiseLite.new()
	stone_ore_n.seed = map_seed ^ 0xB7B7
	stone_ore_n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	stone_ore_n.frequency = 0.045

	var ox: int = chunk.x * S
	var oy: int = chunk.y * S

	for ly in S:
		for lx in S:
			var x: int = posmod(ox + lx, circumference)
			var y: int = oy + ly
			if y < 0 or y >= height:
				out[ly * S + lx] = WorldTiles.AIR
				continue
			var biome: String = _biome_at(map_seed, x, circumference)
			var surface: int = _surface_at(x, surface_y, height, surf_n, biome)
			var atlas: int = _base_tile(x, y, surface, height, _ground_biome_at(map_seed, x, y, circumference))
			atlas = _apply_ores(map_seed, x, y, surface, height, atlas, dirt_ore_n, stone_ore_n)
			out[ly * S + lx] = atlas
	return out


static func surface_at(map_seed: int, x: int, surface_y: int, height: int) -> int:
	var surf_n := FastNoiseLite.new()
	surf_n.seed = map_seed ^ 0x5C5C
	surf_n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	surf_n.frequency = 0.018
	var biome: String = _biome_at(map_seed, x, GameStateStore.get_state().world_width_tiles if GameStateStore.get_state() != null else 512)
	return _surface_at(x, surface_y, height, surf_n, biome)


static func _biome_at(map_seed: int, x: int, circumference: int) -> String:
	var state := GameStateStore.get_state()
	var pool: Array = [SurfaceBiomeCatalog.FOREST]
	if state != null:
		pool = state.surface_biome_pool()
	var wl: int = state.world_level if state != null else 0
	return SurfaceBiomeMap.biome_at_x(map_seed, x, circumference, pool, wl)


static func _ground_biome_at(map_seed: int, x: int, y: int, circumference: int) -> String:
	var state := GameStateStore.get_state()
	if state == null:
		return SurfaceBiomeCatalog.FOREST
	return SurfaceBiomeMap.ground_biome_at(
		map_seed, x, y, circumference, state.surface_biome_pool(), state.world_level
	)


static func _surface_at(
	x: int, surface_y: int, height: int, surf_n: FastNoiseLite, biome: String = SurfaceBiomeCatalog.FOREST
) -> int:
	var amp: float = 4.0
	match SurfaceBiomeCatalog.normalize_id(biome):
		SurfaceBiomeCatalog.TUNDRA:
			amp = 7.0
		SurfaceBiomeCatalog.DESERT:
			amp = 3.0
		SurfaceBiomeCatalog.SWAMP:
			amp = 2.5
		SurfaceBiomeCatalog.VOIDSCAR:
			amp = 5.5
		_:
			amp = 4.0
	var sy: int = surface_y + int(round(surf_n.get_noise_1d(float(x)) * amp))
	return clampi(sy, surface_y - 4, mini(surface_y + 8, maxi(8, height / 5)))


static func _base_tile(
	_x: int, y: int, surface: int, height: int, biome: String = SurfaceBiomeCatalog.FOREST
) -> int:
	## Solid strata only — connected caves come from CaveGenerator sparse carves.
	if y < surface:
		return WorldTiles.AIR
	if y == height - 1:
		## Bedrock floor: deepest stack tile (Core always below diggable stack).
		var layers := WorldTiles.active_strata_layers()
		var deep_id: String = layers[layers.size() - 1] if layers.size() > 0 else StrataLayerCatalog.STONE
		return StrataLayerCatalog.primary_tile(deep_id)
	var d: int = y - surface
	## Biome ground fills the whole topsoil span (top layer, then sub layer), then stone.
	var ground: Dictionary = SurfaceBiomeCatalog.ground_layers(biome)
	if not ground.is_empty():
		var end_d: int = topsoil_end(surface)
		if d <= end_d:
			var top_end: int = int(floor(float(end_d) * float(ground["top_frac"])))
			return int(ground["top"]) if d <= top_end else int(ground["sub"])
	return WorldTiles.stratum_for_y(y, surface)


## Deepest topsoil depth (d = y - surface): end of the dirt stratum.
static func topsoil_end(surface: int) -> int:
	var ends := StrataLayerCatalog.end_depths(
		WorldTiles.active_strata_layers(), WorldTiles.active_world_height(), surface
	)
	return int(ends[0])


static func _has(id: String) -> bool:
	var state := GameStateStore.get_state()
	return state != null and state.has_unlock(id)


static func _has_strata(id: String) -> bool:
	return StrataLayerCatalog.owns(WorldTiles.active_strata_layers(), id)


static func _apply_ores(
	map_seed: int,
	x: int,
	y: int,
	surface: int,
	height: int,
	atlas: int,
	dirt_ore_n: FastNoiseLite,
	stone_ore_n: FastNoiseLite
) -> int:
	if atlas == WorldTiles.AIR or atlas == WorldTiles.LAKE or atlas == WorldTiles.MAGMA_ROCK:
		return atlas
	var rich_mineral := _has(WorldUnlockCatalog.MINERAL)
	var rich_artifact := _has(WorldUnlockCatalog.ARTIFACT)
	var allow_crystal := _has(WorldUnlockCatalog.CRYSTAL_STRATA) or _has_strata(StrataLayerCatalog.CRYSTAL)
	var depth: int = y - surface
	var layer_id: String = WorldTiles.layer_id_for_cell_y(y, surface)
	var band: int = int(WorldTiles.depth_band_for_cell_y(y, surface))

	## Dirt / topsoil (H0): always scarce MINERAL + rarer ARTIFACT.
	## Prestige mineral/artifact unlocks only densify (bible: topsoil Always).
	if (
		layer_id == StrataLayerCatalog.DIRT
		or band == int(WorldTiles.DepthBand.DIRT)
		or atlas == WorldTiles.DIRT
		or atlas == WorldTiles.GRASS
		or atlas == WorldTiles.SAND
		or atlas == WorldTiles.SNOW
		or atlas == WorldTiles.ASH
		or atlas == WorldTiles.MUD
		or atlas == WorldTiles.VOID_SOIL
	):
		if depth < 2:
			return atlas
		var step: int = 7 if (rich_mineral or rich_artifact) else 12
		var chance: float = 0.38 if (rich_mineral or rich_artifact) else 0.14
		var noise_min: float = -0.15 if (rich_mineral or rich_artifact) else 0.08
		var fill: float = 0.72 if (rich_mineral or rich_artifact) else 0.28
		var art_p: float = 0.48 if rich_artifact else 0.16
		if _in_cluster(map_seed, x, y, step, chance, 4011):
			var n: float = dirt_ore_n.get_noise_2d(float(x), float(y))
			if n > noise_min and _cell_roll(map_seed, x, y, 9001) < fill:
				if _cell_roll(map_seed, x, y, 9004) < art_p:
					return WorldTiles.ARTIFACT
				return WorldTiles.MINERAL
		return atlas

	## Stone layer: mineral veins stay prestige-gated (Stone Shelf economy).
	if (
		layer_id == StrataLayerCatalog.STONE
		or layer_id == StrataLayerCatalog.IRON
		or atlas == WorldTiles.STONE
		or atlas == WorldTiles.SANDSTONE
		or atlas == WorldTiles.IRON_ROCK
		or atlas == WorldTiles.PRISM_CRUST
	):
		if rich_mineral and _in_cluster(map_seed, x, y, 11, 0.24, 5023):
			var sn: float = stone_ore_n.get_noise_2d(float(x), float(y))
			if sn > 0.12 and _cell_roll(map_seed, x, y, 9002) < 0.42:
				return WorldTiles.MINERAL
		return atlas

	## Prestige pool bands: sparse crystal / void accents without reshuffling stack order.
	if layer_id == StrataLayerCatalog.CRYSTAL or layer_id == StrataLayerCatalog.DIAMOND or atlas == WorldTiles.CRYSTAL or atlas == WorldTiles.DIAMOND:
		var allow_void := _has(WorldUnlockCatalog.VOID_STRATUM)
		if allow_void and y >= int(float(height) * 0.90):
			if _in_cluster(map_seed, x, y, 12, 0.22, 8053):
				if _cell_roll(map_seed, x, y, 9006) < 0.55:
					return WorldTiles.VOID
		if allow_crystal and layer_id == StrataLayerCatalog.CRYSTAL and _in_cluster(map_seed, x, y, 16, 0.18, 7041):
			if _cell_roll(map_seed, x, y, 9005) < 0.35:
				return WorldTiles.CRYSTAL
		return atlas

	## Ancient Ruins: artifact pockets through the deep-stone band.
	if layer_id == StrataLayerCatalog.TBA and _in_cluster(map_seed, x, y, 10, 0.30, 6091):
		if _cell_roll(map_seed, x, y, 9007) < 0.45:
			return WorldTiles.ARTIFACT

	if layer_id == StrataLayerCatalog.TBA or atlas == WorldTiles.DEEP_STONE or atlas == WorldTiles.SCRAP_SEAM:
		if allow_crystal and _in_cluster(map_seed, x, y, 14, 0.14, 6037):
			if _cell_roll(map_seed, x, y, 9003) < 0.35:
				return WorldTiles.CRYSTAL
	return atlas


## World-space cluster disks so neighboring chunks stitch to the same blobs.
static func _in_cluster(map_seed: int, x: int, y: int, step: int, chance: float, salt: int) -> bool:
	var gx0: int = int(floor(float(x) / float(step))) - 1
	var gy0: int = int(floor(float(y) / float(step))) - 1
	var radius: float = float(step) * 0.42
	for gy in range(gy0, gy0 + 3):
		for gx in range(gx0, gx0 + 3):
			var h: int = _hash3(map_seed, gx, gy, salt)
			var rng := RandomNumberGenerator.new()
			rng.seed = h if h != 0 else 1
			if rng.randf() > chance:
				continue
			var cx: float = float(gx * step) + rng.randf() * float(step)
			var cy: float = float(gy * step) + rng.randf() * float(step)
			var dx: float = float(x) - cx
			var dy: float = float(y) - cy
			if dx * dx + dy * dy <= radius * radius:
				return true
	return false


static func _cell_roll(map_seed: int, x: int, y: int, salt: int) -> float:
	var rng := RandomNumberGenerator.new()
	var h: int = _hash3(map_seed, x, y, salt)
	rng.seed = h if h != 0 else 1
	return rng.randf()


static func _hash3(a: int, b: int, c: int, d: int) -> int:
	var h: int = a
	h = (h * 31 + b) & 0x7fffffff
	h = (h * 31 + c) & 0x7fffffff
	h = (h * 31 + d) & 0x7fffffff
	return h if h != 0 else 1
