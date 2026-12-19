extends Object
class_name StrataLayerCatalog
## Prestige dig-strata stack (Y depth only). Surface biomes stay separate.
## World 1: dirt → stone → Core. Later: append unused pool id before Core.


const DIRT := "dirt"
const STONE := "stone"
const CRYSTAL := "crystal"
const DIAMOND := "diamond"
const IRON := "iron"
const SCRAP := "scrap"
const TOXIC := "toxic"
const MAGMA := "magma"
const ICE := "ice"
const TBA := "tba"

## Always present; never rolled from the prestige pool.
const BASE_LAYERS: Array[String] = [DIRT, STONE]

## Random insert-before-Core pool (DESIGN.md).
const POOL: Array[String] = [
	CRYSTAL,
	DIAMOND,
	IRON,
	SCRAP,
	TOXIC,
	MAGMA,
	ICE,
	TBA,
]

## Depth share weights when rescaling to map height (Core reserved separately).
## Each layer is bigger than the one below it: dirt > stone > pool layers.
const WEIGHT_DIRT := 2.5
const WEIGHT_STONE := 1.0
const WEIGHT_POOL := 0.75
const CORE_RESERVE := 4 ## Bedrock / portal cells above map bottom.


static func default_layers() -> PackedStringArray:
	return PackedStringArray(BASE_LAYERS)


static func normalize_id(id: String) -> String:
	var s := id.strip_edges().to_lower()
	if s == "" or s == "core":
		return ""
	match s:
		"crystal_strata", "resource_crystal":
			return CRYSTAL
		"band_deep_stone", "deep", "deep_stone":
			return "" ## Obsolete band gate — not a stack layer.
		"feature_magma":
			return MAGMA
		_:
			return s


static func is_base(id: String) -> bool:
	var n := normalize_id(id)
	return n == DIRT or n == STONE


static func is_pool(id: String) -> bool:
	var n := normalize_id(id)
	return POOL.has(n)


static func owns(layers: PackedStringArray, id: String) -> bool:
	var want := normalize_id(id)
	if want == "":
		return false
	for x in layers:
		if normalize_id(str(x)) == want:
			return true
	return false


static func sanitize(layers: PackedStringArray) -> PackedStringArray:
	## Ensure dirt→stone prefix; drop unknowns/dupes; preserve gain order for pool ids.
	var out := PackedStringArray()
	out.append(DIRT)
	out.append(STONE)
	var seen: Dictionary = {DIRT: true, STONE: true}
	for raw in layers:
		var id := normalize_id(str(raw))
		if id == "" or seen.has(id):
			continue
		if not is_pool(id) and id != DIRT and id != STONE:
			continue
		if is_base(id):
			continue
		seen[id] = true
		out.append(id)
	return out


## Best-effort migrate older slots that only had unlocks / world_level.
static func migrate_from_save(
	raw_layers: Variant, unlocked: PackedStringArray, world_level: int
) -> PackedStringArray:
	if typeof(raw_layers) == TYPE_ARRAY or typeof(raw_layers) == TYPE_PACKED_STRING_ARRAY:
		var arr: Array = []
		for x in raw_layers:
			arr.append(str(x))
		var sanitized := sanitize(PackedStringArray(arr))
		if sanitized.size() >= 2:
			return sanitized
	var out := default_layers()
	## Unlock → layer map (gain order follows unlocked_features order).
	for u in unlocked:
		var layer := normalize_id(str(u))
		if layer == "" or is_base(layer):
			continue
		if is_pool(layer) and not owns(out, layer):
			out.append(layer)
	## world_level counts prestiges; pad only if unlocks under-specified (TBA stubs).
	var want_extra: int = maxi(0, world_level)
	var have_extra: int = maxi(0, out.size() - BASE_LAYERS.size())
	var pad := 0
	while have_extra + pad < want_extra and pad < 8:
		if not owns(out, TBA):
			out.append(TBA)
		else:
			break
		pad += 1
		have_extra = out.size() - BASE_LAYERS.size()
	return sanitize(out)


static func remaining_pool(owned: PackedStringArray) -> Array[String]:
	var pool: Array[String] = []
	for id in POOL:
		if not owns(owned, id):
			pool.append(id)
	return pool


