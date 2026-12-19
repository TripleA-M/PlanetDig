extends Object
class_name FXLibrary
## Central visual FX hooks. Weather uses WeatherFX shaders (rain/snow/fog/heat_haze) + veils.
## heat_haze.gdshader is Dig-authored (free pack gap); rain/snow/fog from WeatherFX addon.


const _WeatherFX := preload("res://addons/weather_fx/weather_fx.gd")
## Name prefix of effects on their way out.
const _FADING := "fading_"
## Craft UI pulse colors (Phase 5). Avoid DigTokens load-order coupling.
static var _CRAFT_OK: Color = ArtPalette.role("ok")
static var _CRAFT_FAIL: Color = ArtPalette.role("fail")


## Parent WeatherFX under `host` (world/canvas Node2D). Optional `veil_host` for ColorRect
## veils (CanvasLayer) — same host is fine when it can parent Controls.
## Returns { "fx": Array, "veil": ColorRect }.
static func apply_weather(
	host: Node, kind: String, intensity: float = 1.0, veil_host: Node = null,
	variant: Dictionary = {}, fade: float = 0.0
) -> Dictionary:
	var vh: Node = veil_host if veil_host != null else host
	clear_weather(host, vh, fade)
	var k := WeatherCatalog.normalize_kind(kind)
	var fx: Array = []
	var veil: ColorRect = null
	if host == null or k == WeatherCatalog.CLEAR:
		return {"fx": fx, "veil": veil}
	var dens := clampf(intensity, 0.15, 1.5)
	_WeatherFX.default_pixel_size = 2
	if k == WeatherCatalog.RAIN:
		## Fallback full-screen rain. Live WeatherSystem prefers SurfacePrecip (tile-colliding).
		var rain: Node2D = _add(host, "rain", variant, {
			"density": 0.45 * dens,
			"wind": 0.28,
			"fall_speed": 1.1,
			"intensity": dens,
			"z_index": 40,
		})
		rain.call("fade_in", maxf(fade, 0.6))
		fx.append(rain)
	elif k == WeatherCatalog.SNOW:
		## Slate-blue flakes + denser/larger so they read on frost/tan lower sky (not pure white).
		var snow: Node2D = _add(host, "snow", variant, {
			"density": 0.78 * dens,
			"wind": 0.18,
			"fall_speed": 0.65,
			"drift": 0.55,
			"flake_size": 5.2,
			"color": ArtPalette.tone("ice", 0),
			"intensity": dens,
			"z_index": 40,
		})
		snow.call("fade_in", maxf(fade, 0.8))
		fx.append(snow)
	elif k == WeatherCatalog.SANDSTORM:
		## Sandy fog + Dig heat_haze shimmer + veil.
		var fog: Node2D = _add(host, "fog", variant, {
			"density": 0.42 * dens,
			"wind": 0.7,
			"fog_scale": 1.35,
			"ground_fog": 0.3,
			"color": ArtPalette.tone("sand", 2, 0.78),
			"intensity": dens,
			"z_index": 40,
		})
		fog.call("fade_in", maxf(fade, 0.7))
		fx.append(fog)
		if ResourceLoader.exists("res://addons/weather_fx/shaders/heat_haze.gdshader"):
			var haze: Node2D = _add(host, "heat_haze", variant, {
				"density": 0.35 * dens,
				"wind": 0.45,
				"distortion": 1.4,
				"warm_tint": 0.12,
				"intensity": 0.45 * dens,
				"z_index": 41,
			})
			haze.call("fade_in", maxf(fade, 0.7))
			fx.append(haze)
		veil = _make_veil(vh, ArtPalette.tone("sand", 0, 0.16 * dens), "placeholder_sandstorm_veil")
	elif k == WeatherCatalog.FOG:
		## Low pale mist hugging the ground, swamp-tinted.
		var mist: Node2D = _add(host, "fog", variant, {
			"density": 0.5 * dens,
			"wind": 0.1,
			"fog_scale": 1.6,
			"ground_fog": 0.7,
			"color": ArtPalette.tone("swamp", 3, 0.9),
			"intensity": 0.95 * dens,
			"z_index": 40,
		})
		mist.call("fade_in", maxf(fade, 1.2))
		fx.append(mist)
		veil = _make_veil(vh, ArtPalette.tone("swamp", 1, 0.12 * dens), "placeholder_fog_veil")
	elif k == WeatherCatalog.ASHFALL:
		## Slow grey ash flakes + a few falling embers.
		var ash: Node2D = _add(host, "snow", variant, {
			"density": 0.55 * dens,
			"wind": 0.3,
			"fall_speed": 0.38,
			"drift": 0.7,
			"flake_size": 3.6,
			"color": ArtPalette.tone("bone", 0, 0.9),
			"intensity": dens,
			"z_index": 40,
		})
		ash.call("fade_in", maxf(fade, 0.9))
		fx.append(ash)
		var embers: Node2D = _add(host, "snow", variant, {
			"density": 0.12 * dens,
			"wind": 0.45,
			"fall_speed": 0.55,
			"drift": 1.1,
			"flake_size": 2.6,
			"color": ArtPalette.tone("ember", 2),
			"intensity": dens,
			"z_index": 41,
		})
		embers.call("fade_in", maxf(fade, 0.9))
		fx.append(embers)
		veil = _make_veil(vh, ArtPalette.tone("dirt", 0, 0.14 * dens), "placeholder_ashfall_veil")
	return {"fx": fx, "veil": veil}


