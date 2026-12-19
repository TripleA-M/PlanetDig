extends Area2D
class_name DroppedLoot
## Loot the full hold could not take, lying where it was dug. Walk over it once there is room
## (after incinerating, or with a bigger rack) to pick it up. Not saved: it is lost on reload.

const MAX_LIVE := 60

var item_id: String = ""
var amount: int = 1
var credits: float = 0.0
var _label: Label
var _time := 0.0


static func spawn(parent: Node, at: Vector2, id: String, count: int, value: float) -> void:
	var live := parent.get_tree().get_nodes_in_group("dropped_loot")
	if live.size() >= MAX_LIVE:
		(live[0] as Node).queue_free()
	var d := DroppedLoot.new()
	d.item_id = id
	d.amount = count
	d.credits = value
	d.position = at
	parent.add_child(d)


func _ready() -> void:
	add_to_group("dropped_loot")
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16, 16)
	shape.shape = rect
	add_child(shape)
	z_index = 1
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()
	var state := GameStateStore.get_state()
	if state == null:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and _try_take(state):
			queue_free()
			return


## Picks up what fits. Returns true when nothing is left.
func _try_take(state: GameStateStore) -> bool:
	if item_id == "ground":
		var per := credits / float(maxi(amount, 1))
		while amount > 0 and state.add_ground(1, per):
			amount -= 1
			credits -= per
	else:
		amount -= state.add_cargo(item_id, amount, false)
	return amount <= 0


func _draw() -> void:
	var bob := sin(_time * 4.0) * 1.0
	var col := ArtPalette.tone("dirt", 3) if item_id == "ground" else ArtPalette.tone("gold", 2)
	draw_rect(Rect2(-4, -4 + bob, 8, 8), ArtPalette.OUTLINE)
	draw_rect(Rect2(-3, -3 + bob, 6, 6), col)
	draw_rect(Rect2(-3, -3 + bob, 6, 1), ArtPalette.tone("bone", 3))
