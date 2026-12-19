extends Node2D
class_name EventSystem
## Random world events every few minutes of play (EventCatalog):
##   meteor  warning streak, then a crater near the rig lined with star iron (METEORITE)
##   storm   forced storm weather (WeatherSystem.start_storm) with bolts aimed near a rig in the open
##   trader  a drone hovers nearby for a while; E opens TradePanel
## Crater cells are normal world changes, so they save. Events themselves do not.

signal event_message(title: String, text: String)
signal meteor_warned(cell: Vector2i)
signal meteor_impacted(cell: Vector2i)
signal storm_started
signal trader_arrived
signal trader_left

const PROTECTED := [WorldTiles.LAKE, WorldTiles.MAGMA_ROCK, WorldTiles.VAULT_SEAL, WorldTiles.RELIC_CACHE]
const PX := 2.0 ## art pixel size in world units

@export var world_path: NodePath = NodePath("../World")
@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var player_path: NodePath = NodePath("../Player")
@export var health_path: NodePath = NodePath("../HealthSystem")
@export var weather_path: NodePath = NodePath("../WeatherSystem")
@export var falling_path: NodePath = NodePath("../FallingBlockSystem")

## Off in tests that must not be interrupted.
var auto_events: bool = true
var _next_in: float = EventCatalog.FIRST_DELAY
var _rng := RandomNumberGenerator.new()
var _world: Node
var _dig: DigSystem
var _player: Node2D
var _health: Node
var _weather: Node
var _falling: Node

## Meteor in flight: {cell, left, from}.
var _meteor: Dictionary = {}
var _storm_warn: float = -1.0
var _storm_on: bool = false
var _bolt_in: float = 0.0
var _lightning_hooked: bool = false
## Trader: {anchor, left, offers, leave}.
var _trader: Dictionary = {}
var _trade_panel: TradePanel
var _prompt: Control
var _sparks: Array = [] ## {p, v, life, max, c}
var _rings: Array = [] ## {p, t, max, c}
var _t: float = 0.0


func _ready() -> void:
	add_to_group("event_system")
	z_index = 30
	_rng.randomize()
	_world = get_node_or_null(world_path)
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_player = get_node_or_null(player_path) as Node2D
	_health = get_node_or_null(health_path)
	_weather = get_node_or_null(weather_path)
	_falling = get_node_or_null(falling_path)
	_trade_panel = TradePanel.new()
	add_child(_trade_panel)
	_prompt = DigMenuChrome.prompt_caption([{"action": "dig"}, " TRADE"])
	_prompt.visible = false
	_prompt.z_index = 5
	add_child(_prompt)
	var st := GameStateStore.get_state()
	if st != null:
		st.world_regenerated.connect(func(_i: Dictionary) -> void: _clear())


func _clear() -> void:
	_meteor = {}
	_trader = {}
	_storm_warn = -1.0
	_sparks.clear()
	_rings.clear()
	_prompt.visible = false
	queue_redraw()


## Start an event now (also the build-mode cheats). Returns false if one of that kind is running.
func trigger(kind: String) -> bool:
	match kind:
		EventCatalog.METEOR:
			return _start_meteor()
		EventCatalog.STORM:
			return _start_storm()
		EventCatalog.TRADER:
			return _start_trader()
	return false


func is_busy() -> bool:
	return not _meteor.is_empty() or not _trader.is_empty() or _storm_warn >= 0.0 or _storm_on


func _process(delta: float) -> void:
	_t += delta
	if _player == null or _dig == null:
		return
	if auto_events and not _is_dead():
		_next_in -= delta
		if _next_in <= 0.0:
			_next_in = _rng.randf_range(EventCatalog.GAP.x, EventCatalog.GAP.y)
			if not is_busy():
				trigger(EventCatalog.pick(_rng))
	_tick_meteor(delta)
	_tick_storm(delta)
	_tick_trader(delta)
	_tick_fx(delta)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _trader.is_empty() or _trade_panel.is_open() or not event.is_action_pressed("dig"):
		return
	if _near_trader():
		_trade_panel.open_panel(_trader["offers"])
		get_viewport().set_input_as_handled()


## --- Meteor -------------------------------------------------------------------

