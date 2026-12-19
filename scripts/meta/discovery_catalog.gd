extends Object
class_name DiscoveryCatalog
## Things to find underground: ruins with relic caches, sealed vaults, fossils, one landmark per
## surface biome, mother-lode (jackpot) ore and the rig's recovered logs.
## Placement: DiscoveryPlanner (world gen). Runtime: DiscoverySystem. Art: tiles RUIN_BRICK,
## RELIC_CACHE, VAULT_SEAL, FOSSIL (tools/gen_terrain_tiles_hd.py).

## --- Ruins ------------------------------------------------------------------

## Room shapes DiscoveryPlanner can build. Each is varied further by size and damage rolls.
const RUIN_HALL := "hall" ## Long room, doorways both ends, caches along the floor.
const RUIN_SHRINE := "shrine" ## Tall room, central pillar with a cache on top.
const RUIN_TOWER := "tower" ## Narrow shaft with broken floors every few rows.
const RUIN_CRYPT := "crypt" ## Low, wide room with cache alcoves in the walls.
const RUIN_EFFIGY := "effigy" ## Rare: the back wall shows a figure. Looks familiar.
const RUIN_KINDS: Array[String] = [RUIN_HALL, RUIN_SHRINE, RUIN_TOWER, RUIN_CRYPT, RUIN_EFFIGY]
const RUIN_WEIGHTS := {RUIN_HALL: 3.0, RUIN_SHRINE: 2.0, RUIN_TOWER: 1.5, RUIN_CRYPT: 2.0, RUIN_EFFIGY: 0.4}

## One ruin per this many columns of world width (more inside the Ancient Ruins stratum).
const RUIN_COLUMNS_EACH := 70
## Ruins sit at least this many rows under the local surface, and stay off the world floor.
const RUIN_MIN_DEPTH := 14
const RUIN_FLOOR_MARGIN := 10
## Missing-brick chance (decay) for each wall cell; deeper ruins are better kept.
const RUIN_DECAY := 0.12

## --- Vaults -----------------------------------------------------------------

## Vaults: deep, sealed rooms. Every seal cell of one vault opens with a single Vault Key.
const VAULT_COUNT_MIN := 1
const VAULT_COUNT_MAX := 3
const VAULT_MIN_DEPTH_FRAC := 0.35
const VAULT_W := 9
const VAULT_H := 6

## --- Fossils ----------------------------------------------------------------

## Fossils per 100 columns of world width, in stone between these depth fractions.
const FOSSILS_PER_100_COLUMNS := 16
const FOSSIL_DEPTH := Vector2(0.06, 0.7)

## --- Mother lode (jackpot ore) ---------------------------------------------

## Some ore blocks are a mother lode: rolled per cell from the seed (nothing stored).
const JACKPOT_TILES: Array[int] = [
	WorldTiles.MINERAL, WorldTiles.IRON_ROCK, WorldTiles.CRYSTAL, WorldTiles.DIAMOND,
]
const JACKPOT_CHANCE_TOP := 0.025
const JACKPOT_CHANCE_BOTTOM := 0.07
## Extra ore: base x this range, then x HazardCatalog.ore_mult like normal ore.
const JACKPOT_ORE := Vector2i(10, 18)
const JACKPOT_SALT := 0x51A7


## --- Landmarks ---------------------------------------------------------------

## One per surface biome in the world: a brick monolith on the surface with a crypt under it.
const LANDMARKS := {
	"forest": {"name": "Rootbound Spire", "item": "wood"},
	"desert": {"name": "Sunken Obelisk", "item": "sunstone"},
	"tundra": {"name": "Frozen Beacon", "item": "frost_iron"},
	"swamp": {"name": "Drowned Gate", "item": "bog_iron"},
	"ashland": {"name": "Cinder Throne", "item": "ember_crystal"},
	"canyon": {"name": "Echo Pillar", "item": "sunstone"},
	"crystal_waste": {"name": "Prism Needle", "item": "crystal"},
	"voidscar": {"name": "Hollow Mark", "item": "void_fragment"},
}
## How close (cells) the rig must come for the landmark to be logged.
const LANDMARK_LOG_RADIUS := 10
## Easter egg: a second wreck on the far side of the planet.
const TWIN_WRECK := "twin_wreck"
const TWIN_WRECK_NAME := "The Other Wreck"


static func landmark_name(id: String) -> String:
	if id == TWIN_WRECK:
		return TWIN_WRECK_NAME
	var d: Dictionary = LANDMARKS.get(id, {})
	return str(d.get("name", "Unknown Structure"))


## --- Relic cache loot ---------------------------------------------------------

