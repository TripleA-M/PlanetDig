extends RefCounted
class_name GenerationVersion
## Bump when cave/strata/chunk binary formats or gen rules change.


const WORLD_GEN_VERSION := 14 ## Deeper, wider biomes; layers shrink going down.


static func matches(stored: int) -> bool:
	return stored == WORLD_GEN_VERSION
