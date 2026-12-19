extends Node
class_name WeatherSystem
## Season precip, biome ambient FX, ground veils, and tile modulate.
## Follows DepthBackground for near-surface + locked biome (same latch, no thrash).
## Rain = world-space SurfacePrecip; snow/sandstorm = WeatherFX.


signal weather_changed(kind: String)

@export var player_path: NodePath = NodePath("../Player")
@export var world_path: NodePath = NodePath("../World")
@export var ground_path: NodePath = NodePath("../World/Ground")
@export var background_path: NodePath = NodePath("../DepthBackground")

var current_kind: String = WeatherCatalog.CLEAR
var current_leaf_state: String = WeatherCatalog.LEAF_FULL
var current_ambient: String = SurfaceBiomeCatalog.AMBIENT_NONE

var _player: Node2D
var _world: Node
var _ground: CanvasItem
var _bg: Node
## Screen-space Controls (ground veil / wet sheen). Not for WeatherFX Node2Ds.
var _fx_ui: CanvasLayer
## World/canvas host for WeatherFX — covers_view math needs the camera canvas xform.
var _fx_world: Node2D
var _ground_veil: TextureRect
var _wet_sheen: TextureRect
var _surface_rain: SurfacePrecip
var _lightning: WeatherLightning
## Random weather spell: reroll `_spell_roll` (kind) and `_spell_strength` every spell.
## Event storm (EventSystem): seconds left of forced storm weather.
var storm_left: float = 0.0
var _spell_rng := RandomNumberGenerator.new()
var _spell_left: float = 0.0
var _spell_roll: float = 0.5
var _spell_strength: float = 1.0
## Rotating looks (WeatherVariants) so a long spell or biome never repeats one loop.
var _weather_look: int = -1
var _ambient_look: int = -1
var _leaf_look: int = -1
var _look_left: float = 0.0
var _last_biome: String = ""
var _last_season: String = ""
var _last_near_surface: bool = true
var _last_fx_intensity: float = -1.0
var _last_weather_enabled: bool = true
var _applied_fx_intensity: float = 1.0
var _applied_ambient: String = ""
var _applied_ambient_intensity: float = -1.0
var _applied_leaf: String = ""
var _refresh_cooldown: float = 0.0
var _ground_modulate_target: Color = Color.WHITE

const _WET_SHEEN_PATH := "res://art/fx/wet_sheen.png"


func _ready() -> void:
	add_to_group("weather_system")
	_spell_rng.randomize()
	_weather_look = WeatherVariants.next_index(-1)
	_ambient_look = WeatherVariants.next_index(-1)
	_leaf_look = WeatherVariants.next_index(-1)
	_look_left = randf_range(WeatherVariants.ROTATE_MIN_SEC, WeatherVariants.ROTATE_MAX_SEC)
	_player = get_node_or_null(player_path) as Node2D
	_world = get_node_or_null(world_path)
	_ground = get_node_or_null(ground_path) as CanvasItem
	_bg = get_node_or_null(background_path)
	_ensure_fx_hosts()
	_ensure_surface_rain()
	var state := GameStateStore.get_state()
	if state != null:
		if state.has_signal("season_changed") and not state.season_changed.is_connected(_on_season_changed):
			state.season_changed.connect(_on_season_changed)
		if state.has_signal("world_regenerated") and not state.world_regenerated.is_connected(_on_world):
			state.world_regenerated.connect(_on_world)
	_connect_biome_hazard()
	_connect_depth_background()
	call_deferred("_refresh")


func _process(delta: float) -> void:
	if storm_left > 0.0:
		storm_left -= delta
		if storm_left <= 0.0:
			storm_left = 0.0
			_refresh()
	_spell_left -= delta
	if _spell_left <= 0.0:
		_new_spell()
		_refresh()
	_look_left -= delta
	if _look_left <= 0.0:
		rotate_looks()
	_lerp_ground_modulate(delta)
	_refresh_cooldown = maxf(_refresh_cooldown - delta, 0.0)
	if _refresh_cooldown > 0.0:
		return
	_refresh_cooldown = 0.35
	var near := _is_near_surface()
	var state := GameStateStore.get_state()
	var biome := _resolve_biome_id()
	var season := SeasonCatalog.BLOOM
	var fx_i := FXLibrary.get_fx_intensity()
	if state != null:
		season = SeasonCatalog.normalize(state.season_id)
	var weather_on := FXLibrary.is_weather_enabled()
	## Do NOT compare climate dens here — moisture/cold/heat vary per tile and
	## used to force a full weather restart on every column step.
	if (
		biome != _last_biome
		or season != _last_season
		or near != _last_near_surface
		or not is_equal_approx(fx_i, _last_fx_intensity)
		or weather_on != _last_weather_enabled
	):
		_refresh()
	else:
		_nudge_precip_density()