func _start_meteor() -> bool:
	if not _meteor.is_empty():
		return false
	var st := GameStateStore.get_state()
	var g := _grid()
	if st == null or g == null:
		return false
	var pc := _dig.cell_at_world(_player.global_position)
	var off := _rng.randi_range(EventCatalog.METEOR_OFFSET.x, EventCatalog.METEOR_OFFSET.y)
	var x := pc.x + off * (1 if _rng.randf() < 0.5 else -1)
	var top := _ground_top(g, x)
	if top < 0:
		return false
	var cell := Vector2i(x, top)
	_meteor = {"cell": cell, "left": EventCatalog.METEOR_WARN_SEC,
		"dir": -1.0 if _rng.randf() < 0.5 else 1.0}
	event_message.emit(EventCatalog.METEOR_TITLE, EventCatalog.METEOR_TEXT)
	meteor_warned.emit(cell)
	return true


## First solid row in column x, searched from above the generated surface.
func _ground_top(g: WorldGrid, x: int) -> int:
	var st := GameStateStore.get_state()
	var sy := st.local_surface_y_at(posmod(x, maxi(st.world_width_tiles, 1)))
	for y in range(maxi(sy - 14, 0), sy + 40):
		if not g.is_empty(x, y):
			return y
	return -1


func _meteor_pos(t: float) -> Vector2:
	var end := _dig.cell_world_center(_meteor["cell"])
	var start := end + Vector2(-float(_meteor["dir"]) * 520.0, -760.0)
	return start.lerp(end, t)


func _tick_meteor(delta: float) -> void:
	if _meteor.is_empty():
		return
	_meteor["left"] = float(_meteor["left"]) - delta
	var k := 1.0 - float(_meteor["left"]) / EventCatalog.METEOR_WARN_SEC
	if k > 0.15 and _rng.randf() < 0.8:
		var head := _meteor_pos(k * k)
		_spark(head, Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-30, 10)), 0.5,
			ArtPalette.tone("ember", _rng.randi_range(1, 3)))
	if float(_meteor["left"]) <= 0.0:
		var cell: Vector2i = _meteor["cell"]
		_meteor = {}
		impact(cell)


## Carve a crater at `cell` (top ground cell), line its floor with star iron, hurt a rig nearby.
func impact(cell: Vector2i) -> void:
	var g := _grid()
	var st := GameStateStore.get_state()
	if g == null or st == null:
		return
	var r := EventCatalog.METEOR_RADIUS
	var ry := float(r) * 0.8
	var center := cell + Vector2i(0, 1)
	var floor_cells: Array[Vector2i] = []
	for dx in range(-r, r + 1):
		var deepest := -1
		for dy in range(-r, r + 1):
			var fx := float(dx) / float(r)
			var fy := float(dy) / ry
			if fx * fx + fy * fy > 1.0:
				continue
			var c := st.wrap_cell(center + Vector2i(dx, dy))
			if not g.in_bounds_y(c.y):
				continue
			var a := g.get_effective(c.x, c.y)
			if a == WorldGrid.EMPTY or PROTECTED.has(a):
				continue
			g.erase(c.x, c.y)
			deepest = maxi(deepest, center.y + dy)
		var below := Vector2i(center.x + dx, maxi(deepest, center.y) + 1)
		var bc := st.wrap_cell(below)
		if g.in_bounds_y(bc.y) and not g.is_empty(bc.x, bc.y) and not PROTECTED.has(g.get_effective(bc.x, bc.y)):
			floor_cells.append(bc)
	## Star iron in the middle of the floor, scorched iron rock around it.
	floor_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return absi(a.x - center.x) < absi(b.x - center.x))
	var cores := _rng.randi_range(EventCatalog.METEOR_CORE_CELLS.x, EventCatalog.METEOR_CORE_CELLS.y)
	for i in floor_cells.size():
		var fc := floor_cells[i]
		if i < cores:
			g.set_atlas(fc.x, fc.y, WorldTiles.METEORITE)
			var under := st.wrap_cell(fc + Vector2i(0, 1))
			if i < 2 and g.in_bounds_y(under.y) and not PROTECTED.has(g.get_effective(under.x, under.y)):
				g.set_atlas(under.x, under.y, WorldTiles.METEORITE)
		elif _rng.randf() < EventCatalog.METEOR_RIM_CHANCE:
			g.set_atlas(fc.x, fc.y, WorldTiles.IRON_ROCK)
	if _falling != null and _falling.has_method("wake_around"):
		for dx in [-r - 1, -r, r, r + 1]:
			_falling.call("wake_around", st.wrap_cell(center + Vector2i(dx, 0)))
	st.request_save("meteor", false)
	## Damage and juice.
	var at := _dig.cell_world_center(center)
	var ts := float(GameStateStore.TILE_SIZE)
	var dist := _player.global_position.distance_to(at) / ts
	if dist <= EventCatalog.METEOR_HURT_RADIUS and _health != null and _health.has_method("hurt"):
		var dmg := EventCatalog.METEOR_DAMAGE * (1.0 - 0.6 * dist / EventCatalog.METEOR_HURT_RADIUS)
		_health.call("hurt", roundf(dmg), "meteor")
	FXLibrary.camera_nudge(self, clampf(5.0 - dist * 0.12, 1.2, 5.0))
	for i in 46:
		var v := Vector2(_rng.randf_range(-170, 170), _rng.randf_range(-260, -60))
		var c := ArtPalette.tone("ember", _rng.randi_range(0, 3)) if i % 3 == 0 else Color(0.32, 0.3, 0.3)
		_spark(at, v, _rng.randf_range(0.6, 1.3), c)
	_rings.append({"p": at, "t": 0.0, "max": 0.6, "c": ArtPalette.tone("ember", 2)})
	meteor_impacted.emit(center)
	event_message.emit(EventCatalog.IMPACT_TITLE, EventCatalog.IMPACT_TEXT)


