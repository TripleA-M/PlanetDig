extends Node2D
class_name ComboHud
## Chain counter above the robot ("CHAIN x7"); pops on each link, flashes gold on a reward.
## View only: the chain lives in DigCombo.

const HOLD_AFTER_END := 0.6

@export var player_path: NodePath = NodePath("../Player")

var _player: Node2D
var _count: int = 0
var _shown: int = 0
var _bump: float = 0.0
var _reward_t: float = 0.0
var _fade: float = 0.0


func _ready() -> void:
	z_index = 41
	_player = get_node_or_null(player_path) as Node2D
	call_deferred("_bind")


func _bind() -> void:
	var combo := get_tree().get_first_node_in_group("dig_combo")
	if combo == null:
		return
	combo.connect("combo_changed", _on_changed)
	combo.connect("combo_reward", func(_id: String, _n: int, _c: int) -> void: _reward_t = 0.7)


func _on_changed(count: int) -> void:
	_count = count
	if count >= DigCombo.SHOW_FROM:
		_shown = count
		_bump = 1.0
		_fade = 1.0 + HOLD_AFTER_END
	set_process(true)


func _process(delta: float) -> void:
	_bump = maxf(0.0, _bump - delta * 6.0)
	_reward_t = maxf(0.0, _reward_t - delta)
	if _count < DigCombo.SHOW_FROM:
		_fade = maxf(0.0, _fade - delta * 2.0)
	queue_redraw()
	if _fade <= 0.0 and _bump <= 0.0 and _reward_t <= 0.0:
		set_process(false)


func _draw() -> void:
	if _player == null or _shown < DigCombo.SHOW_FROM or _fade <= 0.0:
		return
	var cam := get_viewport().get_camera_2d()
	var z := cam.zoom.x if cam != null else 1.0
	var col := ArtPalette.light("gold") if _reward_t > 0.0 else ArtPalette.light("bone")
	col.a = clampf(_fade, 0.0, 1.0)
	var fs := 20 if _bump > 0.4 else 16
	var txt := "CHAIN x%d" % _shown
	var pos := (_player.global_position + Vector2(14, -20)).round()
	draw_set_transform(pos, 0.0, Vector2.ONE / z)
	DigTokens.draw_text(self, Vector2(0.0, 0.0), txt, col, fs)
	draw_set_transform(Vector2.ZERO)
