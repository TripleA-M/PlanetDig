extends Node2D
## Chip shake + crack flash + debris burst when blocks take dig damage.
## Timing/intensity via FXLibrary (Phase 7); draw stays local.

@export var dig_system_path: NodePath

var _dig: DigSystem
var _shake_cell: Vector2i = Vector2i(-9999, -9999)
var _shake_t: float = 0.0
var _crack_t: float = 0.0
var _crack_ratio: float = 0.0
var _flash_a: float = 0.35
var _debris: Array = []


func _ready() -> void:
	z_index = 25
	set_process(false)
	if dig_system_path != NodePath(""):
		_dig = get_node_or_null(dig_system_path) as DigSystem
	if _dig == null:
		_dig = get_node_or_null("../DigSystem") as DigSystem
	if _dig == null:
		return
	if not _dig.chipped.is_connected(_on_chipped):
		_dig.chipped.connect(_on_chipped)
	if not _dig.dug.is_connected(_on_dug):
		_dig.dug.connect(_on_dug)
	var fall := get_node_or_null("../FallingBlockSystem")
	if fall != null:
		fall.connect("block_landed", _on_block_landed)


func _on_block_landed(cell: Vector2i, atlas_x: int) -> void:
	set_process(true)
	_spawn_debris(cell, atlas_x, 6, 55.0)


func _process(delta: float) -> void:
	var dirty := false
	if _shake_t > 0.0:
		_shake_t = maxf(_shake_t - delta, 0.0)
		dirty = true
	if _crack_t > 0.0:
		_crack_t = maxf(_crack_t - delta, 0.0)
		dirty = true
	if not _debris.is_empty():
		var live: Array = []
		for d in _debris:
			d["t"] = float(d["t"]) - delta
			d["pos"] = d["pos"] + d["vel"] * delta
			d["vel"] = d["vel"] + Vector2(0.0, 420.0) * delta
			if float(d["t"]) > 0.0:
				live.append(d)
		_debris = live
		dirty = true
	if dirty:
		queue_redraw()
	elif _shake_t <= 0.0 and _crack_t <= 0.0 and _debris.is_empty():
		set_process(false)


func _on_chipped(cell: Vector2i, remaining: int, max_hp: int, atlas_x: int) -> void:
	set_process(true)
	_shake_cell = cell
	var crack_ratio := 1.0 - (float(remaining) / float(maxi(max_hp, 1)))
	var world_pos := _dig.cell_world_center(cell) if _dig != null else global_position
	var p: Dictionary = FXLibrary.dig_hit_feedback(self, world_pos, atlas_x, crack_ratio)
	_shake_t = float(p.get("shake_t", 0.12))
	_crack_t = float(p.get("crack_t", 0.22))
	_crack_ratio = float(p.get("crack_ratio", crack_ratio))
	_flash_a = float(p.get("flash_a", 0.35))
	_spawn_debris(cell, atlas_x, int(p.get("debris_count", 4)), float(p.get("debris_speed", 70.0)))
	queue_redraw()


func _on_dug(cell: Vector2i, ore: int, atlas_x: int) -> void:
	set_process(true)
	_shake_cell = cell
	_crack_t = 0.0
	var world_pos := _dig.cell_world_center(cell) if _dig != null else global_position
	var p: Dictionary = FXLibrary.block_break_feedback(self, world_pos, atlas_x, ore)
	_shake_t = float(p.get("shake_t", 0.08))
	_spawn_debris(cell, atlas_x, int(p.get("debris_count", 10)), float(p.get("debris_speed", 140.0)))
	queue_redraw()


func _spawn_debris(cell: Vector2i, atlas_x: int, count: int, speed: float) -> void:
	if _dig == null:
		return
	var center := _dig.cell_world_center(cell)
	var color := WorldTiles.debris_color(atlas_x)
	for i in count:
		var ang := randf() * TAU
		var spd := speed * randf_range(0.45, 1.15)
		_debris.append({
			"pos": to_local(center) + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0)),
			"vel": Vector2(cos(ang), sin(ang) - 0.35) * spd,
			"t": randf_range(0.28, 0.5),
			"life": 0.4,
			"size": randf_range(1.5, 3.2),
			"color": color,
		})


func _draw() -> void:
	if _dig != null and (_shake_t > 0.0 or _crack_t > 0.0) and _shake_cell.x > -9000:
		var center := to_local(_dig.cell_world_center(_shake_cell))
		if _shake_t > 0.0:
			center += Vector2(randf_range(-1.6, 1.6), randf_range(-1.2, 1.2))
		var half := float(GameStateStore.TILE_SIZE) * 0.5
		var rect := Rect2(center - Vector2(half, half), Vector2(half * 2.0, half * 2.0))
		if _crack_t > 0.0:
			var life := maxf(_crack_t, 0.001)
			var flash := Color(ArtPalette.light("brass"), _flash_a * clampf(life / 0.22, 0.0, 1.0))
			draw_rect(rect, flash, true)
			_draw_cracks(center, half, _crack_ratio, Color(ArtPalette.OUTLINE, 0.85))
	for d in _debris:
		var life: float = maxf(float(d.get("life", 0.4)), 0.001)
		var a: float = clampf(float(d["t"]) / life, 0.0, 1.0)
		var c: Color = d["color"]
		c.a = a
		var s: float = float(d["size"])
		var p: Vector2 = d["pos"]
		draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), c, true)


func _draw_cracks(center: Vector2, half: float, ratio: float, color: Color) -> void:
	var segs: int = clampi(int(ceil(ratio * 4.0)), 1, 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(center.x * 13.0 + center.y * 29.0))
	for i in segs:
		var a := Vector2(rng.randf_range(-half + 2.0, half - 2.0), rng.randf_range(-half + 2.0, half - 2.0))
		var b := a + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
		draw_line(center + a, center + b, color, 1.0)
