extends Object
class_name HotbarCatalog
## Quick-use item catalog for top hotbar slots 1–4. Extend here — do not hardcode in HUD.


const SLOT_COUNT := 4

## Default assignment order (slot index → preferred item id).
const DEFAULT_SLOTS: Array[String] = [
	ItemCatalog.FLARE,
	ItemCatalog.RATION,
	ItemCatalog.BLAST_CHARGE,
	ItemCatalog.SCAFFOLD,
]


static func default_slots() -> PackedStringArray:
	var out := PackedStringArray()
	for id in DEFAULT_SLOTS:
		out.append(id)
	while out.size() < SLOT_COUNT:
		out.append("")
	return out


static func normalize_slot_id(id: String) -> String:
	var s := id.strip_edges()
	if s.is_empty():
		return ""
	if not is_hotbar_item(s):
		return ""
	return s


static func is_hotbar_item(id: String) -> bool:
	return (
		DEFAULT_SLOTS.has(id)
		or id == ItemCatalog.RESONANCE_CHARGE
		or id == ItemCatalog.LINE_CHARGE
		or ConsumableCatalog.has(id)
	)


static func display_name(id: String) -> String:
	if id.is_empty():
		return ""
	return ItemCatalog.display_name(id)


const _ITEM_ICON_SCRIPT: GDScript = preload("res://scripts/meta/item_icon_catalog.gd")


static func icon_path(id: String) -> String:
	## Prefer item icon catalog (blast/charge + item art); HUD chips as fallback.
	## Preload avoids class_name cache races when inventory/hotbar parse early.
	var p := str(_ITEM_ICON_SCRIPT.call("path", id))
	if not p.is_empty():
		return p
	match id:
		ItemCatalog.FLARE:
			return DigTokens.ICON_FLARE
		ItemCatalog.RATION:
			return DigTokens.ICON_RATION
		_:
			return ""


static func load_icon(id: String) -> Texture2D:
	return DigTokens.load_icon(icon_path(id)) as Texture2D


## True if the item can be activated from the hotbar (consumable / tool charge).
static func is_usable(id: String) -> bool:
	match id:
		ItemCatalog.FLARE, ItemCatalog.RATION, ItemCatalog.BLAST_CHARGE, ItemCatalog.LINE_CHARGE:
			return true
		_:
			return ConsumableCatalog.has(id)


static func use_hint(id: String) -> String:
	match id:
		ItemCatalog.FLARE:
			return "Light (press again)"
		ItemCatalog.RATION:
			return "Eat (press again)"
		ItemCatalog.BLAST_CHARGE:
			return "Blast (B or press again)"
		ItemCatalog.LINE_CHARGE:
			return "Line dig (V or press again)"
		_:
			return "Use (press again)" if ConsumableCatalog.has(id) else ""
