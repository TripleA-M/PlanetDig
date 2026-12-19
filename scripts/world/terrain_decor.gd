extends Node2D
class_name TerrainDecor
## Procedural terrain dressing drawn over the Ground TileMapLayer (child of it, same transform).
## - Surface caps (grass / snow / sand lip / ash / crystal / void moss) on sky-exposed tops, with tufts.
## - Edge shapes and rims are baked into the tiles (tools/gen_tile_edges.py); decor only adds
##   ceiling drips and keeps caps inside the rounded corners.
## - Tunnel ambient occlusion: soft shade on air cells hugging walls underground.
## Redraws only when the camera crosses a cell or the world changes (dig / regen / periodic).
## Ore glints live in the OreGlints child (per-frame, small list).

const REDRAW_INTERVAL := 1.0
const VIEW_MARGIN := 3
## Cells deeper than surface + this never count as sky-exposed (cave floors stay bare).
const SKY_SCAN_DEPTH := 14

var _ground: TileMapLayer
var _grid: WorldGrid
var _last_view: Rect2i = Rect2i()
var _dirty: bool = true
var _timer: float = 0.0
var _glints: Node2D
var _season: String = SeasonCatalog.BLOOM
var _tex_cache: Dictionary = {}
var _surface_cache: Dictionary = {}

## Back wall behind dug cells: the original tile, dimmed (tunnels no longer show the sky).
const BACKWALL_TINT := Color(0.3, 0.27, 0.27, 1.0)
## Natural (never-solid) air only gets a back wall this far below the local surface (keeps the crater open).
const NATURAL_WALL_DEPTH := 8
## Sky-open dug cells this close to the surface keep the sky (crater, shaft mouths).
const SKY_WALL_SKIP := 6


func setup(ground: TileMapLayer, grid: WorldGrid) -> void:
	_ground = ground
	_grid = grid
	## Ground is scaled down for 2x art (WorldTiles.ART_SCALE); decor works in world units.
	if ground.scale.x > 0.0:
		scale = Vector2.ONE / ground.scale.x
	add_to_group("terrain_decor")
	use_parent_material = true ## Lit receiver shader → night/underground darkness applies.
	z_index = 1
	_glints = OreGlints.new()
	_glints.name = "OreGlints"
	add_child(_glints)
	var st := GameStateStore.get_state()
	if st != null:
		_season = st.season_id
		if not st.world_regenerated.is_connected(_on_world_changed):
			st.world_regenerated.connect(_on_world_changed)
		if not st.season_changed.is_connected(_on_season_changed):
			st.season_changed.connect(_on_season_changed)
	var dig := get_tree().get_first_node_in_group("dig_system")
	if dig == null:
		dig = get_node_or_null("/root/Main/DigSystem")
	if dig != null and dig.has_signal("dug"):
		dig.connect("dug", _on_dug)


func mark_dirty() -> void:
	_dirty = true


func _on_world_changed(_info: Dictionary) -> void:
	_dirty = true
	_surface_cache.clear()


func _on_season_changed(id: String) -> void:
	_season = id
	_dirty = true


func _on_dug(_cell: Vector2i, _ore: int, _atlas: int) -> void:
	_dirty = true


func _process(delta: float) -> void:
	if _ground == null or _grid == null or _grid.width <= 0:
		return
	_timer += delta
	var view := _visible_cells()
	if view != _last_view or _dirty or _timer >= REDRAW_INTERVAL:
		_last_view = view
		_dirty = false
		_timer = 0.0
		queue_redraw()


func _visible_cells() -> Rect2i:
	var vp := get_viewport()
	var cam := vp.get_camera_2d()
	if cam == null:
		return Rect2i()
	var tile := float(GameStateStore.TILE_SIZE)
	var half := vp.get_visible_rect().size / cam.zoom * 0.5
	var c_local := to_local(cam.get_screen_center_position())
	var x0 := int(floor((c_local.x - half.x) / tile)) - VIEW_MARGIN
	var y0 := int(floor((c_local.y - half.y) / tile)) - VIEW_MARGIN
	var x1 := int(ceil((c_local.x + half.x) / tile)) + VIEW_MARGIN
	var y1 := int(ceil((c_local.y + half.y) / tile)) + VIEW_MARGIN
	return Rect2i(x0, y0, x1 - x0, y1 - y0)


func _cell(x: int, y: int) -> int:
	if y < 0 or y >= _grid.height:
		return WorldTiles.AIR
	return _grid.get_effective(x, y)


func _solid(a: int) -> bool:
	return WorldTiles.is_solid(a)


