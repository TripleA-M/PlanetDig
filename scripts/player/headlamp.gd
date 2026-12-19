@tool
extends LitSpotLight2D
## Helmet lamp: a soft cone that swings toward the dig target, or the way the robot faces.
## Faint in daylight, strong underground and at night. Pure presentation.
## @tool only so Lit's base light previews in the editor; the aiming runs in the game alone.

@export var player_path: NodePath = NodePath("..")
@export var dig_system_path: NodePath = NodePath("../../DigSystem")
@export var day_energy: float = 0.2
@export var dark_energy: float = 1.8
@export var turn_speed: float = 14.0
## Head position, and how far ahead of it the beam starts so it does not wash out the robot.
@export var head_offset: Vector2 = Vector2(0.0, -6.0)
@export var reach_start: float = 8.0

var _player: CharacterBody2D
var _dig: DigSystem


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(false)
		return
	_player = get_node_or_null(player_path) as CharacterBody2D
	_dig = get_node_or_null(dig_system_path) as DigSystem


func _process(delta: float) -> void:
	if _player == null:
		return
	var aim: Vector2 = _player.get("facing")
	if _dig != null and _dig.has_selection:
		aim = _dig.cell_world_center(_dig.selected_cell) - global_position
	rotation = lerp_angle(rotation, aim.angle(), clampf(delta * turn_speed, 0.0, 1.0))
	position = head_offset + Vector2.from_angle(rotation) * reach_start
	energy = lerpf(day_energy, dark_energy, _darkness())


func _darkness() -> float:
	var st := GameStateStore.get_state()
	if st == null:
		return 1.0
	var surface := st.local_surface_y_at(int(floor(_player.global_position.x / GameStateStore.TILE_SIZE)))
	var under := VisionCatalog.underground_depth_factor(_player.global_position.y, surface, GameStateStore.TILE_SIZE)
	return maxf(under, VisionCatalog.night_factor(st.day_phase))
