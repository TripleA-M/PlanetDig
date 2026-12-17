extends Object
class_name DayCycle
## What the surface sky shows at a given day_phase: sun and moon arcs, sky tint, stars.
## Night limits match VisionCatalog, which still owns how dark it gets.

const SUNRISE := VisionCatalog.NIGHT_END
const SUNSET := VisionCatalog.NIGHT_START

## [phase, tint] keys around the clock; colours multiply the biome's sky.
const _TINTS: Array = [
	[0.00, Color(0.20, 0.24, 0.45)],
	[0.16, Color(0.24, 0.27, 0.48)],
	[0.23, Color(1.00, 0.68, 0.58)],
	[0.32, Color(1.00, 1.00, 1.00)],
	[0.62, Color(1.00, 1.00, 1.00)],
	[0.71, Color(1.00, 0.62, 0.45)],
	[0.79, Color(0.24, 0.27, 0.48)],
	[1.00, Color(0.20, 0.24, 0.45)],
]


static func sky_tint(phase: float) -> Color:
	var p := fposmod(phase, 1.0)
	for i in range(1, _TINTS.size()):
		var b: Array = _TINTS[i]
		if p <= float(b[0]):
			var a: Array = _TINTS[i - 1]
			var t := inverse_lerp(float(a[0]), float(b[0]), p)
			return (a[1] as Color).lerp(b[1] as Color, t)
	return _TINTS[0][1] as Color


## Softer version for the light falling on the ground.
static func light_tint(phase: float) -> Color:
	return Color.WHITE.lerp(sky_tint(phase), 0.45)


## 0 rising → 1 setting, or -1 while below the horizon.
static func sun_progress(phase: float) -> float:
	return _arc(phase, SUNRISE, SUNSET)


static func moon_progress(phase: float) -> float:
	return _arc(phase, SUNSET, SUNRISE)


static func star_amount(phase: float) -> float:
	return clampf((0.85 - sky_tint(phase).g) / 0.55, 0.0, 1.0)


static func _arc(phase: float, rise: float, set_at: float) -> float:
	var t := fposmod(phase - rise, 1.0) / fposmod(set_at - rise, 1.0)
	return t if t <= 1.0 else -1.0
