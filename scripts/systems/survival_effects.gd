extends Node
class_name SurvivalEffects
## Ticks ration dig buff + temporary flare light on the player.

@export var player_path: NodePath = NodePath("../Player")

var _player: Node2D
var _flare: Node2D


func _ready() -> void:
	add_to_group("survival_effects")
	_player = get_node_or_null(player_path) as Node2D
	var state := GameStateStore.get_state()
	if state != null:
		state.world_regenerated.connect(_on_world_regenerated)


func _process(delta: float) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	state.tick_buffs(delta)
	## Lamp skills: keep a dim dig light even without a flare.
	var lamp_on := state.skill_flare_bonus > 0.0
	if (
		state.ration_buff_left <= 0.0
		and state.flare_left <= 0.0
		and not lamp_on
	):
		_ensure_flare(false)
		return
	if state.ration_buff_left > 0.0:
		state.ration_buff_left = maxf(0.0, state.ration_buff_left - delta)
	if state.flare_left > 0.0:
		state.flare_left = maxf(0.0, state.flare_left - delta)
		_ensure_flare(true)
	elif lamp_on:
		_ensure_lamp_idle(true)
	else:
		_ensure_flare(false)


func _on_world_regenerated(_info: Dictionary) -> void:
	var state := GameStateStore.get_state()
	if state != null:
		state.clear_survival_inventory()
	_ensure_flare(false)


func _ensure_flare(on: bool) -> void:
	if _player == null:
		_player = get_node_or_null(player_path) as Node2D
	if _player == null:
		return
	if on:
		if _flare == null or not is_instance_valid(_flare):
			_flare = _make_flare_light()
			_player.add_child(_flare)
		_apply_light_params(true)
		if "enabled" in _flare:
			_flare.set("enabled", true)
		_flare.visible = true
	elif _flare != null and is_instance_valid(_flare):
		if "enabled" in _flare:
			_flare.set("enabled", false)
		_flare.visible = false


func _ensure_lamp_idle(on: bool) -> void:
	if _player == null:
		_player = get_node_or_null(player_path) as Node2D
	if _player == null:
		return
	if on:
		if _flare == null or not is_instance_valid(_flare):
			_flare = _make_flare_light()
			_player.add_child(_flare)
		_apply_light_params(false)
		if "enabled" in _flare:
			_flare.set("enabled", true)
		_flare.visible = true
	else:
		_ensure_flare(false)


func _apply_light_params(bright_flare: bool) -> void:
	if _flare == null:
		return
	var state := GameStateStore.get_state()
	var bonus := 0.0
	if state != null:
		bonus = state.skill_flare_bonus
	if bright_flare:
		if "color" in _flare:
			_flare.set("color", Color(1.0, 0.55, 0.25, 1.0))
		if "energy" in _flare:
			_flare.set("energy", 1.6 + mini(bonus, 10.0) * 0.04)
		if "range" in _flare:
			_flare.set("range", 200.0 + bonus * 8.0)
	else:
		if "color" in _flare:
			_flare.set("color", Color(0.85, 0.7, 0.45, 1.0))
		if "energy" in _flare:
			_flare.set("energy", 0.55 + mini(bonus, 10.0) * 0.05)
		if "range" in _flare:
			_flare.set("range", 90.0 + bonus * 10.0)


func _make_flare_light() -> Node2D:
	var light: Node2D
	var script := load("res://addons/lit/nodes/lit_point_light_2d.gd") as Script
	if script != null:
		light = script.new() as Node2D
	else:
		light = Node2D.new()
	light.name = "FlareLight"
	if "lit_version" in light:
		light.set("lit_version", "1.1.6")
	if "color" in light:
		light.set("color", Color(1.0, 0.55, 0.25, 1.0))
	if "energy" in light:
		light.set("energy", 1.6)
	if "range" in light:
		light.set("range", 200.0)
	return light


func has_active_flare() -> bool:
	var state := GameStateStore.get_state()
	return state != null and state.flare_left > 0.0 and _flare != null and is_instance_valid(_flare) and bool(_flare.get("enabled"))
