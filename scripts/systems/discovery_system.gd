extends Node
class_name DiscoverySystem
## Runtime side of discoveries: relic cache loot, Vault Key opening, mother-lode ore, landmark
## and effigy logging, and recovered rig logs. Sites come from GameState.discovery_sites
## (DiscoveryPlanner); numbers and text from DiscoveryCatalog. Drawn by DiscoveryFx.

signal discovery_logged(title: String, text: String)
signal cache_opened(cell: Vector2i, items: Dictionary)
signal jackpot_found(cell: Vector2i, ore: int)
signal vault_opened(cell: Vector2i, cells: int)
signal vault_locked(cell: Vector2i)

const SCAN_INTERVAL := 0.5
const VAULT_FLOOD_MAX := 80

@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var world_path: NodePath = NodePath("../World")
@export var player_path: NodePath = NodePath("../Player")

## Build-mode cheat: cells forced to count as a mother lode.
var forced_jackpots: Dictionary = {}
var _dig: DigSystem
var _world: Node
var _player: Node2D
var _scan_t: float = 0.0
var _locked_cd: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("discovery_system")
	_rng.randomize()
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_world = get_node_or_null(world_path)
	_player = get_node_or_null(player_path) as Node2D
	if _dig != null:
		_dig.dug.connect(_on_dug)
		_dig.dig_blocked.connect(_on_dig_blocked)
	var st := GameStateStore.get_state()
	if st != null:
		st.world_regenerated.connect(func(_i: Dictionary) -> void: forced_jackpots.clear())


func _process(delta: float) -> void:
	_locked_cd = maxf(_locked_cd - delta, 0.0)
	_scan_t += delta
	if _scan_t < SCAN_INTERVAL or _player == null or _dig == null:
		return
	_scan_t = 0.0
	_check_sites()


## --- Mother lode -------------------------------------------------------------

func is_jackpot(cell: Vector2i, atlas: int) -> bool:
	var st := GameStateStore.get_state()
	if st == null:
		return false
	var c := st.wrap_cell(cell)
	if forced_jackpots.has(c):
		return true
	return DiscoveryCatalog.is_jackpot(st, c, atlas)


## --- Digs ----------------------------------------------------------------

func _on_dug(cell: Vector2i, _ore: int, atlas: int) -> void:
	var st := GameStateStore.get_state()
	if st == null:
		return
	var c := st.wrap_cell(cell)
	if atlas == WorldTiles.RELIC_CACHE:
		open_cache(cell)
	elif is_jackpot(cell, atlas):
		forced_jackpots.erase(c)
		var depth := HazardCatalog.depth_frac(c.y, st.surface_y_tiles, st.world_height_tiles)
		var ore := int(round(float(_rng.randi_range(DiscoveryCatalog.JACKPOT_ORE.x, DiscoveryCatalog.JACKPOT_ORE.y)) * HazardCatalog.ore_mult(depth)))
		st.add_ore(ore)
		var item := DigLootCatalog.tile_item(atlas)
		if item != "":
			st.add_item(item, 2)
		jackpot_found.emit(cell, ore)
		discovery_logged.emit("MOTHER LODE", "+%d ore" % ore)


func open_cache(cell: Vector2i) -> Dictionary:
	var st := GameStateStore.get_state()
	if st == null:
		return {}
	var c := st.wrap_cell(cell)
	var depth := HazardCatalog.depth_frac(c.y, st.surface_y_tiles, st.world_height_tiles)
	var site := site_at(c)
	var in_vault := not site.is_empty() and str(site.get("kind", "")) == "vault"
	var extra := int(RigModCatalog.stat(st, RunSkillCatalog.CACHE_ROLLS))
	var items := DiscoveryCatalog.roll_cache(depth, in_vault, _rng, extra)
	if not site.is_empty() and str(site.get("kind", "")) == "landmark":
		var lm: Dictionary = DiscoveryCatalog.LANDMARKS.get(str(site.get("id", "")), {})
		if not lm.is_empty():
			var it := str(lm["item"])
			items[it] = int(items.get(it, 0)) + 4
	for id in items:
		if str(id) == ItemCatalog.ORE:
			st.add_ore(int(items[id]))
		elif int(items[id]) > 0:
			st.add_item(str(id), int(items[id]))
	cache_opened.emit(cell, items)
	## Twin wreck: its own log, once. Other caches: a chance of the next unread log.
	if not site.is_empty() and str(site.get("id", "")) == DiscoveryCatalog.TWIN_WRECK:
		if st.mark_site_logged("log:twin_wreck"):
			discovery_logged.emit("LOG RECOVERED", DiscoveryCatalog.TWIN_WRECK_LOG)
			return items
	if in_vault or _rng.randf() < DiscoveryCatalog.LOG_CHANCE:
		var idx := st.take_next_log()
		if idx >= 0:
			discovery_logged.emit(DiscoveryCatalog.log_title(idx), DiscoveryCatalog.LOGS[idx])
	return items


