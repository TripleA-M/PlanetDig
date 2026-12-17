extends Object
class_name WeatherVariants
## Looks that each weather / ambient loop rotates between, plus the shared "how strong" tone.
## A variant multiplies the base numbers in FXLibrary / SurfacePrecip; wind < 0 blows the other way.
## WeatherSystem picks a new one every ROTATE_MIN..MAX seconds and crossfades to it.

## Overall strength of weather and ambient visuals.
const DENSITY_TONE := 0.65
const ALPHA_TONE := 0.75
## Fog density is a noise threshold: scaling it like particle counts makes the fog vanish.
const FOG_DENSITY_TONE := 0.95

const ROTATE_MIN_SEC := 35.0
const ROTATE_MAX_SEC := 70.0
const CROSSFADE_SEC := 4.0

## density: particle / fog amount; wind: slant and drift; speed: fall speed;
## size: flake or drop size; scale: fog billow size; ground: how low fog pools.
const LOOKS: Array[Dictionary] = [
	{"density": 1.0, "wind": 1.0, "speed": 1.0, "size": 1.0, "scale": 1.0, "ground": 1.0},
	{"density": 0.7, "wind": -0.7, "speed": 0.8, "size": 0.85, "scale": 1.35, "ground": 1.3},
	{"density": 1.15, "wind": 1.45, "speed": 1.2, "size": 0.9, "scale": 0.75, "ground": 0.7},
	{"density": 0.85, "wind": 0.35, "speed": 0.65, "size": 1.2, "scale": 1.7, "ground": 1.0},
	{"density": 0.9, "wind": -1.2, "speed": 1.1, "size": 1.05, "scale": 0.9, "ground": 1.5},
]

## Variant value key -> WeatherFX option it multiplies.
const _OPTION_KEYS := {
	"density": "density", "wind": "wind", "speed": "fall_speed",
	"size": "flake_size", "scale": "fog_scale", "ground": "ground_fog",
}


## Random look index, never the one that is showing now.
static func next_index(previous: int) -> int:
	if previous < 0:
		return randi() % LOOKS.size()
	return (previous + 1 + randi() % (LOOKS.size() - 1)) % LOOKS.size()


static func look(index: int) -> Dictionary:
	return LOOKS[posmod(index, LOOKS.size())]


## Tone down and apply a look to one WeatherFX option set.
static func shape(options: Dictionary, variant: Dictionary) -> Dictionary:
	var out := options.duplicate()
	for key in _OPTION_KEYS:
		var opt: String = _OPTION_KEYS[key]
		if out.has(opt):
			out[opt] = float(out[opt]) * float(variant.get(key, 1.0))
	if out.has("density"):
		out["density"] = clampf(
			float(out["density"]) * (FOG_DENSITY_TONE if out.has("fog_scale") else DENSITY_TONE), 0.0, 1.0
		)
	if out.has("wind"):
		out["wind"] = clampf(float(out["wind"]), -1.0, 1.0)
	if out.has("ground_fog"):
		out["ground_fog"] = clampf(float(out["ground_fog"]), 0.0, 1.0)
	if out.has("intensity"):
		out["intensity"] = float(out["intensity"]) * ALPHA_TONE
	return out


static func veil(color: Color) -> Color:
	return Color(color.r, color.g, color.b, color.a * ALPHA_TONE)