func _connect_biome_hazard() -> void:
	for n in get_tree().get_nodes_in_group("biome_tracker"):
		if n.has_signal("biome_changed") and not n.biome_changed.is_connected(_on_biome_changed):
			n.biome_changed.connect(_on_biome_changed)
			return


func _connect_depth_background() -> void:
	if _bg == null or not is_instance_valid(_bg):
		var nodes := get_tree().get_nodes_in_group("depth_background")
		if not nodes.is_empty():
			_bg = nodes[0]
	if _bg == null:
		return
	if _bg.has_signal("biome_locked") and not _bg.biome_locked.is_connected(_on_bg_biome):
		_bg.biome_locked.connect(_on_bg_biome)
	if _bg.has_signal("band_changed") and not _bg.band_changed.is_connected(_on_bg_band):
		_bg.band_changed.connect(_on_bg_band)


func _on_bg_biome(_key: String) -> void:
	_refresh()


func _on_bg_band(_band: int) -> void:
	_refresh()


func _on_season_changed(_season_id: String) -> void:
	_refresh()


func _on_biome_changed(_biome_id: String) -> void:
	_refresh()


func _on_world(_info: Variant = null) -> void:
	_refresh()


func _ensure_fx_hosts() -> void:
	_ensure_fx_ui()
	_ensure_fx_world()


func _ensure_fx_ui() -> void:
	if _fx_ui != null and is_instance_valid(_fx_ui):
		return
	_fx_ui = CanvasLayer.new()
	_fx_ui.name = "WeatherFXLayer"
	_fx_ui.layer = 8
	_fx_ui.follow_viewport_enabled = false
	add_child(_fx_ui)


func _ensure_fx_world() -> void:
	if _fx_world != null and is_instance_valid(_fx_world) and _fx_world.is_inside_tree():
		return
	if _fx_world == null or not is_instance_valid(_fx_world):
		_fx_world = Node2D.new()
		_fx_world.name = "WeatherFXWorld"
		_fx_world.z_index = 40
	## Under Main (gameplay canvas). Deferred — Main may still be setting up children in _ready.
	var host: Node = get_parent()
	if host == null:
		host = self
	if _fx_world.get_parent() == host:
		return
	if _fx_world.get_parent() != null:
		_fx_world.get_parent().remove_child(_fx_world)
	host.call_deferred("add_child", _fx_world)


func _new_spell() -> void:
	_spell_left = _spell_rng.randf_range(WeatherCatalog.SPELL_MIN_SEC, WeatherCatalog.SPELL_MAX_SEC)
	_spell_roll = _spell_rng.randf()
	_spell_strength = _spell_rng.randf_range(0.7, 1.2)


## Crossfade weather, biome air and leaf fall to a different look.
func rotate_looks() -> void:
	_look_left = randf_range(WeatherVariants.ROTATE_MIN_SEC, WeatherVariants.ROTATE_MAX_SEC)
	_weather_look = WeatherVariants.next_index(_weather_look)
	_ambient_look = WeatherVariants.next_index(_ambient_look)
	_leaf_look = WeatherVariants.next_index(_leaf_look)
	_ensure_fx_hosts()
	var fade := WeatherVariants.CROSSFADE_SEC
	if current_kind == WeatherCatalog.RAIN:
		if _surface_rain != null:
			_surface_rain.set_variant(WeatherVariants.look(_weather_look))
	elif current_kind != WeatherCatalog.CLEAR:
		FXLibrary.apply_weather(
			_fx_world, current_kind, _applied_fx_intensity, _fx_ui,
			WeatherVariants.look(_weather_look), fade
		)
	if _applied_ambient != SurfaceBiomeCatalog.AMBIENT_NONE and _applied_ambient != "":
		FXLibrary.apply_biome_ambient(
			_fx_world, _last_biome, _applied_ambient_intensity, _fx_ui,
			WeatherVariants.look(_ambient_look), fade
		)
	if _applied_leaf != "":
		FXLibrary.apply_leaf_fall(
			_fx_world, FXLibrary.get_fx_intensity(), WeatherVariants.look(_leaf_look), fade
		)


func _update_lightning() -> void:
	_ensure_fx_hosts()
	if _lightning == null or not is_instance_valid(_lightning):
		_lightning = WeatherLightning.new()
		_lightning.flash_host = _fx_ui
		_fx_world.add_child(_lightning)
	var storm := storm_left > 0.0 and _last_near_surface
	_lightning.set_active(WeatherCatalog.has_lightning(current_kind) or storm,
		_applied_fx_intensity * (1.5 if storm else 1.0))


