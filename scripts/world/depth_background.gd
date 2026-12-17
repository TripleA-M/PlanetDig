@tool
extends Node2D
class_name DepthBackground
## Biome-locked Terraria-style backdrop.
## Pipeline: lock biome from player X → pick depth band from Y → theme = biome×band.
## SURFACE/DIRT/STONE are per-biome (BackdropCatalog); DEEP+ are universal.
## The surface sky also follows the time of day (DayCycle); underground does not.

signal biome_locked(biome_key: String)
signal band_changed(band: int)

@export var surface_y_tiles: int = WorldTiles.SURFACE_Y
@export var follow_path: NodePath
@export var lit_modulate_path: NodePath = NodePath("../LitCanvasModulate")
@export var band_fade_seconds: float = 2.5
@export var parallax_far: float = 0.04
@export var parallax_mid: float = 0.09
@export var parallax_near: float = 0.16
## Locked backdrop key: verdant | arid | frost | swamp | ash | prism | void
@export var surface_biome: String = "verdant"
## Tileable mountain strips (grey silhouettes; theme ridge_* colors tint them).
## Drawn 1 texel = 1 world pixel so they share the game's pixel grid (docs/ART_STYLE.md).
@export var mountain_far: Texture2D
@export var mountain_mid: Texture2D
@export var mountain_near: Texture2D

const _MOUNTAIN_FAR_PATH := "res://art/background/mountains_far.png"
const _MOUNTAIN_MID_PATH := "res://art/background/mountains_mid.png"
const _MOUNTAIN_NEAR_PATH := "res://art/background/mountains_near.png"

var _follow: Node2D
var _lit: Node
var _scroll_x: float = 0.0
var _time: float = 0.0
var _band: WorldTiles.DepthBand = WorldTiles.DepthBand.SURFACE
var _theme_a: Dictionary = {} ## Target theme (harness / weather readers).
var _fade_from: Dictionary = {}
var _fade_to: Dictionary = {}
var _fade_t: float = 1.0
var _depth_tiles: int = 0 ## Live depth below local dig-line (weather / debug).
var _sky_weight: float = 1.0 ## 1 = open sky (day cycle applies), 0 = underground.


func _ready() -> void:
	add_to_group("depth_background")
	z_index = -100
	z_as_relative = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_mountain_textures()
	_theme_a = _theme_for(_band)
	_fade_from = _theme_a
	_fade_to = _theme_a
	_fade_t = 1.0
	if Engine.is_editor_hint():
		_sync_editor_follow()
		queue_redraw()
		return
	if follow_path != NodePath(""):
		_follow = get_node_or_null(follow_path) as Node2D
	if lit_modulate_path != NodePath(""):
		_lit = get_node_or_null(lit_modulate_path)
	var state := GameStateStore.get_state()
	if state != null and not state.world_regenerated.is_connected(_on_world_regenerated):
		state.world_regenerated.connect(_on_world_regenerated)
	if state != null and state.has_signal("season_changed"):
		if not state.season_changed.is_connected(_on_season_changed):
			state.season_changed.connect(_on_season_changed)
	call_deferred("_sync_biome_from_state")


func _ensure_mountain_textures() -> void:
	if mountain_far == null:
		mountain_far = ResourceLoader.load(_MOUNTAIN_FAR_PATH) as Texture2D
	if mountain_mid == null:
		mountain_mid = ResourceLoader.load(_MOUNTAIN_MID_PATH) as Texture2D
	if mountain_near == null:
		mountain_near = ResourceLoader.load(_MOUNTAIN_NEAR_PATH) as Texture2D


func _sync_editor_follow() -> void:
	## Keep backdrop centered on Player/Camera in the editor viewport.
	var target: Node2D = null
	if follow_path != NodePath(""):
		target = get_node_or_null(follow_path) as Node2D
	if target == null:
		target = get_node_or_null("../Player") as Node2D
	if target == null:
		target = get_node_or_null("../Camera2D") as Node2D
	if target == null:
		return
	global_position = target.global_position
	_scroll_x = target.global_position.x
	if _theme_a.is_empty():
		_theme_a = _theme_for(WorldTiles.DepthBand.SURFACE)
		_fade_from = _theme_a
		_fade_to = _theme_a
		_fade_t = 1.0


