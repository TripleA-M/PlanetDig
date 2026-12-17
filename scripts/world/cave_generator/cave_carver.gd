extends RefCounted
class_name CaveCarver
## Stage 2 — convert graph into an organic open-cell mask.


static func carve(plan: CavePlan, settings: CaveGenerationSettings, rng: RandomNumberGenerator) -> void:
	if plan.width <= 0 or plan.height <= 0:
		return
	plan.mask.fill(0)
	plan.skeleton.fill(0)

	## Rooms first.
	for n in plan.nodes:
		var cell: Vector2i = n["cell"]
		var t: int = int(n.get("type", CavePlan.NodeType.TUNNEL))
		match t:
			CavePlan.NodeType.ENTRANCE:
				_carve_room(plan, settings, rng, cell, settings.small_room_radius, true)
			CavePlan.NodeType.SMALL_ROOM:
				_carve_room(plan, settings, rng, cell, settings.small_room_radius, true)
			CavePlan.NodeType.MEDIUM_ROOM:
				_carve_room(plan, settings, rng, cell, settings.medium_room_radius, true)
			CavePlan.NodeType.LARGE_CHAMBER:
				_carve_room(plan, settings, rng, cell, settings.large_room_radius, true)
			CavePlan.NodeType.TREASURE_ROOM:
				_carve_room(plan, settings, rng, cell, settings.treasure_room_radius, true)
			CavePlan.NodeType.DEAD_END:
				_carve_room(plan, settings, rng, cell, Vector2i(2, 2), true)
			_:
				_carve_disk(plan, cell, 1, true)

	## Tunnels between connected nodes.
	for e in plan.edges:
		var a := plan.node_by_id(int(e["a"]))
		var b := plan.node_by_id(int(e["b"]))
		if a.is_empty() or b.is_empty():
			continue
		var ca: Vector2i = a["cell"]
		var cb: Vector2i = b["cell"]
		var shaft: bool = bool(e.get("shaft", false))
		var width: int = rng.randi_range(settings.tunnel_width_min, settings.tunnel_width_max)
		if shaft:
			_carve_shaft(plan, ca, cb, maxi(1, width - 1), true)
		else:
			_carve_curved_tunnel(plan, settings, rng, ca, cb, width, true)

	plan.carved_count = plan.count_open()


static func _carve_room(
	plan: CavePlan,
	_settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	center: Vector2i,
	radius_range: Vector2i,
	mark_skeleton: bool,
) -> void:
	var rx: int = rng.randi_range(radius_range.x, radius_range.y)
	var ry: int = rng.randi_range(maxi(1, radius_range.x - 1), radius_range.y)
	var wobble := rng.randf() * TAU
	for dy in range(-ry - 1, ry + 2):
		for dx in range(-rx - 1, rx + 2):
			var ang: float = atan2(float(dy), float(dx))
			var edge: float = 1.0 + 0.28 * sin(ang * 3.0 + wobble) + 0.12 * cos(ang * 5.0 - wobble)
			var nx: float = float(dx) / (float(rx) * edge + 0.001)
			var ny: float = float(dy) / (float(ry) * edge + 0.001)
			if nx * nx + ny * ny <= 1.0:
				var x: int = posmod(center.x + dx, plan.width)
				var y: int = center.y + dy
				plan.set_open(x, y, true)
				if mark_skeleton and nx * nx + ny * ny <= 0.45:
					plan.set_skeleton(x, y, true)


static func _carve_disk(plan: CavePlan, center: Vector2i, radius: int, mark_skeleton: bool) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx * dx + dy * dy <= radius * radius:
				var x: int = posmod(center.x + dx, plan.width)
				var y: int = center.y + dy
				plan.set_open(x, y, true)
				if mark_skeleton:
					plan.set_skeleton(x, y, true)