static func is_weather_fx_node(node: Node) -> bool:
	return node != null and node.get_script() == _WeatherFX


## True for a live (not fading out) weather effect node.
static func is_live_weather_fx(node: Node) -> bool:
	return is_weather_fx_node(node) and not str(node.name).begins_with(_FADING)


static func _add(host: Node, effect: String, variant: Dictionary, options: Dictionary) -> Node2D:
	return _WeatherFX.add(host, effect, WeatherVariants.shape(options, variant))


## Drop an effect or veil. It is renamed first so its replacement can reuse the name.
static func _retire(node: Node, fade: float) -> void:
	if str(node.name).begins_with(_FADING):
		if fade <= 0.0:
			node.queue_free()
		return
	node.name = "%s%d" % [_FADING, node.get_instance_id()]
	if fade > 0.0 and is_weather_fx_node(node) and node.is_inside_tree():
		node.call("stop", fade)
	else:
		node.queue_free()


static func clear_weather(host: Node, veil_host: Node = null, fade: float = 0.0) -> void:
	_clear_weather_children(host, fade)
	if veil_host != null and veil_host != host:
		_clear_weather_children(veil_host, fade)


static func _clear_weather_children(host: Node, fade: float) -> void:
	if host == null:
		return
	for child in host.get_children():
		var n := str(child.name)
		if (
			n.begins_with("placeholder_biome_")
			or n.begins_with("biome_ambient_")
			or n.begins_with("leaf_fall_")
		):
			continue ## Owned by apply_biome_ambient / leaf fall / ground veil
		if is_weather_fx_node(child) or n == "placeholder_sandstorm_veil" or n.begins_with("placeholder_fog_") or n.begins_with("placeholder_ashfall_"):
			_retire(child, fade)


## Autumn leaf drift (Storm season on forest/swamp). Snow shader retinted amber/rust.
static func clear_leaf_fall(host: Node, fade: float = 0.0) -> void:
	if host == null:
		return
	for child in host.get_children():
		if str(child.name).begins_with("leaf_fall_"):
			_retire(child, fade)


static func apply_leaf_fall(
	host: Node, intensity: float = 1.0, variant: Dictionary = {}, fade: float = 0.0
) -> void:
	if host == null:
		return
	clear_leaf_fall(host, fade)
	var dens := clampf(intensity, 0.15, 1.5)
	_WeatherFX.default_pixel_size = 2
	var leaves: Node2D = _add(host, "snow", variant, {
		"density": 0.42 * dens,
		"wind": 0.42,
		"fall_speed": 0.48,
		"drift": 0.85,
		"flake_size": 4.4,
		"color": ArtPalette.tone("copper", 3, 0.92),
		"intensity": 0.75 * dens,
		"z_index": 39,
	})
	leaves.name = "leaf_fall_storm"
	leaves.call("fade_in", maxf(fade, 0.7))


