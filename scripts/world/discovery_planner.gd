extends RefCounted
class_name DiscoveryPlanner
## World gen: stamps ruins, sealed vaults, fossils, one landmark per surface biome and the
## far-side wreck into a fresh world as sparse changes. Deterministic from the world seed.
## Returns the site list GameState saves (DiscoverySystem reads it at runtime).
## Shapes and numbers: DiscoveryCatalog. Never touches the crash site or loads chunks
## (cells are written blind; caves and lakes are respected through the change map).

const SAFE_COLUMNS := 26


static func stamp(grid: WorldGrid, state: GameStateStore, spawn_x: int, spawn_sy: int) -> Array:
	var w: int = state.world_width_tiles
	var h: int = state.world_height_tiles
	var rng := RandomNumberGenerator.new()
	rng.seed = state.world_seed ^ 0xD15C
	var sites: Array = []
	_landmarks(grid, state, rng, spawn_x, sites)
	_twin_wreck(grid, state, spawn_x, sites)
	_ruins(grid, state, rng, spawn_x, w, h, sites)
	_vaults(grid, state, rng, spawn_x, w, h, sites)
	_fossils(grid, state, rng, spawn_x, w, h)
	return sites


## --- Helpers ---------------------------------------------------------------

static func _surface(state: GameStateStore, x: int) -> int:
	return ChunkGenerator.surface_at(state.world_seed, posmod(x, state.world_width_tiles), state.surface_y_tiles, state.world_height_tiles)


static func _near_spawn(x: int, spawn_x: int, w: int, cols: int = SAFE_COLUMNS) -> bool:
	var d: int = absi(posmod(x - spawn_x, w))
	return mini(d, w - d) < cols


## Cells a stamp must not overwrite: lakes and the indestructible crater pad.
static func _protected(grid: WorldGrid, x: int, y: int) -> bool:
	var c := Vector2i(posmod(x, grid.width), y)
	if not grid.chunks.changes.has(c):
		return false
	var a: int = int(grid.chunks.changes[c])
	return WorldTiles.is_lake(a) or WorldTiles.is_magma_rock(a)


static func _put(grid: WorldGrid, x: int, y: int, atlas: int) -> void:
	if y <= 0 or y >= grid.height - 1 or _protected(grid, x, y):
		return
	if atlas == WorldTiles.AIR:
		grid.erase(posmod(x, grid.width), y)
	else:
		grid.set_atlas(posmod(x, grid.width), y, atlas)


static func _site(kind: String, id: String, x0: int, y0: int, rw: int, rh: int, w: int) -> Dictionary:
	return {"kind": kind, "id": id, "x": posmod(x0 + rw / 2, w), "y": y0 + rh / 2,
		"rect": [posmod(x0, w), y0, rw, rh]}


## Hollow brick box: walls (with decay), air inside.
static func _room(grid: WorldGrid, rng: RandomNumberGenerator, x0: int, y0: int, rw: int, rh: int,
		wall: int, decay: float) -> void:
	for dy in rh:
		for dx in rw:
			var edge := dx == 0 or dy == 0 or dx == rw - 1 or dy == rh - 1
			if not edge:
				_put(grid, x0 + dx, y0 + dy, WorldTiles.AIR)
			elif decay <= 0.0 or rng.randf() >= decay:
				_put(grid, x0 + dx, y0 + dy, wall)


static func _door(grid: WorldGrid, x: int, floor_y: int) -> void:
	_put(grid, x, floor_y - 1, WorldTiles.AIR)
	_put(grid, x, floor_y - 2, WorldTiles.AIR)


## --- Ruins -----------------------------------------------------------------