## --- Storm --------------------------------------------------------------------

func _start_storm() -> bool:
	if _storm_warn >= 0.0 or _storm_on or _weather == null or not _weather.has_method("start_storm"):
		return false
	_storm_warn = EventCatalog.STORM_WARN_SEC
	event_message.emit(EventCatalog.STORM_TITLE, EventCatalog.STORM_TEXT)
	return true


func _tick_storm(delta: float) -> void:
	if _storm_warn >= 0.0:
		_storm_warn -= delta
		if _storm_warn < 0.0:
			_weather.call("start_storm", EventCatalog.STORM_SEC)
			_storm_on = true
			_bolt_in = _rng.randf_range(EventCatalog.STORM_BOLT_GAP.x, EventCatalog.STORM_BOLT_GAP.y)
			_hook_lightning()
			storm_started.emit()
		return
	if not _storm_on:
		return
	if not bool(_weather.call("is_storm")):
		_storm_on = false
		event_message.emit(EventCatalog.STORM_END_TITLE, EventCatalog.STORM_END_TEXT)
		return
	_bolt_in -= delta
	if _bolt_in > 0.0:
		return
	_bolt_in = _rng.randf_range(EventCatalog.STORM_BOLT_GAP.x, EventCatalog.STORM_BOLT_GAP.y)
	if not _in_open():
		return
	var lit: WeatherLightning = _weather.call("get_lightning")
	if lit != null:
		var ts := float(GameStateStore.TILE_SIZE)
		var pc := _dig.cell_at_world(_player.global_position)
		var cx := pc.x + _rng.randi_range(-EventCatalog.STORM_BOLT_SPREAD, EventCatalog.STORM_BOLT_SPREAD)
		var gy := pc.y + 1
		var g := _grid()
		for y in range(pc.y - 8, pc.y + 12):
			if g != null and not g.is_empty(cx, y):
				gy = y
				break
		var hit := _dig.cell_world_center(Vector2i(cx, gy)) - Vector2(0, ts * 0.5)
		lit.strike_at(hit.x, NAN, hit.y)
		if g != null and _rng.randf() < SurfaceVeinCatalog.FUSE_CHANCE:
			fuse(Vector2i(cx, gy))


func _hook_lightning() -> void:
	if _lightning_hooked:
		return
	var lit: WeatherLightning = _weather.call("get_lightning")
	if lit != null:
		lit.struck.connect(_on_struck)
		_lightning_hooked = true


func _on_struck(ground: Vector2) -> void:
	for i in 10:
		_spark(ground, Vector2(_rng.randf_range(-90, 90), _rng.randf_range(-140, -30)), 0.45,
			ArtPalette.tone("ice", _rng.randi_range(1, 3)))
	if not _storm_on or not _in_open():
		return
	var ts := float(GameStateStore.TILE_SIZE)
	if absf(_player.global_position.x - ground.x) > EventCatalog.STORM_BOLT_HURT * ts:
		return
	if absf(_player.global_position.y - ground.y) > ts * 4.0:
		return
	if _health != null and _health.has_method("hurt"):
		_health.call("hurt", EventCatalog.STORM_BOLT_DAMAGE, "lightning")