## Biome ambient air (heat/cold/toxic/ash/prism/void). Uses fog + Dig heat_haze + ColorRect veils.
static func apply_biome_ambient(
	host: Node, biome_id: String, intensity: float = 1.0, veil_host: Node = null,
	variant: Dictionary = {}, fade: float = 0.0
) -> Dictionary:
	var vh: Node = veil_host if veil_host != null else host
	clear_biome_ambient(host, vh, fade)
	var kind := SurfaceBiomeCatalog.ambient_fx(biome_id)
	var fx: Array = []
	var veil: ColorRect = null
	if host == null or kind == SurfaceBiomeCatalog.AMBIENT_NONE:
		return {"fx": fx, "veil": veil, "kind": kind}
	var dens := clampf(intensity, 0.15, 1.5)
	_WeatherFX.default_pixel_size = 2
	match kind:
		SurfaceBiomeCatalog.AMBIENT_HEAT:
			## Dig heat_haze (screen shimmer) + light warm fog + amber veil.
			if ResourceLoader.exists("res://addons/weather_fx/shaders/heat_haze.gdshader"):
				var haze: Node2D = _add(host, "heat_haze", variant, {
					"density": 0.4 * dens,
					"wind": 0.2,
					"distortion": 1.5,
					"warm_tint": 0.14,
					"band_top": 0.35,
					"intensity": 0.5 * dens,
					"z_index": 36,
				})
				haze.name = "biome_ambient_heat"
				haze.call("fade_in", maxf(fade, 0.5))
				fx.append(haze)
			var heat_fog: Node2D = _add(host, "fog", variant, {
				"density": 0.1 * dens,
				"wind": 0.22,
				"fog_scale": 1.15,
				"ground_fog": 0.08,
				"color": ArtPalette.tone("ember", 2, 0.4),
				"intensity": 0.4 * dens,
				"z_index": 35,
			})
			heat_fog.name = "biome_ambient_heat_fog"
			heat_fog.call("fade_in", maxf(fade, 0.5))
			fx.append(heat_fog)
			veil = _make_veil(vh, ArtPalette.tone("ember", 0, 0.05 * dens), "placeholder_biome_heat_veil")
		SurfaceBiomeCatalog.AMBIENT_COLD:
			var cold_fog: Node2D = _add(host, "fog", variant, {
				"density": 0.38 * dens,
				"wind": 0.12,
				"fog_scale": 1.2,
				"ground_fog": 0.45,
				"color": ArtPalette.tone("ice", 2, 0.65),
				"intensity": 0.6 * dens,
				"z_index": 35,
			})
			cold_fog.name = "biome_ambient_cold"
			cold_fog.call("fade_in", maxf(fade, 0.6))
			fx.append(cold_fog)
			veil = _make_veil(vh, ArtPalette.tone("ice", 0, 0.10 * dens), "placeholder_biome_cold_veil")
		SurfaceBiomeCatalog.AMBIENT_TOXIC:
			var tox_fog: Node2D = _add(host, "fog", variant, {
				"density": 0.42 * dens,
				"wind": 0.15,
				"fog_scale": 1.25,
				"ground_fog": 0.4,
				"color": ArtPalette.tone("toxic", 2, 0.7),
				"intensity": 0.65 * dens,
				"z_index": 35,
			})
			tox_fog.name = "biome_ambient_toxic"
			tox_fog.call("fade_in", maxf(fade, 0.55))
			fx.append(tox_fog)
			veil = _make_veil(vh, ArtPalette.tone("toxic", 0, 0.16 * dens), "placeholder_biome_toxic_veil")
		SurfaceBiomeCatalog.AMBIENT_ASH:
			var ash_fog: Node2D = _add(host, "fog", variant, {
				"density": 0.5 * dens,
				"wind": 0.4,
				"fog_scale": 1.3,
				"ground_fog": 0.28,
				"color": ArtPalette.tone("dirt", 3, 0.75),
				"intensity": 0.7 * dens,
				"z_index": 35,
			})
			ash_fog.name = "biome_ambient_ash"
			ash_fog.call("fade_in", maxf(fade, 0.55))
			fx.append(ash_fog)
			veil = _make_veil(vh, ArtPalette.tone("dirt", 0, 0.22 * dens), "placeholder_biome_ash_veil")
		SurfaceBiomeCatalog.AMBIENT_PRISM:
			var prism_fog: Node2D = _add(host, "fog", variant, {
				"density": 0.32 * dens,
				"wind": 0.08,
				"fog_scale": 1.4,
				"ground_fog": 0.15,
				"color": ArtPalette.tone("violet", 2, 0.6),
				"intensity": 0.55 * dens,
				"z_index": 35,
			})
			prism_fog.name = "biome_ambient_prism"
			prism_fog.call("fade_in", maxf(fade, 0.7))
			fx.append(prism_fog)
			veil = _make_veil(vh, ArtPalette.tone("violet", 1, 0.14 * dens), "placeholder_biome_prism_veil")
		SurfaceBiomeCatalog.AMBIENT_VOID:
			var void_fog: Node2D = _add(host, "fog", variant, {
				"density": 0.55 * dens,
				"wind": 0.05,
				"fog_scale": 1.5,
				"ground_fog": 0.5,
				"color": ArtPalette.tone("void", 1, 0.8),
				"intensity": 0.75 * dens,
				"z_index": 35,
			})
			void_fog.name = "biome_ambient_void"
			void_fog.call("fade_in", maxf(fade, 0.65))
			fx.append(void_fog)
			veil = _make_veil(vh, ArtPalette.tone("void", 0, 0.28 * dens), "placeholder_biome_void_veil")
		_:
			pass
	return {"fx": fx, "veil": veil, "kind": kind}


