extends RefCounted
class_name CaveDecorator
## Stage 5 — depth themes, wall ores, secrets, spawn markers (no enemy nodes yet).


static func decorate(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	map_seed: int,
	surface_base: int,
) -> void:
	plan.spawn_markers.clear()
	_place_wall_ores(plan, settings, rng, map_seed, surface_base)
	_place_dead_end_secrets(plan, settings, rng, surface_base)
	_place_chamber_features(plan, settings, rng, surface_base)
	_place_spawn_markers(plan, settings, rng, surface_base)


static func apply_to_grid(plan: CavePlan, grid: WorldGrid) -> Dictionary:
	## Carve air + place wall content, never overwriting magma.
	var carved := 0
	var skipped_magma := 0
	var w: int = plan.width
	var h: int = plan.height
	var changes: Dictionary = grid.chunks.changes if grid.chunks != null else {}
	for y in h:
		for x in w:
			if not plan.is_open(x, y):
				continue
			var cell := Vector2i(x, y)
			## Avoid loading every chunk: only skip cells already stamped as magma/lake.
			if changes.has(cell) and _blocked_tile(int(changes[cell])):
				skipped_magma += 1
				continue
			grid.erase(x, y)
			carved += 1

	var ores: Array = plan.get_meta("wall_ores", []) if plan.has_meta("wall_ores") else []
	for entry in ores:
		var cell: Vector2i = entry["cell"]
		var atlas: int = int(entry["atlas"])
		var eff2: int = grid.get_effective(cell.x, cell.y)
		if _blocked_tile(eff2) or eff2 == WorldTiles.AIR or not WorldTiles.is_solid(eff2):
			continue
		grid.set_atlas(cell.x, cell.y, atlas)

	var secrets: Array = plan.get_meta("secrets", []) if plan.has_meta("secrets") else []
	for entry in secrets:
		var cell2: Vector2i = entry["cell"]
		var atlas2: int = int(entry["atlas"])
		var eff3: int = grid.get_effective(cell2.x, cell2.y)
		if _blocked_tile(eff3):
			continue
		if plan.is_open(cell2.x, cell2.y) or eff3 == WorldTiles.AIR:
			var wall := _adjacent_solid_on_grid(grid, plan, cell2)
			if wall.x >= 0:
				grid.set_atlas(wall.x, wall.y, atlas2)
		elif WorldTiles.is_solid(eff3):
			grid.set_atlas(cell2.x, cell2.y, atlas2)

	var features: Array = plan.get_meta("features", []) if plan.has_meta("features") else []
	for entry in features:
		var cell3: Vector2i = entry["cell"]
		var atlas3: int = int(entry["atlas"])
		var eff4: int = grid.get_effective(cell3.x, cell3.y)
		if _blocked_tile(eff4):
			continue
		if atlas3 == WorldTiles.LAKE:
			grid.set_atlas(cell3.x, cell3.y, WorldTiles.LAKE)
		elif atlas3 == WorldTiles.CRYSTAL:
			if plan.is_open(cell3.x, cell3.y) or eff4 == WorldTiles.AIR:
				var wall2 := _adjacent_solid_on_grid(grid, plan, cell3)
				if wall2.x >= 0:
					grid.set_atlas(wall2.x, wall2.y, WorldTiles.CRYSTAL)
			elif WorldTiles.is_solid(eff4):
				grid.set_atlas(cell3.x, cell3.y, WorldTiles.CRYSTAL)

	return {"carved": carved, "skipped_magma": skipped_magma}


static func _blocked_tile(atlas: int) -> bool:
	return WorldTiles.is_magma_rock(atlas) or atlas == WorldTiles.LAKE

static func _place_wall_ores(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	_map_seed: int,
	surface_base: int,
) -> void:
	var ores: Array = []
	var w: int = plan.width
	var h: int = plan.height
	## Sample border open cells sparsely for performance.
	for y in range(1, h - 1, 2):
		for x in range(0, w, 2):
			if not plan.is_open(x, y):
				continue
			if not _is_border(plan, x, y):
				continue
			if rng.randf() > settings.wall_ore_chance:
				continue
			var d: Vector2i = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][rng.randi_range(0, 3)]
			var wx: int = posmod(x + d.x, w)
			var wy: int = y + d.y
			if plan.is_open(wx, wy):
				continue
			var band: int = int(WorldTiles.depth_band_for_cell_y(wy, surface_base))
			var atlas: int = _ore_for_band(band, rng)
			if atlas < 0:
				continue
			ores.append({"cell": Vector2i(wx, wy), "atlas": atlas})
	plan.set_meta("wall_ores", ores)


static func _place_dead_end_secrets(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	surface_base: int,
) -> void:
	var secrets: Array = []
	for n in plan.nodes:
		var t: int = int(n.get("type", 0))
		if t != CavePlan.NodeType.DEAD_END and t != CavePlan.NodeType.TREASURE_ROOM:
			continue
		if rng.randf() > settings.dead_end_secret_chance:
			continue
		var cell: Vector2i = n["cell"]
		if _near_entrance(plan, cell, settings.entrance_safe_radius):
			continue
		var band: int = int(WorldTiles.depth_band_for_cell_y(cell.y, surface_base))
		var atlas: int = _ore_for_band(band, rng)
		if atlas < 0:
			continue
		secrets.append({"cell": cell, "atlas": atlas})
	plan.set_meta("secrets", secrets)


