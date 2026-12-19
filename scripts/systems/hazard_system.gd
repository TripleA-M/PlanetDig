extends Node
class_name HazardSystem
## Dig hazards (HazardCatalog): gas pockets, lava pockets + flowing lava, unstable rock.
## Rules and state only; HazardFx draws, SfxDirector plays the warnings, HealthSystem takes damage.

signal hazard_warning(cell: Vector2i, kind: String)
signal gas_released(world_pos: Vector2)
signal lava_released(cell: Vector2i)
signal lava_cooled(cell: Vector2i)
signal crumble_started(cell: Vector2i)
signal crumbled(cell: Vector2i, atlas_x: int)
signal ignited(world_pos: Vector2)

const DAMAGE_TICK := 0.5

@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var world_path: NodePath = NodePath("../World")
@export var player_path: NodePath = NodePath("../Player")

var _dig: DigSystem
var _world: Node
var _player: CharacterBody2D
## [{pos: Vector2, t: float, r: float (px)}]
var gas_clouds: Array[Dictionary] = []
## virtual cell → {age: float, still: float}
var lava: Dictionary = {}
## [{cell: Vector2i, left: int}]
var _lava_sources: Array[Dictionary] = []
## virtual cell → seconds of warning so far
var crumbling: Dictionary = {}
var _lava_t: float = 0.0
var _dmg_acc: Dictionary = {}
var _dmg_t: float = 0.0


func _ready() -> void:
	add_to_group("hazard_system")
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_world = get_node_or_null(world_path)
	_player = get_node_or_null(player_path) as CharacterBody2D
	if _dig != null:
		_dig.chipped.connect(_on_chipped)
		_dig.dug.connect(_on_dug)
	var st := GameStateStore.get_state()
	if st != null:
		st.world_regenerated.connect(func(_i: Dictionary) -> void: clear_all())


func clear_all() -> void:
	gas_clouds.clear()
	lava.clear()
	_lava_sources.clear()
	crumbling.clear()
	_dmg_acc.clear()


## Hazard hidden in a (virtual) cell that currently holds `atlas`.
func kind_at(cell: Vector2i, atlas: int) -> String:
	var st := GameStateStore.get_state()
	if st == null:
		return ""
	return HazardCatalog.kind_at(st, st.wrap_cell(cell), atlas)


func _on_chipped(cell: Vector2i, _remaining: int, _max_hp: int, atlas_x: int) -> void:
	var kind := kind_at(cell, atlas_x)
	if kind == HazardCatalog.GAS or kind == HazardCatalog.LAVA:
		hazard_warning.emit(cell, kind)


func _on_dug(cell: Vector2i, _ore: int, atlas_x: int) -> void:
	match kind_at(cell, atlas_x):
		HazardCatalog.GAS:
			spawn_gas(_dig.cell_world_center(cell))
		HazardCatalog.LAVA:
			release_lava(cell, randi_range(HazardCatalog.LAVA_VOLUME_MIN, HazardCatalog.LAVA_VOLUME_MAX))
	## Unstable rock above (or beside) a fresh hole loses its support.
	for off in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var c: Vector2i = cell + off
		if kind_at(c, _atlas(c)) == HazardCatalog.UNSTABLE:
			start_crumble(c)


## --- Gas -----------------------------------------------------------------

func spawn_gas(world_pos: Vector2) -> void:
	gas_clouds.append({"pos": world_pos, "t": 0.0, "r": HazardCatalog.GAS_RADIUS * _tile()})
	gas_released.emit(world_pos)


## --- Lava ----------------------------------------------------------------

func release_lava(cell: Vector2i, volume: int) -> void:
	_lava_sources.append({"cell": cell, "left": volume})
	lava_released.emit(cell)


func is_lava(cell: Vector2i) -> bool:
	return lava.has(cell)


