extends RefCounted
class_name CaveValidator
## Stage 4 — flood fill, pocket cleanup, repair tunnels, reachability checks.


static func validate_and_repair(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
) -> bool:
	_fill_tiny_pockets(plan, settings)
	_keep_largest_per_system(plan)
	_restore_skeleton(plan)
	if not _ensure_reachability(plan, settings, rng):
		return false
	_paint_regions(plan)
	plan.valid = _final_checks(plan)
	return plan.valid


static func apply_fallback_starter(
	plan: CavePlan,
	_settings: CaveGenerationSettings,
	spawn_x: int,
	crater_floor_y: int,
) -> void:
	## Minimal guaranteed shaft + chamber in stone/deep under crater.
	plan.used_fallback = true
	var w: int = plan.width
	var h: int = plan.height
	var x: int = posmod(spawn_x, w)
	var surface: int = ChunkGenerator.surface_at(plan.map_seed, x, plan.surface_base, h)
	var y_min: int = CavePlan.cave_band_y_min(surface)
	var y_max: int = CavePlan.cave_band_y_max(surface, h)
	var y0: int = clampi(maxi(y_min, crater_floor_y + 3), y_min, y_max)
	var y1: int = clampi(y0 + 18, y_min, y_max)
	for y in range(y0, y1 + 1):
		for dx in range(-1, 2):
			var cx: int = posmod(x + dx, w)
			plan.set_open(cx, y, true)
			plan.set_skeleton(cx, y, true)
	var chamber := Vector2i(x, y1)
	for dy in range(-4, 5):
		for dx in range(-5, 6):
			if dx * dx + dy * dy <= 20:
				var cx: int = posmod(x + dx, w)
				var cy: int = clampi(y1 + dy, y_min, y_max)
				plan.set_open(cx, cy, true)
				if dx * dx + dy * dy <= 8:
					plan.set_skeleton(cx, cy, true)
	plan.nodes.clear()
	plan.edges.clear()
	plan.nodes.append({
		"id": 0,
		"cell": Vector2i(x, y0),
		"type": CavePlan.NodeType.ENTRANCE,
		"system": 0,
		"depth": 0,
		"major": true,
	})
	plan.nodes.append({
		"id": 1,
		"cell": chamber,
		"type": CavePlan.NodeType.LARGE_CHAMBER,
		"system": 0,
		"depth": 4,
		"major": true,
	})
	plan.edges.append({"a": 0, "b": 1, "shaft": true})
	plan.entrance_cell = Vector2i(x, y0)
	plan.deepest_cell = chamber
	plan.starter_system = 0
	plan.strip_outside_cave_bands()
	_paint_regions(plan)
	plan.valid = true
	plan.carved_count = plan.count_open()


static func _fill_tiny_pockets(plan: CavePlan, settings: CaveGenerationSettings) -> void:
	var w: int = plan.width
	var h: int = plan.height
	var seen := PackedByteArray()
	seen.resize(w * h)
	seen.fill(0)
	for y in h:
		for x in w:
			var idx: int = y * w + x
			if plan.mask[idx] == 0 or seen[idx] != 0:
				continue
			var cells: Array[Vector2i] = []
			_flood(plan, x, y, seen, cells)
			if cells.size() < settings.min_pocket_fill_size:
				for c in cells:
					if not plan.is_skeleton(c.x, c.y):
						plan.set_open(c.x, c.y, false)


static func _keep_largest_per_system(plan: CavePlan) -> void:
	## Tag open cells near each system's nodes; keep largest component touching each system.
	var w: int = plan.width
	var h: int = plan.height
	var seen := PackedByteArray()
	seen.resize(w * h)
	seen.fill(0)
	var keep := PackedByteArray()
	keep.resize(w * h)
	keep.fill(0)

	var systems: Dictionary = {}
	for n in plan.nodes:
		var s: int = int(n.get("system", 0))
		if not systems.has(s):
			systems[s] = []
		(systems[s] as Array).append(n)

	for s in systems.keys():
		var best: Array[Vector2i] = []
		var local_seen := PackedByteArray()
		local_seen.resize(w * h)
		local_seen.fill(0)
		for n in systems[s]:
			var cell: Vector2i = n["cell"]
			if not plan.is_open(cell.x, cell.y):
				## Search nearby open cell.
				cell = _nearest_open(plan, cell)
			if cell.x < 0:
				continue
			var idx: int = cell.y * w + posmod(cell.x, w)
			if local_seen[idx] != 0:
				continue
			var cells: Array[Vector2i] = []
			_flood(plan, cell.x, cell.y, local_seen, cells)
			if cells.size() > best.size():
				best = cells
		for c in best:
			keep[c.y * w + posmod(c.x, w)] = 1

	## Preserve skeleton even if outside kept components.
	for y in h:
		for x in w:
			var idx: int = y * w + x
			if keep[idx] != 0 or plan.skeleton[idx] != 0:
				continue
			plan.mask[idx] = 0


