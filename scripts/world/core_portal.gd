extends Area2D
## Core Heart m2: 3 phases → prestige. Resonance charges stabilize phase-2 regen.


signal phase_changed(phase: int)
signal core_broken

@export var dig_system_path: NodePath = NodePath("../../DigSystem")
@export var auto_place_depth_fraction: float = 0.92
@export var phase_hp: int = 8
@export var weak_hits_needed: int = 3

const PHASE_SHELL := 1
const PHASE_REGEN := 2
const PHASE_WEAK := 3

var _label: Label
var _dig: DigSystem
var _hp: int = 8
var _phase: int = PHASE_SHELL
var _weak_hits: int = 0
var _broken: bool = false
var _regen_accum: float = 0.0
var _core_cell: Vector2i = Vector2i.ZERO


func _ready() -> void:
	add_to_group("core_portal")
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1
	body_entered.connect(_on_body)
	_build()
	_dig = get_node_or_null(dig_system_path) as DigSystem
	var state := GameStateStore.get_state()
	if state != null:
		state.world_regenerated.connect(func(_i): call_deferred("place_at_core"))
	call_deferred("place_at_core")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F10:
			if BuildMode.enabled():
				_force_break_debug()
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _broken:
		return
	var state := GameStateStore.get_state()
	if state == null:
		return
	if state.resonance_stable_left > 0.0:
		state.resonance_stable_left = maxf(0.0, state.resonance_stable_left - delta)
	if _phase == PHASE_REGEN and state.resonance_stable_left <= 0.0:
		_regen_accum += delta
		if _regen_accum >= 2.2:
			_regen_accum = 0.0
			_hp = mini(phase_hp, _hp + 1)
			_refresh_shell_tiles()
			_refresh_label()
	if _player_in_range() == null:
		return
	if Input.is_action_just_pressed("action"):
		## Stabilize with a resonance charge (phase 2).
		if (
			_phase == PHASE_REGEN
			and state.item_count(ItemCatalog.RESONANCE_CHARGE) > 0
			and state.resonance_stable_left <= 0.0
		):
			state.add_item(ItemCatalog.RESONANCE_CHARGE, -1)
			state.resonance_stable_left = 10.0
			_refresh_label()
			return
		_chip(1)


func _build() -> void:
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 28.0
	shape.shape = circle
	add_child(shape)

	var glow := Polygon2D.new()
	glow.polygon = PackedVector2Array([
		Vector2(-14, -10), Vector2(14, -10), Vector2(10, 14), Vector2(-10, 14)
	])
	glow.color = Color(0.95, 0.35, 0.2, 0.85)
	add_child(glow)

	_label = Label.new()
	_label.text = "CORE"
	_label.position = Vector2(-72, -32)
	_label.add_theme_font_size_override("font_size", 8)
	add_child(_label)


func place_at_core() -> void:
	_phase = PHASE_SHELL
	_hp = phase_hp
	_weak_hits = 0
	_broken = false
	_regen_accum = 0.0
	_refresh_label()
	var state := GameStateStore.get_state()
	var world := get_tree().get_first_node_in_group("tile_world")
	if state == null or world == null:
		return
	if state.has_method("clear_resonance_stable"):
		state.clear_resonance_stable()
	var w: int = state.world_width_tiles
	var h: int = state.world_height_tiles
	var x: int = w / 2
	var y: int = clampi(int(float(h) * auto_place_depth_fraction), state.surface_y_tiles + 20, h - 4)
	_core_cell = Vector2i(x, y)
	if world.has_method("get_grid"):
		var grid = world.call("get_grid")
		if grid != null and grid.has_method("erase"):
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					grid.erase(posmod(x + dx, w), clampi(y + dy, 0, h - 1))
			## Magma shell around the chamber (phase-2 regen target).
			for dy in range(-3, 4):
				for dx in range(-3, 4):
					if absi(dx) == 3 or absi(dy) == 3:
						var sx: int = posmod(x + dx, w)
						var sy: int = clampi(y + dy, 0, h - 1)
						if grid.get_atlas(sx, sy) != WorldTiles.AIR:
							grid.set_atlas(sx, sy, WorldTiles.MAGMA_ROCK)
		if world.has_method("ensure_visible"):
			world.call("ensure_visible", Vector2i(x, y))
	global_position = Vector2((x + 0.5) * GameStateStore.TILE_SIZE, (y + 0.5) * GameStateStore.TILE_SIZE)
	phase_changed.emit(_phase)


