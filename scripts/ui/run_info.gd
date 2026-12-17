class_name RunInfo
extends Object
## Read-only run facts shared by the HUD and the pause menu.


## 0-100: how far the rig is from the surface down to the Core.
static func core_percent(tree: SceneTree) -> int:
	var state := GameStateStore.get_state()
	var cell: Variant = _player_cell_y(tree)
	if state == null or cell == null:
		return 0
	var top := state.surface_y_tiles
	var core_y := state.world_height_tiles - StrataLayerCatalog.CORE_RESERVE
	return clampi(int(100.0 * float(int(cell) - top) / float(maxi(core_y - top, 1))), 0, 100)


static func depth_m(tree: SceneTree) -> int:
	var state := GameStateStore.get_state()
	var cell: Variant = _player_cell_y(tree)
	if state == null or cell == null:
		return 0
	return maxi(0, int(cell) - state.surface_y_tiles)


static func layer_name(tree: SceneTree) -> String:
	var state := GameStateStore.get_state()
	var cell: Variant = _player_cell_y(tree)
	if state == null or cell == null or int(cell) <= state.surface_y_tiles:
		return "Surface"
	var id := WorldTiles.layer_id_for_cell_y(int(cell), state.surface_y_tiles)
	return "Dirt" if id == "" else StrataLayerCatalog.display_name(id)


## Player cell row, or null while the world is not ready.
static func _player_cell_y(tree: SceneTree) -> Variant:
	var player := tree.get_first_node_in_group("player") as Node2D
	var dig := tree.get_first_node_in_group("dig_system") as DigSystem
	if player == null or dig == null:
		return null
	return dig.cell_at_world(player.global_position).y