static func _ensure_reachability(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
) -> bool:
	var entrance := plan.entrance_cell
	if not plan.is_open(entrance.x, entrance.y):
		plan.set_open(entrance.x, entrance.y, true)
		plan.set_skeleton(entrance.x, entrance.y, true)
	var reachable := _reachable_set(plan, entrance)
	var ok := true
	for n in plan.nodes:
		if int(n.get("system", -1)) != plan.starter_system:
			continue
		if not bool(n.get("major", false)):
			continue
		var cell: Vector2i = n["cell"]
		var key := _key(cell, plan.width)
		if reachable.has(key):
			continue
		var open_cell := _nearest_open(plan, cell)
		if open_cell.x < 0:
			open_cell = cell
			plan.set_open(cell.x, cell.y, true)
		CaveCarver.carve_repair_tunnel(plan, settings, rng, entrance, open_cell)
		reachable = _reachable_set(plan, entrance)
		if not reachable.has(_key(open_cell, plan.width)) and not reachable.has(key):
			ok = false
	## Deepest target.
	var deep := plan.deepest_cell
	if deep.x >= 0 and not reachable.has(_key(deep, plan.width)):
		CaveCarver.carve_repair_tunnel(plan, settings, rng, entrance, deep)
		reachable = _reachable_set(plan, entrance)
		if not reachable.has(_key(deep, plan.width)):
			ok = false
	return ok


static func _final_checks(plan: CavePlan) -> bool:
	if plan.entrance_cell.x < 0:
		return false
	var reachable := _reachable_set(plan, plan.entrance_cell)
	if not reachable.has(_key(plan.entrance_cell, plan.width)):
		return false
	if plan.deepest_cell.x >= 0 and not reachable.has(_key(plan.deepest_cell, plan.width)):
		return false
	for n in plan.nodes:
		if int(n.get("system", -1)) != plan.starter_system:
			continue
		if not bool(n.get("major", false)):
			continue
		var cell: Vector2i = n["cell"]
		var near := _nearest_open(plan, cell)
		if near.x < 0 or not reachable.has(_key(near, plan.width)):
			return false
	return true


static func _paint_regions(plan: CavePlan) -> void:
	var w: int = plan.width
	var h: int = plan.height
	plan.region_ids.resize(w * h)
	plan.region_ids.fill(-1)
	var seen := PackedByteArray()
	seen.resize(w * h)
	seen.fill(0)
	var rid := 0
	for y in h:
		for x in w:
			var idx: int = y * w + x
			if plan.mask[idx] == 0 or seen[idx] != 0:
				continue
			var cells: Array[Vector2i] = []
			_flood(plan, x, y, seen, cells)
			for c in cells:
				plan.region_ids[c.y * w + posmod(c.x, w)] = rid
			rid += 1


static func _flood(
	plan: CavePlan,
	sx: int,
	sy: int,
	seen: PackedByteArray,
	out_cells: Array[Vector2i],
) -> void:
	var w: int = plan.width
	var stack: Array[Vector2i] = [Vector2i(posmod(sx, w), sy)]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		if not plan.in_bounds_y(c.y):
			continue
		var idx: int = c.y * w + posmod(c.x, w)
		if seen[idx] != 0 or plan.mask[idx] == 0:
			continue
		seen[idx] = 1
		out_cells.append(Vector2i(posmod(c.x, w), c.y))
		stack.append(Vector2i(posmod(c.x + 1, w), c.y))
		stack.append(Vector2i(posmod(c.x - 1, w), c.y))
		stack.append(Vector2i(c.x, c.y + 1))
		stack.append(Vector2i(c.x, c.y - 1))


static func _reachable_set(plan: CavePlan, start: Vector2i) -> Dictionary:
	var seen := PackedByteArray()
	seen.resize(plan.width * plan.height)
	seen.fill(0)
	var cells: Array[Vector2i] = []
	var s := start
	if not plan.is_open(s.x, s.y):
		s = _nearest_open(plan, start)
	if s.x < 0:
		return {}
	_flood(plan, s.x, s.y, seen, cells)
	var keys := {}
	for c in cells:
		keys[_key(c, plan.width)] = true
	return keys


static func _nearest_open(plan: CavePlan, cell: Vector2i) -> Vector2i:
	if plan.is_open(cell.x, cell.y):
		return Vector2i(posmod(cell.x, plan.width), cell.y)
	for r in range(1, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var x: int = posmod(cell.x + dx, plan.width)
				var y: int = cell.y + dy
				if plan.is_open(x, y):
					return Vector2i(x, y)
	return Vector2i(-1, -1)


static func _restore_skeleton(plan: CavePlan) -> void:
	for i in plan.skeleton.size():
		if plan.skeleton[i] != 0:
			plan.mask[i] = 1


static func _key(cell: Vector2i, w: int) -> int:
	return cell.y * w + posmod(cell.x, w)
