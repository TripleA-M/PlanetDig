extends Node2D
class_name CreatureSystem
## Spawns underground creatures around the rig (more with depth, never near the surface base),
## ticks them, applies contact damage, resolves drill hits and pays drops.
## Creature defs: CreatureCatalog. One creature: Creature (scripts/world/creature.gd).

signal creature_spawned(kind: String, pos: Vector2)
signal creature_hit(kind: String, pos: Vector2)
signal creature_killed(kind: String, pos: Vector2, drops: Dictionary)

const CONTACT_RADIUS := 9.0

@export var player_path: NodePath = NodePath("../Player")
@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var world_path: NodePath = NodePath("../World")

var creatures: Array[Creature] = []
## Build mode: no natural spawns (cheats still spawn).
var spawning_enabled: bool = true
var _player: CharacterBody2D
var _dig: DigSystem
var _world: Node
var _spawn_t: float = 0.0
var _drill_cd: float = 0.0
var _lit_material: Material


func _ready() -> void:
	add_to_group("creature_system")
	_player = get_node_or_null(player_path) as CharacterBody2D
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_world = get_node_or_null(world_path)
	if _player != null:
		var spr := _player.get_node_or_null("Sprite") as Sprite2D
		if spr != null:
			_lit_material = spr.material
		if _player.has_signal("drilling"):
			_player.connect("drilling", _on_drilling)
	var st := GameStateStore.get_state()
	if st != null:
		st.world_regenerated.connect(func(_i: Dictionary) -> void: clear_all())


func clear_all() -> void:
	for c in creatures:
		if is_instance_valid(c):
			c.queue_free()
	creatures.clear()


func spawn(kind: String, world_pos: Vector2) -> Creature:
	var c := Creature.new()
	c.setup(kind, self, _lit_material)
	add_child(c)
	c.global_position = world_pos
	creatures.append(c)
	creature_spawned.emit(kind, world_pos)
	return c


func solid_at(world_pos: Vector2) -> bool:
	var g := _grid()
	if g == null or _dig == null:
		return false
	var cell := _dig.cell_at_world(world_pos)
	if not g.in_bounds_y(cell.y):
		return true
	return WorldTiles.is_solid(g.get_effective_cell(cell))


func _physics_process(delta: float) -> void:
	if _player == null or _dig == null or get_tree().paused:
		return
	_drill_cd = maxf(_drill_cd - delta, 0.0)
	var target := _player.global_position
	var hs := get_tree().get_first_node_in_group("health_system")
	var dead := hs != null and bool(hs.call("is_dead"))
	var far := float(CreatureCatalog.DESPAWN_CELLS * GameStateStore.TILE_SIZE)
	var live: Array[Creature] = []
	for c in creatures:
		if not is_instance_valid(c):
			continue
		if c.global_position.distance_to(target) > far:
			c.queue_free()
			continue
		c.tick(delta, target)
		if not dead and c.contact_cd <= 0.0 and not c.is_buried() and c.global_position.distance_to(target) <= CONTACT_RADIUS:
			c.contact_cd = CreatureCatalog.CONTACT_COOLDOWN
			if hs != null:
				hs.call("hurt", float(CreatureCatalog.def(c.kind).get("damage", 4.0)), c.kind)
		live.append(c)
	creatures = live
	_spawn_t += delta
	if _spawn_t >= CreatureCatalog.SPAWN_INTERVAL:
		_spawn_t = 0.0
		if spawning_enabled:
			_try_spawn()


## --- Drill hits ----------------------------------------------------------

func _on_drilling(dir: Vector2) -> void:
	if _drill_cd > 0.0 or creatures.is_empty():
		return
	var best: Creature = null
	var best_d := CreatureCatalog.DRILL_REACH
	for c in creatures:
		if not is_instance_valid(c):
			continue
		var to := c.global_position - _player.global_position
		var d := to.length()
		## In front of the drill, or touching the rig. Buried borers are out of reach.
		if d <= best_d and (d < 12.0 or to.normalized().dot(dir) > 0.3) and not c.is_buried():
			best = c
			best_d = d
	if best != null:
		_drill_cd = CreatureCatalog.DRILL_COOLDOWN
		hit(best, dir)


