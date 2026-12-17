extends Node
class_name RobotAnimator
## Picks the robot sprite-sheet frame from the player's state each frame.
## Sheet: art/player/robot_sheet.png (tools/gen_robot_sheet.py), 32x40 frames (2x density, sprite scale 0.5), one row per anim.
## Facing is handled by the player (Sprite.flip_h); squash/stretch by PlayerJuice.

## name -> [row, frame_count, fps, loops]. Rows must match tools/gen_robot_sheet.py.
const ANIMS := {
	"idle": [0, 4, 3.0, true],
	"run": [1, 6, 12.0, true],
	"jump": [2, 2, 10.0, true],
	"fall": [3, 2, 8.0, true],
	"dig": [4, 4, 14.0, false],
	"dig_down": [5, 2, 10.0, false],
	"dig_up": [6, 2, 10.0, false],
	"hurt": [7, 2, 12.0, true],
	## Never picked here: RigWake sets these frames while the player is held.
	"wake": [8, 6, 1.0, false],
}
const COLS := 6
const RUN_SPEED_MIN := 12.0
## How long a dig hit / hurt keeps its pose before movement anims resume.
const DIG_HOLD := 0.22
const HURT_HOLD := 0.3
## Climate ticks are small; only real hits flinch the robot.
const HURT_MIN_DAMAGE := 3.0

@export var player_path: NodePath = NodePath("..")
@export var sprite_path: NodePath = NodePath("../Sprite")
@export var dig_system_path: NodePath = NodePath("../../DigSystem")

var _player: CharacterBody2D
var _sprite: Sprite2D
var _dig: DigSystem
var _anim: String = "idle"
var _t: float = 0.0
var _dig_t: float = 0.0
var _dig_anim: String = "dig"
var _hurt_t: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as CharacterBody2D
	_sprite = get_node_or_null(sprite_path) as Sprite2D
	_dig = get_node_or_null(dig_system_path) as DigSystem
	if _sprite != null:
		_sprite.hframes = COLS
		_sprite.vframes = ANIMS.size()
	if _dig != null:
		_dig.chipped.connect(func(c: Vector2i, _r: int, _m: int, _a: int) -> void: _on_dig(c))
		_dig.dug.connect(func(c: Vector2i, _o: int, _a: int) -> void: _on_dig(c))
	var st := GameStateStore.get_state()
	if st != null:
		st.player_hurt.connect(_on_hurt)


func _on_dig(cell: Vector2i) -> void:
	if _player == null or _dig == null:
		return
	var here := _dig.cell_at_world(_player.global_position)
	var d := cell - here
	if d.y > 0 and d.x == 0:
		_dig_anim = "dig_down"
	elif d.y < 0 and d.x == 0:
		_dig_anim = "dig_up"
	else:
		_dig_anim = "dig"
	_dig_t = DIG_HOLD
	_play(_dig_anim, true)


func _on_hurt(amount: float, _source: String) -> void:
	if amount >= HURT_MIN_DAMAGE:
		_hurt_t = HURT_HOLD


func _pick() -> String:
	if _hurt_t > 0.0:
		return "hurt"
	if _dig_t > 0.0:
		return _dig_anim
	if not _player.is_on_floor():
		return "jump" if _player.velocity.y < 0.0 else "fall"
	if absf(_player.velocity.x) > RUN_SPEED_MIN:
		return "run"
	return "idle"


func _play(anim: String, restart: bool = false) -> void:
	if anim != _anim or restart:
		_anim = anim
		_t = 0.0


func _process(delta: float) -> void:
	if _player == null or _sprite == null:
		return
	_dig_t = maxf(_dig_t - delta, 0.0)
	_hurt_t = maxf(_hurt_t - delta, 0.0)
	_play(_pick())
	var spec: Array = ANIMS[_anim]
	var fps: float = spec[2]
	if _anim == "run":
		fps *= clampf(absf(_player.velocity.x) / 120.0, 0.6, 1.4)
	_t += delta * fps
	var n: int = spec[1]
	var f := int(_t)
	f = f % n if bool(spec[3]) else mini(f, n - 1)
	var row: int = spec[0]
	if _anim == "idle":
		## Standing still while aiming straight up / down: move the visor that way.
		var look := _aim_vertical()
		if look != 0:
			row = ANIMS["dig_up" if look < 0 else "dig_down"][0]
			f = 0
	_sprite.frame = row * COLS + f


## -1 / 1 when the selected cell is directly above / below the robot, else 0.
func _aim_vertical() -> int:
	if _dig == null or not _dig.has_selection:
		return 0
	var d := _dig.selected_cell - _dig.cell_at_world(_player.global_position)
	return signi(d.y) if d.x == 0 else 0


func current_anim() -> String:
	return _anim
