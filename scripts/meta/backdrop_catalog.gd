extends Object
class_name BackdropCatalog
## Biome × depth backdrop themes for DepthBackground.
## SURFACE / DIRT / STONE are per backdrop key; DEEP / CRYSTAL are universal.


static func normalize_key(key: String) -> String:
	var k := key.strip_edges().to_lower()
	if k == "dusk":
		return "dusk"
	if k in ["verdant", "arid", "frost", "swamp", "ash", "prism", "void"]:
		return k
	return "verdant"


static func theme_for(biome_key: String, band: WorldTiles.DepthBand) -> Dictionary:
	var key := normalize_key(biome_key)
	match band:
		WorldTiles.DepthBand.SURFACE:
			return _surface(key)
		WorldTiles.DepthBand.DIRT:
			return _dirt(key)
		WorldTiles.DepthBand.STONE:
			return _stone(key)
		WorldTiles.DepthBand.DEEP:
			return _deep()
		_:
			return _crystal()


## Ambient brightness lift per band (0.6.67): daylight surface reads clearly; depth still darkens.
const BAND_AMBIENT_LIFT := {
	WorldTiles.DepthBand.SURFACE: 2.3,
	WorldTiles.DepthBand.DIRT: 1.75,
	WorldTiles.DepthBand.STONE: 1.4,
	WorldTiles.DepthBand.DEEP: 1.2,
}


static func ambient_for(biome_key: String, band: WorldTiles.DepthBand) -> Dictionary:
	var amb := _ambient_raw(biome_key, band)
	var lift: float = float(BAND_AMBIENT_LIFT.get(band, 1.1))
	var c: Color = amb["color"]
	amb["color"] = Color(minf(c.r * lift, 1.0), minf(c.g * lift, 1.0), minf(c.b * lift, 1.0))
	return amb


static func _ambient_raw(biome_key: String, band: WorldTiles.DepthBand) -> Dictionary:
	var key := normalize_key(biome_key)
	match band:
		WorldTiles.DepthBand.SURFACE:
			return _surface_amb(key)
		WorldTiles.DepthBand.DIRT:
			return _dirt_amb(key)
		WorldTiles.DepthBand.STONE:
			return _stone_amb(key)
		WorldTiles.DepthBand.DEEP:
			return {"energy": 0.38, "color": Color(0.10, 0.10, 0.16)}
		_:
			return {"energy": 0.42, "color": Color(0.18, 0.10, 0.28)}


static func _surface(key: String) -> Dictionary:
	match key:
		"arid":
			return _t(
				Color(0.72, 0.78, 0.95), Color(0.95, 0.82, 0.58),
				Color(0.70, 0.55, 0.32), Color(0.58, 0.42, 0.24), Color(0.48, 0.34, 0.18),
				Color(1.0, 0.88, 0.45, 0.75), "hills", 0.0
			)
		"frost":
			return _t(
				Color(0.55, 0.68, 0.92), Color(0.78, 0.88, 0.98),
				Color(0.48, 0.58, 0.72), Color(0.38, 0.48, 0.62), Color(0.28, 0.38, 0.52),
				Color(0.85, 0.95, 1.0, 0.7), "hills", 0.12
			)
		"swamp":
			return _t(
				Color(0.35, 0.48, 0.42), Color(0.22, 0.32, 0.24),
				Color(0.28, 0.40, 0.30), Color(0.22, 0.34, 0.24), Color(0.16, 0.26, 0.18),
				Color(0.45, 0.70, 0.40, 0.45), "hills", 0.05
			)
		"ash":
			return _t(
				Color(0.42, 0.32, 0.30), Color(0.55, 0.28, 0.18),
				Color(0.40, 0.28, 0.22), Color(0.32, 0.20, 0.16), Color(0.24, 0.14, 0.10),
				Color(1.0, 0.45, 0.22, 0.7), "ash_sky", 0.08
			)
		"prism":
			return _t(
				Color(0.38, 0.28, 0.62), Color(0.55, 0.42, 0.78),
				Color(0.42, 0.32, 0.58), Color(0.34, 0.24, 0.48), Color(0.26, 0.18, 0.40),
				Color(0.75, 0.55, 1.0, 0.75), "prism_sky", 0.35
			)
		"void":
			return _t(
				Color(0.12, 0.08, 0.22), Color(0.22, 0.10, 0.28),
				Color(0.22, 0.12, 0.32), Color(0.16, 0.08, 0.26), Color(0.10, 0.05, 0.18),
				Color(0.55, 0.30, 0.85, 0.55), "void_sky", 0.55
			)
		"dusk":
			return _t(
				Color(0.28, 0.22, 0.48), Color(0.75, 0.42, 0.35),
				Color(0.35, 0.28, 0.42), Color(0.28, 0.22, 0.34), Color(0.20, 0.16, 0.26),
				Color(1.0, 0.55, 0.35, 0.65), "hills", 0.25
			)
		_:
			## Verdant forest sky.
			return _t(
				Color(0.52, 0.70, 1.0), Color(0.82, 0.90, 1.0),
				Color(0.40, 0.58, 0.38), Color(0.30, 0.48, 0.30), Color(0.22, 0.38, 0.24),
				Color(1.0, 0.95, 0.7, 0.75), "hills", 0.0
			)


