extends Node2D
class_name HazardFx
## Draws hazards in square pixels: gas clouds, glowing lava (with a dithered halo), crumbling
## rock, visible tells (cracks on unstable rock, warm speckles over lava pockets), leaks when a
## pocket is chipped, and dust trickling before a cave-in. View only; state lives in HazardSystem.

const TELL_SCAN_MARGIN := 2
const GAS_PIXELS := 90

@export var hazard_system_path: NodePath = NodePath("../HazardSystem")
@export var dig_system_path: NodePath = NodePath("../DigSystem")

var _hz: HazardSystem
var _dig: DigSystem
## [{pos, vel, t, life, color}] short pixel particles (leaks, trickles, ignition)
var _bits: Array[Dictionary] = []
## [{cell, kind}] tells in view
var _tells: Array[Dictionary] = []
var _scan_center: Vector2i = Vector2i(-99999, -99999)
## Falling-block cells warning before they drop.
var _trickles: Dictionary = {}
var _time: float = 0.0


func _ready() -> void:
	z_index = 26
	_hz = get_node_or_null(hazard_system_path) as HazardSystem
	_dig = get_node_or_null(dig_system_path) as DigSystem
	if _hz != null:
		_hz.hazard_warning.connect(_on_warning)
		_hz.crumbled.connect(func(c: Vector2i, a: int) -> void:
			_burst(_dig.cell_world_center(c), WorldTiles.debris_color(a), 10, 60.0)
			_rescan())
		_hz.ignited.connect(_on_ignited)
		_hz.lava_cooled.connect(func(_c: Vector2i) -> void: _rescan())
	if _dig != null:
		_dig.dug.connect(func(_c: Vector2i, _o: int, _a: int) -> void: _rescan())
	var fall := get_node_or_null("../FallingBlockSystem")
	if fall != null and fall.has_signal("block_warning"):
		fall.connect("block_warning", func(c: Vector2i) -> void: _trickles[c] = 0.6)


func _rescan() -> void:
	_scan_center = Vector2i(-99999, -99999)


func _process(delta: float) -> void:
	_time += delta
	if _hz == null or _dig == null:
		return
	_update_tells()
	var live: Array[Dictionary] = []
	for b in _bits:
		b["t"] = float(b["t"]) + delta
		b["vel"] = (b["vel"] as Vector2) + Vector2(0, float(b.get("grav", 0.0))) * delta
		b["pos"] = (b["pos"] as Vector2) + (b["vel"] as Vector2) * delta
		if float(b["t"]) < float(b["life"]):
			live.append(b)
	_bits = live
	for c in _trickles.keys():
		_trickles[c] = float(_trickles[c]) - delta
		if randf() < 0.5:
			var p := _dig.cell_world_center(c) + Vector2(randf_range(-6, 6), 8)
			_bits.append({"pos": p, "vel": Vector2(0, 30), "grav": 120.0, "t": 0.0, "life": 0.4,
				"color": ArtPalette.tone("sand", 2) if ArtPalette.RAMPS.has("sand") else Color(0.8, 0.7, 0.5)})
		if float(_trickles[c]) <= 0.0:
			_trickles.erase(c)
	for c in _hz.crumbling.keys():
		if randf() < 0.4:
			var p2 := _dig.cell_world_center(c) + Vector2(randf_range(-7, 7), 8)
			_bits.append({"pos": p2, "vel": Vector2(0, 20), "grav": 140.0, "t": 0.0, "life": 0.45,
				"color": WorldTiles.debris_color(_hz._atlas(c)).lightened(0.2)})
	queue_redraw()


## Rescan visible cells for tells when the camera moves a couple of cells.
func _update_tells() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var center := _dig.cell_at_world(cam.get_screen_center_position())
	if absi(center.x - _scan_center.x) < 2 and absi(center.y - _scan_center.y) < 2:
		return
	_scan_center = center
	_tells.clear()
	var view := get_viewport_rect().size / cam.zoom
	var t := float(GameStateStore.TILE_SIZE)
	var hw := int(ceil(view.x / t * 0.5)) + TELL_SCAN_MARGIN
	var hh := int(ceil(view.y / t * 0.5)) + TELL_SCAN_MARGIN
	for y in range(center.y - hh, center.y + hh + 1):
		for x in range(center.x - hw, center.x + hw + 1):
			var c := Vector2i(x, y)
			var a := _hz._atlas(c)
			if a == WorldGrid.EMPTY:
				continue
			var k := _hz.kind_at(c, a)
			if k == HazardCatalog.UNSTABLE or k == HazardCatalog.LAVA:
				_tells.append({"cell": c, "kind": k})


func _on_warning(cell: Vector2i, kind: String) -> void:
	var col := ArtPalette.tone("toxic", 2) if kind == HazardCatalog.GAS else ArtPalette.tone("ember", 2)
	_burst(_dig.cell_world_center(cell), col, 6, 18.0)


func _on_ignited(pos: Vector2) -> void:
	_burst(pos, ArtPalette.tone("ember", 3), 24, 90.0)
	_burst(pos, ArtPalette.tone("ember", 1), 16, 60.0)
	FXLibrary.spawn_ring(self, pos, ArtPalette.tone("ember", 2, 0.9), 40.0, 0.4)
	FXLibrary.camera_nudge(self, 1.6)


