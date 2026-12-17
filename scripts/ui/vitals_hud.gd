extends CanvasLayer
class_name VitalsHud
## Hull (HP) bar, bottom-left: delayed damage chip, numbers, low-HP pulse + red vignette.

const BAR_SIZE := Vector2(300, 24)
const MARGIN := Vector2(24, 28)
const CHIP_DELAY := 0.45
const CHIP_SPEED := 0.6 ## fraction of max per second
const LOW_FRACTION := 0.3

var _canvas: Control
var _shown: float = 1.0 ## displayed fraction (snaps down instantly, eases up)
var _chip: float = 1.0 ## trailing damage chip
var _chip_wait: float = 0.0
var _flash: float = 0.0
var _heal_flash: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	layer = 6
	_canvas = Control.new()
	_canvas.name = "VitalsCanvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)
	var st := GameStateStore.get_state()
	st.player_hurt.connect(_on_hurt)
	st.player_healed.connect(_on_healed)
	var f := _fraction()
	_shown = f
	_chip = f


func _fraction() -> float:
	var st := GameStateStore.get_state()
	var m := st.max_hp()
	return clampf(st.hp / m, 0.0, 1.0) if m > 0.0 else 0.0


func _on_hurt(amount: float, _source: String) -> void:
	## Small ticks (climate) get a faint flash; real hits flash hard.
	_flash = maxf(_flash, clampf(amount / 20.0, 0.12, 1.0))
	_chip_wait = CHIP_DELAY


func _on_healed(_amount: float) -> void:
	_heal_flash = 1.0


func _process(delta: float) -> void:
	_time += delta
	var f := _fraction()
	if f < _shown:
		_shown = f
	else:
		_shown = move_toward(_shown, f, delta * 0.8)
	if _chip < _shown:
		_chip = _shown
	elif _chip_wait > 0.0:
		_chip_wait -= delta
	else:
		_chip = move_toward(_chip, _shown, delta * CHIP_SPEED)
	_flash = maxf(0.0, _flash - delta * 2.5)
	_heal_flash = maxf(0.0, _heal_flash - delta * 2.0)
	_canvas.queue_redraw()


func _on_draw() -> void:
	var vp := _canvas.size
	var st := GameStateStore.get_state()
	var f := _fraction()
	var low := f <= LOW_FRACTION and f > 0.0
	# Vignette: red edges on hit or low hull.
	var vig := _flash * 0.45
	if low:
		vig = maxf(vig, (0.18 + 0.12 * sin(_time * 5.0)) * (1.0 - f / LOW_FRACTION))
	if vig > 0.01:
		_draw_vignette(vp, Color(0.8, 0.05, 0.05, vig))
	var origin := Vector2(MARGIN.x, vp.y - MARGIN.y - BAR_SIZE.y)
	var frame := Rect2(origin - Vector2(3, 3), BAR_SIZE + Vector2(6, 6))
	_canvas.draw_style_box(DigTokens.make_frame("panel", 14, 0, 0), frame.grow(8))
	var inner := Rect2(origin, BAR_SIZE)
	_canvas.draw_rect(inner, Color(0.16, 0.08, 0.08, 0.9))
	if _chip > _shown:
		_canvas.draw_rect(Rect2(origin, Vector2(BAR_SIZE.x * _chip, BAR_SIZE.y)), Color(0.95, 0.85, 0.6, 0.85))
	var col := DigTokens.OK.lerp(DigTokens.WARNING, clampf((0.65 - f) / 0.35, 0.0, 1.0))
	if f <= LOW_FRACTION:
		col = DigTokens.DANGER.lightened(0.15 * (0.5 + 0.5 * sin(_time * 8.0)))
	col = col.lerp(Color.WHITE, _flash * 0.5 + _heal_flash * 0.3)
	var fill := Rect2(origin, Vector2(BAR_SIZE.x * _shown, BAR_SIZE.y))
	_canvas.draw_rect(fill, col)
	_canvas.draw_rect(Rect2(origin, Vector2(fill.size.x, 4)), Color(1, 1, 1, 0.22))
	# Segment ticks every 25 HP.
	var m := st.max_hp()
	var step := 25.0
	var hp_tick := step
	while hp_tick < m - 0.5:
		var x := origin.x + BAR_SIZE.x * hp_tick / m
		_canvas.draw_line(Vector2(x, origin.y), Vector2(x, origin.y + BAR_SIZE.y), Color(0, 0, 0, 0.35), 1.0)
		hp_tick += step
	var txt := "HULL  %d / %d" % [int(ceil(st.hp)), int(m)]
	var fs := DigTokens.FONT_BODY
	var tpos := origin + Vector2(8, BAR_SIZE.y - 6)
	DigTokens.draw_text(_canvas, tpos, txt, DigTokens.TEXT_PRIMARY, fs)


func _draw_vignette(vp: Vector2, c: Color) -> void:
	var w := minf(vp.x, vp.y) * 0.18
	var clear := Color(c.r, c.g, c.b, 0.0)
	_draw_grad(Rect2(0, 0, vp.x, w), c, clear, true)
	_draw_grad(Rect2(0, vp.y - w, vp.x, w), clear, c, true)
	_draw_grad(Rect2(0, 0, w, vp.y), c, clear, false)
	_draw_grad(Rect2(vp.x - w, 0, w, vp.y), clear, c, false)


func _draw_grad(r: Rect2, a: Color, b: Color, vertical: bool) -> void:
	var pts := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)])
	var cols: PackedColorArray
	if vertical:
		cols = PackedColorArray([a, a, b, b])
	else:
		cols = PackedColorArray([a, b, b, a])
	_canvas.draw_polygon(pts, cols)
