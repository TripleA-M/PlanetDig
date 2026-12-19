extends RefCounted
class_name ChunkWorld
## Chunk-based seamless planet strip: seed regenerates base; sparse changes persist.

const EMPTY := -1
const CHUNK_SIZE := 16

var circumference: int = 512
var height: int = 384
var surface_y: int = 16
var map_seed: int = 0
## When true, _ensure_loaded reads/writes user://worlds/world_0/chunks/.
var disk_cache_enabled: bool = false

## Canonical chunk Vector2i -> PackedInt32Array (CHUNK_SIZE^2 atlases), only while loaded.
var _loaded: Dictionary = {}
## Canonical cell Vector2i -> atlas override (EMPTY = dug air). Never cleared on unload.
var changes: Dictionary = {}
## Virtual chunk coords currently painted on the TileMapLayer.
var _painted_virtual: Dictionary = {}
## Layer last painted; cells whose neighbours change are repainted (shaped edges follow digs).
var _layer: TileMapLayer
## Virtual cells waiting for an edge repaint (flushed once per frame, deferred).
var _dirty: Dictionary = {}


func setup(p_seed: int, p_circumference: int, p_height: int, p_surface_y: int) -> void:
	map_seed = p_seed
	circumference = maxi(CHUNK_SIZE, p_circumference)
	## Keep circumference on a chunk boundary for clean wrapping.
	circumference = maxi(CHUNK_SIZE, (circumference / CHUNK_SIZE) * CHUNK_SIZE)
	height = maxi(CHUNK_SIZE, p_height)
	height = maxi(CHUNK_SIZE, (height / CHUNK_SIZE) * CHUNK_SIZE)
	surface_y = p_surface_y
	_loaded.clear()
	changes.clear()
	_painted_virtual.clear()


func chunks_x() -> int:
	return maxi(1, circumference / CHUNK_SIZE)


func chunks_y() -> int:
	return maxi(1, height / CHUNK_SIZE)


func wrap_cell(cell: Vector2i) -> Vector2i:
	return Vector2i(posmod(cell.x, circumference), clampi(cell.y, 0, height - 1))


func cell_to_chunk(cell: Vector2i) -> Vector2i:
	var c := wrap_cell(cell)
	return Vector2i(int(floor(float(c.x) / float(CHUNK_SIZE))), int(floor(float(c.y) / float(CHUNK_SIZE))))


func virtual_cell_to_canonical_chunk(vcell: Vector2i) -> Vector2i:
	var cx: int = int(floor(float(vcell.x) / float(CHUNK_SIZE)))
	var cy: int = int(floor(float(vcell.y) / float(CHUNK_SIZE)))
	return Vector2i(posmod(cx, chunks_x()), clampi(cy, 0, chunks_y() - 1))


func get_base(cell: Vector2i) -> int:
	var c := wrap_cell(cell)
	if c.y < 0 or c.y >= height:
		return EMPTY
	var ch := cell_to_chunk(c)
	_ensure_loaded(ch)
	var data: PackedInt32Array = _loaded[ch]
	var lx: int = c.x - ch.x * CHUNK_SIZE
	var ly: int = c.y - ch.y * CHUNK_SIZE
	return int(data[ly * CHUNK_SIZE + lx])


func get_effective(cell: Vector2i) -> int:
	var c := wrap_cell(cell)
	if c.y < 0 or c.y >= height or circumference <= 0:
		return EMPTY
	if changes.has(c):
		return int(changes[c])
	return get_base(c)


func dig_out(cell: Vector2i) -> void:
	var c := wrap_cell(cell)
	if c.y < 0 or c.y >= height:
		return
	changes[c] = EMPTY
	_queue_repaint(cell)


func set_change(cell: Vector2i, atlas: int) -> void:
	var c := wrap_cell(cell)
	if c.y < 0 or c.y >= height:
		return
	changes[c] = atlas
	_queue_repaint(cell)


