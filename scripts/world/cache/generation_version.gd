extends RefCounted
class_name GenerationVersion
## Bump when cave/strata/chunk binary formats or gen rules change.


const WORLD_GEN_VERSION := 18 ## Fewer dirt ore veins (re-cut stale v17 chunks).


static func matches(stored: int) -> bool:
	return stored == WORLD_GEN_VERSION
