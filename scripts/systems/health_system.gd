extends Node
class_name HealthSystem
## Hull damage rules: falls, layer threats (GameState.active_threats); regen; death → respawn.
## State (hp) lives in GameState; tuning in HealthCatalog; visuals in VitalsHud / DeathScreen.

signal respawning(lost: Dictionary)
signal respawned
signal crash_site_changed(inside: bool)

@export var player_path: NodePath = NodePath("../Player")
@export var world_path: NodePath = NodePath("../World")
@export var dig_system_path: NodePath = NodePath("../DigSystem")
## Crash cutscene: no damage while it plays, plus grace after it ends.
@export var crash_intro_path: NodePath = NodePath("../CrashIntro")

var _player: CharacterBody2D
var _grace: float = HealthCatalog.GRACE_SECONDS
var _since_hurt: float = 99.0
var _dot_acc: Dictionary = {}
var _dot_tick: float = 0.0
var _dead: bool = false
var _at_crash_site: bool = false
var _crash_intro: CanvasLayer
var _sprite: Sprite2D

## Build mode cheat (Shift+F4): no damage from any source. Not saved.
static var god_mode: bool = false


func _ready() -> void:
	add_to_group("health_system")
	_player = get_node_or_null(player_path) as CharacterBody2D
	if _player != null:
		_sprite = _player.get_node_or_null("Sprite") as Sprite2D
	if _player != null and _player.has_signal("landed"):
		_player.connect("landed", _on_landed)
	var st := GameStateStore.get_state()
	if st != null:
		st.player_died.connect(_on_died)
		st.world_regenerated.connect(func(_i: Dictionary) -> void: _grace = HealthCatalog.GRACE_SECONDS)
		if st.hp <= 0.0:
			st.restore_full_hp()
	_crash_intro = get_node_or_null(crash_intro_path) as CanvasLayer
	if _crash_intro != null and _crash_intro.has_signal("finished"):
		_crash_intro.connect("finished", func() -> void: grant_grace())


func is_dead() -> bool:
	return _dead


## Short invulnerability (teleports, respawn).
func grant_grace(seconds: float = HealthCatalog.GRACE_SECONDS) -> void:
	_grace = maxf(_grace, seconds)


func _on_landed(fall_speed: float) -> void:
	if _grace > 0.0 or _dead:
		return
	var st := GameStateStore.get_state()
	var resist := clampf(RigModCatalog.stat(st, RigModCatalog.FALL_RESIST), -1.0, 1.0)
	var dmg := roundf(HealthCatalog.fall_damage(fall_speed) * (1.0 - resist))
	if dmg > 0.0:
		_hurt(dmg, "fall")
		FXLibrary.camera_nudge(self, clampf(dmg / 20.0, 0.6, 2.5))


func _process(delta: float) -> void:
	var st := GameStateStore.get_state()
	if st == null or _dead or get_tree().paused:
		return
	if _crash_intro != null and _crash_intro.visible:
		grant_grace()
		return
	_update_crash_site(st)
	_grace = maxf(_grace - delta, 0.0)
	_since_hurt += delta
	var hazards := _active_hazards(st)
	if _grace <= 0.0:
		for h in hazards:
			var dps := float(HealthCatalog.DPS.get(h, 0.0)) * RigModCatalog.threat_damage_factor(st, h)
			_dot_acc[h] = float(_dot_acc.get(h, 0.0)) + dps * delta
	_dot_tick += delta
	if _dot_tick >= 1.0:
		_dot_tick = 0.0
		for h in _dot_acc.keys():
			var amt := floorf(float(_dot_acc[h]))
			if amt >= 1.0:
				_dot_acc[h] = float(_dot_acc[h]) - amt
				_hurt(amt, str(h))
				if _dead:
					return
		if hazards.is_empty():
			_dot_acc.clear()
	if hazards.is_empty() and st.hp < st.max_hp():
		if _at_crash_site:
			st.heal_player(HealthCatalog.CRASH_SITE_REGEN_PER_SEC * delta)
		elif _since_hurt >= HealthCatalog.REGEN_DELAY:
			st.heal_player(
				HealthCatalog.REGEN_PER_SEC * (1.0 + RigModCatalog.stat(st, RigModCatalog.REGEN)) * delta
			)


