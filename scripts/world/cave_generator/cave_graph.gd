extends RefCounted
class_name CaveGraphBuilder
## Stage 1 — build connected cave graphs (starter + regional systems).


static func build(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	map_seed: int,
	surface_base: int,
	spawn_x: int,
	crater_floor_y: int,
) -> void:
	plan.nodes.clear()
	plan.edges.clear()
	var w: int = plan.width
	var h: int = plan.height
	var next_id := 0

	## Starter entrance at the top of the stone band under the crater (not in dirt).
	var starter_sy: int = ChunkGenerator.surface_at(map_seed, spawn_x, surface_base, h)
	var starter_y: int = CavePlan.cave_band_y_min(starter_sy)
	## Keep below crater floor so hub magma is not carved.
	starter_y = maxi(starter_y, crater_floor_y + 3)
	starter_y = clampi(starter_y, CavePlan.cave_band_y_min(starter_sy), CavePlan.cave_band_y_max(starter_sy, h))
	var starter_entrance := Vector2i(spawn_x, starter_y)
	next_id = _grow_system(
		plan, settings, rng, map_seed, surface_base,
		0, starter_entrance, CavePlan.NodeType.ENTRANCE, next_id, true
	)
	plan.entrance_cell = starter_entrance
	plan.starter_system = 0

	var systems: int = settings.regional_system_count(w)
	var spacing: int = maxi(32, w / maxi(1, systems))
	for s in range(1, systems + 1):
		var ex: int = posmod(spawn_x + s * spacing + rng.randi_range(-8, 8), w)
		## Skip entrances too close to crater spawn.
		if _wrap_dist_x(ex, spawn_x, w) < settings.min_major_room_distance:
			continue
		var sy: int = ChunkGenerator.surface_at(map_seed, ex, surface_base, h)
		var ey: int = CavePlan.cave_band_y_min(sy)
		var entrance := Vector2i(ex, clampi(ey, CavePlan.cave_band_y_min(sy), CavePlan.cave_band_y_max(sy, h)))
		next_id = _grow_system(
			plan, settings, rng, map_seed, surface_base,
			s, entrance, CavePlan.NodeType.ENTRANCE, next_id, false
		)

	_add_occasional_loops(plan, settings, rng)
	_mark_deepest(plan)
	_ensure_main_paths(plan)


static func _grow_system(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	map_seed: int,
	surface_base: int,
	system_id: int,
	start: Vector2i,
	start_type: int,
	next_id: int,
	is_starter: bool,
) -> int:
	var w: int = plan.width
	var h: int = plan.height
	var root_id: int = next_id
	next_id += 1
	plan.nodes.append({
		"id": root_id,
		"cell": start,
		"type": start_type,
		"system": system_id,
		"depth": 0,
		"major": true,
	})

	var frontier: Array = [{"id": root_id, "depth": 0}]
	var major_cells: Array[Vector2i] = [start]
	var target_nodes: int = 6 + (4 if is_starter else rng.randi_range(3, 7))
	var created := 0
	var guard := 0
	while not frontier.is_empty() and created < target_nodes and guard < 240:
		guard += 1
		var idx: int = rng.randi_range(0, frontier.size() - 1)
		var cur: Dictionary = frontier[idx]
		var cur_id: int = int(cur["id"])
		var cur_depth: int = int(cur["depth"])
		var cur_node := plan.node_by_id(cur_id)
		if cur_node.is_empty():
			frontier.remove_at(idx)
			continue
		var degree := _degree(plan, cur_id)
		if degree >= settings.max_node_degree or cur_depth >= settings.max_branch_depth:
			frontier.remove_at(idx)
			continue
		if rng.randf() > settings.branch_probability and degree > 0:
			frontier.remove_at(idx)
			continue

		var parent_cell: Vector2i = cur_node["cell"]
		var child_cell := _walk_to_candidate(
			rng, parent_cell, w, h, map_seed, surface_base, cur_depth, settings
		)
		if child_cell.y < 0:
			continue

		var child_type: int = _pick_type(rng, cur_depth, settings, is_starter)
		var is_major: bool = CavePlan.is_major_type(child_type) and child_type != CavePlan.NodeType.TUNNEL
		if is_major and _too_close_to_majors(child_cell, major_cells, settings.min_major_room_distance, w):
			child_type = CavePlan.NodeType.TUNNEL
			is_major = false

		var child_id: int = next_id
		next_id += 1
		created += 1
		plan.nodes.append({
			"id": child_id,
			"cell": child_cell,
			"type": child_type,
			"system": system_id,
			"depth": cur_depth + 1,
			"major": is_major or child_type == CavePlan.NodeType.DEAD_END,
		})
		var shaft: bool = (
			settings.shaft_chance > 0.0
			and rng.randf() < settings.shaft_chance
			and absi(child_cell.y - parent_cell.y) >= absi(_wrap_dx(child_cell.x, parent_cell.x, w))
		)
		plan.edges.append({"a": cur_id, "b": child_id, "shaft": shaft})
		if is_major:
			major_cells.append(child_cell)
		if child_type != CavePlan.NodeType.DEAD_END and cur_depth + 1 < settings.max_branch_depth:
			frontier.append({"id": child_id, "depth": cur_depth + 1})

	## Ensure at least one deep major room on starter.
	if is_starter:
		_ensure_deep_chamber(plan, settings, rng, map_seed, surface_base, system_id, root_id, next_id)
		next_id = _max_id(plan) + 1
	return next_id