## Pool layers that need another layer owned first, so the new band above the Core
## can always be dug with a tool the player can craft that world.
## Diamond needs Plasma; Plasma needs the Crystal unlock, which only the Crystal layer grants.
const REQUIRES: Dictionary = {DIAMOND: CRYSTAL}


## True when `id` can be appended now without blocking the dig path to the Core.
static func is_progressable(owned: PackedStringArray, id: String) -> bool:
	var need := str(REQUIRES.get(normalize_id(id), ""))
	return need == "" or owns(owned, need)


## Unused pool ids that are safe to roll next (random among these only).
static func rollable_pool(owned: PackedStringArray) -> Array[String]:
	var pool: Array[String] = []
	for id in remaining_pool(owned):
		if is_progressable(owned, id):
			pool.append(id)
	return pool


## Prestige: pick one unused, progressable pool id (deterministic from seed). Empty when exhausted.
static func roll_new(owned: PackedStringArray, rng_seed: int) -> String:
	var pool := rollable_pool(owned)
	if pool.is_empty():
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed if rng_seed != 0 else 1
	return pool[rng.randi_range(0, pool.size() - 1)]


static func append_layer(owned: PackedStringArray, layer_id: String) -> PackedStringArray:
	var id := normalize_id(layer_id)
	if id == "" or owns(owned, id):
		return sanitize(owned)
	if not is_pool(id):
		return sanitize(owned)
	var out := sanitize(owned)
	out.append(id)
	return out


static func display_name(id: String) -> String:
	match normalize_id(id):
		DIRT:
			return "Dirt"
		STONE:
			return "Stone"
		CRYSTAL:
			return "Crystal"
		DIAMOND:
			return "Diamond"
		IRON:
			return "Iron"
		SCRAP:
			return "Scrap"
		TOXIC:
			return "Toxic"
		MAGMA:
			return "Magma"
		ICE:
			return "Ice"
		TBA:
			return "Ancient Ruins"
		_:
			return id.capitalize()


static func description(id: String) -> String:
	match normalize_id(id):
		CRYSTAL:
			return "A crystal band settles above the Core."
		DIAMOND:
			return "Hard diamond seams form above the Core."
		IRON:
			return "Dense iron rock appears above the Core."
		SCRAP:
			return "Buried scrap seams pack above the Core."
		TOXIC:
			return "Soft toxic rock above the Core. Fast to dig, but its fumes fill the toxic meter."
		MAGMA:
			return "A full magma band seals above the Core."
		ICE:
			return "Permafrost ice above the Core. The cold fills the cold meter while you dig."
		TBA:
			return "Buried ruins of an older rig above the Core, studded with artifact pockets."
		_:
			return "Dig strata layer."


## Primary solid tile for this layer (surface grass handled separately).
static func primary_tile(id: String) -> int:
	match normalize_id(id):
		DIRT:
			return WorldTiles.DIRT
		STONE:
			return WorldTiles.STONE
		CRYSTAL:
			return WorldTiles.CRYSTAL
		DIAMOND:
			return WorldTiles.DIAMOND
		IRON:
			return WorldTiles.IRON_ROCK
		SCRAP:
			return WorldTiles.SCRAP_SEAM
		TOXIC:
			return WorldTiles.TOXIC_ROCK
		MAGMA:
			return WorldTiles.MAGMA_SEAM
		ICE:
			return WorldTiles.ICE
		TBA:
			return WorldTiles.DEEP_STONE
		_:
			return WorldTiles.STONE


static func dig_hardness(id: String) -> int:
	return WorldTiles.dig_hardness(primary_tile(id))


static func dig_hp(id: String) -> int:
	return WorldTiles.dig_hp(primary_tile(id))


## Bonus dig loot item id (empty = none beyond tile defaults).
static func loot_item(id: String) -> String:
	match normalize_id(id):
		CRYSTAL, DIAMOND:
			return ItemCatalog.CRYSTAL
		IRON:
			return ItemCatalog.MINERAL
		SCRAP:
			return ItemCatalog.SCRAP
		TOXIC:
			return ItemCatalog.ORE
		MAGMA:
			return ItemCatalog.EMBER_CRYSTAL
		ICE:
			return ItemCatalog.ORE
		_:
			return ""


