extends Node
## Blast Digging: spend a blast charge (B) to clear a 3x3 dig radius at aim.

signal blasted(center: Vector2i, destroyed: int)

@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var player_path: NodePath = NodePath("../Player")
@export var cooldown: float = 0.85

var _dig: DigSystem
var _player: Node2D
var _cooldown_left: float = 0.0


func _ready() -> void:
	add_to_group("blast_system")
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_player = get_node_or_null(player_path) as Node2D


func _process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(0.0, _cooldown_left - delta)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if not event is InputEventKey:
		return
	var ek := event as InputEventKey
	if not ek.pressed or ek.echo:
		return
	if ek.keycode != KEY_B:
		return
	var st := GameStateStore.get_state()
	if st != null and st.at_surface:
		return ## On the surface B belongs to the incinerator (DepotSystem).
	if try_blast():
		get_viewport().set_input_as_handled()


func try_blast() -> bool:
	if _cooldown_left > 0.0:
		return false
	var state := GameStateStore.get_state()
	if state == null or not state.has_unlock(WorldUnlockCatalog.DIG_BLAST):
		return false
	if state.item_count(ItemCatalog.BLAST_CHARGE) < 1:
		return false
	if _dig == null:
		_dig = get_node_or_null(dig_system_path) as DigSystem
	if _dig == null:
		return false
	var center := _blast_center()
	if center.x <= -9000:
		return false
	if not state.spend_items({ItemCatalog.BLAST_CHARGE: 1}):
		return false
	var n := _dig.try_blast_radius(center, 1)
	_cooldown_left = cooldown
	state.request_save("blast", false)
	blasted.emit(center, n)
	return true


func _blast_center() -> Vector2i:
	if _dig != null and _dig.has_selection and _dig.highlight_valid:
		return _dig.selected_cell
	if _player == null:
		_player = get_node_or_null(player_path) as Node2D
	if _player == null or _dig == null:
		return Vector2i(-9999, -9999)
	var facing := Vector2.RIGHT
	if _player.get("facing") != null:
		facing = _player.facing as Vector2
	return _dig.facing_cell_from(_player.global_position, facing)
