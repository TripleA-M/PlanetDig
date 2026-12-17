extends Node
class_name BiomeTracker
## Tracks which surface biome column the rig stands in (weather, HUD, biome perks).

signal biome_changed(biome_id: String)
## First time this save's rig stands on the surface of a biome.
signal biome_discovered(biome_id: String)

## Ignore the first moments after a load or new map, while the rig is being placed.
const SETTLE_SEC := 1.0

@export var player_path: NodePath = NodePath("../Player")

var _player: Node2D
var _last_biome: String = ""
var _settle_left: float = SETTLE_SEC


func _ready() -> void:
	add_to_group("biome_tracker")
	_player = get_node_or_null(player_path) as Node2D
	var state := GameStateStore.get_state()
	if state != null:
		state.world_regenerated.connect(func(_i) -> void:
			_last_biome = ""
			_settle_left = SETTLE_SEC
			SurfaceBiomeMap.clear_cache()
		)
		state.world_seed_changed.connect(func(_s) -> void: _last_biome = "")


func _process(delta: float) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_node_or_null(player_path) as Node2D
		if _player == null:
			return
	var cell_x: int = int(floor(_player.global_position.x / float(GameStateStore.TILE_SIZE)))
	var seed_v: int = state.world_seed if state.world_seed != 0 else state.last_world_seed
	var biome: String = SurfaceBiomeCatalog.normalize_id(
		SurfaceBiomeMap.biome_at_x(
			seed_v, cell_x, state.world_width_tiles, state.surface_biome_pool(), state.world_level
		)
	)
	state.current_surface_biome = biome
	if biome != _last_biome:
		_last_biome = biome
		biome_changed.emit(biome)
	_check_discovery(state, cell_x, biome, delta)


func _check_discovery(state: GameStateStore, cell_x: int, biome: String, delta: float) -> void:
	## Cutscenes disable the player; nothing is discovered until it has control.
	if not _player.can_process():
		return
	if _settle_left > 0.0:
		_settle_left -= delta
		return
	var cell_y := floori(_player.global_position.y / float(GameStateStore.TILE_SIZE))
	if cell_y - state.local_surface_y_at(cell_x) >= WorldTiles.BG_SURFACE_HOLD:
		return
	if state.mark_biome_seen(biome):
		biome_discovered.emit(biome)
