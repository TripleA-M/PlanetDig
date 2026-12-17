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
	for idx in w * h:
		var n: int = counts[idx]
		if mask[idx] != 0:
			if n >= survive:
				next[idx] = 1
		elif n > 0 and n >= birth:
			next[idx] = 1
	plan.mask = next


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
	for y in range(1, h - 1):
		for x in w:
			var idx: int = y * w + x
			var open: bool = plan.mask[idx] != 0
			## Border cell: some neighbour differs from this one.
			var around: int = counts[idx]
			if (open and around == 8) or (not open and around == 0):
				continue
			if plan.is_skeleton(x, y):
				continue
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


static func _restore_skeleton(plan: CavePlan) -> void:
	if plan.skeleton.is_empty():
		return
	for i in plan.skeleton.size():
		if plan.skeleton[i] != 0:
			plan.mask[i] = 1
