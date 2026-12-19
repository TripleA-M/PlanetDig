extends Node
class_name SfxDirector
## Wires gameplay signals to the Sfx autoload. Gameplay scripts never call audio directly.
## Add a new sound: id in SfxCatalog + file from tools/gen_sfx.py + one connect here.

@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var player_path: NodePath = NodePath("../Player")

var _sfx: Node


func _ready() -> void:
	_sfx = get_node_or_null("/root/Sfx")
	if _sfx == null:
		return
	var dig := get_node_or_null(dig_system_path) as DigSystem
	if dig != null:
		dig.chipped.connect(_on_chipped)
		dig.dug.connect(_on_dug)
		dig.dig_blocked.connect(func(_c: Vector2i, _a: int, _h: int) -> void: _play("dig_blocked", 0.04, 0.0, 220))
	var player := get_node_or_null(player_path)
	if player != null:
		if player.has_signal("jumped"):
			player.connect("jumped", func(air: bool) -> void: _play("double_jump" if air else "jump", 0.05))
		if player.has_signal("stepped"):
			player.connect("stepped", func() -> void: _play("step", 0.1, 0.0, 90))
		if player.has_signal("landed"):
			player.connect("landed", func(v: float) -> void: _play("land", 0.08, clampf((v - 300.0) / 60.0, -8.0, 4.0)))
	var st := GameStateStore.get_state()
	if st != null:
		st.crafted.connect(func(_id: String) -> void: _play("craft", 0.02))
		st.cargo_spilled.connect(func(_i: String, _a: int, _c: float) -> void: _play("cargo_full", 0.02, 0.0, 700))
		_last_dig_level = st.dig_level
		_last_hp = st.hp
		_connect_state(st.dig_level_changed, _on_dig_level)
		_connect_state(st.skill_learned, _on_upgrade)
		_connect_state(st.flare_lit, _on_flare)
		_connect_state(st.rebirth_completed, _on_rebirth)
		_connect_state(st.prestige_unlock_gained, _on_unlock)
		_connect_state(st.hp_changed, _on_hp)
		st.skill_points_changed.connect(_on_skill_points)
		if st.has_signal("player_hurt"):
			st.connect("player_hurt", func(_amt: float, _src: String) -> void: _play("hurt", 0.08, 0.0, 120))
		if st.has_signal("player_died"):
			st.connect("player_died", func(_src: String) -> void: _play("death", 0.0))
		if st.has_signal("player_healed"):
			st.connect("player_healed", func(_amt: float) -> void: _play("heal", 0.02, 0.0, 200))
	_connect_group_signal("blast_system", "blasted", func(_c: Vector2i, _n: int) -> void: _play("blast", 0.05))
	_connect_group_signal("line_dig_system", "lined", func(_c: Vector2i, _n: int) -> void: _play("blast", 0.1, -4.0))
	var core := get_node_or_null("../CorePortal")
	if core != null and core.has_signal("phase_changed"):
		core.connect("phase_changed", func(_p: int) -> void: _play("core_hit", 0.0))
	if core != null and core.has_signal("core_broken"):
		core.connect("core_broken", func() -> void: _play("core_break", 0.0))
	_connect_group_signal("falling_blocks", "block_landed", func(_c: Vector2i, a: int) -> void: _play(SfxCatalog.dig_sound(a), 0.12, -6.0, 70))
	_connect_group_signal("weather_system", "weather_changed", _on_weather)
	_connect_group_signal("falling_blocks", "block_warning", func(_c: Vector2i) -> void: _play("creak", 0.1, -2.0, 300))
	_connect_group_signal("hazard_system", "hazard_warning", func(_c: Vector2i, k: String) -> void:
		_play("hiss" if k == HazardCatalog.GAS else "sizzle", 0.08, 0.0, 400))
	_connect_group_signal("hazard_system", "gas_released", func(_p: Vector2) -> void: _play("hiss", 0.0, 3.0, 100))
	_connect_group_signal("hazard_system", "lava_released", func(_c: Vector2i) -> void: _play("sizzle", 0.0, 3.0, 100))
	_connect_group_signal("hazard_system", "crumble_started", func(_c: Vector2i) -> void: _play("creak", 0.12, 0.0, 250))
	_connect_group_signal("hazard_system", "crumbled", func(_c: Vector2i, a: int) -> void: _play(SfxCatalog.break_sound(a), 0.1, -3.0, 60))
	_connect_group_signal("hazard_system", "ignited", func(_p: Vector2) -> void: _play("blast", 0.05))
	_connect_group_signal("discovery_system", "cache_opened", func(_c: Vector2i, _i: Dictionary) -> void: _play("relic", 0.05))
	_connect_group_signal("discovery_system", "jackpot_found", func(_c: Vector2i, _o: int) -> void: _play("jackpot", 0.03))
	_connect_group_signal("discovery_system", "vault_opened", func(_c: Vector2i, _n: int) -> void: _play("vault", 0.0))
	_connect_group_signal("discovery_system", "vault_locked", func(_c: Vector2i) -> void: _play("dig_blocked", 0.04, 0.0, 220))
	_connect_group_signal("event_system", "meteor_warned", func(_c: Vector2i) -> void: _play("meteor_warn", 0.0))
	_connect_group_signal("event_system", "meteor_impacted", func(_c: Vector2i) -> void: _play("meteor_impact", 0.0))
	_connect_group_signal("event_system", "storm_started", func() -> void: _play("thunder", 0.0))
	_connect_group_signal("event_system", "trader_arrived", func() -> void: _play("trader", 0.0))
	_connect_group_signal("creature_system", "creature_hit", func(_k: String, _p: Vector2) -> void: _play("creature_hit", 0.12, 0.0, 60))
	_connect_group_signal("creature_system", "creature_killed", func(_k: String, _p: Vector2, _d: Dictionary) -> void: _play("creature_die", 0.1))
	_connect_group_signal("dig_combo", "combo_reward", func(_id: String, _n: int, _c: int) -> void: _play("combo", 0.0, 0.0, 200))
	_connect_group_signal("layer_threats", "threat_changed", _on_threat)
	_connect_group_signal("depot_system", "built", func() -> void: _play("incinerator_build", 0.0))
	_connect_group_signal("depot_system", "incinerated", func(_u: int, _c: int) -> void: _play("incinerator_burn", 0.0))
	_connect_group_signal("biome_tracker", "biome_discovered", func(_b: String) -> void: _play("biome_found", 0.0))
	_connect_group_signal("biome_tracker", "biome_changed", func(b: String) -> void: _sfx.call("set_biome_ambient", SfxCatalog.biome_sound(b)))


