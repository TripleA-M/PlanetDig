extends RefCounted
class_name CaveSmoother
## Stage 3 — cellular automata + FBM detailing without breaking the skeleton.


static func smooth(plan: CavePlan, settings: CaveGenerationSettings, map_seed: int) -> void:
	if plan.mask.is_empty():
		return
	for _i in settings.ca_iterations:
		_ca_pass(plan, settings)
	_fbm_distort(plan, settings, map_seed)
	_restore_skeleton(plan)
	plan.strip_outside_cave_bands()
	plan.carved_count = plan.count_open()


## Open cells are a tiny share of the map, so neighbour counts are pushed out from them
## instead of pulled per cell (the per-cell version took seconds on every new planet).
static func _ca_pass(plan: CavePlan, settings: CaveGenerationSettings) -> void:
	var w: int = plan.width
	var h: int = plan.height
	var mask := plan.mask
	var counts := _neighbor_counts(plan)
	var next := PackedByteArray()
	next.resize(w * h)
	next.fill(0)
	var survive: int = settings.ca_survive_limit
	var birth: int = settings.ca_birth_limit
	## Only open cells and their neighbours can end up open; visit just those.
	var cand := _near_open(plan)
	var idx: int = cand.find(1)
	while idx >= 0:
		var n: int = counts[idx]
		if mask[idx] != 0:
			if n >= survive:
				next[idx] = 1
		elif n > 0 and n >= birth:
			next[idx] = 1
		idx = cand.find(1, idx + 1)
	plan.mask = next


## 1 for every open cell and its 8 neighbours (X wraps).
static func _near_open(plan: CavePlan) -> PackedByteArray:
	var w: int = plan.width
	var h: int = plan.height
	var mask := plan.mask
	var cand := PackedByteArray()
	cand.resize(w * h)
	cand.fill(0)
	var idx: int = mask.find(1)
	while idx >= 0:
		_mark_around(cand, idx % w, idx / w, w, h)
		idx = mask.find(1, idx + 1)
	return cand


static func _mark_around(cand: PackedByteArray, x: int, y: int, w: int, h: int) -> void:
	for ny in range(maxi(0, y - 1), mini(h, y + 2)):
		var row: int = ny * w
		cand[row + (x - 1 if x > 0 else w - 1)] = 1
		cand[row + x] = 1
		cand[row + (x + 1 if x < w - 1 else 0)] = 1


## Open neighbours (8-way, X wraps) of every cell.
static func _neighbor_counts(plan: CavePlan) -> PackedByteArray:
	var w: int = plan.width
	var h: int = plan.height
	var mask := plan.mask
	var counts := PackedByteArray()
	counts.resize(w * h)
	counts.fill(0)
	var idx: int = mask.find(1)
	while idx >= 0:
		_bump(counts, idx % w, idx / w, w, h, 1)
		idx = mask.find(1, idx + 1)
	return counts


static func _bump(counts: PackedByteArray, x: int, y: int, w: int, h: int, step: int) -> void:
	for ny in range(maxi(0, y - 1), mini(h, y + 2)):
		var row: int = ny * w
		var left: int = row + (x - 1 if x > 0 else w - 1)
		var right: int = row + (x + 1 if x < w - 1 else 0)
		counts[left] += step
		counts[right] += step
		if ny != y:
			counts[row + x] += step


static func _fbm_distort(plan: CavePlan, settings: CaveGenerationSettings, map_seed: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = map_seed ^ settings.seed_salt ^ 0x500714
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = settings.fbm_fractal_octaves
	noise.frequency = settings.fbm_frequency
	var amp: float = settings.fbm_amplitude
	var w: int = plan.width
	var h: int = plan.height
	var counts := _neighbor_counts(plan)
	## Border cells all sit next to an open cell; walk those in row order (same order and
	## result as scanning every cell). Cells opened on the way flag their neighbours.
	var cand := _near_open(plan)
	var lo: int = w
	var hi: int = (h - 1) * w
	var idx: int = cand.find(1, lo)
	while idx >= 0 and idx < hi:
		var x: int = idx % w
		var y: int = idx / w
		var open: bool = plan.mask[idx] != 0
		## Border cell: some neighbour differs from this one.
		var around: int = counts[idx]
		if not ((open and around == 8) or (not open and around == 0)) and not plan.is_skeleton(x, y):
			var n: float = noise.get_noise_2d(float(x), float(y))
			if open and n < -amp * 0.35:
				## Nibble wall inward — fill this open border cell.
				plan.set_open(x, y, false)
				_bump(counts, x, y, w, h, -1)
			elif not open and n > amp * 0.4:
				## Cut alcove into solid border.
				plan.set_open(x, y, true)
				if plan.mask[idx] != 0:
					_bump(counts, x, y, w, h, 1)
					_mark_around(cand, x, y, w, h)
		idx = cand.find(1, idx + 1)


static func _restore_skeleton(plan: CavePlan) -> void:
	if plan.skeleton.is_empty():
		return
	for i in plan.skeleton.size():
		if plan.skeleton[i] != 0:
			plan.mask[i] = 1
