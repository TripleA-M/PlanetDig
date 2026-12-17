extends Node2D
class_name SurfacePrecip
## World-space rain: droplets fall from above the camera and stop on the first solid tile.
## Prefer this over full-screen WeatherFX rain for readable surface weather.


@export var world_path: NodePath = NodePath("../World")
@export var drop_count: int = 80
@export var fall_speed_min: float = 220.0
@export var fall_speed_max: float = 360.0
@export var wind: float = 42.0
@export var drop_length: float = 10.0
@export var color: Color = Color(0.36, 0.52, 0.82, 0.8)

## Rain pixel size; matches WeatherFX.default_pixel_size.
const PX := 2.0

var _active: bool = false
var _look: Dictionary = {}
var _wind_now: float = 42.0
var _intensity: float = 1.0
var _world: Node
var _ground: TileMapLayer
var _drops: Array[Dictionary] = []


func _ready() -> void:
	z_index = 25
	z_as_relative = false
	_resolve_world()
	_ensure_pool()
	set_process(false)
	visible = false


func set_raining(on: bool, intensity: float = 1.0) -> void:
	var next_i := clampf(intensity, 0.15, 1.5)
	var want := on and next_i > 0.05
	var was_active := _active
	_intensity = next_i
	_active = want
	visible = _active
	set_process(_active)
	if _active:
		_resolve_world()
		_ensure_pool()
		## Only scatter drops when rain starts — density tweaks must not restart the storm.
		if not was_active:
			_respawn_all()
	queue_redraw()


## WeatherVariants look: wind eases over, drop speed and length change as drops respawn.
func set_variant(look: Dictionary) -> void:
	_look = look
	if _active:
		_ensure_pool()
	else:
		_wind_now = wind * float(look.get("wind", 1.0))


## Soft intensity change while already raining (no drop respawn).
func set_intensity(intensity: float) -> void:
	_intensity = clampf(intensity, 0.15, 1.5)
	if _active:
		_ensure_pool()
	queue_redraw()


func is_raining() -> bool:
	return _active


func _resolve_world() -> void:
	if _world != null and is_instance_valid(_world):
		if _ground == null or not is_instance_valid(_ground):
			if _world.has_method("get_ground"):
				_ground = _world.call("get_ground") as TileMapLayer
		return
	_world = get_node_or_null(world_path)
	if _world == null:
		_world = get_tree().get_first_node_in_group("tile_world")
	if _world != null and _world.has_method("get_ground"):
		_ground = _world.call("get_ground") as TileMapLayer


func _ensure_pool() -> void:
	var want := maxi(14, int(round(float(drop_count) * _intensity * float(_look.get("density", 1.0)))))
	while _drops.size() < want:
		var drop := _make_drop()
		## A drop added mid-storm starts above the view, not at the world origin.
		if _active and is_inside_tree():
			_respawn_drop(drop, _view_rect(), true)
		_drops.append(drop)
	while _drops.size() > want:
		_drops.pop_back()


func _make_drop() -> Dictionary:
	return {
		"pos": Vector2.ZERO,
		"vy": fall_speed_min,
		"len": drop_length,
		"splash": 0.0,
	}


func _respawn_all() -> void:
	var rect := _view_rect()
	for i in _drops.size():
		_respawn_drop(_drops[i], rect, true)


func _view_rect() -> Rect2:
	var cam := get_viewport().get_camera_2d()
	var vp := get_viewport_rect().size
	if cam == null:
		return Rect2(global_position - vp * 0.5, vp)
	var center := cam.get_screen_center_position()
	var half := vp * 0.5 / cam.zoom
	return Rect2(center - half, half * 2.0)


func _respawn_drop(d: Dictionary, rect: Rect2, scatter: bool) -> void:
	var margin := 24.0
	d["pos"] = Vector2(
		rect.position.x - margin + randf() * (rect.size.x + margin * 2.0),
		rect.position.y - margin - (randf() * rect.size.y * 0.35 if scatter else randf() * 40.0)
	)
	d["vy"] = lerpf(fall_speed_min, fall_speed_max, randf()) * lerpf(0.85, 1.15, _intensity) * float(_look.get("speed", 1.0))
	d["len"] = drop_length * lerpf(0.7, 1.25, randf()) * float(_look.get("size", 1.0))
	d["splash"] = 0.0


func _process(delta: float) -> void:
	if not _active:
		return
	_resolve_world()
	var rect := _view_rect()
	_wind_now = move_toward(_wind_now, wind * float(_look.get("wind", 1.0)), 30.0 * delta)
	var wind_dx := _wind_now * _intensity * delta
	for d in _drops:
		var splash: float = float(d.get("splash", 0.0))
		if splash > 0.0:
			d["splash"] = splash - delta * 4.0
			if float(d["splash"]) <= 0.0:
				_respawn_drop(d, rect, false)
			continue
		var pos: Vector2 = d["pos"] as Vector2
		pos.x += wind_dx
		pos.y += float(d["vy"]) * delta
		d["pos"] = pos
		if pos.y > rect.end.y + 48.0 or pos.x < rect.position.x - 64.0 or pos.x > rect.end.x + 64.0:
			_respawn_drop(d, rect, false)
			continue
		if _hits_solid(pos):
			d["splash"] = 1.0
			d["pos"] = pos
	queue_redraw()


func _hits_solid(world_pos: Vector2) -> bool:
	var atlas := _atlas_at(world_pos)
	## Air / empty = keep falling; lakes and solids stop the drop.
	return atlas >= 0


func _atlas_at(world_pos: Vector2) -> int:
	if _ground != null and is_instance_valid(_ground):
		var cell: Vector2i = _ground.local_to_map(_ground.to_local(world_pos))
		if _world != null and _world.has_method("get_grid"):
			var grid: Variant = _world.call("get_grid")
			if grid != null and grid.has_method("get_effective"):
				return int(grid.call("get_effective", cell.x, cell.y))
		## Fallback: TileMap occupancy.
		var sid := _ground.get_cell_source_id(cell)
		return 0 if sid >= 0 else WorldTiles.AIR
	if _world != null and _world.has_method("get_grid"):
		var grid2: Variant = _world.call("get_grid")
		var tile := GameStateStore.TILE_SIZE
		var cx := int(floor(world_pos.x / float(tile)))
		var cy := int(floor(world_pos.y / float(tile)))
		if grid2 != null and grid2.has_method("get_effective"):
			return int(grid2.call("get_effective", cx, cy))
	return WorldTiles.AIR


func _draw() -> void:
	if not _active:
		return
	## Draw in local space relative to this node (parented under Main at origin).
	var origin := global_position
	var slant := _wind_now * 0.002
	for d in _drops:
		var pos: Vector2 = (d["pos"] as Vector2) - origin
		var splash: float = float(d.get("splash", 0.0))
		if splash > 0.0:
			var sc := Color(color.r, color.g, color.b, color.a * splash * 0.7)
			var spread := 2.0 + (1.0 - splash) * 4.0
			_pixel(pos + Vector2(-spread, -2.0), sc)
			_pixel(pos + Vector2(spread, -2.0), sc)
			continue
		var col := Color(color.r, color.g, color.b, color.a * lerpf(0.55, 1.0, _intensity))
		var steps := maxi(2, int(float(d["len"]) / PX))
		for i in steps:
			_pixel(pos - Vector2(slant * PX * i, PX * i), Color(col, col.a * (1.0 - 0.6 * i / steps)))


func _pixel(at: Vector2, col: Color) -> void:
	draw_rect(Rect2(at.snapped(Vector2(PX, PX)), Vector2(PX, PX)), col)
