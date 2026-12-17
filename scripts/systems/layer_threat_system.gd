extends Node
class_name LayerThreatSystem
## Owns GameState.active_threats: builds exposure while the rig is in a dangerous layer
## (LayerThreatCatalog) and marks the threat active once exposure is full.
## Health, HUD warnings and dig/move speed read active_threats.

signal threat_changed(kind: String, exposure: float, active: bool)

@export var player_path: NodePath = NodePath("../Player")
@export var dig_system_path: NodePath = NodePath("../DigSystem")

var _player: Node2D
## kind -> exposure 0..1
var _exposure: Dictionary = {}
var _last_kind: String = ""
var _last_active: bool = false


func _ready() -> void:
	add_to_group("layer_threats")
	_player = get_node_or_null(player_path) as Node2D
	var state := GameStateStore.get_state()
	if state != null:
		state.world_regenerated.connect(func(_i) -> void: reset())


func reset() -> void:
	_exposure.clear()
	var state := GameStateStore.get_state()
	if state != null:
		state.active_threats = PackedStringArray()


## Current exposure of a threat kind (0..1).
func exposure(kind: String) -> float:
	return float(_exposure.get(kind, 0.0))


## The kind the rig stands in right now ("" = safe).
func current_kind() -> String:
	return _last_kind


func _process(delta: float) -> void:
	var state := GameStateStore.get_state()
	if state == null or get_tree().paused:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_node_or_null(player_path) as Node2D
		if _player == null:
			return
	var dig := get_node_or_null(dig_system_path) as DigSystem
	if dig == null:
		return
	var cell_y := dig.cell_at_world(_player.global_position).y
	var kind := LayerThreatCatalog.kind_at(cell_y, state.surface_y_tiles, state.world_height_tiles)
	if kind != "" and LayerThreatCatalog.is_protected(state, kind):
		kind = ""
	var rise := delta / LayerThreatCatalog.BUILDUP_SEC
	for k in LayerThreatCatalog.ALL:
		var e := float(_exposure.get(k, 0.0))
		e = e + rise if k == kind else e - rise * LayerThreatCatalog.DECAY_MULT
		_exposure[k] = clampf(e, 0.0, 1.0)
	var active := PackedStringArray()
	for k in _exposure.keys():
		## Starts hurting when full; keeps hurting until exposure drains back to zero.
		var e := float(_exposure[k])
		if e >= 1.0 or (e > 0.0 and state.active_threats.has(str(k))):
			active.append(str(k))
	if active != state.active_threats:
		state.active_threats = active
	var now_active := kind != "" and active.has(kind)
	if kind != _last_kind or now_active != _last_active:
		_last_kind = kind
		_last_active = now_active
		threat_changed.emit(kind, exposure(kind), now_active)
