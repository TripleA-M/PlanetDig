extends Area2D
class_name SurvivalPickup
## Surface survival scrap / ration / flare near the crash crater.

enum Kind { SCRAP, RATION, FLARE }

@export var kind: Kind = Kind.SCRAP

var _taken: bool = false
var _visual: ColorRect
var _label: Label


func _ready() -> void:
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1
	body_entered.connect(_on_body)
	_build_visual()


func configure(p_kind: Kind, _bonus: int = -1) -> void:
	kind = p_kind
	_refresh_visual()


func _build_visual() -> void:
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14, 14)
	shape.shape = rect
	add_child(shape)

	_visual = ColorRect.new()
	_visual.size = Vector2(12, 12)
	_visual.position = Vector2(-6, -12)
	add_child(_visual)

	_label = Label.new()
	_label.position = Vector2(-28, -28)
	_label.add_theme_font_size_override("font_size", 8)
	_label.visible = false
	add_child(_label)
	_refresh_visual()


func _refresh_visual() -> void:
	if _visual == null:
		return
	match kind:
		Kind.SCRAP:
			_visual.color = Color(0.72, 0.55, 0.28)
			_label.text = "+scrap"
		Kind.RATION:
			_visual.color = Color(0.45, 0.72, 0.35)
			_label.text = "+ration"
		Kind.FLARE:
			_visual.color = Color(0.95, 0.45, 0.25)
			_label.text = "+flare"


func _on_body(body: Node2D) -> void:
	if _taken or not body.is_in_group("player"):
		return
	_taken = true
	var state := GameStateStore.get_state()
	if state != null:
		match kind:
			Kind.SCRAP:
				state.add_scrap(1, 2)
			Kind.RATION:
				state.add_ration(1)
			Kind.FLARE:
				state.add_flare(1)
	_label.visible = true
	_label.modulate = Color(1, 1, 1, 1)
	var tw := create_tween()
	tw.tween_property(_visual, "modulate:a", 0.0, 0.25)
	tw.parallel().tween_property(_label, "position:y", _label.position.y - 12.0, 0.45)
	tw.parallel().tween_property(_label, "modulate:a", 0.0, 0.45)
	await tw.finished
	queue_free()