func _burst(pos: Vector2, col: Color, n: int, speed: float) -> void:
	for i in n:
		var a := randf() * TAU
		_bits.append({"pos": pos, "vel": Vector2(cos(a), sin(a)) * speed * randf_range(0.4, 1.0),
			"grav": 40.0, "t": 0.0, "life": randf_range(0.35, 0.7), "color": col})


func _draw() -> void:
	if _hz == null or _dig == null:
		return
	var tile := float(GameStateStore.TILE_SIZE)
	var half := tile * 0.5
	_draw_tells(half)
	_draw_lava(tile, half)
	_draw_crumbling(half)
	_draw_gas()
	for b in _bits:
		var c: Color = b["color"]
		c.a = clampf(1.0 - float(b["t"]) / float(b["life"]), 0.0, 1.0)
		draw_rect(Rect2((b["pos"] as Vector2).round(), Vector2.ONE), c, true)


func _draw_tells(half: float) -> void:
	for tl in _tells:
		var cell: Vector2i = tl["cell"]
		var o := _dig.cell_world_center(cell) - Vector2(half, half)
		var h := absi(cell.x * 31 + cell.y * 17)
		if tl["kind"] == HazardCatalog.UNSTABLE:
			## Hairline crack: a short jagged run of dark pixels.
			var col := Color(ArtPalette.OUTLINE, 0.75)
			var x := 3 + h % 9
			for k in 6:
				draw_rect(Rect2(o + Vector2(x + (k % 2), 3 + k * 2), Vector2(1, 2)), col, true)
				x += 1 if (h >> k) & 1 == 1 else -1
		else:
			## Warm speckles pulsing over a lava pocket.
			var a := 0.35 + 0.25 * sin(_time * 2.0 + float(h % 7))
			var col2 := ArtPalette.tone("ember", 2, a)
			for k in 3:
				var px := Vector2(2 + (h >> (k * 3)) % 12, 2 + (h >> (k * 3 + 2)) % 12)
				draw_rect(Rect2(o + px, Vector2.ONE), col2, true)


func _draw_lava(tile: float, half: float) -> void:
	if _hz.lava.is_empty():
		return
	## Dithered glow halo one cell around (checkerboard of soft orange pixels).
	var glow := ArtPalette.tone("ember", 2, 0.18)
	for cell in _hz.lava.keys():
		var o: Vector2 = _dig.cell_world_center(cell) - Vector2(half, half)
		for gy in range(-4, int(tile) + 4, 2):
			for gx in range(-4, int(tile) + 4, 2):
				if gx >= 0 and gx < int(tile) and gy >= 0 and gy < int(tile):
					continue
				if ((gx + gy) / 2) % 2 == 0:
					draw_rect(Rect2(o + Vector2(gx, gy), Vector2.ONE * 2.0), glow, true)
	for cell in _hz.lava.keys():
		var o2: Vector2 = _dig.cell_world_center(cell) - Vector2(half, half)
		var age: float = float(_hz.lava[cell]["age"])
		var cool := clampf((age - HazardCatalog.LAVA_COOL_SEC + 4.0) / 4.0, 0.0, 1.0)
		var base := ArtPalette.tone("ember", 1).lerp(ArtPalette.tone("ember", 0).darkened(0.4), cool)
		draw_rect(Rect2(o2, Vector2(tile, tile)), base, true)
		## Bright crawling pixels; fewer as it cools.
		var n := int(round(8.0 * (1.0 - cool)))
		for k in n:
			var s: int = int(_time * 6.0) + k * 13 + cell.x * 7 + cell.y * 3
			var px := Vector2(posmod(s * 5, int(tile) - 2), posmod(s * 11 + k * 3, int(tile) - 2))
			draw_rect(Rect2(o2 + px, Vector2(2, 1)), ArtPalette.tone("ember", 3 if k % 3 == 0 else 2), true)


func _draw_crumbling(half: float) -> void:
	for cell in _hz.crumbling.keys():
		var o: Vector2 = _dig.cell_world_center(cell) - Vector2(half, half)
		o += Vector2(randi_range(-1, 1), randi_range(-1, 1))
		var k := clampf(float(_hz.crumbling[cell]) / HazardCatalog.CRUMBLE_WARN_SEC, 0.0, 1.0)
		var col := Color(ArtPalette.OUTLINE, 0.6 + 0.4 * k)
		for i in int(3 + k * 5):
			var x := 2 + (i * 5) % 12
			var y := 2 + (i * 7) % 12
			draw_rect(Rect2(o + Vector2(x, y), Vector2(1, 3)), col, true)


func _draw_gas() -> void:
	for g in _hz.gas_clouds:
		var t := float(g["t"])
		var life := HazardCatalog.GAS_LIFE
		var a := clampf(t / 0.4, 0.0, 1.0) * clampf((life - t) / 2.0, 0.0, 1.0)
		var r := float(g["r"]) * (0.55 + 0.45 * clampf(t / 1.5, 0.0, 1.0))
		var center: Vector2 = g["pos"]
		for i in GAS_PIXELS:
			var ang := float(i) * 2.399 + _time * (0.3 + 0.02 * float(i % 5))
			var rad := r * sqrt(float((i * 37) % GAS_PIXELS) / float(GAS_PIXELS))
			var p := (center + Vector2(cos(ang), sin(ang) * 0.7) * rad).round()
			var col := ArtPalette.tone("toxic", 1 + i % 3, (0.42 + 0.22 * float(i % 2)) * a)
			var sz := 3.0 if i % 3 == 0 else 2.0
			draw_rect(Rect2(p, Vector2(sz, sz)), col, true)
