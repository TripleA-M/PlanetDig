extends Node
class_name DigCombo
## Chain-break combo: breaks within COMBO_WINDOW_MS of each other build a chain.
## Every REWARD_EVERY links pays a small bonus: one more of the last resource the chain dug.
## SfxDirector reads the chain for its pitch ramp; ComboHud shows it.

signal combo_changed(count: int)
signal combo_reward(item_id: String, amount: int, count: int)
signal combo_ended(count: int)

const REWARD_EVERY := 10
## Chains shorter than this are not shown.
const SHOW_FROM := 3

@export var dig_system_path: NodePath = NodePath("../DigSystem")

var count: int = 0
var _last_break_ms: int = -100000
var _last_item: String = ""
var _granting: bool = false


func _ready() -> void:
	add_to_group("dig_combo")
	var dig := get_node_or_null(dig_system_path) as DigSystem
	if dig != null:
		dig.dug.connect(_on_dug)
	var st := GameStateStore.get_state()
	if st != null:
		st.item_gained.connect(_on_item_gained)
	set_process(false)


func _on_item_gained(id: String, amount: int) -> void:
	if amount > 0 and not _granting and ItemCatalog.category(id) == ItemCatalog.CAT_RESOURCES:
		_last_item = id


func _on_dug(_cell: Vector2i, _ore: int, _atlas: int) -> void:
	register_break(Time.get_ticks_msec())


## One break at time `now_ms`; returns the chain length.
func register_break(now_ms: int) -> int:
	count = count + 1 if now_ms - _last_break_ms <= FXLibrary.COMBO_WINDOW_MS else 1
	_last_break_ms = now_ms
	combo_changed.emit(count)
	set_process(true)
	if count % REWARD_EVERY == 0 and _last_item != "":
		var st := GameStateStore.get_state()
		if st != null:
			_granting = true
			st.add_item(_last_item, 1)
			_granting = false
			combo_reward.emit(_last_item, 1, count)
	return count


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() - _last_break_ms > FXLibrary.COMBO_WINDOW_MS:
		if count >= SHOW_FROM:
			combo_ended.emit(count)
		count = 0
		combo_changed.emit(0)
		set_process(false)
