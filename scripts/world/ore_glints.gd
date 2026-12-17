extends Node2D
class_name OreGlints
## Per-frame twinkles on valuable tiles; TerrainDecor feeds the visible list on each redraw.

var _cells: Array[Vector2] = []
var _colors: Array[Color] = []
var _t: float = 0.0


func _ready() -> void:
	use_parent_material = true
	z_index = 1


func set_cells(cells: Array[Vector2], colors: Array[Color]) -> void:
	_cells = cells
	_colors = colors


func _process(delta: float) -> void:
	_t += delta
	if not _cells.is_empty():
		queue_redraw()


func _draw() -> void:
	for i in _cells.size():
		var c: Vector2 = _cells[i]
		var seed_v := TerrainLook.hash2(int(c.x), int(c.y))
		## Each ore cell sparkles briefly every ~2.5 s at its own phase.
		var phase := fposmod(_t * 0.4 + seed_v, 1.0)
		if phase > 0.18:
			continue
		var k := sin(phase / 0.18 * PI)
		var off := Vector2(floorf(seed_v * 11.0) - 5.0, floorf(fposmod(seed_v * 53.0, 1.0) * 11.0) - 5.0)
		var p := (c + off).floor()
		var col: Color = _colors[i]
		col.a = k
		var arm := 1.0 + roundf(k * 2.0)
		draw_rect(Rect2(p - Vector2(arm, 0), Vector2(arm * 2.0 + 1.0, 1.0)), col)
		draw_rect(Rect2(p - Vector2(0, arm), Vector2(1.0, arm * 2.0 + 1.0)), col)
		draw_rect(Rect2(p, Vector2(1, 1)), Color(1, 1, 1, k))