func _draw() -> void:
	if _ground == null or _grid == null or _grid.width <= 0:
		return
	var r := _last_view
	if r.size.x <= 0:
		return
	var tile := float(GameStateStore.TILE_SIZE)
	var surface_y: int = GameStateStore.SURFACE_Y_TILES
	var ore_cells: Array[Vector2] = []
	var ore_colors: Array[Color] = []
	## Row cache: one effective lookup per cell (+1 ring).
	var w := r.size.x + 2
	var h := r.size.y + 2
	var cache := PackedInt32Array()
	cache.resize(w * h)
	for yy in h:
		for xx in w:
			cache[yy * w + xx] = _cell(r.position.x - 1 + xx, r.position.y - 1 + yy)

	for yy in range(1, h - 1):
		var cy := r.position.y - 1 + yy
		for xx in range(1, w - 1):
			var cx := r.position.x - 1 + xx
			var a := cache[yy * w + xx]
			var origin := Vector2(cx * tile, cy * tile)
			var up := cache[(yy - 1) * w + xx]
			var dn := cache[(yy + 1) * w + xx]
			var lf := cache[yy * w + xx - 1]
			var rt := cache[yy * w + xx + 1]
			if _solid(a):
				_draw_solid_cell(a, cx, cy, origin, tile, up, dn, lf, rt, surface_y)
				var glint := TerrainLook.glint_color(a)
				if glint.a > 0.0 and (not _solid(up) or not _solid(dn) or not _solid(lf) or not _solid(rt) or cy < surface_y + 40):
					ore_cells.append(origin + Vector2(tile * 0.5, tile * 0.5))
					ore_colors.append(glint)
			else:
				var walled := _draw_backwall(cx, cy, origin, tile)
				if walled or cy > surface_y + 1:
					_draw_air_ao(origin, tile, up, dn, lf, rt)
	if _glints != null:
		_glints.call("set_cells", ore_cells, ore_colors)


func _draw_solid_cell(
	a: int, cx: int, cy: int, origin: Vector2, tile: float, up: int, dn: int, lf: int, rt: int, surface_y: int
) -> void:
	var rim := TerrainLook.rim_color(a)
	if not _solid(up):
		## Caps only on naturally open ground (not floors of dug shafts).
		var natural_open := _grid.get_atlas(cx, cy - 1) == WorldGrid.EMPTY
		if natural_open and cy < surface_y + SKY_SCAN_DEPTH and _sky_open_above(cx, cy):
			_draw_cap(a, cx, cy, origin, tile, not _solid(lf), not _solid(rt))
	if not _solid(dn):
		## Drips / roots hanging off ceilings.
		var hh := TerrainLook.hash2(cx, cy)
		if hh > 0.72:
			var dx := floorf(hh * 97.0) - floorf(hh * 97.0 / tile) * tile
			if dx >= 5.0 and dx <= tile - 6.0: ## not under a rounded corner
				draw_rect(Rect2(origin + Vector2(dx, tile), Vector2(1.0, 1.0 + floorf(hh * 3.0))), Color(rim, 0.55))


func _sky_open_above(cx: int, cy: int) -> bool:
	var y := cy - 1
	var stop := GameStateStore.SURFACE_Y_TILES - 6
	while y >= stop:
		if _solid(_cell(cx, y)):
			return false
		y -= 1
	return true


## How far down the tile's top edge starts in column px, for a corner rounded by
## tools/gen_tile_edges.py (CORNER_R art px at WorldTiles.ART_SCALE).
const CORNER_R_WORLD := 4.5


static func corner_drop(px: float, rounded: bool) -> float:
	if not rounded or px >= CORNER_R_WORLD:
		return 0.0
	var d := CORNER_R_WORLD - px - 0.5
	return ceilf(CORNER_R_WORLD - sqrt(maxf(CORNER_R_WORLD * CORNER_R_WORLD - d * d, 0.0)))


