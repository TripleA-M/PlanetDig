extends Control
class_name MenuCloseup
## Title backdrop once the tutorial has been finished: the rig at its bench, holding up finds
## one against another. Art: art/ui/menu_robot.png (tools/gen_robot_sheet.py) and item icons.

const ROBOT: Texture2D = preload("res://art/ui/menu_robot.png")
const POSE := Vector2(64, 40)
## Screen px per robot art px (20 per source pixel before the 2x sheet).
const ROBOT_PX := 10.0
const ICON_PX := 6.0
const TOP := 420.0
const BENCH_ROW := 34.0
## Poses in menu_robot.png.
enum Pose { LEFT, LEFT_TILT, RIGHT, RIGHT_TILT, HAPPY, BOTH, BLINK, DOWN }
## One round: lift two finds off the bench, study them (BEATS), set them down, choose again.
const PICK_SEC := 0.8
const PUT_SEC := 0.8
## Empty bench between rounds.
const GAP_SEC := 0.5
## [pose, seconds] while holding a pair: a look at each in turn, a second glance, then a happy hop.
const BEATS := [
	[Pose.LEFT, 0.5], [Pose.LEFT_TILT, 1.3], [Pose.RIGHT, 0.5], [Pose.RIGHT_TILT, 1.3],
	[Pose.BLINK, 0.12], [Pose.LEFT, 0.55], [Pose.RIGHT, 0.55], [Pose.BOTH, 0.25],
	[Pose.BLINK, 0.12], [Pose.HAPPY, 1.5],
]
## Finds already sorted onto the bench: [item, offset from the bench centre]. Shown once found.
const LOOT := [["scrap", -540.0], ["iron_plate", -430.0], ["lens", 390.0], ["wire_coil", 500.0]]

var _time := 0.0
## Held so the textures stay alive after the draw call that queued them.
var _icons: Dictionary = {}
var _found: Array[String] = []
## Items in the left and right hand this round; "" leaves a hand empty.
var _pair: Array[String] = ["", ""]
var _round := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_found = FoundLedger.all()


## Two different finds at random. With one find only one hand is used; with none, plain ore.
func _choose_pair() -> void:
	var pool := _found.duplicate()
	if pool.is_empty():
		pool.append(ItemCatalog.ORE)
	for hand in 2:
		_pair[hand] = "" if pool.is_empty() else str(pool.pop_at(randi() % pool.size()))


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	_draw_wall()
	var hold := 0.0
	for beat in BEATS:
		hold += float(beat[1])
	var total := PICK_SEC + hold + PUT_SEC + GAP_SEC
	if int(_time / total) != _round:
		_round = int(_time / total)
		_choose_pair()
	var t := fposmod(_time, total)
	var pose := Pose.DOWN
	## 0 = resting on the bench, 1 = up in the hands.
	var raised := 0.0
	var on_bench := true
	if t < PICK_SEC:
		raised = clampf((t / PICK_SEC - 0.35) / 0.65, 0.0, 1.0)
		pose = Pose.BOTH if raised > 0.5 else Pose.DOWN
	elif t < PICK_SEC + hold:
		on_bench = false
		raised = 1.0
		t -= PICK_SEC
		for beat in BEATS:
			if t < float(beat[1]):
				pose = beat[0]
				break
			t -= float(beat[1])
	elif t < PICK_SEC + hold + PUT_SEC:
		raised = 1.0 - clampf((t - PICK_SEC - hold) / (PUT_SEC * 0.65), 0.0, 1.0)
		pose = Pose.BOTH if raised > 0.5 else Pose.DOWN
	else:
		pose = Pose.BLINK if t > total - GAP_SEC * 0.5 else Pose.DOWN
		on_bench = false
	var look_left := pose == Pose.LEFT or pose == Pose.LEFT_TILT
	var look_right := pose == Pose.RIGHT or pose == Pose.RIGHT_TILT
	var happy := pose == Pose.HAPPY

	var robot_size := POSE * ROBOT_PX
	## Breathing moves in whole art pixels; two small hops when pleased.
	var lift := 0.0
	if happy and t < 0.8:
		lift = -snappedf(absf(sin(t / 0.4 * PI)) * 4.0, 1.0) * ROBOT_PX
	elif fposmod(_time, 2.4) > 1.2:
		lift = ROBOT_PX
	var origin := Vector2(snappedf(size.x * 0.68 - robot_size.x * 0.5, ROBOT_PX), TOP + lift)
	var low := pose == Pose.DOWN
	var left := origin + Vector2(9, 30 if low or look_right else 22) * ROBOT_PX
	var right := origin + Vector2(55, 30 if low or look_left else 22) * ROBOT_PX
	## The lamp sits on the side the head is turned to and points at that item.
	if look_left:
		_draw_beam(origin + Vector2(23, 8) * ROBOT_PX, left + Vector2(0, -96))
	elif look_right:
		_draw_beam(origin + Vector2(41, 8) * ROBOT_PX, right + Vector2(0, -96))
	draw_texture_rect_region(ROBOT, Rect2(origin, robot_size), Rect2(Vector2(int(pose) * POSE.x, 0), POSE))
	if happy:
		_draw_hearts(origin + Vector2(robot_size.x * 0.5, 0.0), t)
	var centre := size.x * 0.68
	var bench_y := TOP + BENCH_ROW * ROBOT_PX
	_draw_bench(centre, bench_y)
	## In front of the bench, so a set-down find is seen resting on it.
	if on_bench or raised >= 1.0:
		var rest_left := Vector2(centre - 260.0, bench_y + 90.0)
		var rest_right := Vector2(centre + 260.0, bench_y + 90.0)
		var held_left := origin + Vector2(9, 22 if not look_right else 30) * ROBOT_PX
		var held_right := origin + Vector2(55, 22 if not look_left else 30) * ROBOT_PX
		_draw_item(_pair[0], left if raised >= 1.0 else rest_left.lerp(held_left, raised), ICON_PX, look_left or happy)
		_draw_item(_pair[1], right if raised >= 1.0 else rest_right.lerp(held_right, raised), ICON_PX, look_right or happy)
	_draw_shade()