func _sync_biome_from_state() -> void:
	var state := GameStateStore.get_state()
	if state != null and state.crash_biome_id != "":
		_lock_biome(SurfaceBiomeCatalog.backdrop_key(state.crash_biome_id), true)
	else:
		_lock_biome("verdant", true)


func _on_world_regenerated(info: Dictionary) -> void:
	var biome_id := str(info.get("crash_biome_id", ""))
	var state := GameStateStore.get_state()
	if biome_id == "" and state != null:
		biome_id = state.crash_biome_id
	if biome_id == "":
		biome_id = SurfaceBiomeCatalog.FOREST
	_lock_biome(SurfaceBiomeCatalog.backdrop_key(biome_id), true)


func _on_season_changed(_season_id: String) -> void:
	_theme_a = _theme_for(_band)
	_fade_from = _theme_a
	_fade_to = _theme_a
	_fade_t = 1.0
	queue_redraw()


func is_near_surface() -> bool:
	return _band == WorldTiles.DepthBand.SURFACE


func get_locked_biome_key() -> String:
	return surface_biome


func get_depth_band() -> WorldTiles.DepthBand:
	return _band


func _lock_biome(key: String, snap: bool) -> void:
	## Biome changes only on border (or world snap). Stays fixed until next border.
	key = BackdropCatalog.normalize_key(key)
	if key == surface_biome and not snap:
		return
	if snap:
		surface_biome = key
		_band = WorldTiles.DepthBand.SURFACE
		_theme_a = _theme_for(_band)
		_fade_from = _theme_a
		_fade_to = _theme_a
		_fade_t = 1.0
		biome_locked.emit(surface_biome)
		return
	_fade_from = _display_theme()
	surface_biome = key
	_fade_to = _theme_for(_band)
	_theme_a = _fade_to
	_fade_t = 0.0
	biome_locked.emit(surface_biome)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		_time += delta
		_ensure_mountain_textures()
		_sync_editor_follow()
		queue_redraw()
		return
	_time += delta
	var target := _resolve_follow()
	if target == null:
		return
	var cam := get_viewport().get_camera_2d()
	if cam != null:
		global_position = cam.get_screen_center_position()
	else:
		global_position = target.global_position
	_scroll_x = target.global_position.x

	var state := GameStateStore.get_state()
	var cell_x: int = int(floor(target.global_position.x / float(GameStateStore.TILE_SIZE)))
	var local_sy: int = surface_y_tiles
	if state != null:
		surface_y_tiles = state.surface_y_tiles
		local_sy = state.local_surface_y_at(cell_x)
		_lock_biome(SurfaceBiomeCatalog.backdrop_key(state.surface_biome_at_x(cell_x)), false)

	var cell_y: int = int(floor(target.global_position.y / float(GameStateStore.TILE_SIZE)))
	_depth_tiles = cell_y - local_sy
	var raw := _raw_band_at(cell_y, local_sy)
	var new_band := _latch_band(raw, _depth_tiles)
	if new_band != _band:
		_fade_from = _display_theme()
		_band = new_band
		_fade_to = _theme_for(_band)
		_theme_a = _fade_to
		_fade_t = 0.0
		band_changed.emit(int(_band))
	else:
		## Keep target theme in sync (season tint / locked biome while settled).
		if _fade_t >= 1.0:
			_theme_a = _theme_for(_band)
			_fade_to = _theme_a

	if _fade_t < 1.0:
		_fade_t = minf(1.0, _fade_t + delta / maxf(band_fade_seconds, 0.05))

	var open_sky := 1.0 if _band == WorldTiles.DepthBand.SURFACE else 0.0
	_sky_weight = move_toward(_sky_weight, open_sky, delta / maxf(band_fade_seconds, 0.05))

	_apply_lit_atmosphere(delta)
	queue_redraw()