## Rig is at the crash site (fast repair).
func is_at_crash_site() -> bool:
	return _at_crash_site


func _update_crash_site(st: GameStateStore) -> void:
	var dig := get_node_or_null(dig_system_path) as DigSystem
	if _player == null or dig == null or st.world_width_tiles <= 0:
		return
	var cell := dig.cell_at_world(_player.global_position)
	var half := st.world_width_tiles / 2
	var dx := posmod(cell.x - st.world_spawn_x + half, st.world_width_tiles) - half
	var inside := (
		absi(dx) <= HealthCatalog.CRASH_SITE_RADIUS
		and cell.y <= st.world_crater_floor_y + HealthCatalog.CRASH_SITE_DEPTH
	)
	if inside != _at_crash_site:
		_at_crash_site = inside
		crash_site_changed.emit(inside)


func _active_hazards(st: GameStateStore) -> Array[String]:
	var out: Array[String] = []
	for t in st.active_threats:
		out.append(t)
	return out


## Damage from world sources (cave-ins, hazards, creatures). Respects grace and god mode.
## Returns true if damage was applied.
func hurt(amount: float, source: String) -> bool:
	if _grace > 0.0 or _dead or amount <= 0.0:
		return false
	if _crash_intro != null and _crash_intro.visible:
		return false
	_hurt(amount, source)
	return not god_mode


func _hurt(amount: float, source: String) -> void:
	var st := GameStateStore.get_state()
	if st == null or god_mode:
		return
	_since_hurt = 0.0
	st.damage_player(amount, source)


func _on_died(_source: String) -> void:
	if _dead:
		return
	_dead = true
	_dot_acc.clear()
	var st := GameStateStore.get_state()
	var lost: Dictionary = apply_death_penalty(st) if st != null else {}
	respawning.emit(lost)
	if _player != null:
		_player.set_physics_process(false)
		_player.velocity = Vector2.ZERO
	_break_apart()
	await get_tree().create_timer(HealthCatalog.RESPAWN_DELAY, true).timeout
	_respawn()


## Drop part of each resource stack; returns {id: lost}.
static func apply_death_penalty(st: GameStateStore) -> Dictionary:
	var lost: Dictionary = {}
	for id in ItemCatalog.ALL:
		if not HealthCatalog.is_droppable_on_death(id):
			continue
		var n := st.item_count(id)
		var drop := int(floor(float(n) * HealthCatalog.DEATH_LOSS_FRACTION))
		if drop > 0:
			st.add_item(id, -drop)
			lost[id] = drop
	return lost


func _respawn() -> void:
	var st := GameStateStore.get_state()
	var world := get_node_or_null(world_path)
	if world != null and world.has_method("respawn_player_at_crater"):
		world.call("respawn_player_at_crater")
	if _player != null:
		_player.set_physics_process(true)
		_player.velocity = Vector2.ZERO
	_set_body_visible(true)
	if st != null:
		st.restore_full_hp()
		st.request_save("respawn", false)
	_dead = false
	_grace = HealthCatalog.GRACE_SECONDS
	_since_hurt = 99.0
	respawned.emit()
	if has_node("/root/Sfx"):
		get_node("/root/Sfx").call("play", "respawn", 0.0)


## Death: the robot falls apart into its own pixels; body hidden until respawn.
func _break_apart() -> void:
	if _sprite != null and FXLibrary.get_fx_intensity() > 0.001:
		PixelBreakdown.spawn(_sprite)
	_set_body_visible(false)
	FXLibrary.camera_nudge(self, 2.0)


func _set_body_visible(on: bool) -> void:
	if _player == null:
		return
	for n in ["Sprite", "HeldItem", "DigDrone"]:
		var c := _player.get_node_or_null(n) as CanvasItem
		if c != null:
			c.visible = on