static func _ensure_deep_chamber(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	map_seed: int,
	surface_base: int,
	system_id: int,
	root_id: int,
	next_id: int,
) -> void:
	var deepest_y := -1
	var has_chamber := false
	for n in plan.nodes:
		if int(n.get("system", -1)) != system_id:
			continue
		var cell: Vector2i = n["cell"]
		deepest_y = maxi(deepest_y, cell.y)
		var t: int = int(n.get("type", 0))
		if t == CavePlan.NodeType.LARGE_CHAMBER or t == CavePlan.NodeType.MEDIUM_ROOM:
			has_chamber = true
	if has_chamber and deepest_y > 0:
		return
	var root := plan.node_by_id(root_id)
	if root.is_empty():
		return
	var base: Vector2i = root["cell"]
	var tx: int = posmod(base.x + rng.randi_range(-4, 4), plan.width)
	var surface: int = ChunkGenerator.surface_at(map_seed, tx, surface_base, plan.height)
	var y_min: int = CavePlan.cave_band_y_min(surface)
	var y_max: int = CavePlan.cave_band_y_max(surface, plan.height)
	var target := Vector2i(tx, clampi(base.y + rng.randi_range(12, 28), y_min, y_max))
	var cid: int = next_id
	plan.nodes.append({
		"id": cid,
		"cell": target,
		"type": CavePlan.NodeType.LARGE_CHAMBER,
		"system": system_id,
		"depth": settings.max_branch_depth,
		"major": true,
	})
	plan.edges.append({"a": root_id, "b": cid, "shaft": true})


static func _walk_to_candidate(
	rng: RandomNumberGenerator,
	from: Vector2i,
	w: int,
	h: int,
	map_seed: int,
	surface_base: int,
	depth: int,
	settings: CaveGenerationSettings,
) -> Vector2i:
	var x: int = from.x
	var y: int = from.y
	var steps: int = rng.randi_range(6, 14)
	for _i in steps:
		var dir: int = rng.randi_range(0, 5)
		match dir:
			0, 1:
				x = posmod(x - 1, w)
			2, 3:
				x = posmod(x + 1, w)
			4:
				y += 1
			5:
				y += rng.randi_range(1, 2) if rng.randf() < 0.7 else -1
		y = clampi(y, 2, h - 5)
	var surface: int = ChunkGenerator.surface_at(map_seed, x, surface_base, h)
	var y_min: int = CavePlan.cave_band_y_min(surface)
	var y_max: int = CavePlan.cave_band_y_max(surface, h)
	## Stay in stone / deep only; push deeper with graph depth.
	var prefer_y: int = y_min + mini(depth * 3, y_max - y_min)
	y = clampi(maxi(y, prefer_y), y_min, y_max)
	## Prefer downward progress within the allowed bands.
	if y <= from.y and depth < settings.max_branch_depth:
		y = clampi(from.y + rng.randi_range(2, 6), y_min, y_max)
	return Vector2i(x, y)