static func _place_chamber_features(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	surface_base: int,
) -> void:
	var features: Array = []
	for n in plan.nodes:
		var t: int = int(n.get("type", 0))
		if t != CavePlan.NodeType.LARGE_CHAMBER and t != CavePlan.NodeType.MEDIUM_ROOM:
			continue
		var cell: Vector2i = n["cell"]
		if _near_entrance(plan, cell, settings.entrance_safe_radius):
			continue
		var band: int = int(WorldTiles.depth_band_for_cell_y(cell.y, surface_base))
		var st := GameStateStore.get_state()
		var allow_crystal := st != null and st.has_unlock(WorldUnlockCatalog.CRYSTAL_STRATA)
		var allow_lakes := st != null and st.has_unlock(WorldUnlockCatalog.LAKES)
		if (
			allow_crystal
			and band >= int(WorldTiles.DepthBand.DEEP)
			and rng.randf() < settings.chamber_crystal_chance
		):
			features.append({"cell": cell + Vector2i(0, 1), "atlas": WorldTiles.CRYSTAL})
		var lake_mult := 1.0
		if st != null and st.has_method("surface_biome_at_x"):
			lake_mult = SurfaceBiomeCatalog.lake_chance_mult(st.surface_biome_at_x(cell.x))
		var lake_p := settings.chamber_lake_chance * lake_mult
		if (
			allow_lakes
			and band >= int(WorldTiles.DepthBand.STONE)
			and rng.randf() < lake_p
		):
			var half := SurfaceBiomeCatalog.lake_guarantee_half_width(
				st.surface_biome_at_x(cell.x) if st != null and st.has_method("surface_biome_at_x") else ""
			)
			for lx in range(-half, half + 1):
				features.append({
					"cell": Vector2i(posmod(cell.x + lx, plan.width), cell.y + 2),
					"atlas": WorldTiles.LAKE,
				})
	plan.set_meta("features", features)


static func _place_spawn_markers(
	plan: CavePlan,
	settings: CaveGenerationSettings,
	rng: RandomNumberGenerator,
	surface_base: int,
) -> void:
	for n in plan.nodes:
		var t: int = int(n.get("type", 0))
		if (
			t != CavePlan.NodeType.MEDIUM_ROOM
			and t != CavePlan.NodeType.LARGE_CHAMBER
			and t != CavePlan.NodeType.TUNNEL
		):
			continue
		if rng.randf() > settings.spawn_marker_chance:
			continue
		var cell: Vector2i = n["cell"]
		if _near_entrance(plan, cell, settings.entrance_safe_radius):
			continue
		if not plan.is_open(cell.x, cell.y):
			cell = CaveValidator._nearest_open(plan, cell)
		if cell.x < 0:
			continue
		## Prefer floor-ish cell (open with solid below).
		var floor := _find_floor(plan, cell)
		plan.spawn_markers.append({
			"cell": floor,
			"kind": "enemy_cave",
			"depth": floor.y - surface_base,
			"system": int(n.get("system", 0)),
		})


static func _ore_for_band(band: int, rng: RandomNumberGenerator) -> int:
	var st := GameStateStore.get_state()
	var allow_m := st != null and st.has_unlock(WorldUnlockCatalog.MINERAL)
	var allow_a := st != null and st.has_unlock(WorldUnlockCatalog.ARTIFACT)
	var allow_c := st != null and st.has_unlock(WorldUnlockCatalog.CRYSTAL_STRATA)
	match band:
		int(WorldTiles.DepthBand.DIRT):
			if allow_a and (not allow_m or rng.randf() < 0.65):
				return WorldTiles.ARTIFACT
			return WorldTiles.MINERAL if allow_m else -1
		int(WorldTiles.DepthBand.STONE):
			return WorldTiles.MINERAL if allow_m else -1
		int(WorldTiles.DepthBand.DEEP), int(WorldTiles.DepthBand.CRYSTAL):
			if allow_c and rng.randf() < 0.45:
				return WorldTiles.CRYSTAL
			return WorldTiles.MINERAL if allow_m else (-1 if not allow_c else WorldTiles.CRYSTAL)
		_:
			return -1


static func _near_entrance(plan: CavePlan, cell: Vector2i, radius: int) -> bool:
	var e := plan.entrance_cell
	if e.x < 0:
		return false
	var dx: int = absi(cell.x - e.x)
	dx = mini(dx, plan.width - dx)
	var dy: int = absi(cell.y - e.y)
	return dx * dx + dy * dy <= radius * radius


static func _find_floor(plan: CavePlan, cell: Vector2i) -> Vector2i:
	var x: int = posmod(cell.x, plan.width)
	var y: int = cell.y
	for _i in 8:
		if plan.is_open(x, y) and not plan.is_open(x, y + 1):
			return Vector2i(x, y)
		y += 1
		if y >= plan.height - 1:
			break
	return Vector2i(x, cell.y)


static func _is_border(plan: CavePlan, x: int, y: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not plan.is_open(posmod(x + d.x, plan.width), y + d.y):
			return true
	return false


static func _adjacent_solid_on_grid(grid: WorldGrid, plan: CavePlan, cell: Vector2i) -> Vector2i:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var x: int = posmod(cell.x + d.x, plan.width)
		var y: int = cell.y + d.y
		if y < 0 or y >= plan.height:
			continue
		if plan.is_open(x, y):
			continue
		var eff: int = grid.get_effective(x, y)
		if WorldTiles.is_solid(eff) and not _blocked_tile(eff):
			return Vector2i(x, y)
	return Vector2i(-1, -1)
