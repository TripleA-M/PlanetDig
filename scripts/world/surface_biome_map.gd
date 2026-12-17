extends RefCounted
class_name SurfaceBiomeMap
## Wrap-aware 1D surface biomes: one wide contiguous band per unlocked biome, widths
## circ / n ± SEGMENT_JITTER in a seeded order, so bigger worlds get wider biomes.
## Moisture / heat follow the band's catalog climate (crossfaded at borders) for weather/FX.
## Dig Y strata stay independent. Crash site keeps ≥ CRASH_BORDER_MARGIN tiles from borders.


const MIN_BIOMES := 3
const CRASH_BORDER_MARGIN := 24
## Band width varies ±this share around circ / n.
const SEGMENT_JITTER := 0.2
## Tiles of moisture/heat crossfade on each side of a biome border.
const CLIMATE_BLEND := 12
## Border distance (tiles) where hazard intensity reaches 1.0.
const HAZARD_CORE := 16
const HAZARD_EDGE := 0.35
## Ground blocks from the neighbouring biome scatter this many columns into each side.
const GROUND_BLEND := 10
## Share of neighbour blocks in the column touching the border (fades to 0).
const GROUND_BLEND_PEAK := 0.45
const MIN_CIRC := 64

static var _cache_key: String = ""
static var _last_args: Array = []
static var _last_pool: Array = []
static var _circ: int = 0
static var _columns: PackedStringArray = PackedStringArray()
static var _moisture: PackedFloat32Array = PackedFloat32Array()
static var _heat: PackedFloat32Array = PackedFloat32Array()
## Hill amplitude per column, crossfaded over CLIMATE_BLEND so borders never step.
static var _amp: PackedFloat32Array = PackedFloat32Array()
static var _border: PackedInt32Array = PackedInt32Array()
static var _pool: Array[String] = []
## Set by GameStateStore.apply_world_size_from_tier (world size): <1 = wider biomes.
static var biome_scale: float = 1.0


static func clear_cache() -> void:
	_last_args = []
	_cache_key = ""
	_circ = 0
	_columns = PackedStringArray()
	_moisture = PackedFloat32Array()
	_heat = PackedFloat32Array()
	_amp = PackedFloat32Array()
	_border = PackedInt32Array()
	_pool.clear()


static func biome_at_x(
	map_seed: int, x: int, circumference: int, pool: Array, world_level: int = 0
) -> String:
	_ensure_climate(map_seed, circumference, pool, world_level)
	if _columns.is_empty():
		return SurfaceBiomeCatalog.FOREST
	var circ: int = maxi(1, _circ)
	return str(_columns[posmod(x, circ)])


## Biome whose ground block fills one cell: the column's own biome, or near a border
## sometimes the neighbour's. Visual/terrain only; weather and loot stay per column.
static func ground_biome_at(
	map_seed: int, x: int, y: int, circumference: int, pool: Array, world_level: int = 0
) -> String:
	var own: String = biome_at_x(map_seed, x, circumference, pool, world_level)
	var bd: int = _border_distance_cached(x)
	if bd > GROUND_BLEND or _pool.size() <= 1:
		return own
	var chance: float = GROUND_BLEND_PEAK * (1.0 - float(bd - 1) / float(GROUND_BLEND))
	var xc: int = posmod(x, _circ)
	var roll: int = posmod(hash(Vector3i(xc, y, map_seed)), 1000)
	if float(roll) >= chance * 1000.0:
		return own
	var left: String = str(_columns[posmod(xc - bd, _circ)])
	return left if left != own else str(_columns[posmod(xc + bd, _circ)])


## Surface hill amplitude (tiles) at wrap cell_x, smoothed across biome borders.
static func surface_amp_at(
	map_seed: int, x: int, circumference: int, pool: Array, world_level: int = 0
) -> float:
	_ensure_climate(map_seed, circumference, pool, world_level)
	if _amp.is_empty():
		return SurfaceBiomeCatalog.surface_amp(SurfaceBiomeCatalog.FOREST)
	return _amp[posmod(x, maxi(1, _circ))]


## Moisture sample [0,1] at wrap cell_x (after climate build).
static func moisture_at_x(
	map_seed: int, x: int, circumference: int, pool: Array, world_level: int = 0
) -> float:
	_ensure_climate(map_seed, circumference, pool, world_level)
	if _moisture.is_empty():
		return 0.5
	return _moisture[posmod(x, maxi(1, _circ))]


## Heat sample [0,1] at wrap cell_x (after climate build).
static func heat_at_x(
	map_seed: int, x: int, circumference: int, pool: Array, world_level: int = 0
) -> float:
	_ensure_climate(map_seed, circumference, pool, world_level)
	if _heat.is_empty():
		return 0.5
	return _heat[posmod(x, maxi(1, _circ))]


## 1 = cold crust, 0 = hot (1 − heat). For weather / FX scaling — not dig strata.
static func cold_factor_at_x(
	map_seed: int, x: int, circumference: int, pool: Array, world_level: int = 0
) -> float:
	return clampf(1.0 - heat_at_x(map_seed, x, circumference, pool, world_level), 0.0, 1.0)