static func _pick_type(
	rng: RandomNumberGenerator,
	depth: int,
	_settings: CaveGenerationSettings,
	is_starter: bool,
) -> int:
	var roll := rng.randf()
	if depth <= 1:
		return CavePlan.NodeType.TUNNEL if roll < 0.55 else CavePlan.NodeType.SMALL_ROOM
	if roll < 0.28:
		return CavePlan.NodeType.TUNNEL
	if roll < 0.48:
		return CavePlan.NodeType.SMALL_ROOM
	if roll < 0.68:
		return CavePlan.NodeType.MEDIUM_ROOM
	if roll < 0.82:
		return CavePlan.NodeType.LARGE_CHAMBER if depth >= 3 or is_starter else CavePlan.NodeType.MEDIUM_ROOM
	if roll < 0.92:
		return CavePlan.NodeType.DEAD_END
	return CavePlan.NodeType.TREASURE_ROOM


static func _add_occasional_loops(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
) -> void:
	var by_system: Dictionary = {}
	for n in plan.nodes:
		var s: int = int(n.get("system", 0))
		if not by_system.has(s):
			by_system[s] = []
		(by_system[s] as Array).append(n)
	for s in by_system.keys():
		var arr: Array = by_system[s]
		if arr.size() < 4 or rng.randf() > settings.loop_probability:
			continue
		var a: Dictionary = arr[rng.randi_range(0, arr.size() - 1)]
		var b: Dictionary = arr[rng.randi_range(0, arr.size() - 1)]
		if int(a["id"]) == int(b["id"]):
			continue
		if _has_edge(plan, int(a["id"]), int(b["id"])):
			continue
		var ca: Vector2i = a["cell"]
		var cb: Vector2i = b["cell"]
		if _wrap_dist_x(ca.x, cb.x, plan.width) + absi(ca.y - cb.y) > 40:
			continue
		plan.edges.append({"a": int(a["id"]), "b": int(b["id"]), "shaft": false})


static func _ensure_main_paths(plan: CavePlan) -> void:
	## Graph edges already form trees + loops; deepest marking is enough for carve targets.
	pass


static func _mark_deepest(plan: CavePlan) -> void:
	var best_y := -1
	var best_cell := plan.entrance_cell
	for n in plan.nodes:
		if int(n.get("system", -1)) != plan.starter_system:
			continue
		if not bool(n.get("major", false)) and int(n.get("type", 0)) == CavePlan.NodeType.TUNNEL:
			continue
		var cell: Vector2i = n["cell"]
		if cell.y > best_y:
			best_y = cell.y
			best_cell = cell
	plan.deepest_cell = best_cell


static func _degree(plan: CavePlan, id: int) -> int:
	var d := 0
	for e in plan.edges:
		if int(e["a"]) == id or int(e["b"]) == id:
			d += 1
	return d


static func _has_edge(plan: CavePlan, a: int, b: int) -> bool:
	for e in plan.edges:
		var ea: int = int(e["a"])
		var eb: int = int(e["b"])
		if (ea == a and eb == b) or (ea == b and eb == a):
			return true
	return false


static func _too_close_to_majors(
	cell: Vector2i,
	majors: Array[Vector2i],
	min_dist: int,
	w: int,
) -> bool:
	for m in majors:
		var dx: int = _wrap_dist_x(cell.x, m.x, w)
		var dy: int = absi(cell.y - m.y)
		if dx * dx + dy * dy < min_dist * min_dist:
			return true
	return false


static func _wrap_dist_x(a: int, b: int, w: int) -> int:
	var d: int = absi(a - b)
	return mini(d, w - d)


static func _wrap_dx(a: int, b: int, w: int) -> int:
	var d: int = a - b
	if d > w / 2:
		d -= w
	if d < -w / 2:
		d += w
	return d


static func _max_id(plan: CavePlan) -> int:
	var m := -1
	for n in plan.nodes:
		m = maxi(m, int(n.get("id", -1)))
	return m