static func clear_biome_ambient(host: Node, veil_host: Node = null, fade: float = 0.0) -> void:
	_clear_biome_ambient_children(host, fade)
	if veil_host != null and veil_host != host:
		_clear_biome_ambient_children(veil_host, fade)


static func _clear_biome_ambient_children(host: Node, fade: float) -> void:
	if host == null:
		return
	for child in host.get_children():
		var n := str(child.name)
		## Do not clear ground cover veil (WeatherSystem owns placeholder_biome_ground_veil).
		if n == "placeholder_biome_ground_veil":
			continue
		if n.begins_with("biome_ambient_") or n.begins_with("placeholder_biome_"):
			_retire(child, maxf(fade, 0.3))


static func _make_veil(host: Node, color: Color, node_name: String) -> ColorRect:
	var veil := ColorRect.new()
	veil.name = node_name
	veil.color = WeatherVariants.veil(color)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.z_index = 30
	host.add_child(veil)
	return veil


## --- Craft / upgrade UI feedback (Phase 5 visual fidelity). PLACEHOLDER: flash only; no final SFX. ---
## Skill / prestige (Phase 6). PLACEHOLDER: ColorRect / modulate pulses; no final particles/SFX.

static var _SKILL_OK: Color = ArtPalette.role("tech")
static var _SKILL_FAIL: Color = ArtPalette.role("fail")
static var _PRESTIGE_ORANGE: Color = ArtPalette.role("heat")
static var _REBIRTH_BRASS: Color = ArtPalette.role("brass")


## Pulse a control on craft success/fail. Optional `sound_id` reserved for future AudioBus.
static func craft_feedback(host: Node, ok: bool, control: Control = null, _sound_id: String = "") -> void:
	if control != null and is_instance_valid(control):
		pulse_control(host, control, _CRAFT_OK if ok else _CRAFT_FAIL)
	## PLACEHOLDER audio: wire when craft/upgrade SFX exist under art/audio/


## Upgrades screen buy / deny pulse.
static func skill_allocate_feedback(host: Node, ok: bool, control: Control = null) -> void:
	if control != null and is_instance_valid(control):
		pulse_control(host, control, _SKILL_OK if ok else _SKILL_FAIL, 0.4)
	## PLACEHOLDER: skill allocate SFX / node burst VFX


## Full-screen ColorRect flash for core-break / prestige eject. PLACEHOLDER transition.
static func prestige_screen_flash(
	host: Node,
	flash: ColorRect,
	peak_a: float = 0.95,
	hold: float = 0.12,
	fade: float = 0.45
) -> Tween:
	if host == null or flash == null or not is_instance_valid(flash):
		return null
	flash.visible = true
	flash.color = Color(_PRESTIGE_ORANGE.r, _PRESTIGE_ORANGE.g, _PRESTIGE_ORANGE.b, 0.0)
	var tw: Tween = host.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(flash, "color:a", peak_a, hold)
	tw.tween_property(flash, "color:a", 0.35, fade)
	return tw


## Confirm-step pulse on rebirth button / panel. PLACEHOLDER.
static func rebirth_confirm_feedback(host: Node, control: Control = null) -> void:
	if control != null and is_instance_valid(control):
		pulse_control(host, control, _REBIRTH_BRASS, 0.5)


