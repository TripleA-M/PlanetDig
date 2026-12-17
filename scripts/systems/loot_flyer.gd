extends Node2D
class_name LootFlyer
## Loot feedback: item icons pop out of a broken block, arc to the robot, then a stacking
## "+N Item" popup floats above it. Gains with no dig this frame (craft, fish) pop at the robot.
## Listens to GameState.item_gained + DigSystem.dug; draws in world space.

const FLY_TIME := 0.42
const POPUP_TIME := 1.3
const POPUP_MERGE_TIME := 0.9
const MAX_POPUPS := 4

@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var player_path: NodePath = NodePath("../Player")

var _dig: DigSystem
var _player: Node2D
var _pending: Array[Dictionary] = [] ## gains waiting for a dug this frame
var _flyers: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _icons: Dictionary = {}
var _font: Font


func _ready() -> void:
	z_index = 40
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_player = get_node_or_null(player_path) as Node2D
	_font = ThemeDB.fallback_font
	var st := GameStateStore.get_state()
	if st != null:
		st.item_gained.connect(_on_item_gained)
	if _dig != null:
		_dig.dug.connect(_on_dug)


func _on_item_gained(id: String, amount: int) -> void:
	_pending.append({"id": id, "amount": amount})
	_flush_pending.call_deferred()


func _on_dug(cell: Vector2i, _ore: int, _atlas: int) -> void:
	if _dig == null or _pending.is_empty():
		return
	var from := _dig.cell_world_center(cell)
	for g in _pending:
		var n := mini(int(g["amount"]), 4)
		for i in n:
			_flyers.append({
				"id": g["id"], "amount": int(g["amount"]) if i == 0 else 0,
				"from": from, "t": -i * 0.05,
				"ctrl": from + Vector2(randf_range(-22, 22), randf_range(-30, -14)),
			})
	_pending.clear()


func _flush_pending() -> void:
	## Anything not claimed by a dug this frame pops straight above the robot.
	for g in _pending:
		_add_popup(str(g["id"]), int(g["amount"]))
	_pending.clear()


func _target() -> Vector2:
	return _player.global_position + Vector2(0, -6) if _player != null else global_position


func _process(delta: float) -> void:
	if _flyers.is_empty() and _popups.is_empty():
		return
	var live: Array[Dictionary] = []
	for f in _flyers:
		f["t"] = float(f["t"]) + delta
		if float(f["t"]) >= FLY_TIME:
			if int(f["amount"]) > 0:
				_add_popup(str(f["id"]), int(f["amount"]))
			continue
		live.append(f)
	_flyers = live
	var lp: Array[Dictionary] = []
	for p in _popups:
		p["t"] = float(p["t"]) + delta
		if float(p["t"]) < POPUP_TIME:
			lp.append(p)
	_popups = lp
	queue_redraw()


func _add_popup(id: String, amount: int) -> void:
	var rare := _is_rare(id)
	if has_node("/root/Sfx"):
		get_node("/root/Sfx").call("play", "pickup_rare" if rare else "pickup", 0.08, 0.0, 45)
	for p in _popups:
		if p["id"] == id and float(p["t"]) < POPUP_MERGE_TIME:
			p["amount"] = int(p["amount"]) + amount
			p["t"] = minf(float(p["t"]), 0.15)
			p["bump"] = 1.0
			return
	_popups.push_front({"id": id, "amount": amount, "t": 0.0, "bump": 1.0, "rare": rare})
	if _popups.size() > MAX_POPUPS:
		_popups.resize(MAX_POPUPS)


func _is_rare(id: String) -> bool:
	return id in [ItemCatalog.CRYSTAL, ItemCatalog.ARTIFACT, ItemCatalog.VOID_FRAGMENT, ItemCatalog.CORE_SHARD,
		ItemCatalog.EMBER_CRYSTAL, ItemCatalog.RESONANCE_ORE, ItemCatalog.SUNSTONE, ItemCatalog.WIND_GLASS]


func _icon(id: String) -> Texture2D:
	if not _icons.has(id):
		_icons[id] = ItemIconCatalog.load_icon(id)
	return _icons[id]


func _draw() -> void:
	var tgt := _target()
	for f in _flyers:
		var t := float(f["t"])
		if t < 0.0:
			continue
		var k := t / FLY_TIME
		var e := k * k * (3.0 - 2.0 * k)
		var a: Vector2 = f["from"]
		var c: Vector2 = f["ctrl"]
		var p := a.lerp(c, e).lerp(c.lerp(tgt, e), e)
		var s := 7.0 * (1.0 - 0.4 * k)
		var tex := _icon(str(f["id"]))
		if tex != null:
			draw_texture_rect(tex, Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false)
		else:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), ArtPalette.role("reward"))
	## Text is drawn at screen scale (1 / camera zoom) so it stays crisp.
	var cam := get_viewport().get_camera_2d()
	var z := cam.zoom.x if cam != null else 1.0
	var y := -22.0
	for p in _popups:
		var t := float(p["t"])
		var alpha := clampf((POPUP_TIME - t) / 0.35, 0.0, 1.0)
		var rise := minf(t, 0.4) * 14.0
		var bump := maxf(0.0, 1.0 - t * 6.0)
		var pos := tgt + Vector2(0, y - rise)
		var col := ArtPalette.light("gold") if bool(p["rare"]) else ArtPalette.light("bone")
		col.a = alpha
		var txt := "+%d %s" % [int(p["amount"]), ItemCatalog.display_name(str(p["id"]))]
		var fs := 24 if bump > 0.5 else 16
		var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var icon_px := float(fs) + 2.0
		var total := w + icon_px + 4.0
		draw_set_transform(pos, 0.0, Vector2.ONE / z)
		var x0 := -total * 0.5
		var tex := _icon(str(p["id"]))
		if tex != null:
			draw_texture_rect(tex, Rect2(Vector2(x0, -icon_px + 3.0), Vector2(icon_px, icon_px)), false, Color(1, 1, 1, alpha))
		var tp := Vector2(x0 + icon_px + 4.0, 0.0)
		DigTokens.draw_text(self, tp, txt, col, fs)
		draw_set_transform(Vector2.ZERO)
		y -= 8.5