func get_lightning() -> WeatherLightning:
	if _lightning == null or not is_instance_valid(_lightning):
		_update_lightning()
	return _lightning


## Start (or extend) an event storm: forced storm weather and lightning for `seconds`.
func start_storm(seconds: float) -> void:
	storm_left = maxf(storm_left, seconds)
	_refresh()


func is_storm() -> bool:
	return storm_left > 0.0


func _ensure_surface_rain() -> void:
	if _surface_rain != null and is_instance_valid(_surface_rain):
		return
	_surface_rain = SurfacePrecip.new()
	_surface_rain.name = "SurfacePrecip"
	_surface_rain.world_path = world_path
	var host := get_parent()
	if host != null:
		host.call_deferred("add_child", _surface_rain)
	else:
		call_deferred("add_child", _surface_rain)


func _resolve_biome_id() -> String:
	## Prefer DepthBackground locked key (border-latched) so weather does not thrash mid-column.
	_connect_depth_background()
	if _bg != null and is_instance_valid(_bg) and _bg.has_method("get_locked_biome_key"):
		var key := str(_bg.call("get_locked_biome_key"))
		var from_key := SurfaceBiomeCatalog.id_from_backdrop_key(key)
		if from_key != "":
			return from_key
	var state := GameStateStore.get_state()
	if state == null:
		return SurfaceBiomeCatalog.FOREST
	if _player == null or not is_instance_valid(_player):
		_player = get_node_or_null(player_path) as Node2D
	if _player != null and is_instance_valid(_player):
		var cx := int(floor(_player.global_position.x / float(GameStateStore.TILE_SIZE)))
		return SurfaceBiomeCatalog.normalize_id(state.surface_biome_at_x(cx))
	return SurfaceBiomeCatalog.normalize_id(state.current_surface_biome)


func _is_near_surface() -> bool:
	## Single source of truth: DepthBackground SURFACE band latch.
	_connect_depth_background()
	if _bg != null and is_instance_valid(_bg) and _bg.has_method("is_near_surface"):
		return bool(_bg.call("is_near_surface"))
	## Fallback if BG missing (harness / menus).
	if _player == null or not is_instance_valid(_player):
		_player = get_node_or_null(player_path) as Node2D
	if _player == null:
		return true
	var cell_y := int(floor(_player.global_position.y / float(GameStateStore.TILE_SIZE)))
	var cell_x := int(floor(_player.global_position.x / float(GameStateStore.TILE_SIZE)))
	var surface_y := WorldTiles.SURFACE_Y
	var state := GameStateStore.get_state()
	if state != null:
		surface_y = state.local_surface_y_at(cell_x)
	return cell_y < surface_y + WorldTiles.BG_SURFACE_HOLD


func _refresh() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	_last_biome = _resolve_biome_id()
	_last_season = SeasonCatalog.normalize(state.season_id)
	_last_near_surface = _is_near_surface()
	_last_fx_intensity = FXLibrary.get_fx_intensity()
	_last_weather_enabled = FXLibrary.is_weather_enabled()
	current_leaf_state = WeatherCatalog.leaf_state(_last_season)
	var want := WeatherCatalog.CLEAR
	## Gameplay weather (weather finds) ignores the FX settings; the look below honours them.
	var actual := WeatherCatalog.CLEAR
	if _last_near_surface:
		actual = WeatherCatalog.weather_roll(_last_season, _last_biome, _spell_roll)
		if storm_left > 0.0:
			actual = WeatherCatalog.storm_kind(_last_biome)
	state.current_weather = actual
	state.weather_storm = storm_left > 0.0
	if _last_weather_enabled and _last_fx_intensity > 0.001:
		want = actual
	_apply_weather(want)
	_apply_ambient()
	_update_leaf_fall()
	_update_ground_veil()
	_update_wet_sheen()
	_update_tile_modulate_target()
	_update_lightning()


