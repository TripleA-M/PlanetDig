extends Node2D
## Chip shake + crack flash + debris burst when blocks take dig damage.
## Debris chunks bounce off solid ground; hard blocks throw sparks; every hit puffs pixel dust.
## Timing/intensity via FXLibrary (Phase 7); draw stays local. All particles are square pixels.

const SPARK_COLORS: Array[Color] = [Color(1.0, 0.97, 0.8), Color(1.0, 0.82, 0.4), Color(1.0, 0.6, 0.25)]
const MAX_PARTICLES := 220

@export var dig_system_path: NodePath

var _dig: DigSystem
var _world: Node
var _shake_cell: Vector2i = Vector2i(-9999, -9999)
var _shake_t: float = 0.0
var _crack_t: float = 0.0
var _crack_ratio: float = 0.0
var _flash_a: float = 0.35
var _debris: Array = []
var _sparks: Array = []
var _dust: Array = []


func _ready() -> void:
	z_index = 25
	set_process(false)
	if dig_system_path != NodePath(""):
		_dig = get_node_or_null(dig_system_path) as DigSystem
	if _dig == null:
		_dig = get_node_or_null("../DigSystem") as DigSystem
	if _dig == null:
		return
	_world = get_node_or_null("../World")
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
			d["vel"] = d["vel"] + Vector2(0.0, 420.0) * delta
			_move_bouncing(d, delta)
			if float(d["t"]) > 0.0:
				live.append(d)
		_debris = live
		dirty = true
	if not _sparks.is_empty():
		var live_s: Array = []
		for sp in _sparks:
			sp["t"] = float(sp["t"]) - delta
			sp["prev"] = sp["pos"]
			sp["vel"] = sp["vel"] * (1.0 - 3.0 * delta) + Vector2(0.0, 160.0) * delta
			sp["pos"] = sp["pos"] + sp["vel"] * delta
			if float(sp["t"]) > 0.0:
				live_s.append(sp)
		_sparks = live_s
		dirty = true
	if not _dust.is_empty():
		var live_d: Array = []
		for du in _dust:
			du["t"] = float(du["t"]) - delta
			du["vel"] = du["vel"] * (1.0 - 2.5 * delta) + Vector2(0.0, -6.0) * delta
			du["pos"] = du["pos"] + du["vel"] * delta
			if float(du["t"]) > 0.0:
				live_d.append(du)
		_dust = live_d
		dirty = true
	if dirty:
		queue_redraw()
	elif _shake_t <= 0.0 and _crack_t <= 0.0:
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
	_spawn_dust(cell, atlas_x, 2)
	if WorldTiles.dig_hardness(atlas_x) >= 1:
		_spawn_sparks(cell, 3 + WorldTiles.dig_hardness(atlas_x) * 2)
	queue_redraw()


func _on_dug(cell: Vector2i, ore: int, atlas_x: int) -> void:
	set_process(true)
	_shake_cell = cell
	_crack_t = 0.0
	var world_pos := _dig.cell_world_center(cell) if _dig != null else global_position
	var p: Dictionary = FXLibrary.block_break_feedback(self, world_pos, atlas_x, ore)
	_shake_t = float(p.get("shake_t", 0.08))
	_spawn_debris(cell, atlas_x, int(p.get("debris_count", 10)), float(p.get("debris_speed", 140.0)))
	_spawn_dust(cell, atlas_x, 5)
	if WorldTiles.dig_hardness(atlas_x) >= 1:
		_spawn_sparks(cell, 4 + WorldTiles.dig_hardness(atlas_x) * 3)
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


func particle_count() -> int:
	return _debris.size() + _sparks.size() + _dust.size()


