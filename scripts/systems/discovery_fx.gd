extends Node2D
class_name DiscoveryFx
## Draws discoveries in square pixels: gold twinkles over mother-lode ore (the tell), and
## bursts when a relic cache, mother lode or vault opens. View only; logic in DiscoverySystem.

const SCAN_MARGIN := 2
const MAX_BITS := 260

@export var discovery_system_path: NodePath = NodePath("../DiscoverySystem")
@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var world_path: NodePath = NodePath("../World")

var _ds: DiscoverySystem
var _dig: DigSystem
var _world: Node
var _bits: Array[Dictionary] = []
var _lodes: Array[Vector2i] = []
var _scan_center := Vector2i(-99999, -99999)
var _time: float = 0.0


func _ready() -> void:
	z_index = 26
	_ds = get_node_or_null(discovery_system_path) as DiscoverySystem
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_world = get_node_or_null(world_path)
	if _ds != null:
		_ds.cache_opened.connect(func(c: Vector2i, _i: Dictionary) -> void:
			var p := _dig.cell_world_center(c)
			_burst(p, ArtPalette.tone("cyan", 2), 22, 70.0)
			_burst(p, ArtPalette.tone("brass", 2), 14, 50.0)
			FXLibrary.spawn_ring(self, p, ArtPalette.tone("cyan", 2, 0.8), 28.0, 0.35))
		_ds.jackpot_found.connect(func(c: Vector2i, _o: int) -> void:
			var p := _dig.cell_world_center(c)
			_burst(p, ArtPalette.tone("gold", 3), 34, 95.0)
			_burst(p, ArtPalette.tone("gold", 2), 22, 60.0)
			FXLibrary.spawn_ring(self, p, ArtPalette.tone("gold", 2, 0.9), 44.0, 0.45)
			FXLibrary.camera_nudge(self, 1.2)
			_rescan())
		_ds.vault_opened.connect(func(c: Vector2i, _n: int) -> void:
			var p := _dig.cell_world_center(c)
			_burst(p, ArtPalette.tone("violet", 3), 40, 110.0)
			_burst(p, ArtPalette.tone("violet", 1), 30, 70.0)
			FXLibrary.spawn_ring(self, p, ArtPalette.tone("violet", 2, 0.9), 64.0, 0.6)
			FXLibrary.camera_nudge(self, 2.0))
		_ds.vault_locked.connect(func(c: Vector2i) -> void:
			_burst(_dig.cell_world_center(c), ArtPalette.tone("violet", 2), 8, 30.0))
	if _dig != null:
		_dig.dug.connect(func(_c: Vector2i, _o: int, _a: int) -> void: _rescan())


func _rescan() -> void:
	_scan_center = Vector2i(-99999, -99999)


func _process(delta: float) -> void:
	_time += delta
	if _ds == null or _dig == null:
		return
	_update_lodes()
	var live: Array[Dictionary] = []
	for b in _bits:
		b["t"] = float(b["t"]) + delta
		b["vel"] = (b["vel"] as Vector2) + Vector2(0, 60.0) * delta
		b["pos"] = (b["pos"] as Vector2) + (b["vel"] as Vector2) * delta
		if float(b["t"]) < float(b["life"]):
			live.append(b)
	_bits = live
	queue_redraw()


## Mother-lode cells in view (rescanned when the camera moves a couple of cells).
func _update_lodes() -> void:
	var cam := get_viewport().get_camera_2d()
	var g: WorldGrid = _world.call("get_grid") if _world != null and _world.has_method("get_grid") else null
	if cam == null or g == null:
		return
	var center := _dig.cell_at_world(cam.get_screen_center_position())
	if absi(center.x - _scan_center.x) < 2 and absi(center.y - _scan_center.y) < 2:
		return
	_scan_center = center
	_lodes.clear()
	var view := get_viewport_rect().size / cam.zoom
	var t := float(GameStateStore.TILE_SIZE)
	var hw := int(ceil(view.x / t * 0.5)) + SCAN_MARGIN
	var hh := int(ceil(view.y / t * 0.5)) + SCAN_MARGIN
	for y in range(center.y - hh, center.y + hh + 1):
		if not g.in_bounds_y(y):
			continue
		for x in range(center.x - hw, center.x + hw + 1):
			var c := Vector2i(x, y)
			var a := g.get_effective_cell(c)
			if DiscoveryCatalog.JACKPOT_TILES.has(a) and _ds.is_jackpot(c, a):
				_lodes.append(c)


func _draw() -> void:
	if _dig == null:
		return
	var half := float(GameStateStore.TILE_SIZE) * 0.5
	## Twinkles: two gold pixels per lode cell, popping on and off out of step.
	for c in _lodes:
		var o := _dig.cell_world_center(c) - Vector2(half, half)
		var h := absi(c.x * 73 + c.y * 37)
		for k in 3:
			var phase := sin(_time * (2.2 + float(k) * 0.7) + float((h >> k) % 11))
			if phase < 0.35:
				continue
			var px := Vector2(2 + (h >> (k * 2)) % 12, 2 + (h >> (k * 3 + 1)) % 12)
			var col := ArtPalette.tone("gold", 3, clampf(phase, 0.0, 1.0))
			draw_rect(Rect2(o + px, Vector2.ONE), col, true)
			if phase > 0.85:
				draw_rect(Rect2(o + px + Vector2(-1, 0), Vector2(3, 1)), Color(col, 0.5), true)
				draw_rect(Rect2(o + px + Vector2(0, -1), Vector2(1, 3)), Color(col, 0.5), true)
	for b in _bits:
		var c2: Color = b["color"]
		c2.a = clampf(1.0 - float(b["t"]) / float(b["life"]), 0.0, 1.0)
		draw_rect(Rect2((b["pos"] as Vector2).round(), Vector2.ONE), c2, true)


func _burst(pos: Vector2, col: Color, n: int, speed: float) -> void:
	for i in n:
		if _bits.size() >= MAX_BITS:
			return
		var a := randf() * TAU
		_bits.append({"pos": pos, "vel": Vector2(cos(a), sin(a) - 0.4) * speed * randf_range(0.4, 1.0),
			"t": 0.0, "life": randf_range(0.5, 0.95), "color": col})
