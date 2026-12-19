extends RefCounted
class_name CavePlan
## Result of the cave pipeline: mask, graph, markers, debug metadata.


enum NodeType {
	ENTRANCE,
	TUNNEL,
	SMALL_ROOM,
	MEDIUM_ROOM,
	LARGE_CHAMBER,
	DEAD_END,
	TREASURE_ROOM,
}

var width: int = 0
var height: int = 0
var map_seed: int = 0
## Local surface baseline for band checks (stone / deep only).
var surface_base: int = WorldTiles.SURFACE_Y
## Per-column surface cache for allows_cave_at (filled lazily).
var _surface_cache: PackedInt32Array = PackedInt32Array()
## 1 = carve to air.
var mask: PackedByteArray = PackedByteArray()
## 1 = must stay open after smoothing.
var skeleton: PackedByteArray = PackedByteArray()
## Node dicts: id, cell (Vector2i), type (NodeType), system (int), depth (int), major (bool)
var nodes: Array = []
## Edge dicts: a (int), b (int), shaft (bool)
var edges: Array = []
## Spawn markers: {cell, kind, depth}
var spawn_markers: Array = []
## Flood region ids per cell (-1 solid/empty outside); for debug.
var region_ids: PackedInt32Array = PackedInt32Array()
var entrance_cell: Vector2i = Vector2i(-1, -1)
var deepest_cell: Vector2i = Vector2i(-1, -1)
var starter_system: int = 0
var valid: bool = false
var used_fallback: bool = false
var attempts: int = 0
var carved_count: int = 0


func index(x: int, y: int) -> int:
	return y * width + posmod(x, width)


func in_bounds_y(y: int) -> bool:
	return y >= 0 and y < height


func is_open(x: int, y: int) -> bool:
	if not in_bounds_y(y) or width <= 0:
		return false
	return mask[index(x, y)] != 0


func set_open(x: int, y: int, open: bool = true) -> void:
	if not in_bounds_y(y) or width <= 0:
		return
	## Caves only exist in stone + deep-stone bands.
	if open and not allows_cave_at(x, y):
		return
	mask[index(x, y)] = 1 if open else 0


func is_skeleton(x: int, y: int) -> bool:
	if not in_bounds_y(y) or width <= 0 or skeleton.is_empty():
		return false
	return skeleton[index(x, y)] != 0


func set_skeleton(x: int, y: int, on: bool = true) -> void:
	if not in_bounds_y(y) or width <= 0:
		return
	if on and not allows_cave_at(x, y):
		return
	if skeleton.size() != width * height:
		skeleton.resize(width * height)
		skeleton.fill(0)
	skeleton[index(x, y)] = 1 if on else 0


func _ensure_surface_cache() -> void:
	if _surface_cache.size() == width and width > 0:
		return
	_surface_cache.resize(width)
	for x in width:
		_surface_cache[x] = ChunkGenerator.surface_at(map_seed, x, surface_base, height)


func surface_at_x(x: int) -> int:
	_ensure_surface_cache()
	return _surface_cache[posmod(x, width)]


## Stone + prestige deep-mapped layers (not dirt, not crystal/diamond).
func allows_cave_at(x: int, y: int) -> bool:
	if not in_bounds_y(y) or width <= 0:
		return false
	var surface: int = surface_at_x(x)
	var layer_id: String = WorldTiles.layer_id_for_cell_y(y, surface)
	return StrataLayerCatalog.allows_caves(layer_id)


static func cave_band_y_min(surface: int) -> int:
	## First cell after dirt band in the active stack.
	var layers := WorldTiles.active_strata_layers()
	var ends := StrataLayerCatalog.end_depths(layers, WorldTiles.active_world_height(), surface)
	if layers.is_empty() or ends.is_empty():
		return surface + WorldTiles.BAND_DIRT_END + 1
	## Dirt is always index 0; stone starts after dirt end.
	return surface + int(ends[0]) + 1


static func cave_band_y_max(surface: int, world_height: int) -> int:
	## Lowest cave-allowed layer end (skip crystal/diamond if deepest).
	var layers := WorldTiles.active_strata_layers()
	var ends := StrataLayerCatalog.end_depths(layers, world_height, surface)
	var max_end: int = WorldTiles.BAND_STONE_END
	for i in layers.size():
		if StrataLayerCatalog.allows_caves(layers[i]):
			max_end = int(ends[i])
	return mini(world_height - 5, surface + max_end)


func clamp_to_cave_band(x: int, y: int) -> int:
	var surface: int = surface_at_x(x)
	return clampi(y, cave_band_y_min(surface), cave_band_y_max(surface, height))


func strip_outside_cave_bands() -> void:
	## Clear any open/skeleton cells that escaped into dirt or crystal.
	_ensure_surface_cache()
	## Band limits depend only on the column surface; a few surfaces repeat across hundreds
	## of columns, so work each out once (this ran several times per planet build).
	var bands := {}
	for x in width:
		var surface: int = _surface_cache[x]
		var band: Vector2i = bands.get(surface, Vector2i(-1, -1))
		if band.x < 0:
			band = Vector2i(cave_band_y_min(surface), cave_band_y_max(surface, height))
			bands[surface] = band
		var y0: int = band.x
		var y1: int = band.y
		for y in height:
			if y >= y0 and y <= y1:
				continue
			var idx: int = index(x, y)
			mask[idx] = 0
			if not skeleton.is_empty():
				skeleton[idx] = 0


func allocate(w: int, h: int) -> void:
	width = w
	height = h
	mask.resize(w * h)
	mask.fill(0)
	skeleton.resize(w * h)
	skeleton.fill(0)
	region_ids.resize(w * h)
	region_ids.fill(-1)
	_surface_cache = PackedInt32Array()
	nodes.clear()
	edges.clear()
	spawn_markers.clear()
	valid = false
	used_fallback = false
	carved_count = 0


func count_open() -> int:
	var n := 0
	for i in mask.size():
		if mask[i] != 0:
			n += 1
	return n


func node_by_id(id: int) -> Dictionary:
	for n in nodes:
		if int(n.get("id", -1)) == id:
			return n
	return {}


static func is_major_type(t: int) -> bool:
	return (
		t == NodeType.SMALL_ROOM
		or t == NodeType.MEDIUM_ROOM
		or t == NodeType.LARGE_CHAMBER
		or t == NodeType.TREASURE_ROOM
		or t == NodeType.ENTRANCE
	)