static func _dirt(key: String) -> Dictionary:
	match key:
		"arid":
			return _t(
				Color(0.42, 0.30, 0.16), Color(0.22, 0.14, 0.08),
				Color(0.52, 0.38, 0.20), Color(0.42, 0.30, 0.15), Color(0.32, 0.22, 0.10),
				Color(0.85, 0.62, 0.28, 0.4), "roots", 0.0
			)
		"frost":
			return _t(
				Color(0.28, 0.34, 0.44), Color(0.14, 0.18, 0.26),
				Color(0.40, 0.48, 0.58), Color(0.30, 0.38, 0.48), Color(0.20, 0.28, 0.38),
				Color(0.70, 0.85, 1.0, 0.35), "roots", 0.08
			)
		"swamp":
			return _t(
				Color(0.20, 0.28, 0.18), Color(0.10, 0.16, 0.10),
				Color(0.28, 0.38, 0.24), Color(0.22, 0.30, 0.18), Color(0.14, 0.22, 0.12),
				Color(0.40, 0.65, 0.32, 0.35), "roots", 0.0
			)
		"ash":
			return _t(
				Color(0.34, 0.20, 0.14), Color(0.16, 0.08, 0.06),
				Color(0.44, 0.26, 0.16), Color(0.34, 0.18, 0.12), Color(0.24, 0.12, 0.08),
				Color(0.95, 0.40, 0.18, 0.4), "roots", 0.04
			)
		"prism":
			return _t(
				Color(0.28, 0.18, 0.40), Color(0.14, 0.08, 0.22),
				Color(0.40, 0.26, 0.52), Color(0.30, 0.18, 0.42), Color(0.20, 0.12, 0.32),
				Color(0.70, 0.45, 1.0, 0.4), "roots", 0.12
			)
		"void":
			return _t(
				Color(0.16, 0.10, 0.24), Color(0.06, 0.04, 0.12),
				Color(0.26, 0.14, 0.36), Color(0.18, 0.10, 0.28), Color(0.12, 0.06, 0.20),
				Color(0.50, 0.28, 0.80, 0.4), "roots", 0.2
			)
		"dusk":
			return _t(
				Color(0.26, 0.16, 0.30), Color(0.12, 0.06, 0.14),
				Color(0.36, 0.22, 0.38), Color(0.28, 0.16, 0.30), Color(0.18, 0.10, 0.22),
				Color(0.90, 0.45, 0.30, 0.35), "roots", 0.1
			)
		_:
			## Verdant — mossy forest roots, not brown dirt.
			return _t(
				Color(0.22, 0.34, 0.20), Color(0.10, 0.18, 0.10),
				Color(0.32, 0.48, 0.28), Color(0.24, 0.38, 0.22), Color(0.16, 0.28, 0.16),
				Color(0.45, 0.75, 0.35, 0.45), "roots", 0.0
			)


static func _stone(key: String) -> Dictionary:
	match key:
		"arid":
			return _t(
				Color(0.28, 0.24, 0.18), Color(0.12, 0.10, 0.08),
				Color(0.42, 0.36, 0.26), Color(0.32, 0.28, 0.20), Color(0.22, 0.18, 0.14),
				Color(0.75, 0.60, 0.35, 0.28), "rock", 0.1
			)
		"frost":
			return _t(
				Color(0.18, 0.24, 0.32), Color(0.08, 0.12, 0.18),
				Color(0.34, 0.42, 0.52), Color(0.24, 0.32, 0.40), Color(0.16, 0.22, 0.30),
				Color(0.65, 0.80, 1.0, 0.28), "rock", 0.22
			)
		"swamp":
			return _t(
				Color(0.16, 0.22, 0.18), Color(0.06, 0.10, 0.08),
				Color(0.28, 0.36, 0.28), Color(0.20, 0.28, 0.22), Color(0.14, 0.18, 0.14),
				Color(0.45, 0.70, 0.40, 0.25), "rock", 0.12
			)
		"ash":
			return _t(
				Color(0.26, 0.16, 0.14), Color(0.10, 0.06, 0.05),
				Color(0.38, 0.24, 0.18), Color(0.28, 0.16, 0.12), Color(0.18, 0.10, 0.08),
				Color(1.0, 0.42, 0.20, 0.3), "rock", 0.14
			)
		"prism":
			return _t(
				Color(0.20, 0.16, 0.30), Color(0.08, 0.06, 0.14),
				Color(0.36, 0.28, 0.48), Color(0.26, 0.20, 0.38), Color(0.18, 0.14, 0.28),
				Color(0.70, 0.50, 1.0, 0.32), "rock", 0.28
			)
		"void":
			return _t(
				Color(0.12, 0.08, 0.20), Color(0.04, 0.02, 0.08),
				Color(0.24, 0.14, 0.34), Color(0.16, 0.10, 0.26), Color(0.10, 0.06, 0.18),
				Color(0.55, 0.30, 0.85, 0.3), "rock", 0.35
			)
		"dusk":
			return _t(
				Color(0.20, 0.14, 0.26), Color(0.08, 0.05, 0.12),
				Color(0.32, 0.22, 0.38), Color(0.24, 0.16, 0.30), Color(0.16, 0.10, 0.22),
				Color(0.95, 0.50, 0.35, 0.28), "rock", 0.2
			)
		_:
			return _t(
				Color(0.16, 0.22, 0.18), Color(0.07, 0.10, 0.09),
				Color(0.28, 0.36, 0.30), Color(0.20, 0.28, 0.22), Color(0.14, 0.20, 0.16),
				Color(0.50, 0.70, 0.45, 0.28), "rock", 0.14
			)


