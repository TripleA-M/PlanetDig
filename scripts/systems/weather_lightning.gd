extends Node2D
class_name WeatherLightning
## Storm lightning: a jagged bolt from the top of the view to the local surface near the
## player, a short screen flash and delayed thunder. WeatherSystem turns it on/off
## (WeatherCatalog.has_lightning). Colours come from ArtPalette.

const INTERVAL_MIN := 16.0
const INTERVAL_MAX := 38.0
const BOLT_LIFE := 0.32
const FLASH_ALPHA := 0.13

## Ground point of each bolt (world space); EventSystem uses it for storm damage.
signal struck(ground: Vector2)

var flash_host: CanvasLayer
var intensity: float = 1.0

var _active: bool = false
var _wait: float = 4.0
var _bolt_t: float = 0.0
var _points: PackedVector2Array = PackedVector2Array()
var _forks: Array[PackedVector2Array] = []
var _flash: ColorRect
var _thunder_in: float = -1.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "WeatherLightning"
	z_index = 38
	_rng.randomize()
	set_process(false)


func set_active(on: bool, dens: float = 1.0) -> void:
	intensity = clampf(dens, 0.2, 1.5)
	if on == _active:
		return
	_active = on
	if on:
		_wait = _rng.randf_range(2.0, 5.0)
		set_process(true)
	else:
		_points = PackedVector2Array()
		_forks.clear()
		_bolt_t = 0.0
		if _flash != null:
			_flash.color.a = 0.0
		queue_redraw()


func is_active() -> bool:
	return _active


## Strike now (also used by the harness).
func strike() -> void:
	var view := _view_rect()
	if view.size.x <= 1.0:
		return
	var x := view.position.x + view.size.x * _rng.randf_range(0.15, 0.85)
	strike_at(x + _rng.randf_range(-40.0, 40.0), x)


## Bolt that lands at world x `ground_x` (aimed storm bolts). `top_x` is where it leaves the sky;
## `ground_y` overrides the generated surface height (real terrain from the caller).
func strike_at(ground_x: float, top_x: float = NAN, ground_y: float = NAN) -> void:
	var view := _view_rect()
	if view.size.x <= 1.0:
		return
	if is_nan(top_x):
		top_x = ground_x + _rng.randf_range(-30.0, 30.0)
	var top := Vector2(top_x, view.position.y - 8.0)
	if is_nan(ground_y):
		ground_y = _surface_y_at(ground_x, view.end.y)
	_points = _jag(top, Vector2(ground_x, ground_y), 14, 10.0)
	_points[_points.size() - 1] = Vector2(ground_x, ground_y)
	struck.emit(Vector2(ground_x, ground_y))
	_forks.clear()
	for i in 2:
		var at := _points[_rng.randi_range(3, _points.size() - 4)]
		var end := at + Vector2(_rng.randf_range(-50.0, 50.0), _rng.randf_range(30.0, 70.0))
		_forks.append(_jag(at, end, 5, 6.0))
	_bolt_t = BOLT_LIFE
	_ensure_flash()
	if _flash != null:
		_flash.color = ArtPalette.tone("ice", -1, FLASH_ALPHA * intensity)
	_thunder_in = _rng.randf_range(0.25, 1.1)
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if _active:
		_wait -= delta
		if _wait <= 0.0:
			_wait = _rng.randf_range(INTERVAL_MIN, INTERVAL_MAX) / maxf(intensity, 0.4)
			strike()
	if _thunder_in >= 0.0:
		_thunder_in -= delta
		if _thunder_in < 0.0:
			var sfx := get_node_or_null("/root/Sfx")
			if sfx != null and sfx.has_method("play"):
				sfx.call("play", "thunder")
	if _bolt_t > 0.0:
		_bolt_t = maxf(_bolt_t - delta, 0.0)
		if _bolt_t <= 0.0:
			_points = PackedVector2Array()
			_forks.clear()
		queue_redraw()
	if _flash != null and _flash.color.a > 0.0:
		_flash.color.a = maxf(_flash.color.a - delta * 1.6, 0.0)
	if not _active and _bolt_t <= 0.0 and _thunder_in < 0.0 and (_flash == null or _flash.color.a <= 0.0):
		set_process(false)


func _draw() -> void:
	if _points.size() < 2 or _bolt_t <= 0.0:
		return
	var k := _bolt_t / BOLT_LIFE
	## Flicker: the bolt blinks once mid-life like a real return stroke.
	if k > 0.45 and k < 0.6:
		return
	var glow := ArtPalette.tone("cyan", 1, 0.45 * k)
	var core := ArtPalette.tone("ice", -1, k)
	draw_polyline(_points, glow, 4.0)
	draw_polyline(_points, core, 1.5)
	for f in _forks:
		draw_polyline(f, glow, 2.5)
		draw_polyline(f, core, 1.0)


func _jag(a: Vector2, b: Vector2, steps: int, spread: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var t := float(i) / float(steps)
		var p := a.lerp(b, t)
		if i > 0 and i < steps:
			p.x += _rng.randf_range(-spread, spread)
		pts.append(p.round())
	return pts


func _view_rect() -> Rect2:
	var vp := get_viewport()
	if vp == null:
		return Rect2()
	var inv := vp.get_canvas_transform().affine_inverse()
	var r := vp.get_visible_rect()
	return Rect2(inv * r.position, (inv.basis_xform(r.size)))


func _surface_y_at(world_x: float, fallback: float) -> float:
	var state := GameStateStore.get_state()
	if state == null:
		return fallback
	var ts := float(GameStateStore.TILE_SIZE)
	var cx := int(floor(world_x / ts))
	return minf(float(state.local_surface_y_at(cx)) * ts, fallback)


func _ensure_flash() -> void:
	if _flash != null and is_instance_valid(_flash):
		return
	if flash_host == null or not is_instance_valid(flash_host):
		return
	_flash = ColorRect.new()
	_flash.name = "lightning_flash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	flash_host.add_child(_flash)