func _draw_cap(a: int, cx: int, cy: int, origin: Vector2, tile: float, open_left: bool = false, open_right: bool = false) -> bool:
	var cap := TerrainLook.cap_for(a, _season)
	if cap.is_empty():
		return false
	var base: Color = cap["base"]
	var light: Color = cap["light"]
	var tuft: int = int(cap.get("tuft", 0))
	## Band over the top of the tile (wavy bottom edge).
	for px in int(tile):
		var hh := TerrainLook.hash2(cx * 16 + px, cy)
		var depth := 3.0 + floorf(hh * 3.0)
		## Follow the rounded corners of the tile under the cap.
		var drop := maxf(corner_drop(float(px), open_left), corner_drop(tile - 1.0 - float(px), open_right))
		draw_rect(Rect2(origin + Vector2(px, drop), Vector2(1.0, depth)), base)
		if hh > 0.5:
			draw_rect(Rect2(origin + Vector2(px, drop), Vector2(1.0, 1.0)), light)
	## Tufts poking into the air cell above.
	if tuft > 0:
		for i in 5:
			var hh2 := TerrainLook.hash2(cx * 7 + i * 31, cy * 3 + i)
			if hh2 < 0.35:
				continue
			var bx := floorf(hh2 * 977.0) - floorf(hh2 * 977.0 / tile) * tile
			if (open_left and bx < CORNER_R_WORLD) or (open_right and bx > tile - 1.0 - CORNER_R_WORLD):
				continue
			var bh := 1.0 + floorf(hh2 * float(tuft))
			draw_rect(Rect2(origin + Vector2(bx, -bh), Vector2(1.0, bh)), base)
			draw_rect(Rect2(origin + Vector2(bx, -bh), Vector2(1.0, 1.0)), light)
		var flower: Color = cap.get("flower", Color(0, 0, 0, 0))
		var hf := TerrainLook.hash2(cx * 13 + 5, cy * 11)
		if flower.a > 0.0 and hf > 0.86:
			var fx := 3.0 + floorf(hf * 41.0) - floorf(hf * 41.0 / 10.0) * 10.0
			draw_rect(Rect2(origin + Vector2(fx, -3), Vector2(1, 2)), base)
			draw_rect(Rect2(origin + Vector2(fx - 1, -5), Vector2(3, 2)), flower)
	return true


func _draw_air_ao(origin: Vector2, tile: float, up: int, dn: int, lf: int, rt: int) -> void:
	var shade := Color(0.0, 0.0, 0.02, 0.32)
	var clear := Color(0.0, 0.0, 0.02, 0.0)
	var band := 6.0
	if _solid(up):
		_grad_rect(Rect2(origin, Vector2(tile, band)), shade, clear, true)
	if _solid(dn):
		_grad_rect(Rect2(origin + Vector2(0, tile - band * 0.5), Vector2(tile, band * 0.5)), clear, Color(shade, 0.18), true)
	if _solid(lf):
		_grad_rect(Rect2(origin, Vector2(band, tile)), shade, clear, false)
	if _solid(rt):
		_grad_rect(Rect2(origin + Vector2(tile - band, 0), Vector2(band, tile)), clear, shade, false)


func _grad_rect(rect: Rect2, from: Color, to: Color, vertical: bool) -> void:
	var p := rect.position
	var s := rect.size
	var pts := PackedVector2Array([p, p + Vector2(s.x, 0), p + s, p + Vector2(0, s.y)])
	var cols: PackedColorArray
	if vertical:
		cols = PackedColorArray([from, from, to, to])
	else:
		cols = PackedColorArray([from, to, to, from])
	draw_polygon(pts, cols)


func _local_surface(cx: int) -> int:
	var key := posmod(cx, maxi(_grid.width, 1))
	if not _surface_cache.has(key):
		var st := GameStateStore.get_state()
		_surface_cache[key] = st.local_surface_y_at(key) if st != null else GameStateStore.SURFACE_Y_TILES
	return int(_surface_cache[key])


func _draw_backwall(cx: int, cy: int, origin: Vector2, tile: float) -> bool:
	var base := _grid.get_atlas(cx, cy)
	var surf := _local_surface(cx)
	if base == WorldTiles.AIR or base == WorldGrid.EMPTY or base == WorldTiles.LAKE:
		if cy <= surf + NATURAL_WALL_DEPTH:
			return false
		base = WorldTiles.stratum_for_y(cy, surf)
		if base == WorldTiles.AIR:
			return false
	elif cy < surf:
		return false
	elif cy <= surf + SKY_WALL_SKIP and _sky_open_above(cx, cy + 1):
		return false ## Crater bowl / shaft mouth: keep the sky visible.
	var sid := WorldTiles.paint_source_id(base)
	var tex := _source_texture(sid)
	if tex == null:
		return false
	var coords := WorldTiles.paint_coords(base, Vector2i(cx, cy))
	var apx := float(WorldTiles.ART_PX)
	var region := Rect2(coords.x * apx, coords.y * apx, apx, apx)
	draw_texture_rect_region(tex, Rect2(origin, Vector2(tile, tile)), region, BACKWALL_TINT)
	return true


func _source_texture(sid: int) -> Texture2D:
	if _tex_cache.has(sid):
		return _tex_cache[sid]
	var tex: Texture2D = null
	if _ground.tile_set != null and _ground.tile_set.has_source(sid):
		var src := _ground.tile_set.get_source(sid) as TileSetAtlasSource
		if src != null:
			tex = src.texture
	_tex_cache[sid] = tex
	return tex
