extends Node
class_name OnDemand
## Menus and developer tools that main.tscn does not load up front: each is compiled and built the
## first time it is asked for. Must stay the first child of Main, so live panels get input first.
## Add rarely opened screens here instead of as nodes in main.tscn.

const SCRIPTS := {
	&"PauseMenu": "res://scripts/ui/pause_menu.gd",
	&"InventoryPanel": "res://scripts/ui/inventory_panel.gd",
	&"UpgradesPanel": "res://scripts/ui/upgrades_panel.gd",
	&"RebirthPanel": "res://scripts/ui/rebirth_panel.gd",
	&"PrestigeSequence": "res://scripts/ui/prestige_sequence.gd",
	&"MechanicHarness": "res://scripts/dev/mechanic_harness.gd",
	&"CaveDebugOverlay": "res://scripts/world/cave_generator/cave_debug_overlay.gd",
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("on_demand")
	if BuildMode.enabled():
		ensure_dev_tools.call_deferred()


## The named sibling, built now if this is its first use.
func ensure(id: StringName) -> Node:
	var found := get_parent().get_node_or_null(NodePath(id))
	if found != null:
		return found
	## The sequence looks its rebirth panel up when it enters the tree.
	if id == &"PrestigeSequence":
		ensure(&"RebirthPanel")
	var node: Node = (load(SCRIPTS[id]) as GDScript).new()
	node.name = id
	get_parent().add_child(node)
	get_parent().move_child(node, get_index() + 1)
	return node


func ensure_dev_tools() -> void:
	ensure(&"MechanicHarness")
	ensure(&"CaveDebugOverlay")


## Build mode can be switched on mid-run; this runs before the tools' own key handling.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and BuildMode.enabled():
		ensure_dev_tools()


## First press of a menu key. Once built, the menu handles its own keys.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		_open(&"InventoryPanel", &"toggle")
	elif event.is_action_pressed("skill_tree"):
		_open(&"UpgradesPanel", &"toggle")
	elif event.is_action_pressed("ui_cancel"):
		_open(&"PauseMenu", &"toggle_menu")


func _open(id: StringName, method: StringName) -> void:
	if get_parent().has_node(NodePath(id)):
		return
	ensure(id).call(method)
	get_viewport().set_input_as_handled()