static func pulse_control(host: Node, control: Control, tint: Color, duration: float = 0.35) -> void:
	if host == null or control == null or not is_instance_valid(control):
		return
	var base := control.modulate
	var flash := Color(tint.r, tint.g, tint.b, 1.0)
	control.modulate = flash
	var tw: Tween = host.create_tween()
	tw.tween_property(control, "modulate", base, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## --- Game-feel (Phase 7). PLACEHOLDER crack/debris/flash/particles; intensity from settings. ---

const SETTINGS_PATH := "user://settings.cfg"
static var _HAZARD_FLASH: Color = ArtPalette.role("fail")
static var _BIOME_CYAN: Color = ArtPalette.role("tech")
static var _CORE_ORANGE: Color = ArtPalette.tone("ember", 1)
## Mirror DigTokens.EDGE_WARN_ALPHA — avoid DigTokens load-order coupling.
const _EDGE_WARN_ALPHA := 0.55
## Base DigNoise amplitude/duration from `resources/dig_noise.tres` (Phantom intensity curve).
const _DIG_NOISE_BASE_AMP := 8.0
const _DIG_NOISE_BASE_DUR := 0.28

static var _fx_intensity: float = 1.0
static var _fx_intensity_loaded: bool = false
static var _weather_enabled: bool = true
static var _weather_loaded: bool = false
## Settings display/screen_shake: 0 = off, 1 = default, 1.5 = strong. Scales camera_nudge only.
static var _screen_shake: float = 1.0


static func get_fx_intensity() -> float:
	if not _fx_intensity_loaded:
		load_fx_intensity()
	return _fx_intensity


static func set_fx_intensity(v: float) -> void:
	_fx_intensity = clampf(v, 0.0, 1.5)
	_fx_intensity_loaded = true


static func get_screen_shake() -> float:
	if not _fx_intensity_loaded:
		load_fx_intensity()
	return _screen_shake


static func set_screen_shake(v: float) -> void:
	_screen_shake = clampf(v, 0.0, 1.5)


static func is_weather_enabled() -> bool: ## Settings display/weather_enabled
	if not _weather_loaded:
		load_fx_intensity()
	return _weather_enabled


static func set_weather_enabled(on: bool) -> void:
	_weather_enabled = on
	_weather_loaded = true


static func load_fx_intensity() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_fx_intensity = clampf(float(cfg.get_value("display", "fx_intensity", 1.0)), 0.0, 1.5)
		_weather_enabled = bool(cfg.get_value("display", "weather_enabled", true))
		_screen_shake = clampf(float(cfg.get_value("display", "screen_shake", 1.0)), 0.0, 1.5)
	else:
		_fx_intensity = 1.0
		_weather_enabled = true
	_fx_intensity_loaded = true
	_weather_loaded = true


static func save_fx_intensity() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("display", "fx_intensity", get_fx_intensity())
	cfg.set_value("display", "weather_enabled", is_weather_enabled())
	cfg.set_value("display", "screen_shake", get_screen_shake())
	cfg.save(SETTINGS_PATH)


## Dig chip hit: camera nudge + tuned crack/debris params for BlockBreakFx. PLACEHOLDER.
static func dig_hit_feedback(
	host: Node,
	_world_pos: Vector2,
	_atlas_x: int,
	crack_ratio: float
) -> Dictionary:
	var i := get_fx_intensity()
	camera_nudge(host, 0.55 * i)
	return {
		"shake_t": 0.12 * lerpf(0.35, 1.0, i),
		"crack_t": 0.22 * lerpf(0.4, 1.0, i),
		"crack_ratio": crack_ratio,
		"debris_count": maxi(1, int(round(4.0 * i))),
		"debris_speed": 70.0 * lerpf(0.55, 1.15, i),
		"flash_a": 0.35 * i,
	}


## Dig combo tuning (SfxDirector pitch ramp).
const COMBO_WINDOW_MS := 900
const COMBO_PITCH_STEP := 0.045
const COMBO_MAX_STEPS := 8
## Hit-stop: a few frames of frozen time on heavy impacts (scaled by FX intensity).
const HIT_STOP_HARD := 0.035
const HIT_STOP_RARE := 0.07
const HIT_STOP_CORE := 0.09

static var _hit_stop_until_ms: int = 0


## Rare finds get a bigger break: flash ring, sparkle, longer hit-stop.
static func is_rare_break(atlas_x: int) -> bool:
	return (
		WorldTiles.is_artifact(atlas_x)
		or WorldTiles.is_crystal(atlas_x)
		or atlas_x == WorldTiles.DIAMOND
		or WorldTiles.is_void(atlas_x)
	)


## Freeze game time briefly (real-time timer restores it). Overlapping calls extend, never stack.
static func hit_stop(host: Node, seconds: float) -> void:
	var dur := seconds * get_fx_intensity()
	if host == null or not host.is_inside_tree() or dur < 0.01:
		return
	var now := Time.get_ticks_msec()
	var until := now + int(dur * 1000.0)
	if until <= _hit_stop_until_ms:
		return
	_hit_stop_until_ms = until
	Engine.time_scale = 0.05
	_arm_hit_stop_restore(host.get_tree(), dur)


## Safety net, called every physics tick: if a restore timer was lost, never stay in slow motion.
static func hit_stop_watchdog() -> void:
	if Engine.time_scale < 1.0 and Time.get_ticks_msec() > _hit_stop_until_ms + 250:
		Engine.time_scale = 1.0


## The timer counts frame deltas, which can run a few ms behind the wall clock; a timer that
## fires "early" used to skip the restore and leave the game in slow motion for good.
## Now it re-arms for whatever is left, and only the last one restores.
static func _arm_hit_stop_restore(tree: SceneTree, wait: float) -> void:
	var t := tree.create_timer(maxf(wait, 0.01), true, false, true)
	t.timeout.connect(func() -> void:
		var left := _hit_stop_until_ms - Time.get_ticks_msec()
		if left > 4:
			_arm_hit_stop_restore(tree, float(left) / 1000.0)
		else:
			Engine.time_scale = 1.0
	)


## Expanding ring that fades out (rare finds, core hits).
static func spawn_ring(host: Node, world_pos: Vector2, color: Color, radius: float = 28.0, dur: float = 0.4) -> void:
	if host == null or not host.is_inside_tree():
		return
	var parent: Node = host.get_tree().current_scene if host.get_tree().current_scene != null else host
	var ring := Line2D.new()
	ring.width = 2.0
	ring.default_color = color
	ring.z_index = 29
	var pts := PackedVector2Array()
	for k in 25:
		var a := TAU * float(k) / 24.0
		pts.append(Vector2(cos(a), sin(a)) * radius)
	ring.points = pts
	ring.global_position = world_pos
	ring.scale = Vector2.ONE * 0.2
	parent.add_child(ring)
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "modulate:a", 0.0, dur)
	tw.chain().tween_callback(ring.queue_free)


