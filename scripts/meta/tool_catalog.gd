extends Object
class_name ToolCatalog
## Dig-tool specials by dig_level (Hands=0 ... Singularity=5).


## Extra HP chips per successful dig hit (Resonance+).
static func chip_damage(dig_level: int) -> int:
	if dig_level >= 4:
		return 2
	return 1