static func hazard_intensity_at_x(
	map_seed: int, x: int, circumference: int, pool: Array, world_level: int = 0
) -> float:
	## 1.0 in a biome's core; down to HAZARD_EDGE right at a border.
	_ensure_climate(map_seed, circumference, pool, world_level)
	if _columns.is_empty() or _pool.size() <= 1:
		return 1.0
	var bd: int = _border_distance_cached(x)
	if bd >= HAZARD_CORE:
		return 1.0
	return lerpf(HAZARD_EDGE, 1.0, float(bd) / float(HAZARD_CORE))


static func border_distance_at_x(
	map_seed: int, x: int, circumference: int, pool: Array, world_level: int = 0
) -> int:
	_ensure_climate(map_seed, circumference, pool, world_level)
	if _columns.is_empty():
		return 999
	var circ: int = maxi(1, _circ)
	return _border_distance_cached(x)


## Pick a crash biome that appears with enough interior columns for a margin.
static func pick_crash_biome(
	map_seed: int, pool: Array, circumference: int = 0, world_level: int = 0
) -> String:
	if pool.is_empty():
		return SurfaceBiomeCatalog.FOREST
	var circ: int = circumference if circumference > 0 else MIN_CIRC
	_ensure_climate(map_seed, circ, pool, world_level)
	var present: Array[String] = []
	var roomy: Array[String] = []
	var counts: Dictionary = _biome_counts()
	for id in _pool:
		var n: int = int(counts.get(id, 0))
		if n <= 0:
			continue
		present.append(id)
		if n >= CRASH_BORDER_MARGIN * 2 + 1:
			roomy.append(id)
	var choices: Array[String] = roomy if not roomy.is_empty() else present
	if choices.is_empty():
		return SurfaceBiomeCatalog.normalize_id(str(pool[0]))
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed ^ 0xB10BE
	return choices[rng.randi_range(0, choices.size() - 1)]


static func pick_crash_x(
	map_seed: int, circumference: int, crash_biome: String, pool: Array, world_level: int = 0
) -> int:
	var circ: int = maxi(MIN_CIRC, circumference)
	_ensure_climate(map_seed, circ, pool, world_level)
	var want := SurfaceBiomeCatalog.normalize_id(crash_biome)
	var counts: Dictionary = _biome_counts()
	if int(counts.get(want, 0)) == 0 and not _columns.is_empty():
		want = str(_columns[0])
	var candidates: Array[int] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed ^ 0xC2A51
	var soft_margin: int = mini(CRASH_BORDER_MARGIN, 8)
	for x in circ:
		if str(_columns[x]) != want:
			continue
		var bd: int = _border_distance_cached(x)
		if bd >= soft_margin:
			candidates.append(x)
	if candidates.is_empty():
		## Fall back to any column of want, then center of circ.
		for x2 in circ:
			if str(_columns[x2]) == want:
				candidates.append(x2)
	if candidates.is_empty():
		return int(circ / 2)
	## Prefer the band interior (full geometric margin from both borders).
	var deep: Array[int] = []
	var geo_need: int = mini(CRASH_BORDER_MARGIN, maxi(8, int(circ / 32)))
	for c in candidates:
		if _border_distance_cached(c) >= geo_need:
			deep.append(c)
	var pool_x: Array[int] = deep if not deep.is_empty() else candidates
	return pool_x[rng.randi_range(0, pool_x.size() - 1)]


## Debug / harness: run lengths of contiguous biome columns (wrap-aware first merge).
static func climate_run_widths(
	map_seed: int, circumference: int, pool: Array, world_level: int = 0
) -> Array[int]:
	_ensure_climate(map_seed, circumference, pool, world_level)
	var out: Array[int] = []
	if _columns.is_empty():
		return out
	var circ: int = _circ
	## Find a border to start so wrap-adjacent same-biome merges.
	var start: int = 0
	for i in circ:
		if str(_columns[i]) != str(_columns[posmod(i - 1, circ)]):
			start = i
			break
	var i0: int = start
	var counted: int = 0
	while counted < circ:
		var biome: String = str(_columns[i0])
		var w: int = 0
		while counted + w < circ and str(_columns[posmod(i0 + w, circ)]) == biome:
			w += 1
		out.append(w)
		i0 = posmod(i0 + w, circ)
		counted += w
	return out


## Harness / debug: compact biome×climate dump for current seed (stepped).
static func climate_dump(
	map_seed: int, circumference: int, pool: Array, world_level: int = 0, step: int = 32
) -> Array[Dictionary]:
	_ensure_climate(map_seed, circumference, pool, world_level)
	var rows: Array[Dictionary] = []
	var circ: int = maxi(1, _circ)
	var st: int = maxi(1, step)
	for x in range(0, circ, st):
		rows.append({
			"x": x,
			"biome": str(_columns[x]),
			"moisture": _moisture[x],
			"heat": _heat[x],
			"border": _border_distance_cached(x),
			"hazard": hazard_intensity_at_x(map_seed, x, circ, pool, world_level),
		})
	return rows


