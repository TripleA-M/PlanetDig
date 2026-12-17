extends CanvasLayer
class_name CrashIntro
## Re-entry cutscene: player robot falls through atmosphere in fire, then fades into gameplay.

signal finished

## Before the fall: deep space (fading in unless StarCover is up), a hold, then the view tips down.
@export var space_fade_seconds: float = 1.2
@export var space_hold_seconds: float = 1.0
@export var pan_seconds: float = 2.2
@export var fall_seconds: float = 15.0
@export var bloom_seconds: float = 0.35
@export var fade_to_black_seconds: float = 5.0
@export var fade_from_black_seconds: float = 1.5

## Story captions: [seconds into the fall, text]. The robot's voice: terse, machine-like, calm; no goals.
const CAPTIONS := [
	[0.6, "SIGNAL LOST."],
	[5.0, "DESCENT UNCONTROLLED. UNKNOWN SOURCE BELOW."],
	[9.6, "MEMORY DAMAGED. RESOLVE INTACT."],
]
const RIDGES: Array[Texture2D] = [
	preload("res://art/background/mountains_far.png"),
	preload("res://art/background/mountains_mid.png"),
	preload("res://art/background/mountains_near.png"),
]

var _root: Control
var _tutorial: CrashTutorial
var _wake := RigWake.new()
var _sky: Control
var _caption: Label
var _horizon_tint := Color.WHITE
## 0 = high orbit → 1 = just above the ground.
var _descent := 0.0
## 0 = looking out into space → 1 = looking down at the fall sky.
var _pan := 1.0
var _craft: Node2D
var _fire_core: CPUParticles2D
var _fire_wide: CPUParticles2D
var _sparks: CPUParticles2D
var _plasma: Polygon2D
var _plasma_outer: Polygon2D
var _blackout: ColorRect
var _busy: bool = false
var _skip_requested: bool = false
## Set by force_finish — every await loop must exit promptly.
var _force_abort: bool = false
var _shake_amp: float = 0.0


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	var state := GameStateStore.get_state()
	if state != null:
		state.world_regenerated.connect(_on_world_regenerated)
	call_deferred("_play_if_needed")


func _unhandled_input(event: InputEvent) -> void:
	if not _busy or not visible:
		return
	if (
		event.is_action_pressed("action")
		or event.is_action_pressed("jump")
		or event.is_action_pressed("ui_accept")
	):
		_skip_requested = true
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not _busy or _shake_amp <= 0.0 or _root == null:
		return
	_root.position = Vector2(
		randf_range(-_shake_amp, _shake_amp),
		randf_range(-_shake_amp, _shake_amp)
	)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	## Opaque pixel sky so gameplay never shows through; bleeds past the edges so the
	## re-entry shake (up to 7 px) never uncovers the world behind it.
	_sky = Control.new()
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky.offset_left = -16.0
	_sky.offset_top = -16.0
	_sky.offset_right = 16.0
	_sky.offset_bottom = 16.0
	_sky.mouse_filter = Control.MOUSE_FILTER_STOP
	_sky.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sky.draw.connect(_draw_sky)
	_root.add_child(_sky)

	_craft = _build_craft()
	_root.add_child(_craft)

	_caption = Label.new()
	_caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_top = 72.0
	_caption.offset_left = 96.0
	_caption.offset_right = -96.0
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.add_theme_font_size_override("font_size", 24)
	_caption.add_theme_color_override("font_color", ArtPalette.tone("bone", -1))
	_caption.add_theme_color_override("font_outline_color", ArtPalette.OUTLINE)
	_caption.add_theme_constant_override("outline_size", 8)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	## Above the falling rig (z 5) so its path never hides a line.
	_caption.z_index = 10
	_root.add_child(_caption)

	var skip := DigMenuChrome.prompt_caption([{"action": "action"}, "skip"])
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	skip.offset_top = -48.0
	skip.offset_bottom = -12.0
	_root.add_child(skip)

	_tutorial = CrashTutorial.new()
	add_child(_tutorial)

	_blackout = ColorRect.new()
	_blackout.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blackout.color = Color(0, 0, 0, 0)
	_blackout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blackout.z_index = 20
	add_child(_blackout)


