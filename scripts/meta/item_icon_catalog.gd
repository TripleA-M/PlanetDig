extends Object
class_name ItemIconCatalog
## Paths for inventory / hotbar / in-hand item icons. Procedural digger-style PNGs under art/ui/icons/items/.


const DIR := "res://art/ui/icons/items/"


static func normalize_id(id: String) -> String:
	return id.strip_edges()


static func path(id: String) -> String:
	var sid := normalize_id(id)
	if sid.is_empty():
		return ""
	## Prefer dedicated item icon; fall back empty (UI uses category ColorRect).
	var p := DIR + "icon_%s.png" % sid
	if ResourceLoader.exists(p):
		return p
	## HUD survivals for a few shared chips / new mats without dedicated art yet.
	match sid:
		ItemCatalog.ORE:
			return DigTokens.ICON_ORE
		ItemCatalog.SCRAP:
			return DigTokens.ICON_SCRAP
		ItemCatalog.WOOD:
			return DIR + "icon_scrap.png"
		ItemCatalog.FIBER:
			return DIR + "icon_ration.png"
		ItemCatalog.RATION:
			return DigTokens.ICON_RATION
		ItemCatalog.FLARE:
			return DigTokens.ICON_FLARE
		ItemCatalog.SUNSTONE:
			return DIR + "icon_crystal.png"
		ItemCatalog.FROST_IRON, ItemCatalog.BOG_IRON:
			return DIR + "icon_mineral.png"
		ItemCatalog.LINE_CHARGE:
			return DIR + "icon_blast_charge.png"
		_:
			return ""


static func load_icon(id: String) -> Texture2D:
	return DigTokens.load_icon(path(id))


static func has_icon(id: String) -> bool:
	return not path(id).is_empty()
