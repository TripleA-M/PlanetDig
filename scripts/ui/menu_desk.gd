extends Object
class_name MenuDesk
## The workshop around the title-screen rig: wall, shelf, hanging tools, desk and props.
## Everything is blocks on the same art-pixel grid as the robot (MenuCloseup.PX).

const PX := MenuCloseup.PX
## Half the desk width in art pixels: just wide enough to hide the lowered hands and finds.
const HALF := 70.0

## Small props as pixel maps. Letters pick a ramp tone from INKS; "." is empty, "#" outline.
const INKS := {
	"i": ["iron", 1], "I": ["iron", 2], "L": ["iron", 3], "w": ["wood", 1], "W": ["wood", 2],
	"b": ["brass", 1], "B": ["brass", 2], "c": ["cyan", 1], "C": ["cyan", 2], "r": ["red", 1],
	"R": ["red", 2], "e": ["ember", 2], "o": ["bone", 2], "t": ["toxic", 1], "T": ["toxic", 2],
}
const WRENCH := [
	".##...##.", "#LL#.#LL#", "#LL###LL#", "#IIIIIII#", ".##III##.", "...#I#...", "...#I#...",
	"...#I#...", "...#I#...", "..##I##..", "..#III#..", "..#I#I#..", "..##.##..",
]
const HAMMER := [
	"#########..", "#LLLLIIII#.", "#IIIIiiii#.", "#########..", "...#WW#....", "...#Ww#....",
	"...#Ww#....", "...#Ww#....", "...#Ww#....", "...#Ww#....", "...#ww#....", "...####....",
]
const JAR := [
	".######.", ".#BBBB#.", "########", "#C....c#", "#CooTTc#", "#CoTTtc#", "#CTTttc#",
	"#TTTttt#", "#tttttt#", "########",
]
const MUG := [
	"#########..", "#LLLLLLL#..", "#RRRRRRR###", "#RrrrrrR#.#", "#RrooorR#.#", "#RrooorR###",
	"#RrrrrrR#..", "#rrrrrrr#..", ".#######...",
]
const BOLTS := ["..###......", ".#LII#.###.", ".#IiI##LI#.", "..###.#Ii#.", ".......###."]
const DRIVER := ["#############..", "#RRRR#LLLLLLI#.", "#rrrr#iiiiiii#.", "#############.."]


static func stamp(on: CanvasItem, map: Array, at: Vector2) -> void:
	for y in map.size():
		var row: String = map[y]
		for x in row.length():
			var key := row[x]
			if key == ".":
				continue
			var color := ArtPalette.OUTLINE
			if INKS.has(key):
				color = ArtPalette.tone(str(INKS[key][0]), int(INKS[key][1]))
			on.draw_rect(Rect2(at + Vector2(x, y) * PX, Vector2(PX, PX)), color)


static func block(on: CanvasItem, at: Vector2, w: float, h: float, color: Color) -> void:
	on.draw_rect(Rect2(at, Vector2(w, h) * PX), color)


## Riveted plating, a stepped pool of light, a shelf of jars and a tool rail.
static func draw_wall(on: CanvasItem, centre: float, top: float, time: float) -> void:
	var size: Vector2 = (on as Control).size
	on.draw_rect(Rect2(Vector2.ZERO, size), ArtPalette.tone("void", 0))
	var light := Vector2(centre, top + 220.0)
	for i in range(6, 0, -1):
		on.draw_circle(light, 120.0 * i, Color(ArtPalette.tone("ember", 1), 0.035))
	var left := centre - 119.0 * PX
	for i in range(-2, 8):
		var x := left + i * 40.0 * PX
		on.draw_rect(Rect2(x, 0, PX, size.y), Color(ArtPalette.OUTLINE, 0.7))
		on.draw_rect(Rect2(x + PX, 0, PX, size.y), Color(ArtPalette.tone("iron", 0), 0.35))
		for y in range(2, 108, 22):
			block(on, Vector2(x + PX * 3.0, y * PX), 2, 2, Color(ArtPalette.tone("iron", 1), 0.7))
			block(on, Vector2(x - PX * 4.0, y * PX), 2, 2, Color(ArtPalette.tone("iron", 1), 0.7))
	## Shelf with sample jars, right of the rig.
	var shelf := Vector2(centre + 46.0 * PX, top - 8.0 * PX)
	for i in 3:
		stamp(on, JAR, shelf + Vector2(2 + i * 12, -10) * PX)
	block(on, shelf, 38, 1, ArtPalette.OUTLINE)
	block(on, shelf + Vector2(0, PX), 38, 2, ArtPalette.tone("wood", 1))
	block(on, shelf + Vector2(0, 3.0 * PX), 38, 1, ArtPalette.OUTLINE)
	## Tool rail on the left, beside the menu.
	var rail := Vector2(centre - 62.0 * PX, top - 14.0 * PX)
	block(on, rail, 34, 1, ArtPalette.tone("iron", 2))
	block(on, rail + Vector2(0, PX), 34, 1, ArtPalette.OUTLINE)
	stamp(on, WRENCH, rail + Vector2(4, 2) * PX)
	stamp(on, HAMMER, rail + Vector2(19, 2) * PX)
	## Status lamp blinking over the shelf.
	var on_beat := fposmod(time, 1.6) < 0.8
	block(on, shelf + Vector2(15, -20) * PX, 4, 4, ArtPalette.OUTLINE)
	block(on, shelf + Vector2(16, -19) * PX, 2, 2, ArtPalette.tone("toxic", 2 if on_beat else 0))