func _on_body(body: Node2D) -> void:
	if body.is_in_group("player") and not _broken:
		_refresh_label()


func _player_in_range() -> Node2D:
	var players := get_tree().get_nodes_in_group("player")
	for p in players:
		if p is Node2D and global_position.distance_to((p as Node2D).global_position) <= 40.0:
			return p as Node2D
	return null


func _chip(amount: int) -> void:
	if _broken:
		return
	match _phase:
		PHASE_SHELL:
			_hp = maxi(0, _hp - amount)
			_refresh_label()
			FXLibrary.core_damage_feedback(self, _hp <= 0)
			if _hp <= 0:
				_enter_phase(PHASE_REGEN)
		PHASE_REGEN:
			var state := GameStateStore.get_state()
			var dmg := amount
			if state != null and state.resonance_stable_left <= 0.0:
				## Unstable: half damage (min 1 every other hit via accum — keep 1).
				dmg = maxi(1, int(ceil(float(amount) * 0.5)))
			_hp = maxi(0, _hp - dmg)
			_refresh_label()
			FXLibrary.core_damage_feedback(self, _hp <= 0)
			if _hp <= 0:
				_enter_phase(PHASE_WEAK)
		PHASE_WEAK:
			_weak_hits += amount
			_refresh_label()
			FXLibrary.core_damage_feedback(self, _weak_hits >= weak_hits_needed)
			if _weak_hits >= weak_hits_needed:
				_break_core()


func _enter_phase(phase: int) -> void:
	_phase = phase
	_regen_accum = 0.0
	if phase == PHASE_REGEN:
		_hp = phase_hp
		_refresh_shell_tiles()
	elif phase == PHASE_WEAK:
		_hp = 0
		_weak_hits = 0
	_refresh_label()
	phase_changed.emit(_phase)


func _refresh_shell_tiles() -> void:
	var state := GameStateStore.get_state()
	var world := get_tree().get_first_node_in_group("tile_world")
	if state == null or world == null or not world.has_method("get_grid"):
		return
	var grid = world.call("get_grid")
	if grid == null or not grid.has_method("set_atlas"):
		return
	var w: int = state.world_width_tiles
	var h: int = state.world_height_tiles
	var x: int = _core_cell.x
	var y: int = _core_cell.y
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			if absi(dx) == 3 or absi(dy) == 3:
				var sx: int = posmod(x + dx, w)
				var sy: int = clampi(y + dy, 0, h - 1)
				grid.set_atlas(sx, sy, WorldTiles.MAGMA_ROCK)


func _force_break_debug() -> void:
	_phase = PHASE_WEAK
	_weak_hits = weak_hits_needed
	_break_core()


func _break_core() -> void:
	if _broken:
		return
	_broken = true
	_refresh_label()
	## Phase 7: heavy shake + flash before prestige sequence.
	FXLibrary.rebirth_impact_feedback(self, null)
	var state := GameStateStore.get_state()
	if state != null and state.has_method("grant_core_break_rewards"):
		state.grant_core_break_rewards()
	core_broken.emit()
	_open_rebirth()


func _refresh_label() -> void:
	if _label == null:
		return
	if _broken:
		_label.text = "CORE — broken"
		return
	var state := GameStateStore.get_state()
	var stable := state != null and state.resonance_stable_left > 0.0
	## Pips, not numbers.
	match _phase:
		PHASE_SHELL:
			_label.text = "CORE  " + _pips(_hp, phase_hp)
		PHASE_REGEN:
			_label.text = "CORE  " + _pips(_hp, phase_hp) + ("  STABLE" if stable else "  UNSTABLE")
		PHASE_WEAK:
			_label.text = "CORE  " + _pips(weak_hits_needed - _weak_hits, weak_hits_needed)
	if BuildMode.enabled() and not _broken:
		_label.text += " · F10"


static func _pips(left: int, total: int) -> String:
	var n := 8
	var on := clampi(int(ceil(float(left) / float(maxi(total, 1)) * n)), 0, n)
	return "[" + "|".repeat(on) + ".".repeat(n - on) + "]"


func _open_rebirth() -> void:
	var screens := get_tree().get_first_node_in_group("on_demand") as OnDemand
	if screens != null:
		screens.ensure(&"PrestigeSequence").call("begin")