## Block break: nudge + shard burst; hard blocks add hit-stop, rare finds a ring + sparkle.
static func block_break_feedback(
	host: Node,
	world_pos: Vector2,
	atlas_x: int,
	ore_gained: int
) -> Dictionary:
	var i := get_fx_intensity()
	var rare := is_rare_break(atlas_x)
	camera_nudge(host, (1.5 if rare else 1.0) * i)
	spawn_placeholder_burst(host, world_pos, WorldTiles.debris_color(atlas_x), (1.8 if rare else 1.15) * i)
	if rare:
		hit_stop(host, HIT_STOP_RARE)
		spawn_ring(host, world_pos, Color(ArtPalette.light("brass"), 0.9), 30.0, 0.45)
		spawn_placeholder_burst(host, world_pos, Color(1.0, 0.95, 0.7), 1.0 * i)
	elif WorldTiles.dig_hardness(atlas_x) >= 2:
		hit_stop(host, HIT_STOP_HARD)
	return {
		"shake_t": 0.1 * lerpf(0.4, 1.0, i),
		"debris_count": maxi(2, int(round(10.0 * i))),
		"debris_speed": 140.0 * lerpf(0.55, 1.25, i),
		"ore_gained": ore_gained,
		"atlas_x": atlas_x,
	}


## Player DigParticles on full break (camera nudge owned by block_break_feedback).
static func dig_break_player_fx(host: Node, particles: GPUParticles2D, atlas_x: int) -> void:
	var i := get_fx_intensity()
	if i <= 0.001:
		return
	if particles != null and is_instance_valid(particles):
		var c := WorldTiles.debris_color(atlas_x)
		c.a = clampf(0.55 + 0.45 * i, 0.2, 1.0)
		particles.modulate = c
		particles.restart()
	else:
		## Fallback nudge if BlockBreakFx missing from scene.
		camera_nudge(host, 0.85 * i)