## Banded dusk sky, stars and ridges that rise into view as the rig comes down.
func _draw_sky() -> void:
	var size := _sky.size
	var space := ArtPalette.tone("void", 0)
	var mid := ArtPalette.tone("void", 1).lerp(ArtPalette.tone("ember", 0), _descent)
	var low := ArtPalette.tone("ember", 0).lerp(_horizon_tint, _descent)
	var bands := 32
	## While panning, the sky rises from below and open space leaves through the top.
	var rise := snappedf((1.0 - _pan) * size.y, 4.0)
	_sky.draw_rect(Rect2(Vector2.ZERO, size), space)
	for i in bands:
		var f := float(i) / float(bands - 1)
		var c := space.lerp(mid, f * 2.0) if f < 0.5 else mid.lerp(low, f * 2.0 - 1.0)
		_sky.draw_rect(Rect2(0, rise + i * size.y / float(bands), size.x, size.y / float(bands) + 1.0), c)
	for i in StarCover.FIRST_STAR:
		var rnd := StarCover.seed_point(i)
		var p := Vector2(rnd.x * size.x, fposmod(rnd.y * size.y * 0.6 - _descent * 500.0, size.y * 0.6) + rise)
		StarCover.draw_star(_sky, p, i, 1.0 - _descent)
	if _pan < 1.0:
		StarCover.paint(_sky, size, snappedf(_pan * size.y, 4.0))
	for i in RIDGES.size():
		var tex := RIDGES[i]
		var w := float(tex.get_width())
		var y := size.y - float(tex.get_height()) * _descent + float(i) * 40.0 + (1.0 - _descent) * 160.0
		var x := -snappedf(fposmod(_descent * (120.0 + 90.0 * i), w), 2.0)
		var light := 0.5 + 0.2 * i
		while x < size.x:
			_sky.draw_texture(tex, Vector2(x, snappedf(y, 2.0)), Color(_horizon_tint.darkened(1.0 - light * 0.6), 1.0))
			x += w


func _show_caption(elapsed: float) -> void:
	var text := ""
	var since := 0.0
	for entry in CAPTIONS:
		if elapsed >= float(entry[0]):
			since = elapsed - float(entry[0])
			text = str(entry[1])
	_caption.text = text
	_caption.modulate.a = clampf(since / 0.5, 0.0, 1.0)


func _build_craft() -> Node2D:
	## Shared digger sprite + re-entry fire — head toward +Y (fall), trail at -Y.
	var craft := Node2D.new()
	craft.z_index = 5

	_plasma_outer = Polygon2D.new()
	_plasma_outer.polygon = PackedVector2Array([
		Vector2(-64, -150), Vector2(64, -150), Vector2(40, 24), Vector2(0, 64), Vector2(-40, 24),
	])
	_plasma_outer.color = Color(1.0, 0.25, 0.02, 0.42)
	craft.add_child(_plasma_outer)

	_plasma = Polygon2D.new()
	_plasma.polygon = PackedVector2Array([
		Vector2(-34, -100), Vector2(34, -100), Vector2(22, 14), Vector2(0, 48), Vector2(-22, 14),
	])
	_plasma.color = Color(1.0, 0.7, 0.2, 0.55)
	craft.add_child(_plasma)

	_fire_wide = _make_fire(160, 0.85, 52.0, Color(1.0, 0.32, 0.04, 0.9))
	_fire_wide.position = Vector2(0, -44)
	_fire_wide.emission_sphere_radius = 28.0
	craft.add_child(_fire_wide)

	_fire_core = _make_fire(120, 0.55, 28.0, Color(1.0, 0.9, 0.45, 0.98))
	_fire_core.position = Vector2(0, -22)
	_fire_core.emission_sphere_radius = 14.0
	craft.add_child(_fire_core)

	_sparks = CPUParticles2D.new()
	_sparks.emitting = false
	_sparks.amount = 80
	_sparks.lifetime = 0.7
	_sparks.explosiveness = 0.05
	_sparks.randomness = 0.75
	_sparks.direction = Vector2(0.0, -1)
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 120.0
	_sparks.initial_velocity_max = 320.0
	_sparks.gravity = Vector2(0, -60)
	_sparks.scale_amount_min = 1.2
	_sparks.scale_amount_max = 3.0
	_sparks.color = Color(1.0, 0.75, 0.3, 1.0)
	_sparks.position = Vector2(0, -26)
	craft.add_child(_sparks)

	## Same digger sheet as gameplay (`DiggerLook`) — head toward +Y (fall).
	craft.add_child(DiggerLook.make_intro_body())


	return craft