## The desk hides everything below its edge: legs, lowered hands and sunken finds.
static func draw_desk(on: CanvasItem, centre: float, y: float, time: float) -> void:
	var size: Vector2 = (on as Control).size
	var left := centre - HALF * PX
	var width := HALF * 2.0 * PX
	on.draw_rect(Rect2(left - PX, y, width + PX * 2.0, size.y - y), ArtPalette.OUTLINE)
	on.draw_rect(Rect2(left, y + PX * 8.0, width, size.y - y - PX * 8.0), ArtPalette.tone("wood", 0))
	## Thick top: highlight, planks, shadow lip.
	on.draw_rect(Rect2(left, y + PX, width, PX), ArtPalette.tone("wood", 3))
	on.draw_rect(Rect2(left, y + PX * 2.0, width, PX * 3.0), ArtPalette.tone("wood", 2))
	on.draw_rect(Rect2(left, y + PX * 5.0, width, PX), ArtPalette.tone("wood", 1))
	for i in range(-3, 3):
		var x := centre + i * 23.0 * PX
		block(on, Vector2(x, y + PX * 2.0), 1, 3, ArtPalette.tone("wood", 0))
		block(on, Vector2(x + PX * 7.0, y + PX * 3.0), 6, 1, ArtPalette.tone("wood", 1))
	## Drawers with brass handles.
	for i in range(-1, 2):
		var at := Vector2(centre + (i * 46.0 - 21.0) * PX, y + PX * 11.0)
		block(on, at, 42, 27, ArtPalette.OUTLINE)
		block(on, at + Vector2(PX, PX), 40, 25, ArtPalette.tone("wood", 1))
		block(on, at + Vector2(PX, PX), 40, 1, ArtPalette.tone("wood", 2))
		block(on, at + Vector2(14, 9) * PX, 14, 4, ArtPalette.OUTLINE)
		block(on, at + Vector2(15, 10) * PX, 12, 1, ArtPalette.tone("brass", 2))
		block(on, at + Vector2(15, 11) * PX, 12, 1, ArtPalette.tone("brass", 0))
		for corner in [Vector2(3, 3), Vector2(37, 3), Vector2(3, 22), Vector2(37, 22)]:
			block(on, at + corner * PX, 1, 1, ArtPalette.tone("iron", 2))
	## Props standing on the desk, clear of where the finds are held.
	stamp(on, BOLTS, Vector2(centre - 66.0 * PX, y - 4.0 * PX))
	stamp(on, DRIVER, Vector2(centre - 20.0 * PX, y + PX))
	## Blueprint sheet lying over the desk edge.
	var plan := Vector2(centre + 26.0 * PX, y + PX)
	block(on, plan, 20, 8, ArtPalette.OUTLINE)
	block(on, plan + Vector2(PX, 0), 18, 7, ArtPalette.tone("cyan", 0))
	for i in 3:
		block(on, plan + Vector2(3, 1 + i * 2) * PX, 9 - i * 2, 1, ArtPalette.tone("cyan", 2))
	block(on, plan + Vector2(14, 2) * PX, 3, 3, ArtPalette.tone("cyan", 3))
	var mug := Vector2(centre + 56.0 * PX, y - 8.0 * PX)
	stamp(on, MUG, mug)
	for i in 3:
		var age := fposmod(time * 0.7 + i * 0.33, 1.0)
		var sway := 1.0 if int(age * 4.0 + i) % 2 == 0 else 0.0
		block(on, mug + Vector2(2 + i % 2 * 2 + sway, -2.0 - floorf(age * 8.0)) * PX, 1, 1,
			Color(ArtPalette.tone("bone", -1), 0.6 * (1.0 - age)))