## Climate meter this layer pushes while the rig is inside it ("" = none).
static func climate_kind(id: String) -> String:
	match normalize_id(id):
		TOXIC:
			return "toxic"
		ICE:
			return "cold"
		_:
			return ""


static func allows_caves(id: String) -> bool:
	match normalize_id(id):
		STONE, IRON, SCRAP, TOXIC, MAGMA, ICE, TBA:
			return true
		CRYSTAL, DIAMOND, DIRT:
			return false
		_:
			return false


## Map layer → legacy DepthBand for backdrop / ambient (not gen authority).
static func depth_band(id: String) -> WorldTiles.DepthBand:
	match normalize_id(id):
		DIRT:
			return WorldTiles.DepthBand.DIRT
		STONE:
			return WorldTiles.DepthBand.STONE
		CRYSTAL, DIAMOND:
			return WorldTiles.DepthBand.CRYSTAL
		_:
			return WorldTiles.DepthBand.DEEP


static func weight_for(id: String) -> float:
	match normalize_id(id):
		DIRT:
			return WEIGHT_DIRT
		STONE:
			return WEIGHT_STONE
		_:
			return WEIGHT_POOL


## Inclusive end depths (relative to surface) for each layer in stack order.
## Usable dig column ends just above CORE_RESERVE from map bottom.
static func end_depths(
	layers: PackedStringArray, height: int, surface_y: int = WorldTiles.SURFACE_Y
) -> PackedInt32Array:
	var stack := sanitize(layers)
	var usable: int = maxi(8, height - surface_y - CORE_RESERVE)
	var n: int = stack.size()
	var ends := PackedInt32Array()
	ends.resize(n)
	if n == 0:
		return ends
	var total_w := 0.0
	for id in stack:
		total_w += weight_for(id)
	if total_w <= 0.0:
		total_w = 1.0
	var cursor := 0
	for i in n:
		var share: int
		if i == n - 1:
			share = usable - cursor
		else:
			share = maxi(2, int(round(float(usable) * weight_for(stack[i]) / total_w)))
			if cursor + share >= usable - (n - 1 - i) * 2:
				share = maxi(2, usable - cursor - (n - 1 - i) * 2)
		cursor = mini(usable, cursor + share)
		ends[i] = cursor
	ends[n - 1] = usable
	return ends


static var _depth_memo: Dictionary = {}


## Layer id at cell depth d = y - surface (d <= 0 → empty / surface).
static func layer_at_depth(
	d: int, layers: PackedStringArray, height: int, surface_y: int = WorldTiles.SURFACE_Y
) -> String:
	if d <= 0:
		return ""
	return layer_in_stack(d, stack_and_ends(layers, height, surface_y))


## [sanitised stack, end depths] for one column surface. Memoised: world generation asks
## for hundreds of thousands of cells, and rebuilding the stack each time froze every new
## planet for many seconds. Chunk generation fetches it once per column.
static func stack_and_ends(layers: PackedStringArray, height: int, surface_y: int) -> Array:
	var key: Array = [layers.duplicate(), height, surface_y]
	var hit: Array = _depth_memo.get(key, [])
	if hit.is_empty():
		var built := sanitize(layers)
		hit = [built, end_depths(built, height, surface_y)]
		if _depth_memo.size() >= 256:
			_depth_memo.clear()
		_depth_memo[key] = hit
	return hit


## Layer id at depth d (> 0) in a stack_and_ends() result.
static func layer_in_stack(d: int, hit: Array) -> String:
	var stack: PackedStringArray = hit[0]
	var ends: PackedInt32Array = hit[1]
	for i in stack.size():
		if d <= ends[i]:
			return stack[i]
	return stack[stack.size() - 1] if stack.size() > 0 else STONE


static func fingerprint(layers: PackedStringArray) -> String:
	return ",".join(sanitize(layers))


## Unlock ids granted when a strata layer is appended (craft / density bridges).
static func linked_unlock(layer_id: String) -> String:
	match normalize_id(layer_id):
		CRYSTAL:
			return WorldUnlockCatalog.CRYSTAL_STRATA
		MAGMA:
			return WorldUnlockCatalog.MAGMA
		_:
			return ""
