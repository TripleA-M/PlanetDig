extends Object
class_name ToolCatalog
## Dig-tool specials by dig_level (Stub Drill=0 ... Singularity=5).


## Extra HP chips per successful dig hit (Resonance+).
static func chip_damage(dig_level: int) -> int:
	if dig_level >= 4:
		return 2
	return 1


const _ICON := "res://art/ui/icons/icon_tool_%d.png"
const ICON_TIERS := 6


static func icon(dig_level: int) -> Texture2D:
	return load(_ICON % clampi(dig_level, 0, ICON_TIERS - 1)) as Texture2D
