extends Node
class_name HotbarSystem
## Keys 1–4: select hotbar slot; press again to use usable items (flare, ration, blast, line, repair).


@export var blast_system_path: NodePath = NodePath("../BlastSystem")
@export var line_dig_system_path: NodePath = NodePath("../LineDigSystem")

var _blast: Node
var _line: Node


func _ready() -> void:
	add_to_group("hotbar_system")
	_blast = get_node_or_null(blast_system_path)
	_line = get_node_or_null(line_dig_system_path)
	var state := GameStateStore.get_state()
	if state != null:
		state.ensure_hotbar_defaults()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	## Block while inventory / pause / meta overlays own focus.
	for n in get_tree().get_nodes_in_group("inventory_ui"):
		if n.has_method("is_open") and n.is_open():
			return
	for n in get_tree().get_nodes_in_group("pause_menu"):
		if n.has_method("is_open") and n.is_open():
			return
	for n in get_tree().get_nodes_in_group("upgrades_ui"):
		if n.has_method("is_open") and n.is_open():
			return
	for i in HotbarCatalog.SLOT_COUNT:
		var action := "hotbar_%d" % (i + 1)
		if event.is_action_pressed(action):
			_on_slot_key(i)
			get_viewport().set_input_as_handled()
			return


func _on_slot_key(index: int) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	state.ensure_hotbar_defaults()
	if state.hotbar_selected == index:
		try_use_selected()
	else:
		state.select_hotbar_slot(index)


func try_use_selected() -> bool:
	var state := GameStateStore.get_state()
	if state == null:
		return false
	var id := state.selected_hotbar_item()
	if id.is_empty():
		return false
	return try_use_item(id)


func try_use_item(id: String) -> bool:
	var state := GameStateStore.get_state()
	if state == null or id.is_empty():
		return false
	match id:
		ItemCatalog.FLARE:
			return state.use_flare()
		ItemCatalog.RATION:
			return state.use_ration()
		ItemCatalog.BLAST_CHARGE:
			if _blast == null:
				_blast = get_node_or_null(blast_system_path)
			if _blast != null and _blast.has_method("try_blast"):
				return bool(_blast.call("try_blast"))
			return false
		ItemCatalog.LINE_CHARGE:
			if _line == null:
				_line = get_node_or_null(line_dig_system_path)
			if _line != null and _line.has_method("try_line"):
				return bool(_line.call("try_line"))
			return false
		_:
			return state.use_consumable(id)
