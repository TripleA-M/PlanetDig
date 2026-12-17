extends Node2D
## Dig cursor outline + block health bar for the selected tile.

@export var dig_system_path: NodePath
@export var valid_color: Color = ArtPalette.tone("gold", 2, 0.95)
@export var invalid_color: Color = ArtPalette.tone("red", 2, 0.55)
@export var hp_ok: Color = ArtPalette.tone("toxic", 2, 0.95)
@export var hp_mid: Color = ArtPalette.tone("gold", 2, 0.95)
@export var hp_low: Color = ArtPalette.tone("red", 2, 0.95)

var _dig: DigSystem
var _cell: Vector2i = Vector2i(-9999, -9999)
var _valid: bool = false
var _show: bool = false
var _pulse: float = 0.0


func _ready() -> void:
	z_index = 20
	if dig_system_path != NodePath(""):
		_dig = get_node_or_null(dig_system_path) as DigSystem
	if _dig == null:
		_dig = get_node_or_null("../DigSystem") as DigSystem
	if _dig == null:
		return
	if not _dig.target_changed.is_connected(_on_target_changed):
		_dig.target_changed.connect(_on_target_changed)
	if not _dig.cell_hp_changed.is_connected(_on_hp_changed):
		_dig.cell_hp_changed.connect(_on_hp_changed)
	if not _dig.chipped.is_connected(_on_chipped_pulse):
		_dig.chipped.connect(_on_chipped_pulse)


func _process(delta: float) -> void:
	if _pulse > 0.0:
		_pulse = maxf(_pulse - delta * 4.0, 0.0)
		queue_redraw()


func _on_target_changed(cell: Vector2i, valid: bool) -> void:
	_cell = cell
	_valid = valid
	_show = valid
	queue_redraw()


func _on_hp_changed(cell: Vector2i, _remaining: int, _max_hp: int) -> void:
	if cell == _cell:
		queue_redraw()


func _on_chipped_pulse(_cell_hit: Vector2i, _r: int, _m: int, _a: int) -> void:
	_pulse = 1.0
	queue_redraw()


func _draw() -> void:
	if not _show or _dig == null:
		return
	var layer := _dig.get_layer()
	if layer == null:
		return
	var local_center := to_local(_dig.cell_world_center(_cell))
	var half := float(GameStateStore.TILE_SIZE) * 0.5
	var pulse_pad := _pulse * 1.5
	var rect := Rect2(
		local_center - Vector2(half + pulse_pad, half + pulse_pad),
		Vector2((half + pulse_pad) * 2.0, (half + pulse_pad) * 2.0)
	)
	var color := valid_color if _valid else invalid_color
	draw_rect(rect, Color(color.r, color.g, color.b, color.a * 0.22), true)
	draw_rect(rect, color, false, 1.5)

	var max_hp := _dig.get_cell_max_hp(_cell)
	var hp := _dig.get_cell_hp(_cell)
	if hp < max_hp:
		var ratio := 1.0 - (float(hp) / float(maxi(max_hp, 1)))
		_draw_damage_cracks(local_center, half, ratio)

	_draw_health_bar(local_center, half, hp, max_hp)


func _draw_damage_cracks(center: Vector2, half: float, ratio: float) -> void:
	var segs: int = clampi(int(ceil(ratio * 4.0)), 1, 4)
	var col := Color(ArtPalette.OUTLINE, 0.75)
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(_cell.x * 73856093 + _cell.y * 19349663)
	for i in segs:
		var a := Vector2(rng.randf_range(-half + 2.0, half - 2.0), rng.randf_range(-half + 2.0, half - 2.0))
		var b := Vector2(rng.randf_range(-half + 2.0, half - 2.0), rng.randf_range(-half + 2.0, half - 2.0))
		draw_line(center + a, center + b, col, 1.15)


func _draw_health_bar(center: Vector2, half: float, hp: int, max_hp: int) -> void:
	max_hp = maxi(max_hp, 1)
	hp = clampi(hp, 0, max_hp)
	var bar_w := half * 2.0 - 2.0
	var bar_h := 3.0
	var top_left := Vector2(center.x - bar_w * 0.5, center.y - half - 6.0)
	draw_rect(Rect2(top_left - Vector2(1, 1), Vector2(bar_w + 2.0, bar_h + 2.0)), Color(ArtPalette.OUTLINE, 0.85), true)
	var fill_w := bar_w * (float(hp) / float(max_hp))
	var frac := float(hp) / float(max_hp)
	var fill_col := hp_ok
	if frac <= 0.34:
		fill_col = hp_low
	elif frac <= 0.67:
		fill_col = hp_mid
	if fill_w > 0.0:
		draw_rect(Rect2(top_left, Vector2(fill_w, bar_h)), fill_col, true)
	if max_hp > 1:
		for i in range(1, max_hp):
			var x := top_left.x + bar_w * (float(i) / float(max_hp))
			draw_line(Vector2(x, top_left.y), Vector2(x, top_left.y + bar_h), Color(ArtPalette.OUTLINE, 0.9), 1.0)