## HUD loot toast hook after break. PLACEHOLDER text pulse; no final SFX.
static func loot_popup_feedback(host: Node, toast: Control, text: String) -> void:
	if toast == null or not is_instance_valid(toast) or text == "":
		return
	if toast is Label:
		(toast as Label).text = text
	toast.modulate = Color(_CRAFT_OK.r, _CRAFT_OK.g, _CRAFT_OK.b, 0.9)
	pulse_control(host, toast, _CRAFT_OK, 0.45 * lerpf(0.6, 1.0, get_fx_intensity()))


## Edge tint for active hazards. `edges` = [top, bottom, left, right] ColorRects.
static func hazard_edge_feedback(edges: Array, color: Color, critical: bool) -> void:
	var i := get_fx_intensity()
	var c := color
	if edges.is_empty():
		return
	if c.a <= 0.001 and color == Color(1, 1, 1, 0):
		for e in edges:
			if e is ColorRect and is_instance_valid(e):
				(e as ColorRect).color = Color(1, 1, 1, 0)
		return
	var base_a := _EDGE_WARN_ALPHA * lerpf(0.35, 1.0, i)
	if critical:
		base_a = minf(0.85, base_a * 1.3)
	c.a = base_a
	for e in edges:
		if e is ColorRect and is_instance_valid(e):
			(e as ColorRect).color = c


## One-shot HUD flash when climate damage becomes critical. PLACEHOLDER ColorRect.
static func hazard_damage_feedback(host: Node, kind: String = "dmg") -> void:
	if host == null or get_fx_intensity() <= 0.001:
		return
	var peak := 0.42 * get_fx_intensity()
	var col := _HAZARD_FLASH
	match kind:
		"cold":
			col = ArtPalette.tone("ice", 1)
		"tox", "toxic":
			col = ArtPalette.tone("toxic", 2)
		_:
			pass
	_spawn_screen_flash(host, col, peak, 0.08, 0.28)


## Biome title card enter: pulse + cheap PLACEHOLDER sparkle stub under card.
static func biome_entry_feedback(host: Node, card: Control, biome_id: String = "") -> void:
	if host == null or card == null or not is_instance_valid(card):
		return
	var i := get_fx_intensity()
	if i <= 0.001:
		return
	var tint := _BIOME_CYAN
	if biome_id != "":
		tint = SurfaceBiomeCatalog.entry_tint(biome_id)
	pulse_control(host, card, tint, 0.55)
	_spawn_ui_sparkle_stub(host, card, tint, 0.85 * i)
	## Short full-screen flash so border crossings read without relying on the card alone.
	_spawn_screen_flash(host, tint, 0.22 * i, 0.06, 0.35)


## Core chip / phase hit — heavier camera nudge + optional flash. PLACEHOLDER.
static func core_damage_feedback(host: Node, heavy: bool = false) -> void:
	var i := get_fx_intensity()
	if i <= 0.001:
		return
	camera_nudge(host, (1.55 if heavy else 1.05) * i)
	hit_stop(host, HIT_STOP_CORE * (1.6 if heavy else 1.0))
	if host is Node2D:
		spawn_ring(host, (host as Node2D).global_position, Color(_CORE_ORANGE, 0.85), 44.0 if heavy else 30.0, 0.5)
	if heavy:
		_spawn_screen_flash(host, _CORE_ORANGE, 0.55 * i, 0.1, 0.35)


## Core break / rebirth transition impact (beyond confirm pulse). PLACEHOLDER.
static func rebirth_impact_feedback(host: Node, flash: ColorRect = null) -> void:
	var i := get_fx_intensity()
	camera_nudge(host, 1.8 * i)
	if flash != null and is_instance_valid(flash):
		prestige_screen_flash(host, flash, 0.9 * i, 0.14, 0.5)
	elif host != null:
		_spawn_screen_flash(host, _REBIRTH_BRASS, 0.65 * i, 0.12, 0.4)