func _raw_band_at(cell_y: int, local_sy: int) -> WorldTiles.DepthBand:
	## Sky until past hold; then strata dirt→stone→deep→crystal.
	var d := cell_y - local_sy
	if d < WorldTiles.BG_SURFACE_HOLD:
		return WorldTiles.DepthBand.SURFACE
	return WorldTiles.depth_band_for_cell_y(cell_y, local_sy)


func _latch_band(raw: WorldTiles.DepthBand, depth_tiles: int) -> WorldTiles.DepthBand:
	## Wide enter/exit gap — no thrash at the hold line.
	var leave := WorldTiles.BG_SURFACE_HOLD
	var back := maxi(leave - 8, 4)
	if _band == WorldTiles.DepthBand.SURFACE:
		if depth_tiles >= leave and int(raw) >= int(WorldTiles.DepthBand.DIRT):
			return raw if int(raw) > int(WorldTiles.DepthBand.DIRT) else WorldTiles.DepthBand.DIRT
		return WorldTiles.DepthBand.SURFACE
	if _band == WorldTiles.DepthBand.DIRT:
		if depth_tiles <= back:
			return WorldTiles.DepthBand.SURFACE
		if int(raw) > int(WorldTiles.DepthBand.DIRT):
			return raw
		return WorldTiles.DepthBand.DIRT
	## Stone / deep / crystal: climb back through dirt latch.
	if depth_tiles <= back:
		return WorldTiles.DepthBand.SURFACE
	if int(raw) < int(_band) and raw == WorldTiles.DepthBand.DIRT:
		return WorldTiles.DepthBand.DIRT
	return raw


func _lerp_theme(from_theme: Dictionary, to_theme: Dictionary, t: float) -> Dictionary:
	var out: Dictionary = {}
	var keys: Array = to_theme.keys() if not to_theme.is_empty() else from_theme.keys()
	for key in keys:
		var a: Variant = from_theme.get(key, to_theme.get(key))
		var b: Variant = to_theme.get(key, a)
		if a is Color and b is Color:
			out[key] = (a as Color).lerp(b as Color, t)
		elif a is float and b is float:
			out[key] = lerpf(a as float, b as float, t)
		else:
			out[key] = a if t < 0.5 else b
	return out


func _display_theme() -> Dictionary:
	## Single crossfade only — no continuous dirt wash.
	return _lerp_theme(_fade_from, _fade_to, _fade_t)


func _apply_lit_atmosphere(delta: float) -> void:
	if _lit == null:
		return
	var amb := _ambient_for(_band)
	var from_amb := amb
	if _fade_t < 1.0 and not _fade_from.is_empty():
		from_amb = {
			"energy": lerpf(0.95, float(amb["energy"]), _fade_t),
			"color": (_fade_from.get("top", amb["color"]) as Color).darkened(0.45),
		}
	var target_energy: float = lerpf(float(from_amb["energy"]), float(amb["energy"]), _fade_t)
	var target_color: Color = (from_amb["color"] as Color).lerp(amb["color"] as Color, _fade_t)
	target_energy *= _vision_ambient_mult()
	target_color *= Color.WHITE.lerp(DayCycle.light_tint(_day_phase()), _sky_weight)
	var k := clampf(delta * 2.5, 0.0, 1.0)
	_lit.set("ambient_energy", lerpf(float(_lit.get("ambient_energy")), target_energy, k))
	_lit.set("color", (_lit.get("color") as Color).lerp(target_color, k))


func _day_phase() -> float:
	if Engine.is_editor_hint():
		return 0.45
	var state := GameStateStore.get_state()
	return state.day_phase if state != null else 0.45


func _vision_ambient_mult() -> float:
	var state := GameStateStore.get_state()
	var target := _resolve_follow()
	if state == null or target == null:
		return 1.0
	var cell_x: int = int(floor(target.global_position.x / float(GameStateStore.TILE_SIZE)))
	var local_sy: int = state.local_surface_y_at(cell_x)
	return VisionCatalog.ambient_multiplier(state, target.global_position.y, local_sy)


