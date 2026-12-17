extends Control
class_name MenuCloseup
## Title backdrop once the tutorial has been finished: the rig at its desk, holding up finds
## one against another, then ducking them under the desk for the next pair.
## Art: art/ui/menu_robot.png (tools/gen_robot_sheet.py), item icons and MenuDesk.

const ROBOT: Texture2D = preload("res://art/ui/menu_robot.png")
const POSE := Vector2(128, 80)
## Screen px per art pixel: the robot, the items and the props all share it.
const PX := 7.0
const TOP := 300.0
## Sheet row of the desk edge, and of each hand height in the sheet's poses.
const DESK_ROW := 68.0
const HAND_X := [18.0, 110.0]
const UP_Y := 44.0
## Poses in menu_robot.png.
enum Pose { LEFT, RIGHT, BOTH, DIP_1, DIP_2, UNDER }
const DIP_Y := {Pose.DIP_1: 52.0, Pose.DIP_2: 60.0, Pose.UNDER: 68.0}
## Compared two at a time, then the next pair.
const PAIRS := [
	["ore", "crystal"], ["quartz", "obsidian"], ["sulfur", "magnetite"],
	["circuit", "servo_motor"], ["ember_crystal", "geode"], ["core_shard", "void_fragment"],
]
## [pose, seconds] while holding a pair.
const BEATS := [[Pose.LEFT, 1.6], [Pose.RIGHT, 1.6], [Pose.LEFT, 0.7], [Pose.RIGHT, 0.7], [Pose.BOTH, 1.8]]
const DIPS := [Pose.DIP_1, Pose.DIP_2, Pose.UNDER]
const DIP_SEC := 0.12
## The finds sink (or surface) fully behind the desk.
const SLIDE_SEC := 0.25
## Out of sight, picking the next two.
const RUMMAGE_SEC := 0.7
const SLIDE_DEPTH := 36.0 * PX

var _time := 0.0
## Held so the textures stay alive after the draw call that queued them.
var _icons: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var centre := snappedf(size.x * 0.68, PX)
	MenuDesk.draw_wall(self, centre, TOP, _time)
	var hold := 0.0
	for beat in BEATS:
		hold += float(beat[1])
	var move := SLIDE_SEC + DIP_SEC * DIPS.size()
	var total := move * 2.0 + hold + RUMMAGE_SEC
	var pair: Array = PAIRS[int(_time / total) % PAIRS.size()]
	var t := fposmod(_time, total)

	var pose := Pose.UNDER
	## How far the finds have sunk below the lowest hand position.
	var sunk := 0.0
	var rummaging := false
	if t < SLIDE_SEC:
		sunk = 1.0 - t / SLIDE_SEC
	elif t < move:
		pose = DIPS[DIPS.size() - 1 - mini(int((t - SLIDE_SEC) / DIP_SEC), DIPS.size() - 1)]
	elif t < move + hold:
		var held := t - move
		for beat in BEATS:
			if held < float(beat[1]):
				pose = beat[0]
				break
			held -= float(beat[1])
	elif t < move + hold + DIP_SEC * DIPS.size():
		pose = DIPS[mini(int((t - move - hold) / DIP_SEC), DIPS.size() - 1)]
	elif t < move * 2.0 + hold:
		sunk = (t - move - hold - DIP_SEC * DIPS.size()) / SLIDE_SEC
	else:
		sunk = 1.0
		rummaging = true

	## Breathing moves in whole art pixels; rummaging is a quicker bob.
	var bob := PX if fposmod(_time, 2.4) > 1.2 else 0.0
	if rummaging:
		bob = PX * 2.0 if fposmod(_time, 0.24) > 0.12 else PX
	var origin := Vector2(centre - POSE.x * PX * 0.5, TOP + bob)
	var lamp := origin + Vector2(78, 16) * PX
	if pose == Pose.LEFT or pose == Pose.BOTH:
		_draw_beam(lamp, origin + Vector2(HAND_X[0], UP_Y - 16.0) * PX)
	if pose == Pose.RIGHT or pose == Pose.BOTH:
		_draw_beam(lamp, origin + Vector2(HAND_X[1], UP_Y - 16.0) * PX)
	draw_texture_rect_region(ROBOT, Rect2(origin, POSE * PX), Rect2(Vector2(int(pose) * POSE.x, 0), POSE))

	if sunk < 1.0:
		for hand in 2:
			var examined := pose == Pose.BOTH or int(pose) == hand
			var y := UP_Y
			if DIP_Y.has(pose):
				y = DIP_Y[pose]
			elif not examined:
				y = UP_Y + 8.0
			var palm := origin + Vector2(HAND_X[hand], y) * PX + Vector2(0, snappedf(sunk * SLIDE_DEPTH, PX))
			_draw_item(str(pair[hand]), palm, examined)

	var desk_y := TOP + DESK_ROW * PX
	MenuDesk.draw_desk(self, centre, desk_y, _time)
	_draw_shade()


## Blocks stepping from the headlamp to the item, growing as they go.
func _draw_beam(from: Vector2, to: Vector2) -> void:
	for i in range(1, 9):
		var f := float(i) / 9.0
		var side := snappedf(PX * 2.0 + 140.0 * f, PX)
		var at := from.lerp(to, f) - Vector2(side, side) * 0.5
		draw_rect(Rect2(at.snappedf(PX), Vector2(side, side)), Color(ArtPalette.tone("gold", -1), 0.05))


## `palm` is where the find rests; it bobs while examined.
func _draw_item(id: String, palm: Vector2, examined: bool) -> void:
	if not _icons.has(id):
		_icons[id] = ItemIconCatalog.load_icon(id)
	var icon: Texture2D = _icons[id]
	if icon == null:
		return
	var side := Vector2(32, 32) * PX
	var float_step := PX if examined and fposmod(_time * 2.0, 2.0) > 1.0 else 0.0
	var origin := palm - Vector2(side.x * 0.5, side.y - PX * 3.0 + float_step)
	draw_texture_rect(icon, Rect2(origin, side), false)


## Dark left side so the menu reads clearly.
func _draw_shade() -> void:
	var dark := Color(ArtPalette.OUTLINE, 0.92)
	var clear := Color(ArtPalette.OUTLINE, 0.0)
	var edge := size.x * 0.45
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(edge, 0), Vector2(edge, size.y), Vector2(0, size.y)]),
		PackedColorArray([dark, clear, clear, dark])
	)
