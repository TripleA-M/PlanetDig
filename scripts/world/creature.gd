extends Node2D
class_name Creature
## One underground creature: movement + animation for its kind (CreatureCatalog).
## Spawning, contact damage, drill hits and drops are CreatureSystem's job.

const SHEET := preload("res://art/creatures/creature_sheet.png")
const FRAMES := 4
const ROWS := 3
const ANIM_FPS := 8.0
const GRAVITY := 600.0

var kind: String = ""
var hp: int = 1
var velocity: Vector2 = Vector2.ZERO
## Seconds left before it may touch the rig again (backs off after a hit).
var contact_cd: float = 0.0
var hit_flash: float = 0.0
var _sys: Node
var _sprite: Sprite2D
var _anim: float = 0.0
var _dir: float = 1.0
var _wander: Vector2 = Vector2.ZERO
var _wander_t: float = 0.0
var _buried: bool = false
var _dust_t: float = 0.0


func setup(p_kind: String, system: Node, lit_material: Material) -> void:
	kind = p_kind
	_sys = system
	hp = int(CreatureCatalog.def(kind).get("hp", 1))
	z_index = 4
	_sprite = Sprite2D.new()
	_sprite.texture = SHEET
	_sprite.hframes = FRAMES
	_sprite.vframes = ROWS
	_sprite.scale = Vector2(0.5, 0.5)
	_sprite.material = lit_material
	_sprite.frame = int(CreatureCatalog.def(kind).get("row", 0)) * FRAMES
	add_child(_sprite)
	_dir = -1.0 if randf() < 0.5 else 1.0


func speed() -> float:
	return float(CreatureCatalog.def(kind).get("speed", 30.0))


func sense_px() -> float:
	return float(CreatureCatalog.def(kind).get("sense", 8.0)) * float(GameStateStore.TILE_SIZE)


func is_buried() -> bool:
	return _buried


func tick(delta: float, target: Vector2) -> void:
	contact_cd = maxf(contact_cd - delta, 0.0)
	hit_flash = maxf(hit_flash - delta, 0.0)
	var to_target := target - global_position
	var chasing := to_target.length() <= sense_px() and contact_cd <= 0.0
	match kind:
		CreatureCatalog.BORER:
			_tick_borer(delta, to_target, chasing)
		CreatureCatalog.MITE:
			_tick_mite(delta, to_target, chasing)
		_:
			_tick_flitter(delta, to_target, chasing)
	_anim += delta * ANIM_FPS * (1.6 if chasing else 1.0)
	var row := int(CreatureCatalog.def(kind).get("row", 0))
	_sprite.frame = row * FRAMES + int(_anim) % FRAMES
	if absf(velocity.x) > 1.0:
		_sprite.flip_h = velocity.x < 0.0
	_sprite.modulate = Color(3.0, 3.0, 3.0) if hit_flash > 0.0 else Color.WHITE
	queue_redraw()


## Borer: swims straight through rock; only visible where it breaks into open air.
func _tick_borer(delta: float, to_target: Vector2, chasing: bool) -> void:
	var want := to_target.normalized() if chasing else _wander_dir(delta)
	velocity = velocity.lerp(want * speed() * (1.5 if chasing else 0.6), clampf(delta * 2.0, 0.0, 1.0))
	## Back off after biting.
	if contact_cd > 0.0:
		velocity = velocity.lerp(-to_target.normalized() * speed(), clampf(delta * 4.0, 0.0, 1.0))
	global_position += velocity * delta
	_buried = bool(_sys.call("solid_at", global_position))
	_sprite.visible = not _buried
	_dust_t += delta


## Mite: walks floors with gravity; turns at walls and ledges unless chasing on its level.
func _tick_mite(delta: float, to_target: Vector2, chasing: bool) -> void:
	var t := float(GameStateStore.TILE_SIZE)
	var on_floor := bool(_sys.call("solid_at", global_position + Vector2(0, 5)))
	if on_floor:
		velocity.y = 0.0
	else:
		velocity.y = minf(velocity.y + GRAVITY * delta, 300.0)
	if chasing and absf(to_target.y) < t * 1.5:
		_dir = signf(to_target.x) if absf(to_target.x) > 2.0 else _dir
	var ahead := global_position + Vector2(_dir * 7.0, 0)
	var wall := bool(_sys.call("solid_at", ahead + Vector2(0, -2)))
	var ledge := on_floor and not bool(_sys.call("solid_at", ahead + Vector2(0, 9)))
	if wall or (ledge and not chasing):
		_dir = -_dir
	if contact_cd > 0.0:
		velocity.x = -signf(to_target.x) * speed()
	else:
		velocity.x = _dir * speed() * (1.7 if chasing else 1.0)
	var next := global_position + velocity * delta
	if bool(_sys.call("solid_at", next + Vector2(signf(velocity.x) * 6.0, -2))):
		next.x = global_position.x
	if velocity.y > 0.0 and bool(_sys.call("solid_at", next + Vector2(0, 5))):
		next.y = global_position.y
		velocity.y = 0.0
	global_position = next


## Flitter: erratic flight, dives at the rig; bounces off rock.
func _tick_flitter(delta: float, to_target: Vector2, chasing: bool) -> void:
	var want := to_target.normalized() if chasing else _wander_dir(delta)
	if contact_cd > 0.0:
		want = -to_target.normalized() + Vector2(0, -0.6)
	want += Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6))
	velocity = velocity.lerp(want.normalized() * speed() * (1.4 if chasing else 0.8), clampf(delta * 3.0, 0.0, 1.0))
	var next := global_position + velocity * delta
	if bool(_sys.call("solid_at", Vector2(next.x, global_position.y))):
		velocity.x = -velocity.x
		next.x = global_position.x
	if bool(_sys.call("solid_at", Vector2(global_position.x, next.y))):
		velocity.y = -velocity.y
		next.y = global_position.y
	global_position = next


func _wander_dir(delta: float) -> Vector2:
	_wander_t -= delta
	if _wander_t <= 0.0:
		_wander_t = randf_range(1.0, 2.5)
		var a := randf() * TAU
		_wander = Vector2(cos(a), sin(a) * 0.6)
	return _wander


## Buried borer: rock dust ripples where it moves (the only warning before it breaks out).
func _draw() -> void:
	if kind != CreatureCatalog.BORER or not _buried:
		return
	var col := Color(ArtPalette.light("bone"), 0.55)
	for k in 5:
		var a := _dust_t * 5.0 + float(k) * 1.26
		var p := (Vector2(cos(a), sin(a)) * (3.0 + float(k % 3))).round()
		draw_rect(Rect2(p, Vector2.ONE), col, true)