## --- Vaults --------------------------------------------------------------

func _on_dig_blocked(cell: Vector2i, atlas: int, _hardness: int) -> void:
	if atlas != WorldTiles.VAULT_SEAL:
		return
	var st := GameStateStore.get_state()
	if st == null:
		return
	if st.item_count(ItemCatalog.VAULT_KEY) <= 0:
		if _locked_cd <= 0.0:
			_locked_cd = 2.5
			vault_locked.emit(cell)
			discovery_logged.emit("VAULT SEALED", "Rune lock. Needs a Vault Key.")
		return
	st.spend_items({ItemCatalog.VAULT_KEY: 1})
	var n := open_vault(cell)
	discovery_logged.emit("VAULT OPEN", "Seal broken. %d plates fell." % n)


## Removes every vault seal connected to `cell`. Returns how many cells opened.
func open_vault(cell: Vector2i) -> int:
	var g := _grid()
	if g == null:
		return 0
	var todo: Array[Vector2i] = [cell]
	var seen := {}
	var opened: Array[Vector2i] = []
	while not todo.is_empty() and opened.size() < VAULT_FLOOD_MAX:
		var c: Vector2i = todo.pop_back()
		if seen.has(c):
			continue
		seen[c] = true
		if g.get_effective_cell(c) != WorldTiles.VAULT_SEAL:
			continue
		opened.append(c)
		for off in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			todo.append(c + off)
	var layer: TileMapLayer = _dig.get_layer() if _dig != null else null
	for c in opened:
		g.dig_out(c)
		if layer != null:
			layer.erase_cell(c)
		_dig.forget_cell_hp(c)
	vault_opened.emit(cell, opened.size())
	var st := GameStateStore.get_state()
	if st != null:
		st.request_save("vault", false)
	return opened.size()


## --- Sites -----------------------------------------------------------------

## Site dict whose rect holds the canonical cell, or {}.
func site_at(canonical: Vector2i) -> Dictionary:
	var st := GameStateStore.get_state()
	if st == null:
		return {}
	for s in st.discovery_sites:
		var r: Array = s.get("rect", [])
		if r.size() < 4:
			continue
		var dx := posmod(canonical.x - int(r[0]), st.world_width_tiles)
		var dy := canonical.y - int(r[1])
		if dx < int(r[2]) and dy >= 0 and dy < int(r[3]):
			return s
	return {}


func _check_sites() -> void:
	var st := GameStateStore.get_state()
	if st == null or st.discovery_sites.is_empty():
		return
	var pc := st.wrap_cell(_dig.cell_at_world(_player.global_position))
	var w := st.world_width_tiles
	for s in st.discovery_sites:
		var kind := str(s.get("kind", ""))
		var id := str(s.get("id", ""))
		if kind != "landmark" and id != DiscoveryCatalog.RUIN_EFFIGY:
			continue
		var dx := absi(posmod(pc.x - int(s.get("x", 0)), w))
		dx = mini(dx, w - dx)
		var dy := absi(pc.y - int(s.get("y", 0)))
		if dx > DiscoveryCatalog.LANDMARK_LOG_RADIUS or dy > DiscoveryCatalog.LANDMARK_LOG_RADIUS:
			continue
		if kind == "landmark":
			if st.mark_site_logged("landmark:" + id):
				discovery_logged.emit("LANDMARK LOGGED", DiscoveryCatalog.landmark_name(id).to_upper())
		elif st.mark_site_logged("effigy:%d,%d" % [int(s.get("x", 0)), int(s.get("y", 0))]):
			discovery_logged.emit("STRUCTURE LOGGED", DiscoveryCatalog.EFFIGY_LOG)


func _grid() -> WorldGrid:
	if _world != null and _world.has_method("get_grid"):
		return _world.call("get_grid") as WorldGrid
	return null