## Storm rare spawn: a bolt fuses the ground cell it hit into fused glass.
func fuse(cell: Vector2i) -> bool:
	var g := _grid()
	var st := GameStateStore.get_state()
	if g == null or st == null:
		return false
	var c := st.wrap_cell(cell)
	if not g.in_bounds_y(c.y) or g.is_empty(c.x, c.y):
		return false
	var a := g.get_effective(c.x, c.y)
	if PROTECTED.has(a) or WorldTiles.dig_hardness(a) > 1 or a == WorldTiles.FUSED_GLASS:
		return false
	g.set_atlas(c.x, c.y, WorldTiles.FUSED_GLASS)
	return true


## True when the rig stands with open sky above it (no ground in the next few cells up).
func _in_open() -> bool:
	var g := _grid()
	var st := GameStateStore.get_state()
	if g == null or st == null:
		return false
	var pc := _dig.cell_at_world(_player.global_position)
	if pc.y > st.local_surface_y_at(posmod(pc.x, maxi(st.world_width_tiles, 1))) + 6:
		return false
	for i in range(1, EventCatalog.STORM_COVER_CELLS + 1):
		var c := st.wrap_cell(pc - Vector2i(0, i))
		if g.in_bounds_y(c.y) and not g.is_empty(c.x, c.y):
			return false
	return true


## --- Trader drone ---------------------------------------------------------------

func _start_trader() -> bool:
	if not _trader.is_empty():
		return false
	var ts := float(GameStateStore.TILE_SIZE)
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	_trader = {
		"anchor": _player.global_position + Vector2(side * ts * 3.0, -ts * 2.0),
		"left": EventCatalog.TRADER_STAY_SEC,
		"offers": EventCatalog.roll_trades(_rng),
		"leave": 0.0,
		"from": _player.global_position + Vector2(side * ts * 5.0, -ts * 30.0),
		"arrive": 0.0,
	}
	event_message.emit(EventCatalog.TRADER_TITLE, EventCatalog.TRADER_TEXT)
	trader_arrived.emit()
	return true


func _trader_pos() -> Vector2:
	var anchor: Vector2 = _trader["anchor"]
	var bob := Vector2(0, roundf(sin(_t * 2.4) * 3.0))
	var arrive := float(_trader["arrive"])
	var p := (_trader["from"] as Vector2).lerp(anchor, 1.0 - pow(1.0 - arrive, 3.0))
	if float(_trader["leave"]) > 0.0:
		p += Vector2(0, -float(_trader["leave"]) * float(_trader["leave"]) * 260.0)
	return (p + bob).round()


func _near_trader() -> bool:
	if _trader.is_empty() or float(_trader["leave"]) > 0.0:
		return false
	var ts := float(GameStateStore.TILE_SIZE)
	return _player.global_position.distance_to(_trader_pos()) <= EventCatalog.TRADER_REACH * ts


func _tick_trader(delta: float) -> void:
	if _trader.is_empty():
		_prompt.visible = false
		return
	_trader["arrive"] = minf(float(_trader["arrive"]) + delta / 2.0, 1.0)
	## Drift after the rig so it stays reachable.
	var ts := float(GameStateStore.TILE_SIZE)
	var anchor: Vector2 = _trader["anchor"]
	var want := _player.global_position + Vector2(signf(anchor.x - _player.global_position.x) * ts * 3.0, -ts * 2.0)
	if anchor.distance_to(_player.global_position) > ts * 7.0:
		_trader["anchor"] = anchor.lerp(want, minf(delta * 0.8, 1.0))
	if float(_trader["leave"]) > 0.0:
		_trader["leave"] = float(_trader["leave"]) + delta
		if float(_trader["leave"]) > 2.0:
			_trader = {}
			_prompt.visible = false
		return
	_trader["left"] = float(_trader["left"]) - delta
	if float(_trader["left"]) <= 0.0:
		_trade_panel.close_panel()
		_trader["leave"] = 0.001
		event_message.emit(EventCatalog.TRADER_LEAVE_TITLE, EventCatalog.TRADER_LEAVE_TEXT)
		trader_left.emit()
		return
	var near := _near_trader()
	_prompt.visible = near
	if near:
		_prompt.position = _trader_pos() + Vector2(-_prompt.size.x * 0.5, -30.0)


## --- Shared FX --------------------------------------------------------------------

func _spark(p: Vector2, v: Vector2, life: float, c: Color) -> void:
	if _sparks.size() > 220:
		return
	_sparks.append({"p": p, "v": v, "life": life, "max": life, "c": c})