## Sparks fly from the face of the block the drill hits (towards the robot).
func _spawn_sparks(cell: Vector2i, count: int) -> void:
	var i := FXLibrary.get_fx_intensity()
	if _dig == null or i <= 0.001 or particle_count() > MAX_PARTICLES:
		return
	var center := _dig.cell_world_center(cell)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var toward := (player.global_position - center).normalized() if player != null else Vector2.UP
	var half := float(GameStateStore.TILE_SIZE) * 0.5
	var origin := center + toward * half
	for k in int(round(float(count) * i)):
		var dir := toward.rotated(randf_range(-1.1, 1.1))
		var p := to_local(origin)
		_sparks.append({
			"pos": p, "prev": p,
			"vel": dir * randf_range(90.0, 200.0),
			"t": randf_range(0.12, 0.28),
			"color": SPARK_COLORS[randi() % SPARK_COLORS.size()],
		})


## Slow pixel dust drifting off the hit block, tinted by its material.
func _spawn_dust(cell: Vector2i, atlas_x: int, count: int) -> void:
	var i := FXLibrary.get_fx_intensity()
	if _dig == null or i <= 0.001 or particle_count() > MAX_PARTICLES:
		return
	var center := _dig.cell_world_center(cell)
	var col := WorldTiles.debris_color(atlas_x).lightened(0.25)
	for k in maxi(1, int(round(float(count) * i))):
		_dust.append({
			"pos": to_local(center) + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)),
			"vel": Vector2(randf_range(-14.0, 14.0), randf_range(-16.0, 2.0)),
			"t": randf_range(0.45, 0.8),
			"life": 0.8,
			"size": float(randi_range(1, 2)),
			"color": col,
		})


## Debris moves with gravity and bounces off solid cells (loses speed each bounce).
func _move_bouncing(d: Dictionary, delta: float) -> void:
	var pos: Vector2 = d["pos"]
	var vel: Vector2 = d["vel"]
	var next := pos + vel * delta
	if _dig != null and _solid_at(next):
		if not _solid_at(Vector2(next.x, pos.y)):
			vel.y = -vel.y * 0.35
			vel.x *= 0.7
		else:
			vel.x = -vel.x * 0.4
		next = pos
	d["pos"] = next
	d["vel"] = vel


func _solid_at(local_pos: Vector2) -> bool:
	if _world == null:
		return false
	var g: WorldGrid = _world.call("get_grid") as WorldGrid
	if g == null:
		return false
	var c := _dig.cell_at_world(to_global(local_pos))
	if not g.in_bounds_y(c.y):
		return false
	return g.get_effective_cell(c) != WorldGrid.EMPTY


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
		var p: Vector2 = (d["pos"] as Vector2).round()
		var si := maxf(1.0, roundf(s))
		draw_rect(Rect2(p - Vector2(si, si) * 0.5, Vector2(si, si)), c, true)
	for du in _dust:
		var dl: float = maxf(float(du.get("life", 0.8)), 0.001)
		var dc: Color = du["color"]
		dc.a = 0.45 * clampf(float(du["t"]) / dl, 0.0, 1.0)
		var ds: float = du["size"]
		draw_rect(Rect2((du["pos"] as Vector2).round(), Vector2(ds, ds)), dc, true)
	for sp in _sparks:
		var sc: Color = sp["color"]
		sc.a = clampf(float(sp["t"]) / 0.12, 0.0, 1.0)
		var a: Vector2 = (sp["prev"] as Vector2).round()
		var b: Vector2 = (sp["pos"] as Vector2).round()
		draw_rect(Rect2(b, Vector2.ONE), sc, true)
		if a.distance_to(b) >= 1.0:
			var mid := ((a + b) * 0.5).round()
			sc.a *= 0.6
			draw_rect(Rect2(mid, Vector2.ONE), sc, true)


func _draw_cracks(center: Vector2, half: float, ratio: float, color: Color) -> void:
	var segs: int = clampi(int(ceil(ratio * 4.0)), 1, 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(center.x * 13.0 + center.y * 29.0))
	for i in segs:
		var a := Vector2(rng.randf_range(-half + 2.0, half - 2.0), rng.randf_range(-half + 2.0, half - 2.0))
		var b := a + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
		draw_line(center + a, center + b, color, 1.0)