static func _ruins(grid: WorldGrid, state: GameStateStore, rng: RandomNumberGenerator, spawn_x: int,
		w: int, h: int, sites: Array) -> void:
	var count: int = maxi(3, w / DiscoveryCatalog.RUIN_COLUMNS_EACH)
	if state.strata_layers.has(StrataLayerCatalog.TBA):
		count += count / 2
	var step: float = float(w) / float(count)
	for i in count:
		var x: int = int(float(i) * step + rng.randf() * step * 0.7)
		if _near_spawn(x, spawn_x, w):
			continue
		var kind := _pick_kind(rng)
		var size := _ruin_size(kind, rng)
		var surf := _surface(state, x)
		var y_min := surf + DiscoveryCatalog.RUIN_MIN_DEPTH
		var y_max := h - DiscoveryCatalog.RUIN_FLOOR_MARGIN - size.y
		if y_max <= y_min:
			continue
		var y: int = rng.randi_range(y_min, y_max)
		var depth := HazardCatalog.depth_frac(y, state.surface_y_tiles, h)
		var decay := DiscoveryCatalog.RUIN_DECAY * (1.0 - depth * 0.6)
		build_ruin(grid, rng, kind, x, y, size.x, size.y, decay)
		sites.append(_site("ruin", kind, x, y, size.x, size.y, w))


