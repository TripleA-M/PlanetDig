extends CharacterBody2D
## Robot digger: WASD, 8-way arrow aim (nearest diggable), Space = action.

@export var move_speed: float = 120.0
@export var jump_velocity: float = -260.0
@export var gravity: float = 900.0
@export var fast_fall_mult: float = 1.65
@export var dig_system_path: NodePath

var facing: Vector2 = Vector2.RIGHT
var _dig: DigSystem
## Space held after a dig press keeps digging (repeat rate = dig cooldown).
var _dig_hold_active: bool = false

## Jump feel: coyote time, input buffer, short hop on early release.
const COYOTE_TIME := 0.1
const JUMP_BUFFER := 0.12
const JUMP_CUT := 0.5
var _coyote_t: float = 0.0
var _buffer_t: float = 0.0
var _was_on_floor: bool = true
var _step_dist: float = 0.0
const STEP_PX := 22.0
var _fall_speed: float = 0.0
var _juice: PlayerJuice
var _air_jumps_left: int = 0
const AIR_JUMP_MULT := 0.88
## Fall speed cap (px/s): keeps the body slower than terrain streaming and collision building.
const MAX_FALL_SPEED := 520.0

## Emitted on touchdown with the downward speed at impact (fall damage, FX).
signal landed(fall_speed: float)
signal jumped(air: bool)
## One footfall while walking on the ground (SfxDirector).
signal stepped
## Action held this frame: the drill is out, pointing `dir` (creatures in reach get hit).
signal drilling(dir: Vector2)


func _ready() -> void:
	add_to_group("player")
	if dig_system_path != NodePath(""):
		_dig = get_node_or_null(dig_system_path) as DigSystem
	if _dig == null:
		_dig = get_node_or_null("../DigSystem") as DigSystem
	if _dig != null and not _dig.dug.is_connected(_on_dig_signal):
		_dig.dug.connect(_on_dig_signal)
	_juice = get_node_or_null("Juice") as PlayerJuice


func _physics_process(delta: float) -> void:
	var g: float = gravity
	if not is_on_floor() and Input.is_action_pressed("move_down"):
		g *= fast_fall_mult
	if not is_on_floor():
		velocity.y = minf(velocity.y + g * delta, MAX_FALL_SPEED)
	FXLibrary.hit_stop_watchdog()

	var speed_m := 1.0
	var st := GameStateStore.get_state()
	if st != null:
		speed_m = st.move_speed_multiplier()
	var axis := Input.get_axis("move_left", "move_right")
	if absf(axis) > 0.1:
		facing = Vector2.RIGHT if axis > 0.0 else Vector2.LEFT
		velocity.x = axis * move_speed * speed_m
		_set_flip(facing.x < 0.0)
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed * speed_m)

	_update_jump(delta)

	if _dig != null:
		var aim := _read_aim_dir()
		_handle_cursor(aim)
		if aim == Vector2i.ZERO:
			_dig.refresh_selection(global_position)
		if _dig.has_selection:
			var toward := _dig.cell_world_center(_dig.selected_cell) - global_position
			if absf(toward.x) > 2.0:
				facing = Vector2.RIGHT if toward.x > 0.0 else Vector2.LEFT
				_set_flip(facing.x < 0.0)
		if Input.is_action_just_pressed("action"):
			_dig_hold_active = true
			_dig.try_dig_targeted(global_position, aim)
		elif _dig_hold_active and Input.is_action_pressed("action"):
			_dig.try_dig_targeted(global_position, aim)
		else:
			_dig_hold_active = false
		if _dig_hold_active:
			drilling.emit(Vector2(aim).normalized() if aim != Vector2i.ZERO else facing)

	move_and_slide()
	_after_move()


func _update_jump(delta: float) -> void:
	if is_on_floor():
		_coyote_t = COYOTE_TIME
	else:
		_coyote_t = maxf(_coyote_t - delta, 0.0)
	if Input.is_action_just_pressed("jump"):
		_buffer_t = JUMP_BUFFER
	else:
		_buffer_t = maxf(_buffer_t - delta, 0.0)
	if is_on_floor():
		_air_jumps_left = _max_air_jumps()
	if _buffer_t > 0.0 and _coyote_t > 0.0:
		velocity.y = jump_velocity
		_buffer_t = 0.0
		_coyote_t = 0.0
		if _juice != null:
			_juice.on_jump(false)
		jumped.emit(false)
	elif _buffer_t > 0.0 and _air_jumps_left > 0 and not is_on_floor():
		## Jump Jets: one boost in the air.
		_air_jumps_left -= 1
		velocity.y = jump_velocity * AIR_JUMP_MULT
		_buffer_t = 0.0
		if _juice != null:
			_juice.on_jump(true)
		jumped.emit(true)
	## Release W early → shorter hop.
	if Input.is_action_just_released("jump") and velocity.y < 0.0:
		velocity.y *= JUMP_CUT


func _max_air_jumps() -> int:
	var st := GameStateStore.get_state()
	if st != null and st.item_count(ItemCatalog.JUMP_JETS) > 0:
		return 1
	return 0


func _after_move() -> void:
	var on_floor := is_on_floor()
	if not on_floor:
		_fall_speed = maxf(_fall_speed, velocity.y)
	elif not _was_on_floor:
		if _fall_speed > 60.0:
			if _juice != null:
				_juice.on_land(_fall_speed)
			landed.emit(_fall_speed)
		_fall_speed = 0.0
	else:
		_fall_speed = 0.0
	if on_floor and absf(velocity.x) > 20.0:
		_step_dist += absf(velocity.x) * get_physics_process_delta_time()
		if _step_dist >= STEP_PX:
			_step_dist = 0.0
			stepped.emit()
	else:
		_step_dist = STEP_PX * 0.5
	_was_on_floor = on_floor


func _read_aim_dir() -> Vector2i:
	var x: int = 0
	var y: int = 0
	if Input.is_action_pressed("cursor_left"):
		x -= 1
	if Input.is_action_pressed("cursor_right"):
		x += 1
	if Input.is_action_pressed("cursor_up"):
		y -= 1
	if Input.is_action_pressed("cursor_down"):
		y += 1
	return Vector2i(x, y)


func _handle_cursor(aim: Vector2i) -> void:
	if aim == Vector2i.ZERO:
		return
	## Arrow press/hold locks onto the closest diggable in that 8-way direction.
	_dig.hold_aim(global_position, aim)


func _set_flip(flip: bool) -> void:
	if has_node("Sprite"):
		($Sprite as Sprite2D).flip_h = flip


func _on_dig_signal(_cell: Vector2i, _ore: int, atlas_x: int) -> void:
	_play_dig_fx(atlas_x)


func _play_dig_fx(atlas_x: int) -> void:
	## Phase 7: camera nudge + DigParticles via FXLibrary (no hardcode beyond call).
	var particles := get_node_or_null("DigParticles") as GPUParticles2D
	FXLibrary.dig_break_player_fx(self, particles, atlas_x)
