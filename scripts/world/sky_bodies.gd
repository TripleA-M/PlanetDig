extends Object
class_name SkyBodies
## Draws the pixel sun and moon on their arcs. Position depends only on the time of day;
## the sun's noon colour comes from the biome backdrop.

const SUN_RADIUS := 13
const MOON_RADIUS := 10
const _HORIZON := 0.5 ## fraction of the view height; the ridges hide what sits this low
const _PEAK := 0.38
const _LOW_SUN := Color(1.0, 0.5, 0.25)
const _MOON := Color(0.84, 0.88, 1.0)
const _CRATER := Color(0.62, 0.68, 0.85)


static func draw(canvas: CanvasItem, origin: Vector2, size: Vector2, phase: float, sun_color: Color, alpha: float) -> void:
	var sun := DayCycle.sun_progress(phase)
	if sun >= 0.0:
		var high := sin(sun * PI)
		var col := _LOW_SUN.lerp(Color(sun_color, 1.0).lightened(0.2), clampf(high * 2.0, 0.0, 1.0))
		var at := _on_arc(origin, size, sun)
		_disc(canvas, at, SUN_RADIUS + 12, Color(col, 0.12 * alpha))
		_disc(canvas, at, SUN_RADIUS + 5, Color(col, 0.28 * alpha))
		_disc(canvas, at, SUN_RADIUS, Color(col, alpha))
	var moon := DayCycle.moon_progress(phase)
	if moon >= 0.0:
		var at := _on_arc(origin, size, moon)
		_disc(canvas, at, MOON_RADIUS + 5, Color(_MOON, 0.14 * alpha))
		_disc(canvas, at, MOON_RADIUS, Color(_MOON, alpha))
		for crater in [Rect2(-5, -3, 4, 3), Rect2(1, 2, 3, 3), Rect2(2, -6, 2, 2)]:
			canvas.draw_rect(Rect2(at + crater.position, crater.size), Color(_CRATER, alpha))


static func _on_arc(origin: Vector2, size: Vector2, t: float) -> Vector2:
	return (origin + Vector2(
		size.x * lerpf(0.08, 0.92, t), size.y * (_HORIZON - _PEAK * sin(t * PI))
	)).round()


## One-pixel rows, so the circle keeps hard stepped edges.
static func _disc(canvas: CanvasItem, center: Vector2, radius: int, color: Color) -> void:
	for dy in range(-radius, radius):
		var half := roundf(sqrt(maxf(0.0, float(radius * radius) - pow(float(dy) + 0.5, 2.0))))
		canvas.draw_rect(Rect2(center.x - half, center.y + float(dy), half * 2.0, 1.0), color)