func erase_change_air(cell: Vector2i) -> void:
	set_change(cell, EMPTY)


func clear_all_loaded() -> void:
	_loaded.clear()
	_painted_virtual.clear()


## Estimated solid cells: samples chunks across the world and extrapolates. loaded_only
## samples just the chunks already in memory (no generation; the build log uses it).
func count_solid(loaded_only: bool = false) -> int:
	var sample_solid: int = 0
	var sample_cells: int = 0
	var picks: Array[Vector2i] = []
	if loaded_only:
		for ch in _loaded:
			picks.append(ch)
	else:
		var cx_step: int = maxi(1, chunks_x() / 8)
		var cy_step: int = maxi(1, chunks_y() / 6)
		for cy in range(0, chunks_y(), cy_step):
			for cx in range(0, chunks_x(), cx_step):
				picks.append(Vector2i(cx, cy))
	for ch in picks:
		_ensure_loaded(ch)
		var data: PackedInt32Array = _loaded[ch]
		for i in data.size():
			var lx: int = i % CHUNK_SIZE
			var ly: int = int(i / CHUNK_SIZE)
			var cell := Vector2i(ch.x * CHUNK_SIZE + lx, ch.y * CHUNK_SIZE + ly)
			var a: int = get_effective(cell)
			sample_cells += 1
			if a != EMPTY and WorldTiles.is_solid(a):
				sample_solid += 1
	if sample_cells <= 0:
		return 0
	var total_cells: int = circumference * height
	return int(round(float(sample_solid) / float(sample_cells) * float(total_cells)))


func find_atlas(atlas_x: int) -> Vector2i:
	for key in changes.keys():
		if int(changes[key]) == atlas_x:
			return key as Vector2i
	var spawn := Vector2i(circumference / 2, surface_y)
	return find_atlas_near(atlas_x, spawn, maxi(8, chunks_x() / 2))


func find_atlas_near(atlas_x: int, around_virtual: Vector2i, radius_chunks: int = 6) -> Vector2i:
	var origin := virtual_cell_to_canonical_chunk(around_virtual)
	for dy in range(-radius_chunks, radius_chunks + 1):
		for dx in range(-radius_chunks, radius_chunks + 1):
			var ch := Vector2i(posmod(origin.x + dx, chunks_x()), origin.y + dy)
			if ch.y < 0 or ch.y >= chunks_y():
				continue
			_ensure_loaded(ch)
			var data: PackedInt32Array = _loaded[ch]
			for i in data.size():
				var lx: int = i % CHUNK_SIZE
				var ly: int = int(i / CHUNK_SIZE)
				var cell := Vector2i(ch.x * CHUNK_SIZE + lx, ch.y * CHUNK_SIZE + ly)
				if get_effective(cell) == atlas_x:
					return cell
	return Vector2i(-1, -1)