static func _ensure_climate(
	map_seed: int, circumference: int, pool: Array, world_level: int
) -> void:
	## Fast path: generation asks per cell, and building the cache key dominated chunk load.
	var args: Array = [map_seed, circumference, world_level, biome_scale]
	if args == _last_args and pool == _last_pool and _circ > 0 and _columns.size() == _circ:
		return
	_last_args = args
	_last_pool = pool.duplicate()
	var circ: int = maxi(MIN_CIRC, circumference)
	var norm_pool: Array[String] = []
	for p in pool:
		var id := SurfaceBiomeCatalog.normalize_id(str(p))
		if id != "" and not norm_pool.has(id):
			norm_pool.append(id)
	if norm_pool.is_empty():
		norm_pool = [SurfaceBiomeCatalog.FOREST]
	var key := "%d:%d:%d:%s:%.3f" % [map_seed, circ, world_level, ",".join(norm_pool), biome_scale]
	if key == _cache_key and _columns.size() == circ:
		return
	_cache_key = key
	_circ = circ
	_pool = norm_pool
	_build_climate(map_seed, circ, norm_pool)


static func _build_climate(map_seed: int, circ: int, pool: Array[String]) -> void:
	_columns.resize(circ)
	_moisture.resize(circ)
	_heat.resize(circ)
	_amp.resize(circ)
	_border.resize(circ)
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed ^ 0x5E6B10
	## Seeded band order (Fisher-Yates) and jittered widths.
	var order: Array[String] = pool.duplicate()
	for i in range(order.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: String = order[i]
		order[i] = order[j]
		order[j] = tmp
	var n: int = order.size()
	var weights: Array[float] = []
	var total_w: float = 0.0
	for i in n:
		var w: float = 1.0 + rng.randf_range(-SEGMENT_JITTER, SEGMENT_JITTER)
		weights.append(w)
		total_w += w
	var offset: int = rng.randi_range(0, circ - 1)
	var cursor: int = 0
	for i in n:
		var width: int = circ - cursor
		if i < n - 1:
			width = clampi(int(round(float(circ) * weights[i] / total_w)), 1, circ - cursor - (n - 1 - i))
		for k in width:
			_columns[posmod(offset + cursor + k, circ)] = order[i]
		cursor += width
	for x in circ:
		_border[x] = _border_distance_raw(x, circ)
	_build_climate_samples(map_seed, circ)


## Moisture/heat per column: each band's catalog climate, box-blurred across borders,
## plus a little noise so weather is not perfectly flat inside a band.
static func _build_climate_samples(map_seed: int, circ: int) -> void:
	var base_m := PackedFloat32Array()
	var base_h := PackedFloat32Array()
	base_m.resize(circ)
	base_h.resize(circ)
	for x in circ:
		var c: Vector2 = SurfaceBiomeCatalog.climate_mins(str(_columns[x])) + Vector2(0.15, 0.15)
		base_m[x] = clampf(c.x, 0.0, 1.0)
		base_h[x] = clampf(c.y, 0.0, 1.0)
	var fs := clampf(biome_scale, 0.2, 2.0)
	var moist_n := _make_noise(map_seed ^ 0xA01570, 0.021 * fs, 2)
	var heat_n := _make_noise(map_seed ^ 0xEA7C11, 0.019 * fs, 2)
	var r: int = CLIMATE_BLEND
	var span: float = float(r * 2 + 1)
	for x in circ:
		var sm: float = 0.0
		var sh: float = 0.0
		for k in range(-r, r + 1):
			var xi: int = posmod(x + k, circ)
			sm += base_m[xi]
			sh += base_h[xi]
		_moisture[x] = clampf(sm / span + moist_n.get_noise_1d(float(x)) * 0.06, 0.0, 1.0)
		_heat[x] = clampf(sh / span + heat_n.get_noise_1d(float(x)) * 0.06, 0.0, 1.0)
	var base_a := PackedFloat32Array()
	base_a.resize(circ)
	for x in circ:
		base_a[x] = SurfaceBiomeCatalog.surface_amp(str(_columns[x]))
	for x in circ:
		var sa: float = 0.0
		for k in range(-r, r + 1):
			sa += base_a[posmod(x + k, circ)]
		_amp[x] = sa / span


static func _make_noise(seed_v: int, frequency: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.frequency = frequency
	return n


static func _biome_counts() -> Dictionary:
	var counts: Dictionary = {}
	for i in _columns.size():
		var id: String = str(_columns[i])
		counts[id] = int(counts.get(id, 0)) + 1
	return counts


static func _border_distance_cached(xc: int) -> int:
	if _border.is_empty():
		return 999
	return _border[posmod(xc, _circ)]


static func _border_distance_raw(xc: int, circ: int) -> int:
	var mine: String = str(_columns[xc])
	for d in range(1, circ):
		if str(_columns[posmod(xc - d, circ)]) != mine or str(_columns[posmod(xc + d, circ)]) != mine:
			return d
	return circ
