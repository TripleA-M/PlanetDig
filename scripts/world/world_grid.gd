extends RefCounted
class_name WorldGrid
## Compatibility facade over ChunkWorld (seeded chunks + sparse gameplay changes).

const EMPTY := -1

var chunks: ChunkWorld


func _init() -> void:
	chunks = ChunkWorld.new()


var width: int:
	get:
		return chunks.circumference if chunks != null else 0

var height: int:
	get:
		return chunks.height if chunks != null else 0

## Alias used by older dig/harness code.
var dig_overrides: Dictionary:
	get:
		return chunks.changes if chunks != null else {}


func setup(w: int, h: int, _fill_atlas: int = EMPTY) -> void:
	## Size only — seed applied via WorldGenerator / TileWorld.regenerate.
	if chunks == null:
		chunks = ChunkWorld.new()
	chunks.setup(chunks.map_seed, w, h, chunks.surface_y)


func bind_chunks(world: ChunkWorld) -> void:
	chunks = world


func in_bounds_y(y: int) -> bool:
	return y >= 0 and y < height


func canonical_cell(cell: Vector2i) -> Vector2i:
	if width <= 0:
		return cell
	return Vector2i(posmod(cell.x, width), clampi(cell.y, 0, maxi(0, height - 1)))


func get_atlas(x: int, y: int) -> int:
	return chunks.get_base(Vector2i(x, y))


func get_atlas_cell(cell: Vector2i) -> int:
	return get_atlas(cell.x, cell.y)


func get_effective(x: int, y: int) -> int:
	return chunks.get_effective(Vector2i(x, y))


func get_effective_cell(cell: Vector2i) -> int:
	return chunks.get_effective(cell)


func set_atlas(x: int, y: int, atlas_x: int) -> void:
	## Persist as a change (base terrain is regenerated from seed).
	chunks.set_change(Vector2i(x, y), atlas_x)


func set_atlas_cell(cell: Vector2i, atlas_x: int) -> void:
	set_atlas(cell.x, cell.y, atlas_x)


func erase(x: int, y: int) -> void:
	chunks.erase_change_air(Vector2i(x, y))


func erase_cell(cell: Vector2i) -> void:
	erase(cell.x, cell.y)


func set_override(cell: Vector2i, atlas_x: int) -> void:
	chunks.set_change(cell, atlas_x)


func dig_out(cell: Vector2i) -> void:
	chunks.dig_out(cell)


func is_empty(x: int, y: int) -> bool:
	return get_effective(x, y) == EMPTY


func count_solid(loaded_only: bool = false) -> int:
	return chunks.count_solid(loaded_only)


func find_atlas(atlas_x: int) -> Vector2i:
	return chunks.find_atlas(atlas_x)


func paint_virtual_to_layer(layer: TileMapLayer, vx0: int, y0: int, vx1: int, y1: int) -> void:
	chunks.ensure_virtual_window(layer, vx0, y0, vx1, y1)