func _apply_weather(kind: String) -> void:
	var k := WeatherCatalog.normalize_kind(kind)
	if not FXLibrary.is_weather_enabled() or FXLibrary.get_fx_intensity() <= 0.001:
		k = WeatherCatalog.CLEAR
	var dens := FXLibrary.get_fx_intensity() * _climate_precip_scale(k) * _spell_strength
	_ensure_fx_hosts()
	_ensure_surface_rain()
	## Same kind already running → keep FX alive; only nudge density.
	if k == current_kind:
		if k == WeatherCatalog.CLEAR:
			FXLibrary.clear_weather(_fx_world, _fx_ui)
			if _surface_rain != null:
				_surface_rain.set_raining(false)
			_applied_fx_intensity = dens
			return
		if k == WeatherCatalog.RAIN:
			if _surface_rain != null and _surface_rain.is_raining():
				_surface_rain.set_intensity(dens)
				_applied_fx_intensity = dens
				return
		else:
			var has_fx := false
			for child in _fx_world.get_children():
				var n := str(child.name)
				if FXLibrary.is_live_weather_fx(child) and not (n.begins_with("biome_ambient_") or n.begins_with("leaf_fall_")):
					has_fx = true
					break
			if has_fx:
				_applied_fx_intensity = dens
				return
	current_kind = k
	_applied_fx_intensity = dens
	if k == WeatherCatalog.RAIN:
		FXLibrary.clear_weather(_fx_world, _fx_ui)
		if _surface_rain != null:
			_surface_rain.set_variant(WeatherVariants.look(_weather_look))
			_surface_rain.set_raining(true, dens)
	else:
		if _surface_rain != null:
			_surface_rain.set_raining(false)
		FXLibrary.apply_weather(_fx_world, k, dens, _fx_ui, WeatherVariants.look(_weather_look))
	weather_changed.emit(current_kind)


## Per-tile climate scale without tearing down rain/snow/sand nodes.
func _nudge_precip_density() -> void:
	if current_kind == WeatherCatalog.CLEAR or current_kind == "":
		return
	var dens := FXLibrary.get_fx_intensity() * _climate_precip_scale(current_kind) * _spell_strength
	if is_equal_approx(dens, _applied_fx_intensity):
		return
	_applied_fx_intensity = dens
	if current_kind == WeatherCatalog.RAIN and _surface_rain != null and _surface_rain.is_raining():
		_surface_rain.set_intensity(dens)


func _climate_precip_scale(kind: String) -> float:
	var state := GameStateStore.get_state()
	if state == null or _player == null or not is_instance_valid(_player):
		return 1.0
	var cell_x := int(floor(_player.global_position.x / float(GameStateStore.TILE_SIZE)))
	var cold: float = state.surface_cold_factor_at_x(cell_x)
	var heat: float = state.surface_heat_at_x(cell_x)
	match WeatherCatalog.normalize_kind(kind):
		WeatherCatalog.SNOW:
			return lerpf(0.72, 1.28, cold)
		WeatherCatalog.SANDSTORM:
			return lerpf(0.75, 1.22, heat)
		WeatherCatalog.RAIN:
			return lerpf(0.85, 1.15, state.surface_moisture_at_x(cell_x))
		_:
			return 1.0


func _apply_ambient() -> void:
	_ensure_fx_hosts()
	var dens := FXLibrary.get_fx_intensity()
	var want := SurfaceBiomeCatalog.AMBIENT_NONE
	if _last_near_surface and FXLibrary.is_weather_enabled() and dens > 0.001:
		want = SurfaceBiomeCatalog.ambient_fx(_last_biome)
	if current_kind == WeatherCatalog.SANDSTORM and (
		want == SurfaceBiomeCatalog.AMBIENT_HEAT or want == SurfaceBiomeCatalog.AMBIENT_ASH
	):
		want = SurfaceBiomeCatalog.AMBIENT_NONE
	if current_kind == WeatherCatalog.FOG and want == SurfaceBiomeCatalog.AMBIENT_TOXIC:
		want = SurfaceBiomeCatalog.AMBIENT_NONE
	if current_kind == WeatherCatalog.SNOW and want == SurfaceBiomeCatalog.AMBIENT_COLD:
		want = SurfaceBiomeCatalog.AMBIENT_NONE
	var amb_dens := dens
	if want == _applied_ambient and is_equal_approx(amb_dens, _applied_ambient_intensity):
		return
	_applied_ambient = want
	_applied_ambient_intensity = amb_dens
	current_ambient = want
	if want == SurfaceBiomeCatalog.AMBIENT_NONE:
		FXLibrary.clear_biome_ambient(_fx_world, _fx_ui)
	else:
		FXLibrary.apply_biome_ambient(
			_fx_world, _last_biome, amb_dens, _fx_ui, WeatherVariants.look(_ambient_look)
		)