func sync_camera(layer: TileMapLayer, cam_center: Vector2, zoom: Vector2, vp_size: Vector2, margin_chunks: int = 2) -> void:
	var tile: float = float(GameStateStore.TILE_SIZE)
	var half: Vector2 = (vp_size / zoom) * 0.5
	var top_left: Vector2 = cam_center - half
	var bottom_right: Vector2 = cam_center + half
	var vx0: int = int(floor(top_left.x / tile)) - margin_chunks * CHUNK_SIZE
	var vy0: int = int(floor(top_left.y / tile)) - margin_chunks * CHUNK_SIZE
	var vx1: int = int(floor(bottom_right.x / tile)) + margin_chunks * CHUNK_SIZE
	var vy1: int = int(floor(bottom_right.y / tile)) + margin_chunks * CHUNK_SIZE
	vy0 = clampi(vy0, 0, height - 1)
	vy1 = clampi(vy1, 0, height - 1)

	var vcx0: int = int(floor(float(vx0) / float(CHUNK_SIZE)))
	var vcy0: int = int(floor(float(vy0) / float(CHUNK_SIZE)))
	var vcx1: int = int(floor(float(vx1) / float(CHUNK_SIZE)))
	var vcy1: int = int(floor(float(vy1) / float(CHUNK_SIZE)))

	var needed: Dictionary = {}
	## Load the whole window first so edge masks on chunk borders see their neighbours.
	for vcy in range(vcy0, vcy1 + 1):
		if vcy < 0 or vcy >= chunks_y():
			continue
		for vcx in range(vcx0, vcx1 + 1):
			_ensure_loaded(Vector2i(posmod(vcx, chunks_x()), vcy))
	for vcy in range(vcy0, vcy1 + 1):
		if vcy < 0 or vcy >= chunks_y():
			continue
		for vcx in range(vcx0, vcx1 + 1):
			var vch := Vector2i(vcx, vcy)
			needed[vch] = true
			_paint_virtual_chunk(layer, vch)

	var to_drop: Array = []
	for vch in _painted_virtual.keys():
		if not needed.has(vch):
			_erase_virtual_chunk(layer, vch)
			to_drop.append(vch)
	for vch in to_drop:
		_painted_virtual.erase(vch)

	var keep_canon: Dictionary = {}
	for vch in _painted_virtual.keys():
		var cc := Vector2i(posmod(vch.x, chunks_x()), vch.y)
		keep_canon[cc] = true
	var drop_data: Array = []
	for ch in _loaded.keys():
		if not keep_canon.has(ch):
			drop_data.append(ch)
	for ch in drop_data:
		_loaded.erase(ch)


func ensure_virtual_window(layer: TileMapLayer, vx0: int, vy0: int, vx1: int, vy1: int) -> void:
	vy0 = clampi(vy0, 0, height - 1)
	vy1 = clampi(vy1, 0, height - 1)
	var vcx0: int = int(floor(float(vx0) / float(CHUNK_SIZE)))
	var vcy0: int = int(floor(float(vy0) / float(CHUNK_SIZE)))
	var vcx1: int = int(floor(float(vx1) / float(CHUNK_SIZE)))
	var vcy1: int = int(floor(float(vy1) / float(CHUNK_SIZE)))
	var needed: Dictionary = {}
	## Load the whole window first so edge masks on chunk borders see their neighbours.
	for vcy in range(vcy0, vcy1 + 1):
		if vcy < 0 or vcy >= chunks_y():
			continue
		for vcx in range(vcx0, vcx1 + 1):
			_ensure_loaded(Vector2i(posmod(vcx, chunks_x()), vcy))
	for vcy in range(vcy0, vcy1 + 1):
		if vcy < 0 or vcy >= chunks_y():
			continue
		for vcx in range(vcx0, vcx1 + 1):
			var vch := Vector2i(vcx, vcy)
			needed[vch] = true
			_paint_virtual_chunk(layer, vch)
	## Keep previous painted chunks that still overlap; drop the rest.
	var to_drop: Array = []
	for vch in _painted_virtual.keys():
		if not needed.has(vch):
			_erase_virtual_chunk(layer, vch)
			to_drop.append(vch)
	for vch in to_drop:
		_painted_virtual.erase(vch)
	var keep_canon: Dictionary = {}
	for vch in _painted_virtual.keys():
		keep_canon[Vector2i(posmod(vch.x, chunks_x()), vch.y)] = true
	var drop_data: Array = []
	for ch in _loaded.keys():
		if not keep_canon.has(ch):
			drop_data.append(ch)
	for ch in drop_data:
		_loaded.erase(ch)


func prefetch_chunk(ch: Vector2i) -> void:
	_ensure_loaded(ch)


func _ensure_loaded(ch: Vector2i) -> void:
	ch = Vector2i(posmod(ch.x, chunks_x()), clampi(ch.y, 0, chunks_y() - 1))
	if _loaded.has(ch):
		return
	if disk_cache_enabled:
		var cached := ChunkCache.load_chunk(ch)
		if not cached.is_empty():
			_loaded[ch] = cached
			return
	var data := ChunkGenerator.generate(map_seed, ch, circumference, height, surface_y)
	_loaded[ch] = data
	if disk_cache_enabled and not data.is_empty():
		ChunkCache.save_chunk(ch, data)