func _exit_tree() -> void:
	if _sfx != null:
		_sfx.call("set_ambient", "")
		_sfx.call("set_biome_ambient", "")


## GameState outlives this scene, so connect methods (auto-disconnected when freed).
func _connect_state(sig: Signal, cb: Callable) -> void:
	if not sig.is_connected(cb):
		sig.connect(cb)


func _process(_delta: float) -> void:
	var st := GameStateStore.get_state()
	_sfx.call("set_biome_audible", st != null and st.at_surface)


func _on_dig_level(level: int) -> void:
	if level > _last_dig_level:
		_play("upgrade", 0.0, 0.0, 300)
	_last_dig_level = level


func _on_upgrade() -> void:
	_play("upgrade", 0.0, 0.0, 300)


func _on_flare() -> void:
	_play("flare", 0.05)


func _on_rebirth(_info: Dictionary) -> void:
	_play("rebirth", 0.0)


func _on_unlock(_info: Dictionary) -> void:
	_play("unlock", 0.0)


## Low hull alarm: once, when health drops under the threshold.
func _on_hp(hp: float, max_hp: float) -> void:
	var line := max_hp * LOW_HP_FRACTION
	if hp > 0.0 and hp <= line and _last_hp > line:
		_play("warn", 0.0)
	_last_hp = hp


func _on_weather(kind: String) -> void:
	_sfx.call("set_ambient", SfxCatalog.ambient_sound(kind))


## Entering a threat layer unprotected beeps; full exposure sounds the alarm.
func _on_threat(kind: String, _exposure: float, active: bool) -> void:
	if kind != "":
		_play("threat" if active else "warn", 0.0, 0.0, 1500)


var _last_points: int = -1
var _last_dig_level: int = 0
var _last_hp: float = 0.0
const LOW_HP_FRACTION := 0.3


## Layered hit: a shared base thump + the material layer, each with its own pitch spread;
## hard blocks add a spark crackle.
func _on_chipped(_c: Vector2i, _r: int, _m: int, atlas_x: int) -> void:
	_play("dig_hit", 0.12, -3.0)
	_play(SfxCatalog.dig_sound(atlas_x), 0.1)
	if WorldTiles.dig_hardness(atlas_x) >= 1:
		_play("spark", 0.15, -6.0, 60)


## Break: base thump (lower) + material break; the dig chain (DigCombo) climbs in pitch.
func _on_dug(_cell: Vector2i, _ore: int, atlas_x: int) -> void:
	var combo := get_tree().get_first_node_in_group("dig_combo")
	var chain: int = int(combo.get("count")) - 1 if combo != null else 0
	var step := float(clampi(chain, 0, FXLibrary.COMBO_MAX_STEPS))
	_sfx.call("play", "dig_hit", 0.08, -2.0, 25, 0.8)
	_sfx.call("play", SfxCatalog.break_sound(atlas_x), 0.03, 0.0, 25, 1.0 + FXLibrary.COMBO_PITCH_STEP * step)


func _on_skill_points(points: int) -> void:
	if _last_points >= 0 and points > _last_points:
		_play("level_up", 0.0)
	_last_points = points


func _connect_group_signal(group: String, sig: String, cb: Callable) -> void:
	var n := get_tree().get_first_node_in_group(group)
	if n == null:
		var by_name := {"blast_system": "../BlastSystem", "line_dig_system": "../LineDigSystem", "falling_blocks": "../FallingBlockSystem", "dig_combo": "../DigCombo", "hazard_system": "../HazardSystem", "creature_system": "../CreatureSystem", "discovery_system": "../DiscoverySystem", "event_system": "../EventSystem", "depot_system": "../DepotSystem", "biome_tracker": "../BiomeTracker"}
		n = get_node_or_null(str(by_name.get(group, "")))
	if n != null and n.has_signal(sig):
		n.connect(sig, cb)


func _play(id: String, pitch_var: float = 0.06, vol: float = 0.0, gap_ms: int = 25) -> void:
	_sfx.call("play", id, pitch_var, vol, gap_ms)