static func _deep() -> Dictionary:
	return _t(
		Color(0.07, 0.07, 0.11), Color(0.03, 0.03, 0.06),
		Color(0.15, 0.15, 0.22), Color(0.11, 0.11, 0.16), Color(0.08, 0.08, 0.12),
		Color(0.30, 0.55, 0.75, 0.25), "basalt", 0.4
	)


static func _crystal() -> Dictionary:
	return _t(
		Color(0.11, 0.05, 0.20), Color(0.04, 0.02, 0.09),
		Color(0.30, 0.12, 0.46), Color(0.22, 0.09, 0.36), Color(0.15, 0.07, 0.26),
		Color(0.55, 0.80, 1.0, 0.6), "crystal", 0.85
	)


static func _surface_amb(key: String) -> Dictionary:
	match key:
		"arid":
			return {"energy": 1.0, "color": Color(0.42, 0.36, 0.28)}
		"frost":
			return {"energy": 0.88, "color": Color(0.28, 0.36, 0.48)}
		"swamp":
			return {"energy": 0.78, "color": Color(0.22, 0.30, 0.24)}
		"ash":
			return {"energy": 0.72, "color": Color(0.38, 0.26, 0.20)}
		"prism":
			return {"energy": 0.90, "color": Color(0.34, 0.28, 0.48)}
		"void":
			return {"energy": 0.68, "color": Color(0.18, 0.12, 0.32)}
		"dusk":
			return {"energy": 0.82, "color": Color(0.32, 0.28, 0.42)}
		_:
			return {"energy": 0.95, "color": Color(0.35, 0.38, 0.48)}


static func _dirt_amb(key: String) -> Dictionary:
	match key:
		"arid":
			return {"energy": 0.66, "color": Color(0.36, 0.26, 0.14)}
		"frost":
			return {"energy": 0.58, "color": Color(0.22, 0.28, 0.38)}
		"swamp":
			return {"energy": 0.54, "color": Color(0.18, 0.26, 0.16)}
		"ash":
			return {"energy": 0.56, "color": Color(0.32, 0.18, 0.12)}
		"prism":
			return {"energy": 0.60, "color": Color(0.26, 0.18, 0.36)}
		"void":
			return {"energy": 0.50, "color": Color(0.14, 0.10, 0.24)}
		"dusk":
			return {"energy": 0.56, "color": Color(0.24, 0.16, 0.28)}
		_:
			return {"energy": 0.60, "color": Color(0.20, 0.30, 0.18)}


static func _stone_amb(key: String) -> Dictionary:
	match key:
		"arid":
			return {"energy": 0.50, "color": Color(0.28, 0.22, 0.16)}
		"frost":
			return {"energy": 0.46, "color": Color(0.16, 0.22, 0.32)}
		"swamp":
			return {"energy": 0.44, "color": Color(0.14, 0.20, 0.16)}
		"ash":
			return {"energy": 0.46, "color": Color(0.24, 0.14, 0.12)}
		"prism":
			return {"energy": 0.48, "color": Color(0.20, 0.16, 0.30)}
		"void":
			return {"energy": 0.40, "color": Color(0.12, 0.08, 0.20)}
		"dusk":
			return {"energy": 0.46, "color": Color(0.18, 0.14, 0.26)}
		_:
			return {"energy": 0.46, "color": Color(0.14, 0.20, 0.16)}


static func _t(
	top: Color, bottom: Color,
	ridge_far: Color, ridge_mid: Color, ridge_near: Color,
	accent: Color, style: String, stars: float
) -> Dictionary:
	return {
		"top": top,
		"bottom": bottom,
		"ridge_far": ridge_far,
		"ridge_mid": ridge_mid,
		"ridge_near": ridge_near,
		"accent": accent,
		"style": style,
		"stars": stars,
	}
