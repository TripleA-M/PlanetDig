extends Node2D
class_name PlayerJuice
## Robot game-feel: squash & stretch on the body sprite, dust puffs (jump / land / run / dig),
## a lean into movement. Player calls on_jump / on_land; dig hits arrive by signal.
## Pure presentation: no gameplay state here.

@export var sprite_path: NodePath = NodePath("../Sprite")
@export var dig_system_path: NodePath = NodePath("../../DigSystem")

const RUN_DUST_INTERVAL := 0.13
const SPRING := 18.0
static var DUST_COLOR: Color = ArtPalette.tone("bone", 2, 0.85)

var _sprite: Sprite2D
var _body: CharacterBody2D
var _scale_vel: Vector2 = Vector2.ZERO
var _scale: Vector2 = Vector2.ONE
var _run_t: float = 0.0
var _puffs: Array[Dictionary] = []
var _base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	top_level = true ## Dust stays in world space as the robot moves.
	global_transform = Transform2D.IDENTITY
	z_index = 4
	_body = get_parent() as CharacterBody2D
	_sprite = get_node_or_null(sprite_path) as Sprite2D
	if _sprite != null:
		_base_scale = _sprite.scale
	var dig := get_node_or_null(dig_system_path)
	if dig != null and dig.has_signal("dug"):
		dig.connect("dug", _on_dug)


## Upward launch: stretch tall, puff at the feet.
func on_jump(air: bool = false) -> void:
	kick(Vector2(0.78, 1.28))
	_spawn_puffs(_feet(), 4 if not air else 6, 40.0, air)


## Touchdown: squash by impact speed.
func on_land(fall_speed: float) -> void:
	var k := clampf(fall_speed / 520.0, 0.15, 1.0)
	kick(Vector2(1.0 + 0.4 * k, 1.0 - 0.35 * k))
	_spawn_puffs(_feet(), int(3 + k * 7), 30.0 + 50.0 * k, false)


func kick(s: Vector2) -> void:
	_scale = s
	_scale_vel = Vector2.ZERO


func _on_dug(_cell: Vector2i, _ore: int, _atlas: int) -> void:
	kick(Vector2(1.12, 0.9))


func _feet() -> Vector2:
	if _body == null:
		return global_position
	return _body.global_position + Vector2(0, 8)


func _process(delta: float) -> void:
	if _body == null:
		return
	## Spring the squash back to 1.
	var acc := (Vector2.ONE - _scale) * SPRING * SPRING - _scale_vel * 2.0 * SPRING * 0.55
	_scale_vel += acc * delta
	_scale += _scale_vel * delta
	if _sprite != null:
		_sprite.scale = Vector2(_base_scale.x * _scale.x, _base_scale.y * _scale.y)
		## Keep feet planted while squashing: feet sit 8 px below the sprite origin
		## (16x20 frame, offset -2 → bottom edge at +8).
		_sprite.position.y = (1.0 - _scale.y) * 8.0
		## Lean into horizontal speed.
		_sprite.rotation = lerpf(_sprite.rotation, clampf(_body.velocity.x / 1400.0, -0.12, 0.12), clampf(delta * 12.0, 0.0, 1.0))
	## Running dust.
	if _body.is_on_floor() and absf(_body.velocity.x) > 50.0:
		_run_t -= delta
		if _run_t <= 0.0:
			_run_t = RUN_DUST_INTERVAL
			var back := -signf(_body.velocity.x)
			_spawn_puffs(_feet() + Vector2(back * 4.0, 0), 1, 18.0, false, back)
	else:
		_run_t = 0.0
	## Advance puffs.
	if not _puffs.is_empty():
		var live: Array[Dictionary] = []
		for p in _puffs:
			p["t"] = float(p["t"]) - delta
			if float(p["t"]) <= 0.0:
				continue
			p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
			p["vel"] = (p["vel"] as Vector2) * (1.0 - delta * 4.0) + Vector2(0, -12.0) * delta
			live.append(p)
		_puffs = live
	queue_redraw()


func _spawn_puffs(at: Vector2, count: int, speed: float, air: bool, bias: float = 0.0) -> void:
	var mult := FXLibrary.get_fx_intensity()
	count = maxi(1, int(round(count * mult)))
	for i in count:
		var dir := Vector2(randf_range(-1.0, 1.0) + bias * 0.8, randf_range(-0.6, -0.1)).normalized()
		if air:
			dir = Vector2(randf_range(-0.6, 0.6), randf_range(0.4, 1.0)).normalized()
		var life := randf_range(0.28, 0.5)
		_puffs.append({
			"pos": at + Vector2(randf_range(-3, 3), randf_range(-1, 1)),
			"vel": dir * speed * randf_range(0.5, 1.0),
			"t": life, "life": life, "r": randf_range(1.5, 3.2),
		})


func _draw() -> void:
	for p in _puffs:
		var k := float(p["t"]) / float(p["life"])
		var col := DUST_COLOR
		col.a *= k
		var r := float(p["r"]) * (1.6 - k * 0.6)
		draw_circle(p["pos"] as Vector2, r, col)
