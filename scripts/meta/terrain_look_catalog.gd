extends Object
class_name TerrainLook
## Catalog for procedural terrain dressing (TerrainDecor / OreGlints).
## Per-tile rim + highlight colours, surface caps per tile + season, ore glint tints.
## New tile ids plug in here; TerrainDecor stays generic.

const W := preload("res://scripts/world/world_tiles.gd")


static func hash2(x: int, y: int) -> float:
	var h := int(x) * 374761393 + int(y) * 668265263
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0


## Dark lip on faces touching air.
static func rim_color(a: int) -> Color:
	match a:
		W.SNOW, W.ICE:
			return Color(0.18, 0.28, 0.42, 0.55)
		W.CRYSTAL, W.DIAMOND, W.PRISM_CRUST:
			return Color(0.08, 0.12, 0.28, 0.6)
		W.MAGMA_SEAM, W.MAGMA_ROCK:
			return Color(0.25, 0.04, 0.0, 0.65)
		W.TOXIC_ROCK:
			return Color(0.06, 0.16, 0.02, 0.6)
		W.SAND, W.SANDSTONE:
			return Color(0.32, 0.18, 0.06, 0.5)
		_:
			return Color(0.04, 0.025, 0.02, 0.62)


## Light top edge on exposed tops that carry no cap.
static func highlight_color(a: int) -> Color:
	match a:
		W.SNOW, W.ICE:
			return Color(0.9, 0.97, 1.0, 0.7)
		W.CRYSTAL, W.DIAMOND, W.PRISM_CRUST, W.VOID:
			return Color(0.75, 0.95, 1.0, 0.6)
		W.MAGMA_SEAM, W.MAGMA_ROCK:
			return Color(1.0, 0.55, 0.2, 0.55)
		W.TOXIC_ROCK:
			return Color(0.6, 0.95, 0.3, 0.5)
		_:
			return Color(1.0, 0.92, 0.78, 0.22)


## Surface cap for a sky-exposed top. Empty = no cap.
## Keys: base, light, tuft (max blade height px), flower (optional).
static func cap_for(a: int, season: String) -> Dictionary:
	match a:
		W.DIRT, W.GRASS:
			return _grass_cap(season)
		W.MUD:
			return {"base": Color(0.22, 0.32, 0.16), "light": Color(0.36, 0.48, 0.22), "tuft": 4}
		W.SAND, W.SANDSTONE:
			return {"base": Color(0.93, 0.8, 0.52), "light": Color(1.0, 0.92, 0.7), "tuft": 0}
		W.SNOW, W.ICE:
			return {"base": Color(0.94, 0.97, 1.0), "light": Color(1, 1, 1), "tuft": 0}
		W.ASH:
			return {"base": Color(0.36, 0.33, 0.32), "light": Color(0.95, 0.45, 0.18), "tuft": 2}
		W.PRISM_CRUST:
			return {"base": Color(0.45, 0.85, 0.95), "light": Color(0.85, 1.0, 1.0), "tuft": 3}
		W.VOID_SOIL:
			return {"base": Color(0.32, 0.18, 0.45), "light": Color(0.7, 0.45, 0.95), "tuft": 3}
		_:
			return {}


static func _grass_cap(season: String) -> Dictionary:
	match season:
		SeasonCatalog.FROST:
			return {"base": Color(0.88, 0.93, 0.97), "light": Color(1, 1, 1), "tuft": 2}
		SeasonCatalog.DROUGHT:
			return {"base": Color(0.62, 0.55, 0.25), "light": Color(0.82, 0.74, 0.38), "tuft": 4}
		SeasonCatalog.EMBER:
			return {"base": Color(0.58, 0.32, 0.14), "light": Color(0.88, 0.52, 0.2), "tuft": 4}
		SeasonCatalog.STORM:
			return {"base": Color(0.18, 0.4, 0.22), "light": Color(0.3, 0.58, 0.32), "tuft": 5}
		_:
			return {
				"base": Color(0.3, 0.55, 0.2), "light": Color(0.52, 0.78, 0.3), "tuft": 5,
				"flower": Color(0.98, 0.85, 0.35),
			}


## Twinkle tint for valuable tiles; alpha 0 = none.
static func glint_color(a: int) -> Color:
	match a:
		W.MINERAL:
			return Color(1.0, 0.85, 0.45, 1.0)
		W.ARTIFACT:
			return Color(0.95, 0.75, 1.0, 1.0)
		W.CRYSTAL, W.VOID:
			return Color(0.6, 0.95, 1.0, 1.0)
		W.DIAMOND:
			return Color(0.95, 1.0, 1.0, 1.0)
		W.SCRAP_SEAM:
			return Color(0.85, 0.85, 0.8, 0.8)
		W.MAGMA_SEAM:
			return Color(1.0, 0.5, 0.15, 1.0)
		W.RELIC_CACHE:
			return Color(0.6, 0.95, 1.0, 1.0)
		W.FOSSIL:
			return Color(1.0, 0.95, 0.8, 0.7)
		W.METEORITE:
			return Color(1.0, 0.75, 0.4, 1.0)
		W.COPPER_VEIN, W.EMBER_VEIN, W.ROCK_COPPER, W.ROCK_EMBER, W.ROCK_SAND:
			return Color(1.0, 0.8, 0.5, 0.8)
		W.FROST_VEIN, W.FUSED_GLASS, W.ROCK_FROST, W.ROCK_CRYSTAL:
			return Color(0.75, 0.95, 1.0, 0.8)
		W.SCRAP_VEIN, W.ROCK_SCRAP, W.ROCK_BOG, W.ROCK_VOID:
			return Color(0.9, 0.9, 0.95, 0.6)
		_:
			return Color(0, 0, 0, 0)


## Light a tile gives off underground (CaveLights). Empty dict = none.
## {color, energy, range} — colours from ArtPalette so glow matches the tile art.
static func emissive(a: int) -> Dictionary:
	match a:
		W.MAGMA_SEAM, W.MAGMA_ROCK:
			return {"color": ArtPalette.tone("ember", 2), "energy": 1.1, "range": 96.0}
		W.CRYSTAL, W.VOID:
			return {"color": ArtPalette.tone("cyan", 2), "energy": 0.7, "range": 72.0}
		W.DIAMOND:
			return {"color": ArtPalette.tone("ice", 3), "energy": 0.6, "range": 64.0}
		W.PRISM_CRUST:
			return {"color": ArtPalette.tone("violet", 2), "energy": 0.55, "range": 64.0}
		W.TOXIC_ROCK:
			return {"color": ArtPalette.tone("toxic", 2), "energy": 0.5, "range": 64.0}
		W.RELIC_CACHE:
			return {"color": ArtPalette.tone("cyan", 2), "energy": 0.6, "range": 64.0}
		W.VAULT_SEAL:
			return {"color": ArtPalette.tone("violet", 2), "energy": 0.5, "range": 56.0}
		W.METEORITE:
			return {"color": ArtPalette.tone("ember", 2), "energy": 0.7, "range": 64.0}
		W.FUSED_GLASS:
			return {"color": ArtPalette.tone("cyan", 2), "energy": 0.45, "range": 48.0}
		W.MINERAL:
			return {"color": ArtPalette.tone("gold", 2), "energy": 0.3, "range": 40.0}
		_:
			return {}