func _make_fire(amount: int, lifetime: float, spread: float, color: Color) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = 0.2
	p.explosiveness = 0.02
	p.randomness = 0.55
	p.lifetime_randomness = 0.35
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 10.0
	p.direction = Vector2(0.15, -1)
	p.spread = spread
	p.gravity = Vector2(20, -280)
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 180.0
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.scale_amount_min = 2.5
	p.scale_amount_max = 7.0
	p.color = color
	return p


func _on_world_regenerated(_info: Dictionary) -> void:
	call_deferred("play")


func _play_if_needed() -> void:
	if not visible and not _busy:
		play()


func _harness_busy() -> bool:
	var h := get_tree().root.find_child("MechanicHarness", true, false)
	if h == null:
		return false
	## Harness sets tests_running while run_all is in progress.
	return bool(h.get("tests_running"))


func play() -> void:
	if _busy:
		return
	if _harness_busy():
		return
	var state := GameStateStore.get_state()
	## Build mode skips the crash cutscene (not gameplay-relevant).
	if state != null and (state.skip_crash_intro or BuildMode.enabled()):
		state.skip_crash_intro = false
		_finish_without_cutscene()
		return
	_tutorial.abort()
	_busy = true
	_skip_requested = false
	_force_abort = false
	visible = true
	_blackout.color.a = 0.0
	_root.position = Vector2.ZERO
	_shake_amp = 0.0
	_root.modulate = Color(1, 1, 1, 1)
	## Lock gameplay nodes without pausing the SceneTree (keeps tools/MCP alive).
	_set_gameplay_locked(true)

	var vp := get_viewport().get_visible_rect().size
	_craft.position = Vector2(vp.x * 0.18, -80.0)
	_craft.rotation = deg_to_rad(18.0)
	_craft.scale = Vector2(1.15, 1.15)
	_craft.visible = false
	_set_fire(false)

	## Horizon tint follows the crash biome.
	_horizon_tint = Color(0.92, 0.72, 0.45, 1.0)
	if state != null:
		match SurfaceBiomeCatalog.normalize_id(state.crash_biome_id):
			SurfaceBiomeCatalog.DESERT:
				_horizon_tint = Color(0.95, 0.78, 0.42, 1.0)
			SurfaceBiomeCatalog.TUNDRA:
				_horizon_tint = Color(0.75, 0.82, 0.9, 1.0)
			SurfaceBiomeCatalog.SWAMP:
				_horizon_tint = Color(0.4, 0.55, 0.32, 1.0)
	_descent = 0.0
	_show_caption(0.0)

	await _play_space()
	_craft.visible = true
	_set_fire(not _skip_requested and not _force_abort)

	var end_pos := Vector2(vp.x * 0.62, vp.y * 0.78)
	## Start fading while the dive is still playing (last N seconds).
	var fade_start: float = maxf(0.0, fall_seconds - fade_to_black_seconds)
	var fade_started: bool = false
	var elapsed: float = 0.0
	while elapsed < fall_seconds and not _skip_requested and not _force_abort:
		await get_tree().process_frame
		if _force_abort:
			break
		var dt := get_process_delta_time()
		elapsed += dt
		var t: float = clampf(elapsed / fall_seconds, 0.0, 1.0)
		## Ease-in: accelerates like re-entry.
		var ease_t: float = t * t
		_craft.position = Vector2(
			lerpf(vp.x * 0.18, end_pos.x, ease_t),
			lerpf(-80.0, end_pos.y, ease_t)
		)
		_craft.rotation = deg_to_rad(lerpf(12.0, 28.0, ease_t))
		_craft.scale = Vector2.ONE * lerpf(0.95, 1.45, ease_t)
		_descent = ease_t
		_sky.queue_redraw()
		_show_caption(elapsed)
		_shake_amp = lerpf(0.5, 7.0, ease_t * ease_t)
		## Grow fire envelope into a thick re-entry sheath.
		_fire_wide.amount = int(lerpf(120, 220, ease_t))
		_fire_core.amount = int(lerpf(80, 160, ease_t))
		_fire_wide.scale_amount_max = lerpf(8.0, 20.0, ease_t)
		_fire_core.scale_amount_max = lerpf(5.0, 12.0, ease_t)
		var sheath: float = lerpf(0.85, 1.55, ease_t)
		_plasma.scale = Vector2(sheath, lerpf(1.0, 1.8, ease_t))
		_plasma_outer.scale = Vector2(sheath * 1.15, lerpf(1.1, 2.1, ease_t))
		_plasma.color.a = lerpf(0.4, 0.7, ease_t)
		_plasma_outer.color.a = lerpf(0.28, 0.55, ease_t)
		_plasma.rotation = sin(elapsed * 18.0) * 0.04
		_plasma_outer.rotation = sin(elapsed * 14.0 + 1.0) * 0.05
		if not fade_started and elapsed >= fade_start:
			fade_started = true
			_blackout.color = Color(0, 0, 0, 0)
			var fade_out := create_tween()
			## Keep fading even if inventory/pause left SceneTree.paused.
			fade_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			fade_out.tween_property(_blackout, "color:a", 1.0, fade_to_black_seconds)

	if _force_abort:
		_finish_without_cutscene()
		return

	var to_black: float = fade_to_black_seconds * (0.2 if _skip_requested else 1.0)
	var from_black: float = fade_from_black_seconds * (0.35 if _skip_requested else 1.0)
	if _skip_requested:
		## Skip: quick fade over whatever is still on screen.
		_shake_amp = 0.0
		_set_fire(false)
		var skip_fade := create_tween()
		skip_fade.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		skip_fade.tween_property(_blackout, "color:a", 1.0, to_black)
		## Hard timeout — never hang if tween is killed mid-scene-change.
		var skip_deadline_msec: int = Time.get_ticks_msec() + int(maxi(0.05, to_black) * 1000.0) + 500
		while is_instance_valid(skip_fade) and skip_fade.is_running() and not _force_abort:
			if Time.get_ticks_msec() > skip_deadline_msec:
				break
			await get_tree().process_frame
		_blackout.color.a = 1.0
	else:
		## Let overlapping fade finish under the still-running dive imagery.
		## HARD CAP: previously this loop had no timeout — if the fade tween was
		## killed (regen / scene change) blackout.a stayed <1 and froze the game.
		if not fade_started:
			_blackout.color.a = 1.0
		var fade_guard := 0
		const FADE_GUARD_MAX := 360 ## ~6s at 60fps
		while _blackout.color.a < 0.999 and fade_guard < FADE_GUARD_MAX and not _force_abort:
			await get_tree().process_frame
			fade_guard += 1
		_shake_amp = 0.0
		_root.position = Vector2.ZERO
		_set_fire(false)
		_blackout.color.a = 1.0

	if _force_abort:
		_finish_without_cutscene()
		return

	_root.visible = false
	_root.modulate = Color(1, 1, 1, 1)

	## Under the black: settle the rig on the crater floor and leave it lying there.
	var player := get_tree().get_first_node_in_group("player") as CharacterBody2D
	await _land(player)
	if player != null:
		player.process_mode = Node.PROCESS_MODE_DISABLED
		_wake.lie(player)

	var fade_in := create_tween()
	fade_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade_in.tween_property(_blackout, "color:a", 0.0, from_black)
	var fade_in_deadline: int = Time.get_ticks_msec() + int(maxi(0.05, from_black) * 1000.0) + 500
	while is_instance_valid(fade_in) and fade_in.is_running() and not _force_abort:
		if Time.get_ticks_msec() > fade_in_deadline:
			break
		await get_tree().process_frame
	_blackout.color.a = 0.0

	## The rig gets up and checks itself before the player gets control, then runs its diagnostics.
	if not _force_abort:
		_skip_requested = false
		await _wake.play(player, _tutorial, func() -> bool: return _skip_requested or _force_abort)
	if not _force_abort:
		await _tutorial.wake(player)
	_set_gameplay_locked(false)
	if not _force_abort:
		_tutorial.run_steps(get_tree().current_scene.get_node_or_null("DigSystem") as DigSystem)

	visible = false
	_root.visible = true
	_busy = false
	_skip_requested = false
	_force_abort = false
	finished.emit()