func hit(c: Creature, dir: Vector2) -> void:
	c.hp -= maxi(1, 1 + int(RigModCatalog.stat(GameStateStore.get_state(), RunSkillCatalog.DRILL_DAMAGE)))
	c.hit_flash = 0.12
	c.velocity = dir * 120.0 + Vector2(0, -40)
	c.contact_cd = maxf(c.contact_cd, 0.4)
	creature_hit.emit(c.kind, c.global_position)
	FXLibrary.camera_nudge(self, 0.6)
	if c.hp <= 0:
		_kill(c)


func _kill(c: Creature) -> void:
	var st := GameStateStore.get_state()
	var depth := _depth_at(c.global_position)
	var drops := CreatureCatalog.roll_drops(c.kind, depth)
	if st != null:
		for id in drops:
			st.add_item(str(id), int(drops[id]))
	var spr := c.get_child(0) as Sprite2D
	if spr != null:
		PixelBreakdown.spawn(spr)
	creature_killed.emit(c.kind, c.global_position, drops)
	creatures.erase(c)
	c.queue_free()


## --- Spawning --------------------------------------------------------------

func _try_spawn() -> void:
	var st := GameStateStore.get_state()
	if st == null:
		return
	var depth := _depth_at(_player.global_position)
	if creatures.size() >= CreatureCatalog.max_alive(depth):
		return
	var kind := CreatureCatalog.pick_kind(depth, randf())
	if kind == "":
		return
	var pc := _dig.cell_at_world(_player.global_position)
	var view := _view_cells()
	for _i in 14:
		var r := randi_range(CreatureCatalog.SPAWN_MIN_CELLS, CreatureCatalog.SPAWN_MAX_CELLS)
		var a := randf() * TAU
		var cell := pc + Vector2i(roundi(cos(a) * float(r)), roundi(sin(a) * float(r) * 0.6))
		if view.has_point(cell) or not _spawn_ok(st, kind, cell):
			continue
		spawn(kind, _dig.cell_world_center(cell))
		return


func _spawn_ok(st: GameStateStore, kind: String, cell: Vector2i) -> bool:
	var canon := st.wrap_cell(cell)
	if cell.y < st.local_surface_y_at(canon.x) + CreatureCatalog.MIN_ROWS_UNDERGROUND:
		return false
	if HazardCatalog.is_safe_zone(st, canon):
		return false
	var g := _grid()
	if g == null or not g.in_bounds_y(cell.y + 1):
		return false
	var here := WorldTiles.is_solid(g.get_effective_cell(cell))
	match kind:
		CreatureCatalog.BORER:
			return here
		CreatureCatalog.MITE:
			return not here and WorldTiles.is_solid(g.get_effective_cell(cell + Vector2i(0, 1)))
		_:
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					if WorldTiles.is_solid(g.get_effective_cell(cell + Vector2i(dx, dy))):
						return false
			return true


func _view_cells() -> Rect2i:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return Rect2i()
	var t := float(GameStateStore.TILE_SIZE)
	var half := get_viewport_rect().size / cam.zoom * 0.5 / t
	var c := _dig.cell_at_world(cam.get_screen_center_position())
	return Rect2i(c - Vector2i(ceili(half.x) + 1, ceili(half.y) + 1), Vector2i(ceili(half.x) * 2 + 3, ceili(half.y) * 2 + 3))


func _depth_at(pos: Vector2) -> float:
	var st := GameStateStore.get_state()
	if st == null or _dig == null:
		return 0.0
	return HazardCatalog.depth_frac(_dig.cell_at_world(pos).y, st.surface_y_tiles, st.world_height_tiles)


func _grid() -> WorldGrid:
	if _world != null and _world.has_method("get_grid"):
		return _world.call("get_grid") as WorldGrid
	return null