## Sides of a (virtual) cell that border air: picks the shaped-edge tile row.
## Neighbours in chunks that are not loaded count as solid (no extra chunk generation;
## the paint window has off-screen margin chunks, so visible edges are always right).
func edge_mask(vcell: Vector2i) -> int:
	return WorldTiles.edge_mask_from(
		_peek(vcell + Vector2i(0, -1)), _peek(vcell + Vector2i(1, 0)),
		_peek(vcell + Vector2i(0, 1)), _peek(vcell + Vector2i(-1, 0)))


func _peek(cell: Vector2i) -> int:
	if cell.y < 0 or cell.y >= height:
		return EMPTY
	var c := wrap_cell(cell)
	if changes.has(c):
		return int(changes[c])
	var ch := cell_to_chunk(c)
	if not _loaded.has(ch):
		return 0
	var data: PackedInt32Array = _loaded[ch]
	return int(data[(c.y - ch.y * CHUNK_SIZE) * CHUNK_SIZE + (c.x - ch.x * CHUNK_SIZE)])


func _queue_repaint(vcell: Vector2i) -> void:
	if _layer == null:
		return
	if _dirty.is_empty():
		_flush_repaint.call_deferred()
	for off in [Vector2i.ZERO, Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		_dirty[vcell + off] = true


func _flush_repaint() -> void:
	if _layer == null or not is_instance_valid(_layer):
		_dirty.clear()
		return
	for vcell in _dirty.keys():
		var vch := Vector2i(floori(float(vcell.x) / CHUNK_SIZE), floori(float(vcell.y) / CHUNK_SIZE))
		if not _painted_virtual.has(vch):
			continue
		var atlas := get_effective(vcell)
		if atlas == EMPTY or atlas == WorldTiles.AIR:
			_layer.erase_cell(vcell)
		else:
			_layer.set_cell(vcell, WorldTiles.paint_source_id(atlas),
				WorldTiles.paint_coords(atlas, wrap_cell(vcell), edge_mask(vcell)))
	_dirty.clear()


func _paint_virtual_chunk(layer: TileMapLayer, vch: Vector2i) -> void:
	_layer = layer
	if vch.y < 0 or vch.y >= chunks_y():
		return
	var cc := Vector2i(posmod(vch.x, chunks_x()), vch.y)
	_ensure_loaded(cc)
	var data: PackedInt32Array = _loaded[cc]
	var base_x: int = vch.x * CHUNK_SIZE
	var base_y: int = vch.y * CHUNK_SIZE
	for ly in CHUNK_SIZE:
		for lx in CHUNK_SIZE:
			var atlas: int = int(data[ly * CHUNK_SIZE + lx])
			var canon := Vector2i(cc.x * CHUNK_SIZE + lx, cc.y * CHUNK_SIZE + ly)
			if changes.has(canon):
				atlas = int(changes[canon])
			var vcell := Vector2i(base_x + lx, base_y + ly)
			if atlas == EMPTY or atlas == WorldTiles.AIR:
				layer.erase_cell(vcell)
			else:
				layer.set_cell(
					vcell,
					WorldTiles.paint_source_id(atlas),
					WorldTiles.paint_coords(atlas, canon, edge_mask(vcell))
				)
	_painted_virtual[vch] = true


func _erase_virtual_chunk(layer: TileMapLayer, vch: Vector2i) -> void:
	var base_x: int = vch.x * CHUNK_SIZE
	var base_y: int = vch.y * CHUNK_SIZE
	for ly in CHUNK_SIZE:
		for lx in CHUNK_SIZE:
			layer.erase_cell(Vector2i(base_x + lx, base_y + ly))