func _finish_without_cutscene() -> void:
	## Continue from main menu: no re-entry, unlock gameplay immediately.
	StarCover.release(get_tree())
	visible = false
	_busy = false
	_skip_requested = false
	_force_abort = false
	if _root != null:
		_root.visible = true
		_root.position = Vector2.ZERO
		_root.modulate = Color.WHITE
	if _blackout != null:
		_blackout.color.a = 0.0
	_set_fire(false)
	_set_gameplay_locked(false)
	finished.emit()


## Emergency unlock if cutscene stalls (tween killed mid-regen/scene change, etc.).
func force_finish() -> void:
	_force_abort = true
	_tutorial.abort()
	_skip_requested = true
	_shake_amp = 0.0
	_set_fire(false)
	## a=1 breaks fade-to-black waits; play() then exits via _force_abort checks.
	if _blackout != null:
		_blackout.color.a = 1.0
	if _root != null:
		_root.visible = true
		_root.position = Vector2.ZERO
		_root.modulate = Color.WHITE
	visible = false
	_set_gameplay_locked(false)
	_busy = false
	finished.emit()


## Stars out of black, a moment of quiet, then the camera tips down. Skip or abort ends it early.
func _play_space() -> void:
	_pan = 0.0
	_sky.queue_redraw()
	## Coming from New game the cover already shows these stars: swap under it, no second fade.
	var covered := get_tree().get_first_node_in_group(StarCover.GROUP) != null
	var fade := 0.0 if covered else space_fade_seconds
	_blackout.color = Color(0, 0, 0, 0.0 if covered else 1.0)
	if covered:
		## Two frames so the world's first, slow frames stay hidden.
		for _i in 2:
			await get_tree().process_frame
		StarCover.release(get_tree())
	var total := fade + space_hold_seconds + pan_seconds
	var elapsed := 0.0
	while elapsed < total and not _skip_requested and not _force_abort:
		await get_tree().process_frame
		## Capped so a hitch while the world settles cannot jump past the sequence.
		var dt := minf(get_process_delta_time(), 0.05)
		elapsed += dt
		## The fade moves in eight hard steps to stay in the pixel style.
		if not covered:
			_blackout.color.a = 1.0 - floorf(clampf(elapsed / fade, 0.0, 1.0) * 8.0) / 8.0
		var t := clampf((elapsed - fade - space_hold_seconds) / pan_seconds, 0.0, 1.0)
		_pan = t * t * (3.0 - 2.0 * t)
		_sky.queue_redraw()
	## A skip fades out over whatever is showing, so leave the picture as it is.
	if not _skip_requested:
		_pan = 1.0
		_blackout.color.a = 0.0
		_sky.queue_redraw()


## Let the rig drop to the crater floor (physics only) and settle.
func _land(player: CharacterBody2D) -> void:
	if player == null:
		return
	player.process_mode = Node.PROCESS_MODE_INHERIT
	var deadline := Time.get_ticks_msec() + 2000
	while not _force_abort and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if player.is_on_floor():
			## Let the landing squash finish before the rig is frozen again.
			await get_tree().create_timer(0.35).timeout
			break
	player.velocity = Vector2.ZERO
	player.process_mode = Node.PROCESS_MODE_DISABLED


func _set_gameplay_locked(locked: bool) -> void:
	var mode := Node.PROCESS_MODE_DISABLED if locked else Node.PROCESS_MODE_INHERIT
	var scene := get_tree().current_scene
	if scene == null:
		return
	for path in ["Player", "DigSystem", "CorePortal"]:
		var n := scene.get_node_or_null(path)
		if n != null:
			n.process_mode = mode


func _set_fire(on: bool) -> void:
	_fire_wide.emitting = on
	_fire_core.emitting = on
	_sparks.emitting = on