static func _carve_curved_tunnel(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	from: Vector2i,
	to: Vector2i,
	width: int,
	mark_skeleton: bool,
) -> void:
	## Keep endpoints inside stone/deep before carving.
	from = Vector2i(from.x, plan.clamp_to_cave_band(from.x, from.y))
	to = Vector2i(to.x, plan.clamp_to_cave_band(to.x, to.y))
	var points := _curved_polyline(plan, settings, rng, from, to)
	for p in points:
		_stamp_brush(plan, p, width, mark_skeleton)


static func _carve_shaft(
	plan: CavePlan,
	from: Vector2i,
	to: Vector2i,
	width: int,
	mark_skeleton: bool,
) -> void:
	from = Vector2i(from.x, plan.clamp_to_cave_band(from.x, from.y))
	to = Vector2i(to.x, plan.clamp_to_cave_band(to.x, to.y))
	var x0: int = from.x
	var x1: int = to.x
	var y0: int = from.y
	var y1: int = to.y
	var steps: int = maxi(absi(y1 - y0), _wrap_dist_x(x0, x1, plan.width)) + 1
	for i in steps + 1:
		var t: float = float(i) / float(maxi(1, steps))
		var x: int = posmod(x0 + int(round(float(_wrap_dx(x1, x0, plan.width)) * t)), plan.width)
		var y: int = int(round(lerpf(float(y0), float(y1), t)))
		_stamp_brush(plan, Vector2i(x, y), width, mark_skeleton)


static func _curved_polyline(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	from: Vector2i,
	to: Vector2i,
) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dx: int = _wrap_dx(to.x, from.x, plan.width)
	var dy: int = to.y - from.y
	var dist: float = maxf(1.0, sqrt(float(dx * dx + dy * dy)))
	var steps: int = maxi(4, int(ceil(dist)))
	var mid_n: int = rng.randi_range(1, 3)
	var controls: Array[Vector2] = [Vector2(from)]
	for i in mid_n:
		var t: float = float(i + 1) / float(mid_n + 1)
		var bx: float = float(from.x) + float(dx) * t
		var by: float = float(from.y) + float(dy) * t
		var px: float = float(-dy) / dist
		var py: float = float(dx) / dist
		var amp: float = settings.tunnel_curve_amp * rng.randf_range(-1.0, 1.0)
		controls.append(Vector2(bx + px * amp, by + py * amp))
	controls.append(Vector2(float(from.x + dx), float(to.y)))
	for i in steps + 1:
		var t: float = float(i) / float(steps)
		var p := _chain_lerp(controls, t)
		var x: int = posmod(int(round(p.x)), plan.width)
		var y: int = clampi(int(round(p.y)), 1, plan.height - 2)
		out.append(Vector2i(x, y))
	return out


static func _chain_lerp(pts: Array[Vector2], t: float) -> Vector2:
	if pts.is_empty():
		return Vector2.ZERO
	if pts.size() == 1:
		return pts[0]
	var u: float = clampf(t, 0.0, 1.0) * float(pts.size() - 1)
	var i: int = clampi(int(floor(u)), 0, pts.size() - 2)
	var f: float = u - float(i)
	return pts[i].lerp(pts[i + 1], f)


static func _stamp_brush(plan: CavePlan, center: Vector2i, width: int, mark_skeleton: bool) -> void:
	var r: int = maxi(0, width)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r + (0 if r <= 1 else 1):
				var x: int = posmod(center.x + dx, plan.width)
				var y: int = center.y + dy
				plan.set_open(x, y, true)
				if mark_skeleton and absi(dx) + absi(dy) <= maxi(0, r - 1):
					plan.set_skeleton(x, y, true)


static func _wrap_dist_x(a: int, b: int, w: int) -> int:
	var d: int = absi(a - b)
	return mini(d, w - d)


static func _wrap_dx(to_x: int, from_x: int, w: int) -> int:
	var d: int = to_x - from_x
	if d > w / 2:
		d -= w
	if d < -w / 2:
		d += w
	return d


## Used by validator repair tunnels.
static func carve_repair_tunnel(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	from: Vector2i,
	to: Vector2i,
) -> void:
	var width: int = maxi(settings.tunnel_width_min, 1)
	_carve_curved_tunnel(plan, settings, rng, from, to, width, true)