func _step_lava() -> void:
	for s in _lava_sources:
		var c: Vector2i = s["cell"]
		if int(s["left"]) > 0 and _open(c) and not lava.has(c) and lava.size() < HazardCatalog.LAVA_MAX_CELLS:
			lava[c] = {"age": 0.0, "still": 0.0}
			s["left"] = int(s["left"]) - 1
	_lava_sources = _lava_sources.filter(func(s: Dictionary) -> bool: return int(s["left"]) > 0 and _open(s["cell"]))
	var cells: Array = lava.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y > b.y)
	for c in cells:
		var info: Dictionary = lava[c]
		if not _open(c):
			lava.erase(c) ## something filled the cell (falling sand, scaffold)
			continue
		var to: Vector2i = _flow_target(c)
		if to != c:
			lava.erase(c)
			info["still"] = 0.0
			lava[to] = info
	var dt := HazardCatalog.LAVA_STEP_SEC
	for c in lava.keys():
		var info: Dictionary = lava[c]
		info["age"] = float(info["age"]) + dt
		info["still"] = float(info["still"]) + dt
		if float(info["age"]) >= HazardCatalog.LAVA_COOL_SEC and float(info["still"]) >= 2.0 and not _player_overlaps(c):
			_cool(c)


func _flow_target(c: Vector2i) -> Vector2i:
	var below := c + Vector2i(0, 1)
	if _open(below) and not lava.has(below):
		return below
	var first: int = -1 if randf() < 0.5 else 1
	for dx in [first, -first]:
		var side := c + Vector2i(dx, 0)
		## Spread sideways while lava above pushes or there is a drop beside it; a cell with
		## neither stays put (no endless sloshing), so the flow settles and can cool.
		if _open(side) and not lava.has(side) and (lava.has(c + Vector2i(0, -1)) or _open(side + Vector2i(0, 1))):
			return side
	return c


func _cool(c: Vector2i) -> void:
	lava.erase(c)
	var g := _grid()
	if g == null:
		return
	var atlas := HazardCatalog.LAVA_COOLS_TO
	g.set_atlas_cell(c, atlas)
	var layer: TileMapLayer = _dig.get_layer() if _dig != null else null
	if layer != null:
		layer.set_cell(c, WorldTiles.paint_source_id(atlas), WorldTiles.paint_coords(atlas, g.canonical_cell(c)))
	lava_cooled.emit(c)
	var st := GameStateStore.get_state()
	if st != null:
		st.request_save("dig", false)


## --- Unstable rock -------------------------------------------------------

func start_crumble(cell: Vector2i) -> void:
	if crumbling.has(cell) or _atlas(cell) == WorldGrid.EMPTY:
		return
	crumbling[cell] = 0.0
	crumble_started.emit(cell)


func _collapse(cell: Vector2i) -> void:
	crumbling.erase(cell)
	var g := _grid()
	var atlas := _atlas(cell)
	if g == null or atlas == WorldGrid.EMPTY:
		return
	g.dig_out(cell)
	var layer: TileMapLayer = _dig.get_layer() if _dig != null else null
	if layer != null:
		layer.erase_cell(cell)
	_dig.forget_cell_hp(cell)
	crumbled.emit(cell, atlas)
	var fall := get_tree().get_first_node_in_group("falling_blocks")
	if fall != null:
		fall.call("wake_around", cell)
	## Rock dropping onto the rig right underneath.
	if _player != null:
		var pc := _dig.cell_at_world(_player.global_position)
		if pc.x == cell.x and pc.y > cell.y and pc.y - cell.y <= 4:
			_hurt(HazardCatalog.CRUMBLE_HIT, "cave_in")
	## Neighbouring unstable rock goes too (chain collapse).
	for off in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var c: Vector2i = cell + off
		if kind_at(c, _atlas(c)) == HazardCatalog.UNSTABLE:
			start_crumble(c)
	var st := GameStateStore.get_state()
	if st != null:
		st.request_save("dig", false)


## --- Tick ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _dig == null or _grid() == null or get_tree().paused:
		return
	_check_footing()
	for cell in crumbling.keys():
		crumbling[cell] = float(crumbling[cell]) + delta
		if float(crumbling[cell]) >= HazardCatalog.CRUMBLE_WARN_SEC:
			_collapse(cell)
	if not lava.is_empty() or not _lava_sources.is_empty():
		_lava_t += delta
		while _lava_t >= HazardCatalog.LAVA_STEP_SEC:
			_lava_t -= HazardCatalog.LAVA_STEP_SEC
			_step_lava()
	_tick_gas(delta)
	_tick_damage(delta)