static func _pick_kind(rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in DiscoveryCatalog.RUIN_KINDS:
		total += float(DiscoveryCatalog.RUIN_WEIGHTS[k])
	var t := rng.randf() * total
	for k in DiscoveryCatalog.RUIN_KINDS:
		t -= float(DiscoveryCatalog.RUIN_WEIGHTS[k])
		if t <= 0.0:
			return k
	return DiscoveryCatalog.RUIN_HALL


static func _ruin_size(kind: String, rng: RandomNumberGenerator) -> Vector2i:
	match kind:
		DiscoveryCatalog.RUIN_SHRINE:
			return Vector2i(9 + 2 * rng.randi_range(0, 1), rng.randi_range(8, 10))
		DiscoveryCatalog.RUIN_TOWER:
			return Vector2i(7, rng.randi_range(13, 17))
		DiscoveryCatalog.RUIN_CRYPT:
			return Vector2i(rng.randi_range(15, 19), 5)
		DiscoveryCatalog.RUIN_EFFIGY:
			return Vector2i(13, 11)
		_:
			return Vector2i(rng.randi_range(11, 17), rng.randi_range(6, 8))


## Public so the build-mode cheat can drop a ruin next to the rig.
static func build_ruin(grid: WorldGrid, rng: RandomNumberGenerator, kind: String, x0: int, y0: int,
		rw: int, rh: int, decay: float) -> void:
	var B := WorldTiles.RUIN_BRICK
	var C := WorldTiles.RELIC_CACHE
	var floor_y := y0 + rh - 1
	_room(grid, rng, x0, y0, rw, rh, B, decay)
	match kind:
		DiscoveryCatalog.RUIN_SHRINE:
			var cx := x0 + rw / 2
			var top := y0 + 3
			for y in range(top + 1, floor_y):
				_put(grid, cx, y, B)
			_put(grid, cx - 1, top + 1, B)
			_put(grid, cx + 1, top + 1, B)
			_put(grid, cx, top, C)
			_door(grid, x0, floor_y)
			_door(grid, x0 + rw - 1, floor_y)
		DiscoveryCatalog.RUIN_TOWER:
			var left := true
			var fy := floor_y - 4
			while fy > y0 + 1:
				for dx in range(1, rw - 1):
					var gap := (dx <= 2) if left else (dx >= rw - 3)
					if not gap:
						_put(grid, x0 + dx, fy, B)
				if rng.randf() < 0.6:
					_put(grid, x0 + (rw - 2 if left else 1), fy - 1, C)
				left = not left
				fy -= 4
			_door(grid, x0 + (0 if rng.randf() < 0.5 else rw - 1), floor_y)
			_put(grid, x0 + rw / 2, floor_y - 1, C)
		DiscoveryCatalog.RUIN_CRYPT:
			var n := rng.randi_range(2, 3)
			for i in n:
				var ax := x0 + 2 + int(float(i + 1) * float(rw - 4) / float(n + 1))
				_put(grid, ax, y0, C) ## alcove in the ceiling
			_put(grid, x0 + rng.randi_range(2, rw - 3), floor_y - 1, C)
			_door(grid, x0, floor_y)
			if rng.randf() < 0.5:
				_put(grid, x0 + rng.randi_range(1, rw - 2), floor_y, WorldTiles.FOSSIL)
		DiscoveryCatalog.RUIN_EFFIGY:
			## A brick figure: antenna, head with a visor slot, body, drill arm. Easter egg.
			var cx := x0 + rw / 2
			var fy := floor_y - 1
			var figure := [
				Vector2i(0, -8),
				Vector2i(-1, -7), Vector2i(0, -7), Vector2i(1, -7),
				Vector2i(-1, -6), Vector2i(1, -6),
				Vector2i(-1, -5), Vector2i(0, -5), Vector2i(1, -5),
				Vector2i(-1, -4), Vector2i(0, -4), Vector2i(1, -4), Vector2i(2, -4), Vector2i(3, -4),
				Vector2i(-1, -3), Vector2i(0, -3), Vector2i(1, -3), Vector2i(4, -3),
				Vector2i(-1, -2), Vector2i(1, -2),
				Vector2i(-1, -1), Vector2i(1, -1),
				Vector2i(-2, 0), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(2, 0),
			]
			for o in figure:
				_put(grid, cx + o.x, fy + o.y, B)
			_put(grid, cx, fy - 6, C) ## the visor
			_door(grid, x0, floor_y)
			_door(grid, x0 + rw - 1, floor_y)
		_:
			var n2 := rng.randi_range(1, 2)
			for i in n2:
				_put(grid, x0 + rng.randi_range(2, rw - 3), floor_y - 1, C)
			for px in range(x0 + 4, x0 + rw - 3, 4):
				var ph := rng.randi_range(1, rh - 3)
				for k in ph:
					_put(grid, px, floor_y - 1 - k, B)
			_door(grid, x0, floor_y)
			_door(grid, x0 + rw - 1, floor_y)


## --- Vaults ----------------------------------------------------------------

static func _vaults(grid: WorldGrid, state: GameStateStore, rng: RandomNumberGenerator, spawn_x: int,
		w: int, h: int, sites: Array) -> void:
	var n := rng.randi_range(DiscoveryCatalog.VAULT_COUNT_MIN, DiscoveryCatalog.VAULT_COUNT_MAX)
	var y_min: int = state.surface_y_tiles + int(float(h - state.surface_y_tiles) * DiscoveryCatalog.VAULT_MIN_DEPTH_FRAC)
	var y_max: int = h - DiscoveryCatalog.RUIN_FLOOR_MARGIN - DiscoveryCatalog.VAULT_H
	if y_max <= y_min:
		return
	for _i in n:
		var x: int = rng.randi_range(0, w - 1)
		while _near_spawn(x, spawn_x, w, SAFE_COLUMNS * 2):
			x = posmod(x + SAFE_COLUMNS, w)
		var y: int = rng.randi_range(y_min, y_max)
		build_vault(grid, rng, x, y)
		sites.append(_site("vault", "vault", x, y, DiscoveryCatalog.VAULT_W, DiscoveryCatalog.VAULT_H, w))


static func build_vault(grid: WorldGrid, rng: RandomNumberGenerator, x0: int, y0: int) -> void:
	var rw := DiscoveryCatalog.VAULT_W
	var rh := DiscoveryCatalog.VAULT_H
	_room(grid, rng, x0, y0, rw, rh, WorldTiles.VAULT_SEAL, 0.0)
	var floor_y := y0 + rh - 1
	for i in 3:
		_put(grid, x0 + 2 + i * 2, floor_y - 1, WorldTiles.RELIC_CACHE)
	_put(grid, x0 + 1, floor_y - 1, WorldTiles.MINERAL)
	_put(grid, x0 + rw - 2, floor_y - 1, WorldTiles.MINERAL)


## --- Fossils ---------------------------------------------------------------

static func _fossils(grid: WorldGrid, state: GameStateStore, rng: RandomNumberGenerator, spawn_x: int,
		w: int, h: int) -> void:
	var n: int = w * DiscoveryCatalog.FOSSILS_PER_100_COLUMNS / 100
	var span: int = h - state.surface_y_tiles
	for _i in n:
		var x: int = rng.randi_range(0, w - 1)
		var y: int = state.surface_y_tiles + int(float(span) * rng.randf_range(DiscoveryCatalog.FOSSIL_DEPTH.x, DiscoveryCatalog.FOSSIL_DEPTH.y))
		if _near_spawn(x, spawn_x, w, 10):
			continue
		var c := Vector2i(x, y)
		if grid.chunks.changes.has(c):
			continue ## cave air, lake or another stamp
		var surf := _surface(state, x)
		if y <= surf + ChunkGenerator.topsoil_end(surf):
			continue
		_put(grid, x, y, WorldTiles.FOSSIL)


## --- Landmarks -------------------------------------------------------------

static func _landmarks(grid: WorldGrid, state: GameStateStore, rng: RandomNumberGenerator, spawn_x: int,
		sites: Array) -> void:
	var w: int = state.world_width_tiles
	var pool: Array = state.surface_biome_pool()
	## Column runs per biome; the landmark goes in the middle of its widest run.
	var best := {}
	var run_start := 0
	var prev := ""
	for x in w + 1:
		var b := SurfaceBiomeMap.biome_at_x(state.world_seed, x % w, w, pool, state.world_level) if x < w else ""
		if b != prev:
			if prev != "" and DiscoveryCatalog.LANDMARKS.has(prev):
				var run_len := x - run_start
				if not best.has(prev) or run_len > int(best[prev].y):
					best[prev] = Vector2i(run_start, run_len)
			run_start = x
			prev = b
	for biome in best:
		var run: Vector2i = best[biome]
		var x: int = run.x + run.y / 2 + rng.randi_range(-run.y / 6, run.y / 6)
		if _near_spawn(x, spawn_x, w, SAFE_COLUMNS + 6):
			x = posmod(x + (SAFE_COLUMNS + 12) * (1 if posmod(x - spawn_x, w) < w / 2 else -1), w)
		var top := build_landmark(grid, state, rng, x)
		var s := _site("landmark", str(biome), x - 1, top, 3, 18, w)
		s["x"] = posmod(x, w)
		s["y"] = top + 6
		sites.append(s)


## Brick monolith standing on the surface, with a crypt below. Returns the top row.
static func build_landmark(grid: WorldGrid, state: GameStateStore, rng: RandomNumberGenerator, x: int) -> int:
	var B := WorldTiles.RUIN_BRICK
	var tall := rng.randi_range(6, 9)
	var base := _surface(state, x)
	for dx in range(-1, 2):
		base = mini(base, _surface(state, x + dx))
	var top := base - tall
	for dx in range(-1, 2):
		var ground := _surface(state, x + dx)
		for y in range(top + 1, ground + 1):
			_put(grid, x + dx, y, B)
	for dx in range(-2, 3):
		_put(grid, x + dx, top, B)
	_put(grid, x, top + tall / 2, WorldTiles.RELIC_CACHE)
	## Crypt under the monolith, reached by digging straight down.
	var cy := base + 6
	_room(grid, rng, x - 4, cy, 9, 5, B, 0.0)
	_put(grid, x, cy + 3, WorldTiles.RELIC_CACHE)
	_put(grid, x - 2, cy + 3, WorldTiles.FOSSIL)
	return top


## Easter egg: a second wreck on the far side of the planet (scrap hull shell, one cache).
static func _twin_wreck(grid: WorldGrid, state: GameStateStore, spawn_x: int, sites: Array) -> void:
	var w: int = state.world_width_tiles
	var x: int = posmod(spawn_x + w / 2, w)
	var y: int = _surface(state, x) + 5
	for dy in range(-3, 4):
		for dx in range(-7, 8):
			var e := pow(float(dx) / 7.0, 2.0) + pow(float(dy) / 3.0, 2.0)
			if e > 1.0:
				continue
			_put(grid, x + dx, y + dy, WorldTiles.SCRAP_SEAM if e > 0.45 else WorldTiles.AIR)
	_put(grid, x, y + 2, WorldTiles.RELIC_CACHE)
	var s := _site("landmark", DiscoveryCatalog.TWIN_WRECK, x - 7, y - 3, 15, 7, w)
	sites.append(s)
