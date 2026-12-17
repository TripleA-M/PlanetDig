extends Control
## Animated title backdrop: dusk sky, drifting ridges and a cross-section of the planet with
## the rig digging down a shaft. Drawn from game art at the same 2 px-per-art-pixel density.

const ATLAS: Texture2D = preload("res://art/tiles/dig_atlas.png")
const ROBOT: Texture2D = preload("res://art/player/robot_sheet.png")
const RIDGES: Array[Texture2D] = [
	preload("res://art/background/mountains_far.png"),
	preload("res://art/background/mountains_mid.png"),
	preload("res://art/background/mountains_near.png"),
]
const CELL := 64
const ART := 32
const GROUND_Y := 640
const SHAFT_X := 20 ## cell column of the dig shaft
const SHAFT_DEPTH := 4
const ROBOT_FRAME := Vector2(32, 40)
const DIG_ROW := 5 ## dig_down row of robot_sheet.png
const EMBERS := 46

var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	_draw_sky()
	for i in RIDGES.size():
		_draw_ridge(RIDGES[i], GROUND_Y - RIDGES[i].get_height() + 40 - (2 - i) * 46, 4.0 + i * 7.0, 0.5 + 0.2 * i)
	_draw_ground()
	_draw_rig()
	_draw_embers()
	_draw_shade()


func _draw_sky() -> void:
	var top := ArtPalette.tone("void", 0)
	var mid := ArtPalette.tone("void", 1)
	var low := ArtPalette.tone("ember", 0)
	## Banded gradient keeps the pixel look.
	var bands := 32
	for i in bands:
		var f := float(i) / float(bands - 1)
		var c := top.lerp(mid, f * 2.0) if f < 0.5 else mid.lerp(low, f * 2.0 - 1.0)
		draw_rect(Rect2(0, i * GROUND_Y / float(bands), size.x, GROUND_Y / float(bands) + 1.0), c)
	for i in 70:
		var p := Vector2(fposmod(i * 397.0, size.x), fposmod(i * 131.0, GROUND_Y * 0.55))
		var a := 0.25 + 0.35 * absf(sin(_time * 0.8 + i))
		draw_rect(Rect2(p.snappedf(2.0), Vector2(2, 2)), Color(ArtPalette.tone("bone", -1), a))


func _draw_ridge(tex: Texture2D, y: float, speed: float, light: float) -> void:
	var w := float(tex.get_width())
	var x := -snappedf(fposmod(_time * speed, w), 2.0)
	while x < size.x:
		draw_texture(tex, Vector2(x, y), Color(light * 0.55, light * 0.42, light * 0.62))
		x += w


## Tile column per depth row: grass, dirt, mineral seams, stone, deep rock.
func _tile_for(cx: int, cy: int) -> int:
	if cy == 0:
		return WorldTiles.GRASS
	var h := (cx * 73 + cy * 151) % 17
	if cy <= 2:
		return WorldTiles.MINERAL if h == 3 else WorldTiles.DIRT
	if cy <= 4:
		return WorldTiles.MINERAL if h == 5 else WorldTiles.STONE
	return WorldTiles.CRYSTAL if h == 11 else WorldTiles.DEEP_STONE


func _draw_ground() -> void:
	var cols := int(size.x / CELL) + 1
	var rows := int((size.y - GROUND_Y) / CELL) + 1
	for cy in rows:
		for cx in cols:
			var pos := Vector2(cx * CELL, GROUND_Y + cy * CELL)
			var src := Rect2(_tile_for(cx, cy) * ART, ((cx * 7 + cy * 3) % 4) * ART, ART, ART)
			var shade := clampf(0.95 - cy * 0.09, 0.45, 0.95)
			if cx == SHAFT_X and cy < SHAFT_DEPTH:
				shade *= 0.28
			draw_texture_rect_region(ATLAS, Rect2(pos, Vector2(CELL, CELL)), src, Color(shade, shade, shade))


func _draw_rig() -> void:
	var floor_y := GROUND_Y + SHAFT_DEPTH * CELL
	var centre := Vector2((SHAFT_X + 0.5) * CELL, floor_y - ROBOT_FRAME.y)
	## Lamp glow, stepped so it stays pixel-like.
	for i in range(4, 0, -1):
		var r := 34.0 * i + 3.0 * sin(_time * 3.0)
		draw_circle(centre, r, Color(ArtPalette.tone("ember", 2), 0.035))
	var frame := int(_time * 6.0) % 2
	var src := Rect2(Vector2(frame, DIG_ROW) * ROBOT_FRAME, ROBOT_FRAME)
	draw_texture_rect_region(ROBOT, Rect2(centre - ROBOT_FRAME, ROBOT_FRAME * 2.0), src)
	## Chips flying off the block being dug.
	for i in 6:
		var t := fposmod(_time * 1.6 + i * 0.17, 1.0)
		var dir := -1.0 if i % 2 == 0 else 1.0
		var p := Vector2(centre.x + dir * (8.0 + 44.0 * t), floor_y - 40.0 * t + 56.0 * t * t)
		draw_rect(Rect2(p.snappedf(2.0), Vector2(4, 4)), Color(ArtPalette.tone("dirt", -1), 1.0 - t))


func _draw_embers() -> void:
	for i in EMBERS:
		var rise := fposmod(_time * (14.0 + i % 7 * 5.0) + i * 97.0, size.y)
		var x := fposmod(i * 241.0 + sin(_time * 0.6 + i) * 24.0, size.x)
		var a := 0.55 * (rise / size.y) * (1.0 - rise / size.y) * 3.0
		draw_rect(Rect2(Vector2(x, size.y - rise).snappedf(2.0), Vector2(4, 4)), Color(ArtPalette.tone("ember", 2), a))


## Dark left side so the menu reads clearly.
func _draw_shade() -> void:
	var dark := Color(ArtPalette.OUTLINE, 0.88)
	var clear := Color(ArtPalette.OUTLINE, 0.0)
	var edge := size.x * 0.52
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(edge, 0), Vector2(edge, size.y), Vector2(0, size.y)]),
		PackedColorArray([dark, clear, clear, dark])
	)
