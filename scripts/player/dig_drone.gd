extends Node2D
## Companion drone: hovers behind the robot's shoulder and zaps the dig target when unlocked.
## Art: art/player/drone_sheet.png from tools/gen_drone_sheet.py (row 0 fly, row 1 zap).
## Beam and sparks use ArtPalette so they match the robot's cyan lights.

@export var player_path: NodePath = NodePath("..")
@export var dig_system_path: NodePath = NodePath("../../DigSystem")
@export var chip_interval: float = 0.55
@export var hover_offset: Vector2 = Vector2(-13.0, -17.0)

const SHEET_PATH := "res://art/player/drone_sheet.png"
const FRAMES := 4
const FPS := 14.0
const BEAM_LIFE := 0.12
const ZAP_LIFE := 0.22
## Emitter tip in world units, relative to the drone centre (faces right).
const EMITTER := Vector2(5.0, 4.0)

var _player: Node2D
var _dig: DigSystem
var _cooldown: float = 0.0
var _t: float = 0.0
var _face: int = 1
var _sprite: Sprite2D
var _beam_t: float = 0.0
var _beam_to: Vector2 = Vector2.ZERO
var _zap_t: float = 0.0
var _sparks: Array = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_player = get_node_or_null(player_path) as Node2D
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_sprite = Sprite2D.new()
	_sprite.name = "Body"
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tex := load(SHEET_PATH) as Texture2D
	if tex != null:
		_sprite.texture = tex
		_sprite.hframes = FRAMES
		_sprite.vframes = 2
		_sprite.scale = Vector2.ONE * 0.5 ## 2x density art (28x24 frames).
	add_child(_sprite)
	top_level = true
	var state := GameStateStore.get_state()
	if state != null:
		state.unlocks_changed.connect(_sync_visible)
		state.world_regenerated.connect(func(_i): _sync_visible())
	_sync_visible()
	if _player != null:
		global_position = _player.global_position + hover_offset


func _sync_visible() -> void:
	var state := GameStateStore.get_state()
	visible = state != null and state.has_drone


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_zap_t = maxf(_zap_t - delta, 0.0)
	var row := 1 if _zap_t > 0.0 else 0
	_sprite.frame = row * FRAMES + int(_t * FPS) % FRAMES
	_sprite.flip_h = _face < 0
	if _beam_t > 0.0:
		_beam_t = maxf(_beam_t - delta, 0.0)
	if not _sparks.is_empty():
		var live: Array = []
		for s in _sparks:
			s["t"] = float(s["t"]) - delta
			s["pos"] = s["pos"] + s["vel"] * delta
			s["vel"] = s["vel"] + Vector2(0.0, 260.0) * delta
			if float(s["t"]) > 0.0:
				live.append(s)
		_sparks = live
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not visible or _player == null:
		return
	if _dig != null and _dig.last_aim_dir.x != 0:
		_face = signi(_dig.last_aim_dir.x)
	## Hover behind the shoulder with a slow figure-eight bob, eased so it trails the robot.
	var bob := Vector2(sin(_t * 1.7) * 3.0, sin(_t * 3.4) * 2.0)
	var want := _player.global_position + Vector2(hover_offset.x * _face, hover_offset.y) + bob
	global_position = global_position.lerp(want, clampf(delta * 7.0, 0.0, 1.0)).round()
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _cooldown > 0.0 or _dig == null:
		return
	if not _dig.has_selection or not _dig.highlight_valid:
		return
	var state := GameStateStore.get_state()
	if state == null:
		return
	var target := _dig.highlighted_cell
	_dig._cooldown_left = 0.0
	if _dig.try_dig_targeted(_player.global_position, _dig.last_aim_dir):
		_zap(_dig.cell_world_center(target))
	_cooldown = chip_interval / maxf(0.5, state.dig_speed_multiplier())


func _zap(world_target: Vector2) -> void:
	_beam_to = world_target
	_beam_t = BEAM_LIFE
	_zap_t = ZAP_LIFE
	for i in 4:
		_sparks.append({
			"pos": world_target,
			"vel": Vector2(_rng.randf_range(-60.0, 60.0), _rng.randf_range(-90.0, -30.0)),
			"t": _rng.randf_range(0.15, 0.3),
		})
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("play"):
		sfx.call("play", "drone_zap", 0.1)


func _draw() -> void:
	if _beam_t > 0.0:
		var k := _beam_t / BEAM_LIFE
		var from := Vector2(EMITTER.x * _face, EMITTER.y)
		var to := _beam_to - global_position
		draw_line(from, to, ArtPalette.tone("cyan", 1, 0.5 * k), 3.0)
		draw_line(from, to, ArtPalette.tone("cyan", -1, k), 1.0)
		draw_circle(to, 2.5 * k + 1.0, ArtPalette.tone("cyan", 2, 0.8 * k))
	for s in _sparks:
		var a := clampf(float(s["t"]) / 0.3, 0.0, 1.0)
		var col := ArtPalette.tone("gold", -1, a) if a > 0.5 else ArtPalette.tone("ember", 2, a)
		draw_rect(Rect2((s["pos"] as Vector2) - global_position, Vector2.ONE), col)
