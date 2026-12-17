extends Object
class_name SeasonCatalog
## Planetary seasons: looks and weather only (sky tint, leaves, weather odds).


const BLOOM := "bloom"
const DROUGHT := "drought"
const FROST := "frost"
const STORM := "storm"
const EMBER := "ember"

const ORDER: Array[String] = [BLOOM, DROUGHT, FROST, STORM, EMBER]
## Mid-run season clock (seconds of active play per season). Rebirth also advances.
const DURATION_SEC := 420.0


static func normalize(id: String) -> String:
	var s := id.strip_edges().to_lower()
	if ORDER.has(s):
		return s
	return BLOOM


static func next_after(id: String) -> String:
	var cur := normalize(id)
	var i := ORDER.find(cur)
	if i < 0:
		return DROUGHT
	return ORDER[(i + 1) % ORDER.size()]


static func roll_from_seed(map_seed: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed if map_seed != 0 else 1
	return ORDER[rng.randi_range(0, ORDER.size() - 1)]


static func display_name(id: String) -> String:
	match normalize(id):
		BLOOM:
			return "Bloom"
		DROUGHT:
			return "Drought"
		FROST:
			return "Frost"
		STORM:
			return "Storm"
		EMBER:
			return "Ember"
		_:
			return "Bloom"


static func short_desc(id: String) -> String:
	match normalize(id):
		BLOOM:
			return "Green growth and gentle rain"
		DROUGHT:
			return "Dry air and sandstorms"
		FROST:
			return "Snow and clear cold nights"
		STORM:
			return "Rain, lightning and falling leaves"
		EMBER:
			return "Warm skies and drifting ash"
		_:
			return ""


static func sky_tint(id: String) -> Color:
	match normalize(id):
		DROUGHT:
			return Color(1.08, 0.95, 0.78)
		FROST:
			return Color(0.82, 0.92, 1.12)
		STORM:
			return Color(0.88, 0.86, 1.08)
		EMBER:
			return Color(1.12, 0.88, 0.78)
		_:
			return Color(0.85, 1.05, 0.88)
