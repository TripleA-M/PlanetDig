extends Node2D
class_name CaveLights
## Glow from emissive tiles (magma, crystal, gems, toxic rock) near the camera, so dark caves
## have light pockets. A small pool of LitPointLight2D is reassigned to the brightest clusters
## every SCAN_INTERVAL. Which tiles glow and how: TerrainLook.emissive(). Lives under World
## (world units); TileWorld attaches it next to TerrainDecor.

const POOL_SIZE := 14
const SCAN_INTERVAL := 0.5
## Cells are grouped into CLUSTER×CLUSTER blocks; one light per block at most.
const CLUSTER := 3
const VIEW_MARGIN := 4
## Lights only matter below the surface; skip the sky.
const SURFACE_SKIP_TILES := 2

const _LIGHT_SCRIPT := preload("res://addons/lit/nodes/lit_point_light_2d.gd")

var _grid: WorldGrid
var _ground: TileMapLayer
var _pool: Array[Node2D] = []
var _timer: float = 0.0
var _t: float = 0.0
var _phase: Array[float] = []
var _base_energy: Array[float] = []


func setup(grid: WorldGrid, ground: TileMapLayer) -> void:
	_grid = grid
	_ground = ground
	name = "CaveLights"
	for i in POOL_SIZE:
		var l := _LIGHT_SCRIPT.new() as Node2D
		l.name = "CaveLight%d" % i
		l.set("lit_version", "1.1.6")
		l.set("enabled", false)
		add_child(l)
		_pool.append(l)
		_phase.append(randf() * TAU)
		_base_energy.append(0.0)


func _process(delta: float) -> void:
	if _grid == null or _grid.width <= 0:
		return
	_t += delta
	## Gentle flicker so magma and crystals feel alive.
	for i in _pool.size():
		var l := _pool[i]
		if bool(l.get("enabled")):
			l.set("energy", _base_energy[i] * (0.88 + 0.12 * sin(_t * 3.1 + _phase[i])))
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = SCAN_INTERVAL
	_scan()


func _scan() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var half := get_viewport().get_visible_rect().size / cam.zoom * 0.5
	var c := cam.get_screen_center_position()
	var tl := _cell_at(c - half)
	var br := _cell_at(c + half)
	var x0 := tl.x - VIEW_MARGIN
	var x1 := br.x + VIEW_MARGIN
	var y0 := maxi(0, tl.y - VIEW_MARGIN)
	var y1 := mini(_grid.height - 1, br.y + VIEW_MARGIN)
	var st := GameStateStore.get_state()
	var surf := GameStateStore.SURFACE_Y_TILES
	## block key -> {score, x, y, n, spec}
	var blocks: Dictionary = {}
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var a := _grid.get_effective(x, y)
			if a == WorldTiles.AIR:
				continue
			var spec := TerrainLook.emissive(a)
			if spec.is_empty():
				continue
			if st != null and y <= st.local_surface_y_at(x) + SURFACE_SKIP_TILES:
				continue
			elif st == null and y <= surf + SURFACE_SKIP_TILES:
				continue
			## Tiles next to open air light the cave; buried ones glow much less.
			var open := _grid.get_effective(x, y - 1) == WorldTiles.AIR \
				or _grid.get_effective(x, y + 1) == WorldTiles.AIR \
				or _grid.get_effective(x - 1, y) == WorldTiles.AIR \
				or _grid.get_effective(x + 1, y) == WorldTiles.AIR
			var w := float(spec["energy"]) * (1.0 if open else 0.25)
			var key := Vector2i(floori(float(x) / CLUSTER), floori(float(y) / CLUSTER))
			var b: Dictionary = blocks.get(key, {"score": 0.0, "x": 0.0, "y": 0.0, "n": 0, "spec": spec})
			b["score"] = float(b["score"]) + w
			b["x"] = float(b["x"]) + float(x)
			b["y"] = float(b["y"]) + float(y)
			b["n"] = int(b["n"]) + 1
			if float(spec["energy"]) > float((b["spec"] as Dictionary)["energy"]):
				b["spec"] = spec
			blocks[key] = b
	var list := blocks.values()
	list.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p["score"]) > float(q["score"]))
	for i in _pool.size():
		var l := _pool[i]
		if i >= list.size():
			l.set("enabled", false)
			continue
		var b: Dictionary = list[i]
		var n := float(b["n"])
		var spec: Dictionary = b["spec"]
		var e := float(spec["energy"]) * clampf(float(b["score"]) / float(spec["energy"]) / 3.0, 0.35, 1.0)
		l.global_position = _cell_center(Vector2(float(b["x"]) / n, float(b["y"]) / n))
		l.set("color", spec["color"])
		l.set("range", float(spec["range"]))
		_base_energy[i] = e
		l.set("energy", e)
		l.set("enabled", true)


func _cell_at(world: Vector2) -> Vector2i:
	if _ground != null:
		return _ground.local_to_map(_ground.to_local(world))
	var tile := float(GameStateStore.TILE_SIZE)
	return Vector2i(int(floor(world.x / tile)), int(floor(world.y / tile)))


## Centre of a (fractional) cell in world space, through the Ground transform.
func _cell_center(cell: Vector2) -> Vector2:
	var tile := float(GameStateStore.TILE_SIZE)
	if _ground != null:
		var base := _ground.to_global(_ground.map_to_local(Vector2i.ZERO))
		return base + cell * tile
	return (cell + Vector2(0.5, 0.5)) * tile