func _ambient_for(band: WorldTiles.DepthBand) -> Dictionary:
	var amb := BackdropCatalog.ambient_for(surface_biome, band)
	return _apply_season_tint_amb(amb)


func _season_tint() -> Color:
	if Engine.is_editor_hint():
		return Color.WHITE
	var state := GameStateStore.get_state()
	if state == null:
		return Color.WHITE
	return SeasonCatalog.sky_tint(state.season_id)


func _apply_season_tint_amb(amb: Dictionary) -> Dictionary:
	var tint := _season_tint()
	if tint.is_equal_approx(Color.WHITE):
		return amb
	var c: Color = amb.get("color", Color.WHITE) as Color
	return {"energy": float(amb.get("energy", 1.0)), "color": c * tint}


func _resolve_follow() -> Node2D:
	if _follow != null and is_instance_valid(_follow):
		return _follow
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		_follow = players[0] as Node2D
		return _follow
	return get_viewport().get_camera_2d()


func _theme_for(band: WorldTiles.DepthBand) -> Dictionary:
	return _tint_theme_colors(BackdropCatalog.theme_for(surface_biome, band))


func _tint_theme_colors(theme: Dictionary) -> Dictionary:
	var tint := _season_tint()
	if tint.is_equal_approx(Color.WHITE):
		return theme
	var out := theme.duplicate()
	for key in ["top", "bottom", "ridge_far", "ridge_mid", "ridge_near", "accent"]:
		if out.has(key) and out[key] is Color:
			out[key] = (out[key] as Color) * tint
	return out


func _mix(key: String) -> Variant:
	var d := _display_theme()
	return d.get(key, _theme_a.get(key))


func _draw() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	## Work in world units: the node sits at the camera centre, so the view is vp / zoom.
	var cam := get_viewport().get_camera_2d() if not Engine.is_editor_hint() else null
	if cam != null and cam.zoom.x > 0.0:
		vp = vp / cam.zoom
	var pad := Vector2(80, 80)
	var origin := -vp * 0.5 - pad
	var size := vp + pad * 2.0
	var phase := _day_phase()
	var day := Color.WHITE.lerp(DayCycle.sky_tint(phase), _sky_weight)
	var top: Color = (_mix("top") as Color) * day
	var bottom: Color = (_mix("bottom") as Color) * day
	_draw_vertical_gradient(Rect2(origin, size), top, bottom)

	var stars: float = maxf(float(_mix("stars")), DayCycle.star_amount(phase) * _sky_weight)
	if stars > 0.02:
		_draw_stars(origin, size, stars)

	var style: String = str(_mix("style"))
	var sky := style == "hills" or style == "ash_sky" or style == "prism_sky" or style == "void_sky"
	var accent: Color = _mix("accent") as Color
	## Behind the ridges, so sun and moon rise and set behind them.
	if sky and _sky_weight > 0.01:
		SkyBodies.draw(self, origin + pad, size - pad * 2.0, phase, accent, _sky_weight)
	_draw_mountain_layer(
		mountain_far, origin, size, parallax_far, (_mix("ridge_far") as Color) * day, 0.58
	)
	if sky:
		_draw_haze_band(origin, size, 0.58, 0.16, bottom, HAZE_FAR)
	_draw_mountain_layer(
		mountain_mid, origin, size, parallax_mid, (_mix("ridge_mid") as Color) * day, 0.72
	)
	if sky:
		_draw_haze_band(origin, size, 0.72, 0.14, bottom, HAZE_MID)
	_draw_mountain_layer(
		mountain_near, origin, size, parallax_near, (_mix("ridge_near") as Color) * day, 0.88
	)
	if sky:
		_draw_haze_band(origin, size, 0.88, 0.1, bottom, HAZE_NEAR)

	if style == "hills":
		_draw_clouds(origin, size, day)
	elif style == "ash_sky":
		_draw_clouds(origin, size, day)
		_draw_dust(origin, size, accent, 26) ## cinder motes
	elif style == "prism_sky":
		_draw_clouds(origin, size, day)
		_draw_crystal_shards(origin, size, accent)
	elif style == "void_sky":
		_draw_clouds(origin, size, day)
		_draw_dust(origin, size, accent, 18)
		_draw_vignette(origin, size, 0.28)
	elif style == "roots":
		_draw_dust(origin, size, accent, 18)
	elif style == "rock" or style == "basalt":
		_draw_dust(origin, size, accent, 12)
	elif style == "crystal":
		_draw_crystal_shards(origin, size, accent)
		_draw_dust(origin, size, accent, 22)

	## Soft vignette underground for cave depth.
	if style != "hills" and style != "ash_sky" and style != "prism_sky" and style != "void_sky":
		_draw_vignette(origin, size, 0.35 if style == "crystal" else 0.5)