## Standing on unstable rock starts it crumbling.
func _check_footing() -> void:
	if _player == null or not _player.is_on_floor():
		return
	var feet := _player.global_position + Vector2(0, 9)
	for dx in [-4.0, 4.0]:
		var c := _dig.cell_at_world(feet + Vector2(dx, 0))
		if not crumbling.has(c) and kind_at(c, _atlas(c)) == HazardCatalog.UNSTABLE:
			start_crumble(c)


func _tick_gas(delta: float) -> void:
	if gas_clouds.is_empty():
		return
	var live: Array[Dictionary] = []
	for g in gas_clouds:
		g["t"] = float(g["t"]) + delta
		g["pos"] = (g["pos"] as Vector2) + Vector2(0, -3.0 * delta)
		if _gas_hits_lava(g):
			ignited.emit(g["pos"])
			if _player != null and _player.global_position.distance_to(g["pos"]) <= float(g["r"]) * 1.6:
				_hurt(12.0, "gas")
			continue
		if float(g["t"]) < HazardCatalog.GAS_LIFE:
			live.append(g)
	gas_clouds = live


## Gas touching lava goes up in one flash (an interaction worth discovering).
func _gas_hits_lava(g: Dictionary) -> bool:
	if lava.is_empty():
		return false
	var center := _dig.cell_at_world(g["pos"])
	var r := int(ceil(float(g["r"]) / _tile()))
	for c in lava.keys():
		if absi(c.x - center.x) <= r and absi(c.y - center.y) <= r:
			return true
	return false


func _tick_damage(delta: float) -> void:
	if _player == null:
		return
	var p := _player.global_position
	var dps := {}
	for g in gas_clouds:
		var fade := clampf((HazardCatalog.GAS_LIFE - float(g["t"])) / 2.0, 0.0, 1.0)
		if p.distance_to(g["pos"]) <= float(g["r"]):
			dps["gas"] = maxf(float(dps.get("gas", 0.0)), HazardCatalog.GAS_DPS * fade)
	for c in lava.keys():
		if _player_overlaps(c):
			dps["lava"] = HazardCatalog.LAVA_CONTACT_DPS
			break
	for k in dps.keys():
		_dmg_acc[k] = float(_dmg_acc.get(k, 0.0)) + float(dps[k]) * delta
	_dmg_t += delta
	if _dmg_t >= DAMAGE_TICK:
		_dmg_t = 0.0
		for k in _dmg_acc.keys():
			var amt := floorf(float(_dmg_acc[k]))
			if amt >= 1.0:
				_dmg_acc[k] = float(_dmg_acc[k]) - amt
				_hurt(amt, str(k))
		if dps.is_empty():
			_dmg_acc.clear()


## --- Helpers -------------------------------------------------------------

func _hurt(amount: float, source: String) -> void:
	var hs := get_tree().get_first_node_in_group("health_system")
	if hs != null and hs.has_method("hurt"):
		hs.call("hurt", amount, source)


func _player_overlaps(cell: Vector2i) -> bool:
	if _player == null:
		return false
	var half := Vector2.ONE * _tile() * 0.5
	var center := _dig.cell_world_center(cell)
	var body := Rect2(_player.global_position - Vector2(5, 8), Vector2(10, 16))
	return body.intersects(Rect2(center - half, half * 2.0))


func _tile() -> float:
	return float(GameStateStore.TILE_SIZE)


func _grid() -> WorldGrid:
	if _world != null and _world.has_method("get_grid"):
		return _world.call("get_grid") as WorldGrid
	return null


func _atlas(cell: Vector2i) -> int:
	var g := _grid()
	if g == null or not g.in_bounds_y(cell.y):
		return WorldGrid.EMPTY
	return g.get_effective_cell(cell)


func _open(cell: Vector2i) -> bool:
	var g := _grid()
	return g != null and g.in_bounds_y(cell.y) and g.get_effective_cell(cell) == WorldGrid.EMPTY