## Weighted loot rows: [item, min, max, weight, min_depth_frac].
const CACHE_LOOT := [
	["scrap", 2, 5, 10.0, 0.0],
	["artifact", 1, 1, 6.0, 0.0],
	["iron_plate", 1, 2, 6.0, 0.0],
	["wire_coil", 1, 2, 5.0, 0.0],
	["lens", 1, 1, 4.0, 0.0],
	["flare", 1, 3, 4.0, 0.0],
	["ration", 1, 2, 4.0, 0.0],
	["patch_kit", 1, 1, 3.0, 0.1],
	["blast_charge", 1, 2, 3.0, 0.1],
	["line_charge", 1, 2, 2.5, 0.15],
	["circuit", 1, 1, 3.0, 0.15],
	["relic_circuit", 1, 1, 3.5, 0.2],
	["coolant_cell", 1, 1, 2.0, 0.3],
	["overcharge_cell", 1, 1, 1.5, 0.3],
	["crystal", 1, 2, 2.0, 0.35],
	["vault_key", 1, 1, 1.2, 0.2],
	["core_shard", 1, 1, 0.6, 0.6],
]
## Vault caches add these on top (rig parts are rare elsewhere).
const VAULT_LOOT := [
	["servo_motor", 1, 1, 2.0, 0.0],
	["bit_cooler", 1, 1, 2.0, 0.0],
	["ore_sieve", 1, 1, 2.0, 0.0],
	["prospector_lens", 1, 1, 1.5, 0.0],
	["overcharge_cell", 1, 2, 2.0, 0.0],
	["core_shard", 1, 1, 1.0, 0.0],
]
const CACHE_ROLLS := Vector2i(2, 3)
const CACHE_ORE := Vector2i(4, 9)
## Chance a cache also holds one unread rig log.
const LOG_CHANCE := 0.45


static func roll_cache(depth: float, vault: bool, rng: RandomNumberGenerator, extra_rolls: int = 0) -> Dictionary:
	var out := {}
	out[ItemCatalog.ORE] = int(round(float(rng.randi_range(CACHE_ORE.x, CACHE_ORE.y)) * HazardCatalog.ore_mult(depth)))
	var rolls := rng.randi_range(CACHE_ROLLS.x, CACHE_ROLLS.y) + (1 if vault else 0) + maxi(0, extra_rolls)
	var table: Array = CACHE_LOOT.duplicate()
	if vault:
		table.append_array(VAULT_LOOT)
	for _i in rolls:
		var row: Array = _pick(table, depth, rng)
		if row.is_empty():
			continue
		var id := str(row[0])
		out[id] = int(out.get(id, 0)) + rng.randi_range(int(row[1]), int(row[2]))
	return out


static func _pick(table: Array, depth: float, rng: RandomNumberGenerator) -> Array:
	var total := 0.0
	for row in table:
		if depth >= float(row[4]):
			total += float(row[3])
	var t := rng.randf() * total
	for row in table:
		if depth >= float(row[4]):
			t -= float(row[3])
			if t <= 0.0:
				return row
	return []


## Every item a cache, vault or landmark can hand out (verify_items reachability).
static func loot_items() -> Array[String]:
	var out: Array[String] = []
	for row in CACHE_LOOT + VAULT_LOOT:
		if not out.has(str(row[0])):
			out.append(str(row[0]))
	for id in LANDMARKS:
		var it := str(LANDMARKS[id]["item"])
		if not out.has(it):
			out.append(it)
	return out


## --- Mother lode ------------------------------------------------------------

static func jackpot_chance(depth: float) -> float:
	return lerpf(JACKPOT_CHANCE_TOP, JACKPOT_CHANCE_BOTTOM, clampf(depth, 0.0, 1.0))


## Deterministic: same seed + cell always gives the same answer.
static func is_jackpot(st: GameStateStore, canonical: Vector2i, atlas: int) -> bool:
	if st == null or not JACKPOT_TILES.has(atlas):
		return false
	var depth := HazardCatalog.depth_frac(canonical.y, st.surface_y_tiles, st.world_height_tiles)
	var h := hash(Vector3i(canonical.x, canonical.y, st.world_seed ^ JACKPOT_SALT))
	var bonus := maxf(0.0, 1.0 + RigModCatalog.stat(st, RunSkillCatalog.LODE_CHANCE))
	return float(posmod(h, 100000)) / 100000.0 < jackpot_chance(depth) * bonus


## --- Rig logs (collectible easter eggs) ------------------------------------

## Found one at a time in caches; each save keeps the ones it has read (GameState.found_logs).
const LOGS: Array[String] = [
	"Impact logged. Hull breach. Crew manifest: empty.",
	"Surface scan: no signals. Underground scan: one.",
	"These bricks predate the planet's crust. Impossible.",
	"Wall marks match rig tool spacing. Exactly.",
	"Energy readings below. Rhythmic. Like breathing.",
	"Fossil count rising with depth. Something sank.",
	"Second crash site detected. Far side. Same hull class.",
	"Vault runes decoded: DO NOT WAKE.",
	"Memory block corrupt. Restored from backup. Which backup?",
	"Core temperature: rising. Mission: unchanged.",
	"The bugs avoid the bricks. Noted.",
	"Signal source is not the core. Signal source is above.",
	"Log entries found that I have not written yet.",
	"Previous operator left a note: keep digging.",
	"Rebuild count: unknown. Planet count: one.",
	"Do not trust the depth readout.",
]
## Shown when the effigy ruin is opened (once per save).
const EFFIGY_LOG := "Figure on the wall: antenna, visor, drill arm. It is me."
const TWIN_WRECK_LOG := "Other wreck. My serial number. Older than mine."


static func log_title(index: int) -> String:
	return "LOG %02d/%02d RECOVERED" % [index + 1, LOGS.size()]