func _draw_vertical_gradient(rect: Rect2, top: Color, bottom: Color) -> void:
	var steps := 32
	var h := rect.size.y / float(steps)
	for i in steps:
		var t := float(i) / float(maxi(steps - 1, 1))
		## Ease toward horizon so sky reads richer.
		var eased := t * t * (3.0 - 2.0 * t)
		draw_rect(Rect2(rect.position.x, rect.position.y + h * float(i), rect.size.x, h + 1.0), top.lerp(bottom, eased), true)


func _draw_stars(origin: Vector2, size: Vector2, amount: float) -> void:
	var count := int(36.0 * amount)
	for i in count:
		var seed_v := float(i * 97 + 13)
		var sx := origin.x + fposmod(_hash(seed_v) * size.x + _scroll_x * 0.04, size.x)
		var sy := origin.y + fposmod(_hash(seed_v + 19.0) * size.y * 0.65, size.y * 0.65)
		var twinkle := 0.4 + 0.6 * absf(sin(_time * (1.1 + _hash(seed_v) * 2.2) + seed_v))
		var col := Color(0.8, 0.88, 1.0, 0.4 * amount * twinkle)
		if str(_mix("style")) == "crystal":
			col = Color(0.75, 0.55, 1.0, 0.45 * amount * twinkle)
		var s := 1.0 + floorf(_hash(seed_v + 3.0) * 2.0)
		draw_rect(Rect2(sx, sy, s, s), col, true)


func _draw_clouds(origin: Vector2, size: Vector2, day: Color) -> void:
	var scroll := fposmod(_scroll_x * parallax_far + _time * 1.2, 320.0)
	for i in 4:
		var cx := origin.x + fposmod(float(i) * 200.0 - scroll + _hash(float(i) * 9.0) * 40.0, size.x + 120.0) - 40.0
		var cy := origin.y + size.y * (0.14 + 0.08 * float(i % 3))
		var cloud_a := 0.14
		if surface_biome == "dusk" or surface_biome == "void" or surface_biome == "ash":
			cloud_a = 0.06
		elif surface_biome == "frost" or surface_biome == "prism":
			cloud_a = 0.10
		var col := Color(day.r, day.g, day.b, cloud_a)
		_draw_pixel_cloud(Vector2(snappedf(cx, CLOUD_PX), snappedf(cy, CLOUD_PX)), col)


const CLOUD_PX := 4.0
## Three puffs (offset, radius) merged into one stepped silhouette.
const CLOUD_PUFFS := [[Vector2(0, 0), 22.0], [Vector2(18, 2), 16.0], [Vector2(-14, 4), 14.0]]


## One flat-alpha span per 4 px row: hard pixel edges and no doubled alpha where puffs overlap.
func _draw_pixel_cloud(c: Vector2, col: Color) -> void:
	var y := -22.0
	while y < 20.0:
		var lo := INF
		var hi := -INF
		var ry := y + CLOUD_PX * 0.5
		for puff in CLOUD_PUFFS:
			var o: Vector2 = puff[0]
			var r: float = puff[1]
			var dy := ry - o.y
			if absf(dy) < r:
				var half := sqrt(r * r - dy * dy)
				lo = minf(lo, o.x - half)
				hi = maxf(hi, o.x + half)
		if hi > lo:
			var x0 := snappedf(lo, CLOUD_PX)
			draw_rect(Rect2(c.x + x0, c.y + y, snappedf(hi, CLOUD_PX) - x0, CLOUD_PX), col, true)
		y += CLOUD_PX


