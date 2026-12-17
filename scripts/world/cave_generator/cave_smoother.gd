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


static func _ca_pass(plan: CavePlan, settings: CaveGenerationSettings) -> void:
	var w: int = plan.width
	var h: int = plan.height
	var next := PackedByteArray()
	next.resize(w * h)
	next.fill(0)
	for y in h:
		for x in w:
			var idx: int = y * w + x
			var n: int = _neighbor_open(plan, x, y)
			var open: bool = plan.mask[idx] != 0
			if open:
				next[idx] = 1 if n >= settings.ca_survive_limit else 0
			else:
				next[idx] = 1 if n >= settings.ca_birth_limit else 0
	plan.mask = next


static func _neighbor_open(plan: CavePlan, x: int, y: int) -> int:
	var n := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx: int = posmod(x + dx, plan.width)
			var ny: int = y + dy
			if plan.is_open(nx, ny):
				n += 1
	return n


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
	for y in range(1, h - 1):
		for x in w:
			if plan.is_skeleton(x, y):
				continue
			var n: float = noise.get_noise_2d(float(x), float(y))
			var open: bool = plan.is_open(x, y)
			var border: bool = _is_border(plan, x, y)
			if not border:
				continue
			if open and n < -amp * 0.35:
				## Nibble wall inward — fill this open border cell.
				plan.set_open(x, y, false)
			elif not open and n > amp * 0.4:
				## Cut alcove into solid border.
				plan.set_open(x, y, true)


static func _is_border(plan: CavePlan, x: int, y: int) -> bool:
	var open: bool = plan.is_open(x, y)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			if plan.is_open(posmod(x + dx, plan.width), y + dy) != open:
				return true
	return false


static func _restore_skeleton(plan: CavePlan) -> void:
	if plan.skeleton.is_empty():
		return
	for i in plan.skeleton.size():
		if plan.skeleton[i] != 0:
			plan.mask[i] = 1
