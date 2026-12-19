extends Node
class_name FallingBlockSystem
## Loose ground (WorldTiles.is_loose: sand, snow, ash) always falls straight down when the
## cell below opens up. Sliding diagonally off a ledge only happens by chance
## (slide_chance, rolled each time the block is disturbed), so some cave-ins pile into climbable slopes. Moves persist as world changes like digs. A block never moves into
## the player: it hits the rig once (HealthCatalog.cave_in_damage, more the further it fell),
## then waits overhead until the player steps away.

signal block_landed(cell: Vector2i, atlas_x: int)
## A resting block is about to drop (dust trickle + creak), WARN_STEPS steps before it moves.
signal block_warning(cell: Vector2i)

const STEP_SEC := 0.05
const MAX_ACTIVE := 96
## Chance a resting loose block next to an open drop slides off it.
const SLIDE_CHANCE := 0.3
## Cave-in warning: a block that starts falling from rest waits this many steps (0.5 s) first.
const WARN_STEPS := 10
const WAKE_OFFSETS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)]

@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var world_path: NodePath = NodePath("../World")

var _dig: DigSystem
var _world: Node
## Virtual cell → true once the block has moved (landing FX only for moved blocks).
var _active: Dictionary = {}
var _t: float = 0.0
var slide_chance: float = SLIDE_CHANCE
## Cell → cells fallen so far (for cave-in damage); cell → true once it has hit the rig.
var _fallen: Dictionary = {}
var _struck: Dictionary = {}
## Cell → warning steps left before a resting block drops.
var _warn: Dictionary = {}


func _ready() -> void:
	add_to_group("falling_blocks")
	set_process(false)
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_world = get_node_or_null(world_path)
	if _dig != null:
		_dig.dug.connect(func(c: Vector2i, _o: int, _a: int) -> void: wake_around(c))
	var st := GameStateStore.get_state()
	if st != null:
		st.world_regenerated.connect(func(_i: Dictionary) -> void:
			_active.clear()
			_fallen.clear()
			_struck.clear()
			_warn.clear())


## A cell just opened: loose blocks above it (or diagonally above) may fall in.
func wake_around(cell: Vector2i) -> void:
	for off in WAKE_OFFSETS:
		_wake(cell + off, false)


func active_count() -> int:
	return _active.size()


func _wake(cell: Vector2i, moved: bool) -> void:
	if _active.size() >= MAX_ACTIVE and not _active.has(cell):
		return
	if not WorldTiles.is_loose(_atlas(cell)):
		return
	_active[cell] = bool(_active.get(cell, false)) or moved
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	if _t < STEP_SEC:
		return
	_t = 0.0
	step_all()


## One fall step for every active block, lowest first.
func step_all() -> void:
	var cells: Array = _active.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y > b.y)
	var prev: Dictionary = _active
	_active = {}
	for c in cells:
		_step(c, bool(prev[c]))
	if _active.is_empty():
		set_process(false)


func _step(c: Vector2i, moved: bool) -> void:
	var atlas: int = _atlas(c)
	if not WorldTiles.is_loose(atlas):
		return
	var to: Vector2i = _target(c)
	if to.y > c.y and to.x != c.x and randf() >= slide_chance:
		to = c
	if to == c:
		if moved:
			_land(c, atlas)
		_fallen.erase(c)
		_struck.erase(c)
		_warn.erase(c)
		return
	if not moved:
		if not _warn.has(c):
			_warn[c] = WARN_STEPS
			block_warning.emit(c)
		if int(_warn[c]) > 0:
			_warn[c] = int(_warn[c]) - 1
			_active[c] = false
			return
	_warn.erase(c)
	if _blocks_player(to):
		_active[c] = moved
		if not _struck.has(c):
			_struck[c] = true
			_strike_player(int(_fallen.get(c, 0)))
		return
	_move(c, to, atlas)
	_fallen[to] = int(_fallen.get(c, 0)) + 1
	_fallen.erase(c)
	_struck.erase(c)
	_active[to] = true
	wake_around(c)


func _target(c: Vector2i) -> Vector2i:
	var below := c + Vector2i(0, 1)
	if _open(below):
		return below
	var first: int = -1 if posmod(c.x * 31 + c.y * 17, 2) == 0 else 1
	for dx in [first, -first]:
		if _open(c + Vector2i(dx, 0)) and _open(c + Vector2i(dx, 1)):
			return c + Vector2i(dx, 1)
	return c


func _move(from: Vector2i, to: Vector2i, atlas: int) -> void:
	var g: WorldGrid = _grid()
	g.dig_out(from)
	g.set_atlas_cell(to, atlas)
	var layer: TileMapLayer = _dig.get_layer() if _dig != null else null
	if layer != null:
		layer.erase_cell(from)
		layer.set_cell(to, WorldTiles.paint_source_id(atlas), WorldTiles.paint_coords(atlas, g.canonical_cell(to)))
	if _dig != null:
		_dig.forget_cell_hp(from)
		_dig.forget_cell_hp(to)


func _land(c: Vector2i, atlas: int) -> void:
	block_landed.emit(c, atlas)
	var st := GameStateStore.get_state()
	if st != null:
		st.request_save("dig", false)


func _open(cell: Vector2i) -> bool:
	var g: WorldGrid = _grid()
	if g == null or not g.in_bounds_y(cell.y):
		return false
	return g.get_effective_cell(cell) == WorldGrid.EMPTY


func _atlas(cell: Vector2i) -> int:
	var g: WorldGrid = _grid()
	if g == null or not g.in_bounds_y(cell.y):
		return WorldGrid.EMPTY
	return g.get_effective_cell(cell)


func _grid() -> WorldGrid:
	if _world != null and _world.has_method("get_grid"):
		return _world.call("get_grid") as WorldGrid
	return null


func _strike_player(cells_fallen: int) -> void:
	var hs := get_tree().get_first_node_in_group("health_system")
	if hs != null and hs.has_method("hurt"):
		if bool(hs.call("hurt", HealthCatalog.cave_in_damage(cells_fallen), "cave_in")):
			FXLibrary.camera_nudge(self, 1.2)


func _blocks_player(cell: Vector2i) -> bool:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or _dig == null:
		return false
	var half := Vector2.ONE * float(GameStateStore.TILE_SIZE) * 0.5
	var center := _dig.cell_world_center(cell)
	var body := Rect2(player.global_position - Vector2(5, 8), Vector2(10, 16)).grow(-0.5)
	return body.intersects(Rect2(center - half, half * 2.0))