func _draw_dust(origin: Vector2, size: Vector2, color: Color, count: int) -> void:
	for i in count:
		var seed_v := float(i * 41 + 7)
		var sx := origin.x + fposmod(_hash(seed_v) * size.x + _scroll_x * parallax_mid + _time * 1.5, size.x)
		var sy := origin.y + fposmod(_hash(seed_v + 11.0) * size.y + _time * (1.2 + _hash(seed_v) * 1.8), size.y)
		var a := 0.12 + 0.18 * absf(sin(_time * 1.4 + seed_v))
		draw_rect(Rect2(sx, sy, 2, 2), Color(color.r, color.g, color.b, a), true)


func _draw_vignette(origin: Vector2, size: Vector2, strength: float) -> void:
	var edge := Color(0, 0, 0, strength * 0.55)
	var band := size.y * 0.12
	draw_rect(Rect2(origin.x, origin.y, size.x, band), edge, true)
	draw_rect(Rect2(origin.x, origin.y + size.y - band, size.x, band), edge, true)


func _draw_crystal_shards(origin: Vector2, size: Vector2, color: Color) -> void:
	var scroll := fposmod(_scroll_x * parallax_mid, 220.0)
	var pulse := 0.75 + 0.25 * sin(_time * 1.6)
	for i in 6:
		var base_x := origin.x - 40.0 + float(i) * 160.0 - scroll
		var base_y := origin.y + size.y * (0.32 + 0.1 * float(i % 2))
		var h := 36.0 + float((i * 17) % 34)
		var pts := PackedVector2Array([
			Vector2(base_x, base_y + h),
			Vector2(base_x + 9.0, base_y),
			Vector2(base_x + 18.0, base_y + h * 0.85),
		])
		draw_colored_polygon(pts, Color(color.r, color.g, color.b, color.a * 0.4 * pulse))


## Tile a mountain strip and scroll it slowly on player X (Terraria-style).
func _draw_mountain_layer(
	tex: Texture2D,
	origin: Vector2,
	size: Vector2,
	parallax: float,
	tint: Color,
	anchor_frac: float
) -> void:
	if tex == null:
		return
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	if tw <= 0.0 or th <= 0.0:
		return
	## Strips are drawn at 2x pixel density (tools/gen_backdrop_art.py → scale2x), shown at half size.
	var draw_h := th * 0.5
	var tile_w := tw * 0.5
	var scroll := roundf(fposmod(_scroll_x * parallax, tile_w))
	## Anchor near the lower sky so layers stack like Terraria hills.
	var y := roundf(origin.y + size.y * anchor_frac - draw_h)
	var x := origin.x - scroll - tile_w
	var end_x := origin.x + size.x + tile_w
	var col := Color(tint.r, tint.g, tint.b, clampf(tint.a if tint.a > 0.01 else 1.0, 0.55, 1.0))
	while x < end_x:
		draw_texture_rect(tex, Rect2(x, y, tile_w, draw_h), false, col)
		x += tile_w


## Aerial-perspective haze: sky colour thickens toward the foot of each mountain layer.
const HAZE_FAR := 0.62
const HAZE_MID := 0.45
const HAZE_NEAR := 0.28


func _draw_haze_band(origin: Vector2, size: Vector2, anchor_frac: float, height_frac: float, col: Color, strength: float) -> void:
	var band_h := size.y * height_frac
	var y0 := roundf(origin.y + size.y * anchor_frac - band_h)
	var steps := maxi(1, int(band_h))
	## One row per world pixel, no overlap, so the gradient has no visible stripes.
	for i in steps:
		var t := float(i + 1) / float(steps)
		draw_rect(Rect2(origin.x, y0 + float(i), size.x, 1.0), Color(col, strength * t * t), true)


func _hash(v: float) -> float:
	var x := sin(v * 12.9898) * 43758.5453
	return x - floor(x)