## Little pixel hearts float up while it is pleased.
func _draw_hearts(from: Vector2, age: float) -> void:
	const SHAPE := ["01010", "11111", "11111", "01110", "00100"]
	for i in 3:
		var a := age - 0.25 * i
		if a < 0.0:
			continue
		var at := (from + Vector2((i - 1) * 150.0, -20.0 - a * 90.0)).snappedf(8.0)
		var color := Color(ArtPalette.tone("pink", 2), 1.0 - clampf(a - 0.6, 0.0, 1.0))
		for y in SHAPE.size():
			for x in 5:
				if str(SHAPE[y])[x] == "1":
					draw_rect(Rect2(at + Vector2(x - 2, y) * 8.0, Vector2(8, 8)), color)


## Workshop plating in flat panels with a stepped pool of light behind the rig.
func _draw_wall() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ArtPalette.tone("void", 0))
	var centre := Vector2(size.x * 0.68, TOP + 160.0)
	for i in range(5, 0, -1):
		draw_circle(centre, 130.0 * i, Color(ArtPalette.tone("ember", 1), 0.035))
	for x in range(0, int(size.x), 240):
		draw_rect(Rect2(x, 0, 10, size.y), Color(ArtPalette.OUTLINE, 0.55))
		for y in range(60, int(size.y), 240):
			draw_rect(Rect2(x + 30, y, 10, 10), ArtPalette.tone("iron", 0))


## Blocks stepping from the headlamp to the item, growing as they go.
func _draw_beam(from: Vector2, to: Vector2) -> void:
	for i in range(1, 9):
		var f := float(i) / 9.0
		var side := snappedf(20.0 + 130.0 * f, 10.0)
		var at := from.lerp(to, f) - Vector2(side, side) * 0.5
		draw_rect(Rect2(at.snappedf(10.0), Vector2(side, side)), Color(ArtPalette.tone("gold", -1), 0.05))


## `at` is the palm; the icon floats just above it and glints while examined.
func _draw_item(id: String, at: Vector2, px: float, examined: bool) -> void:
	if id.is_empty():
		return
	var icon := _icon(id)
	if icon == null:
		return
	var side := Vector2(32, 32) * px
	var float_step := px if examined and fposmod(_time * 2.0, 2.0) > 1.0 else 0.0
	var origin := (at - Vector2(side.x * 0.5, side.y - px * 2.0 + float_step)).snappedf(px)
	draw_texture_rect(icon, Rect2(origin, side), false)
	if examined and fposmod(_time, 1.3) < 0.22:
		var spark := origin + side * Vector2(0.72, 0.26)
		var color := ArtPalette.tone("bone", -1)
		draw_rect(Rect2(spark, Vector2(px, px) * 2.0), color)
		for offset in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
			draw_rect(Rect2(spark + offset * px, Vector2(px, px) * 2.0), Color(color, 0.6))


func _icon(id: String) -> Texture2D:
	if not _icons.has(id):
		_icons[id] = ItemIconCatalog.load_icon(id)
	return _icons[id]


func _draw_bench(centre_x: float, y: float) -> void:
	draw_rect(Rect2(0, y, size.x, size.y - y), ArtPalette.tone("iron", 0))
	draw_rect(Rect2(0, y, size.x, 10), ArtPalette.OUTLINE)
	draw_rect(Rect2(0, y + 10, size.x, 20), ArtPalette.tone("brass", 0))
	draw_rect(Rect2(0, y + 150, size.x, 10), ArtPalette.OUTLINE)
	for entry in LOOT:
		var icon := _icon(str(entry[0]))
		if icon != null and _found.has(str(entry[0])):
			var at := Vector2(centre_x + float(entry[1]), y + 36.0).snappedf(3.0)
			draw_texture_rect(icon, Rect2(at, Vector2(96, 96)), false)


## Dark left side so the menu reads clearly.
func _draw_shade() -> void:
	var dark := Color(ArtPalette.OUTLINE, 0.92)
	var clear := Color(ArtPalette.OUTLINE, 0.0)
	var edge := size.x * 0.45
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(edge, 0), Vector2(edge, size.y), Vector2(0, size.y)]),
		PackedColorArray([dark, clear, clear, dark])
	)