func _tick_fx(delta: float) -> void:
	for i in range(_sparks.size() - 1, -1, -1):
		var s: Dictionary = _sparks[i]
		s["life"] = float(s["life"]) - delta
		if float(s["life"]) <= 0.0:
			_sparks.remove_at(i)
			continue
		s["v"] = (s["v"] as Vector2) + Vector2(0, 420.0 * delta)
		s["p"] = (s["p"] as Vector2) + (s["v"] as Vector2) * delta
	for i in range(_rings.size() - 1, -1, -1):
		var r: Dictionary = _rings[i]
		r["t"] = float(r["t"]) + delta
		if float(r["t"]) >= float(r["max"]):
			_rings.remove_at(i)


func _draw() -> void:
	if not _meteor.is_empty():
		_draw_meteor()
	if not _trader.is_empty():
		_draw_trader()
	for s in _sparks:
		var c: Color = s["c"]
		c.a = clampf(float(s["life"]) / float(s["max"]) * 1.4, 0.0, 1.0)
		var p := ((s["p"] as Vector2) / PX).floor() * PX
		draw_rect(Rect2(p, Vector2(PX, PX)), c)
	for r in _rings:
		var k := float(r["t"]) / float(r["max"])
		var c2: Color = r["c"]
		c2.a = 1.0 - k
		draw_arc(r["p"], 8.0 + k * 90.0, 0.0, TAU, 28, c2, 2.0)


func _draw_meteor() -> void:
	var k := 1.0 - float(_meteor["left"]) / EventCatalog.METEOR_WARN_SEC
	var target := _dig.cell_world_center(_meteor["cell"])
	## Blinking target chevrons over the impact point.
	if int(_t * 4.0) % 2 == 0:
		var red := ArtPalette.tone("ember", 1)
		for i in 3:
			var y := target.y - 30.0 - float(i) * 6.0
			draw_rect(Rect2(target.x - 6.0 + float(i) * 2.0, y, 12.0 - float(i) * 4.0, PX), red)
	if k < 0.15:
		return
	var head := _meteor_pos(k * k)
	var back := _meteor_pos(maxf(k * k - 0.12, 0.0))
	for i in 10:
		var t := float(i) / 10.0
		var p := (back.lerp(head, t) / PX).floor() * PX
		var c := ArtPalette.tone("ember", mini(3, int(t * 4.0)), t)
		var sz := PX * (1.0 + t * 2.0)
		draw_rect(Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), c)
	draw_rect(Rect2((head / PX).floor() * PX - Vector2(4, 4), Vector2(8, 8)), ArtPalette.tone("ember", 3))
	draw_rect(Rect2((head / PX).floor() * PX - Vector2(2, 2), Vector2(4, 4)), Color(1, 1, 0.9))


func _draw_trader() -> void:
	var p := _trader_pos()
	var leave := float(_trader["leave"])
	var a := 1.0 - clampf(leave / 2.0, 0.0, 1.0)
	var iron := ArtPalette.tone("iron", 2, a)
	var dark := ArtPalette.tone("iron", 0, a)
	var brass := ArtPalette.tone("brass", 2, a)
	## Rotor: two blades that alternate each frame step.
	var blade := 10.0 if int(_t * 18.0) % 2 == 0 else 6.0
	draw_rect(Rect2(p + Vector2(-blade, -10), Vector2(blade * 2.0, PX)), ArtPalette.tone("iron", 3, a))
	draw_rect(Rect2(p + Vector2(-1, -8), Vector2(PX, 2)), dark)
	## Body, eye and a crate on a hook.
	draw_rect(Rect2(p + Vector2(-8, -6), Vector2(16, 10)), dark)
	draw_rect(Rect2(p + Vector2(-7, -5), Vector2(14, 8)), iron)
	var eye := ArtPalette.tone("cyan", 2 + int(_t * 3.0) % 2, a)
	draw_rect(Rect2(p + Vector2(-2, -3), Vector2(4, 4)), eye)
	draw_rect(Rect2(p + Vector2(-1, 4), Vector2(PX, 4)), dark)
	draw_rect(Rect2(p + Vector2(-5, 8), Vector2(10, 8)), brass)
	draw_rect(Rect2(p + Vector2(-5, 11), Vector2(10, PX)), ArtPalette.tone("brass", 0, a))


## --- Helpers ----------------------------------------------------------------------

func _grid() -> WorldGrid:
	if _world == null or not _world.has_method("get_grid"):
		return null
	return _world.call("get_grid") as WorldGrid


func _is_dead() -> bool:
	return _health != null and _health.has_method("is_dead") and bool(_health.call("is_dead"))
