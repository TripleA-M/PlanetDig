extends CanvasLayer
class_name StarCover
## Deep space with twinkling pixel stars. Covers the scene load after New game, above everything,
## until CrashIntro has the identical picture up underneath and releases it.

const GROUP := "star_cover"
const FIRST_STAR := 70
const LAST_STAR := 260
const FADE_STEPS := 8.0
## Never leave the player stuck behind the cover.
const MAX_WAIT_SEC := 10.0

var _sky: Control
var _age := 0.0


## Fades the stars in over the menu, then changes scene behind them.
static func change_scene(tree: SceneTree, path: String, fade_sec: float) -> void:
	var cover := StarCover.new()
	tree.root.add_child(cover)
	var tw := cover.create_tween()
	tw.tween_method(cover._set_fade, 0.0, 1.0, fade_sec)
	tw.tween_callback(tree.change_scene_to_file.bind(path))


## Frees the cover if one is up. Returns true when there was one.
static func release(tree: SceneTree) -> bool:
	var cover := tree.get_first_node_in_group(GROUP)
	if cover == null:
		return false
	cover.remove_from_group(GROUP)
	cover.queue_free()
	return true


## Space stars, shifted up by `rise` pixels as the view tips down.
static func paint(canvas: CanvasItem, size: Vector2, rise: float) -> void:
	for i in range(FIRST_STAR, LAST_STAR):
		var rnd := seed_point(i)
		draw_star(canvas, Vector2(rnd.x * size.x, rnd.y * size.y - rise), i, 1.0)


static func seed_point(i: int) -> Vector2:
	return Vector2(fposmod(sin(i * 12.9898) * 43758.5453, 1.0), fposmod(sin(i * 78.233) * 43758.5453, 1.0))


## Twinkles in hard steps (no smooth fades); a few stars flare into a pixel cross.
## Timed off the clock so the cover and the intro stay in step.
static func draw_star(canvas: CanvasItem, at: Vector2, i: int, strength: float) -> void:
	const LEVELS := [0.3, 0.55, 1.0, 0.55]
	var time := Time.get_ticks_msec() * 0.001
	var step := (int(time * (2.0 + float(i % 5))) + i * 7) % LEVELS.size()
	var color := ArtPalette.tone("cyan", -1) if i % 11 == 0 else ArtPalette.tone("bone", -1)
	color.a = float(LEVELS[step]) * strength
	var p := at.snappedf(3.0)
	var px := 6.0 if i % 9 == 0 else 3.0
	canvas.draw_rect(Rect2(p, Vector2(px, px)), color)
	if i % 7 == 0 and step == 2:
		var arm := Color(color, color.a * 0.5)
		for offset in [Vector2(-px, 0), Vector2(px, 0), Vector2(0, -px), Vector2(0, px)]:
			canvas.draw_rect(Rect2(p + offset, Vector2(px, px)), arm)


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	_sky = Control.new()
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky.draw.connect(_draw_cover)
	add_child(_sky)
	_set_fade(0.0)


func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	## Smooth frames only: the load itself may stall for seconds and must not count.
	_age += minf(delta, 0.1)
	if _age > MAX_WAIT_SEC:
		release(get_tree())
		return
	_sky.queue_redraw()


func _set_fade(t: float) -> void:
	_sky.modulate.a = floorf(t * FADE_STEPS) / FADE_STEPS


func _draw_cover() -> void:
	_sky.draw_rect(Rect2(Vector2.ZERO, _sky.size), ArtPalette.tone("void", 0))
	paint(_sky, _sky.size, 0.0)