static func camera_nudge(host: Node, strength: float = 1.0) -> void:
	## Scale Phantom DigNoise amplitude + duration by strength * FX intensity (Phase 8).
	var scaled := strength * get_fx_intensity() * get_screen_shake()
	if scaled <= 0.05:
		return
	var tree: SceneTree = null
	if host != null and host.is_inside_tree():
		tree = host.get_tree()
	elif Engine.get_main_loop() is SceneTree:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var dur := _DIG_NOISE_BASE_DUR * lerpf(0.55, 1.35, clampf(scaled / 1.5, 0.0, 1.0))
	var amp := _DIG_NOISE_BASE_AMP * clampf(scaled, 0.12, 1.85)
	for emitter in tree.get_nodes_in_group("dig_noise"):
		if emitter == null or not emitter.has_method("emit"):
			continue
		var noise: Variant = emitter.get("noise")
		if noise != null and noise.has_method("set_amplitude"):
			noise.call("set_amplitude", amp)
		if emitter.has_method("set_duration"):
			emitter.call("set_duration", dur)
		emitter.call("emit")
		return


## PLACEHOLDER world burst: short-lived Polygon2D shards (no final particle art).
static func spawn_placeholder_burst(
	host: Node,
	world_pos: Vector2,
	color: Color,
	intensity: float = 1.0
) -> void:
	if host == null or intensity <= 0.05:
		return
	var parent: Node = host
	if host.get_tree() != null and host.get_tree().current_scene != null:
		parent = host.get_tree().current_scene
	var holder := Node2D.new()
	holder.name = "placeholder_break_burst"
	holder.z_index = 28
	holder.global_position = world_pos
	parent.add_child(holder)
	var n: int = clampi(int(round(6.0 * intensity)), 3, 12)
	for _i in n:
		var shard := Polygon2D.new()
		var s := randf_range(1.5, 3.5)
		shard.polygon = PackedVector2Array([
			Vector2(-s, -s), Vector2(s, -s * 0.4), Vector2(s * 0.3, s)
		])
		var c := color
		c.a = 0.85
		shard.color = c
		var ang := randf() * TAU
		shard.position = Vector2(cos(ang), sin(ang)) * randf_range(2.0, 6.0)
		holder.add_child(shard)
		var dest := shard.position + Vector2(cos(ang), sin(ang) - 0.3) * randf_range(18.0, 42.0) * intensity
		var tw: Tween = shard.create_tween()
		tw.set_parallel(true)
		tw.tween_property(shard, "position", dest, 0.35)
		tw.tween_property(shard, "modulate:a", 0.0, 0.35)
	var end_tw: Tween = holder.create_tween()
	end_tw.tween_interval(0.4)
	end_tw.tween_callback(holder.queue_free)


static func _spawn_screen_flash(
	host: Node,
	tint: Color,
	peak_a: float,
	hold: float,
	fade: float
) -> void:
	if host == null or not host.is_inside_tree():
		return
	var layer := CanvasLayer.new()
	layer.name = "placeholder_fx_flash_layer"
	layer.layer = 80
	host.get_tree().root.add_child(layer)
	var flash := ColorRect.new()
	flash.name = "placeholder_fx_flash"
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color(tint.r, tint.g, tint.b, 0.0)
	layer.add_child(flash)
	var tw: Tween = layer.create_tween()
	tw.tween_property(flash, "color:a", peak_a, hold)
	tw.tween_property(flash, "color:a", 0.0, fade)
	tw.tween_callback(layer.queue_free)


static func _spawn_ui_sparkle_stub(host: Node, card: Control, tint: Color, intensity: float) -> void:
	## PLACEHOLDER: tiny ColorRects that drift under the biome title card.
	if card.get_parent() == null:
		return
	var wrap := Control.new()
	wrap.name = "placeholder_biome_sparkles"
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(wrap)
	var count: int = clampi(int(round(4.0 * intensity)), 2, 6)
	for _i in count:
		var dot := ColorRect.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.size = Vector2(3, 3)
		dot.color = Color(tint.r, tint.g, tint.b, 0.7)
		dot.position = Vector2(randf_range(8.0, 40.0), randf_range(4.0, 28.0))
		wrap.add_child(dot)
		var tw: Tween = host.create_tween()
		tw.set_parallel(true)
		tw.tween_property(dot, "position:y", dot.position.y - randf_range(8.0, 18.0), 0.7)
		tw.tween_property(dot, "modulate:a", 0.0, 0.7)
	var end_tw: Tween = host.create_tween()
	end_tw.tween_interval(0.75)
	end_tw.tween_callback(wrap.queue_free)
