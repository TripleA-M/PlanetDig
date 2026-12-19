extends Object
class_name HazardCatalog
## Hidden dig hazards and depth scaling. Tune here; HazardSystem applies, HazardFx draws.
## Hazards are not stored in the world: each cell's hazard is a stable hash of (seed, cell), so
## generation output is unchanged and a dug cell never triggers twice (it is no longer solid).
##   gas      — pocket in rock: hisses when chipped, releases a toxic cloud when broken open.
##   lava     — pocket deep down: faint warm speckle; breaking it lets lava gush and flow.
##   unstable — cracked rock: crumbles shortly after the rig stands on it or loses support.
## Deeper = more hazards AND richer ore (ore_mult).

const GAS := "gas"
const LAVA := "lava"
const UNSTABLE := "unstable"

## Depth fraction (0 = surface, 1 = world floor) where each hazard starts, and its chance per
## qualifying cell at that start and at the floor (linear in between).
const RULES := {
	GAS: {"from": 0.10, "chance_top": 0.004, "chance_bottom": 0.022, "salt": 7919},
	LAVA: {"from": 0.42, "chance_top": 0.003, "chance_bottom": 0.014, "salt": 104729},
	UNSTABLE: {"from": 0.05, "chance_top": 0.010, "chance_bottom": 0.045, "salt": 1299709},
}

## Rock a hazard can sit in (never ore, loot, loose ground, lakes or the crater rock).
const GAS_HOSTS: Array[int] = [WorldTiles.STONE, WorldTiles.DEEP_STONE, WorldTiles.TOXIC_ROCK,
	WorldTiles.SANDSTONE, WorldTiles.IRON_ROCK]
const LAVA_HOSTS: Array[int] = [WorldTiles.DEEP_STONE, WorldTiles.MAGMA_SEAM, WorldTiles.STONE]
const UNSTABLE_HOSTS: Array[int] = [WorldTiles.DIRT, WorldTiles.STONE, WorldTiles.DEEP_STONE,
	WorldTiles.SANDSTONE, WorldTiles.MUD]

## No hazards this close to the crash site (columns either side of spawn, rows under the crater).
const SAFE_RADIUS := 14
const SAFE_DEPTH := 24

## Gas cloud.
const GAS_DPS := 6.0
const GAS_RADIUS := 2.6 ## cells
const GAS_LIFE := 10.0
## Lava.
const LAVA_CONTACT_DPS := 14.0
const LAVA_VOLUME_MIN := 6
const LAVA_VOLUME_MAX := 12
const LAVA_STEP_SEC := 0.12
const LAVA_COOL_SEC := 16.0
const LAVA_MAX_CELLS := 220
## Lava cools into this rock (diggable).
const LAVA_COOLS_TO := WorldTiles.MAGMA_SEAM
## Unstable rock: warning time before it gives way, and the hit if it lands on the rig.
const CRUMBLE_WARN_SEC := 0.7
const CRUMBLE_HIT := 8.0

## Ore richness: x1 at the surface up to x(1 + ORE_DEPTH_BONUS) at the world floor.
const ORE_DEPTH_BONUS := 1.0


static func depth_frac(cell_y: int, surface_y: int, height: int) -> float:
	if height <= surface_y:
		return 0.0
	return clampf(float(cell_y - surface_y) / float(height - surface_y), 0.0, 1.0)


static func ore_mult(depth: float) -> float:
	return 1.0 + ORE_DEPTH_BONUS * clampf(depth, 0.0, 1.0)


static func chance(kind: String, depth: float) -> float:
	var r: Dictionary = RULES.get(kind, {})
	if r.is_empty() or depth < float(r["from"]):
		return 0.0
	var k := (depth - float(r["from"])) / maxf(1.0 - float(r["from"]), 0.001)
	return lerpf(float(r["chance_top"]), float(r["chance_bottom"]), k)


static func hosts(kind: String) -> Array[int]:
	match kind:
		GAS:
			return GAS_HOSTS
		LAVA:
			return LAVA_HOSTS
		_:
			return UNSTABLE_HOSTS


## Stable 0..1 roll for a canonical cell.
static func roll(world_seed: int, cell: Vector2i, salt: int) -> float:
	var h: int = (cell.x * 73856093) ^ (cell.y * 19349663) ^ (world_seed * 83492791) ^ (salt * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(posmod(h, 1000003)) / 1000003.0


## Hazard hidden in `canonical` (wrapped) cell holding `atlas`; "" for none.
## Order matters: lava beats gas beats unstable when rolls overlap.
static func kind_at(st: GameStateStore, canonical: Vector2i, atlas: int) -> String:
	if st == null or atlas < 0 or is_safe_zone(st, canonical):
		return ""
	var depth := depth_frac(canonical.y, st.surface_y_tiles, st.world_height_tiles)
	for kind in [LAVA, GAS, UNSTABLE]:
		if not hosts(kind).has(atlas):
			continue
		var c := chance(kind, depth)
		if c > 0.0 and roll(st.world_seed, canonical, int(RULES[kind]["salt"])) < c:
			return kind
	return ""


static func is_safe_zone(st: GameStateStore, canonical: Vector2i) -> bool:
	if st.world_width_tiles <= 0:
		return true
	var half := st.world_width_tiles / 2
	var dx := posmod(canonical.x - st.world_spawn_x + half, st.world_width_tiles) - half
	return absi(dx) <= SAFE_RADIUS and canonical.y <= st.world_crater_floor_y + SAFE_DEPTH


static func source_label(kind: String) -> String:
	match kind:
		GAS:
			return "Gas pocket"
		LAVA:
			return "Lava"
		_:
			return ""