func _update_leaf_fall() -> void:
	_ensure_fx_hosts()
	var leaf := current_leaf_state
	var want := (
		_last_near_surface
		and FXLibrary.is_weather_enabled()
		and FXLibrary.get_fx_intensity() > 0.05
		and leaf == WeatherCatalog.LEAF_FALLING
		and WeatherCatalog.is_rain_biome(_last_biome)
	)
	var key := leaf if want else ""
	if key == _applied_leaf:
		return
	_applied_leaf = key
	if want:
		FXLibrary.apply_leaf_fall(
			_fx_world, FXLibrary.get_fx_intensity(), WeatherVariants.look(_leaf_look)
		)
	else:
		FXLibrary.clear_leaf_fall(_fx_world)


func _update_ground_veil() -> void:
	_ensure_fx_hosts()
	var col := Color(1, 1, 1, 0)
	if _last_near_surface and FXLibrary.is_weather_enabled():
		if current_kind == WeatherCatalog.SNOW:
			col = Color(1, 1, 1, 0)
		elif (
			_last_season == SeasonCatalog.FROST
			and not WeatherCatalog.is_arid_biome(_last_biome)
		):
			col = Color(0.92, 0.95, 1.0, 0.16)
		else:
			col = SurfaceBiomeCatalog.ground_veil_color(_last_biome)
			if current_kind == WeatherCatalog.RAIN and col.a < 0.05:
				col = Color(0.35, 0.45, 0.55, 0.12)
	if col.a <= 0.01:
		if _ground_veil != null and is_instance_valid(_ground_veil):
			_ground_veil.queue_free()
			_ground_veil = null
		return
	if _ground_veil == null or not is_instance_valid(_ground_veil):
		_ground_veil = TextureRect.new()
		_ground_veil.texture = _veil_fade_texture()
		_ground_veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_ground_veil.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_ground_veil.name = "placeholder_biome_ground_veil"
		_ground_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ground_veil.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_ground_veil.anchor_top = 0.45
		_ground_veil.offset_top = 0.0
		_ground_veil.offset_bottom = 0.0
		_ground_veil.z_index = 20
		_fx_ui.add_child(_ground_veil)
	_ground_veil.modulate = WeatherVariants.veil(col)
	_ground_veil.visible = true


## White, fading in downwards in small steps so the ground haze has no hard top edge.
static func _veil_fade_texture() -> ImageTexture:
	const STEPS := 24
	var img := Image.create_empty(1, STEPS, false, Image.FORMAT_RGBA8)
	for y in STEPS:
		img.set_pixel(0, y, Color(1, 1, 1, clampf(float(y) / float(STEPS / 2), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _update_wet_sheen() -> void:
	_ensure_fx_hosts()
	var show := (
		_last_near_surface
		and FXLibrary.is_weather_enabled()
		and current_kind == WeatherCatalog.RAIN
		and FXLibrary.get_fx_intensity() > 0.05
	)
	if not show:
		if _wet_sheen != null and is_instance_valid(_wet_sheen):
			_wet_sheen.queue_free()
			_wet_sheen = null
		return
	if _wet_sheen == null or not is_instance_valid(_wet_sheen):
		_wet_sheen = TextureRect.new()
		_wet_sheen.name = "placeholder_wet_sheen"
		_wet_sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wet_sheen.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_wet_sheen.anchor_top = 0.55
		_wet_sheen.offset_top = 0.0
		_wet_sheen.offset_bottom = 0.0
		_wet_sheen.stretch_mode = TextureRect.STRETCH_TILE
		_wet_sheen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_wet_sheen.z_index = 21
		var tex := load(_WET_SHEEN_PATH) as Texture2D
		_wet_sheen.texture = tex
		_fx_ui.add_child(_wet_sheen)
	_wet_sheen.modulate = Color(1, 1, 1, 0.3 * clampf(FXLibrary.get_fx_intensity(), 0.2, 1.2))
	_wet_sheen.visible = true


func _update_tile_modulate_target() -> void:
	if _last_near_surface:
		_ground_modulate_target = SurfaceBiomeCatalog.tile_modulate(_last_biome)
	else:
		_ground_modulate_target = Color.WHITE


func _lerp_ground_modulate(delta: float) -> void:
	if _ground == null or not is_instance_valid(_ground):
		_ground = get_node_or_null(ground_path) as CanvasItem
	if _ground == null:
		return
	var cur := _ground.modulate
	var dist := (
		absf(cur.r - _ground_modulate_target.r)
		+ absf(cur.g - _ground_modulate_target.g)
		+ absf(cur.b - _ground_modulate_target.b)
	)
	if dist > 0.35:
		_ground.modulate = _ground_modulate_target
		return
	var k := clampf(delta * 5.0, 0.0, 1.0)
	_ground.modulate = cur.lerp(_ground_modulate_target, k)
