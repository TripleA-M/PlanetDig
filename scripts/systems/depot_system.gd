extends Node2D
class_name DepotSystem
## The incinerator depot. On the surface, B builds it where the rig stands (once per run); next to
## it, B burns the whole cargo hold down: material joins stock (usable for crafting) and ground
## pays credits. It also keeps GameState.at_surface current, which gates crafting.
## Underground, B stays the blast charge key (BlastSystem).

signal built
signal incinerated(units: int, credits: int)

@export var dig_system_path: NodePath = NodePath("../DigSystem")
@export var player_path: NodePath = NodePath("../Player")
## How close (tiles) the rig must be to feed the incinerator.
@export var reach_tiles: float = 4.0

## The incinerator is two tiles wide; depot_x is its left tile. Art pixels are world pixels.
const WIDTH_TILES := 2
const NOTICE_SEC := 2.4

var _dig: DigSystem
var _player: Node2D
var _notice: Label
var _notice_left: float = 0.0
var _flash: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	add_to_group("depot_system")
	z_index = 0
	_dig = get_node_or_null(dig_system_path) as DigSystem
	_player = get_node_or_null(player_path) as Node2D
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_notice = Label.new()
	_notice.add_theme_font_size_override("font_size", 16)
	_notice.add_theme_color_override("font_color", ArtPalette.tone("ember", 3))
	_notice.add_theme_color_override("font_outline_color", ArtPalette.OUTLINE)
	_notice.add_theme_constant_override("outline_size", 6)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_notice.offset_top = -150.0
	_notice.offset_left = -400.0
	_notice.offset_right = 400.0
	_notice.modulate.a = 0.0
	layer.add_child(_notice)
	var state := GameStateStore.get_state()
	if state != null:
		state.depot_changed.connect(queue_redraw)


## The player's cell, or (-9999, -9999) without a player or dig layer.
func _player_cell() -> Vector2i:
	if _player == null:
		_player = get_node_or_null(player_path) as Node2D
	if _dig == null:
		_dig = get_node_or_null(dig_system_path) as DigSystem
	if _player == null or _dig == null or _dig.get_layer() == null:
		return Vector2i(-9999, -9999)
	return _dig.cell_at_world(_player.global_position)


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(_flash - delta, 0.0)
	if _notice_left > 0.0:
		_notice_left = maxf(_notice_left - delta, 0.0)
		_notice.modulate.a = clampf(_notice_left / 0.5, 0.0, 1.0)
	var state := GameStateStore.get_state()
	if state == null or state.world_width_tiles <= 0:
		return
	var cell := _player_cell()
	if cell.x > -9000:
		var sy := state.local_surface_y_at(posmod(cell.x, state.world_width_tiles))
		## The crash crater counts as surface (the rig wakes up in it).
		var health := get_tree().get_first_node_in_group("health_system") as HealthSystem
		state.at_surface = cell.y <= sy or (health != null and health.is_at_crash_site())
	visible = state.has_depot() and cell.x > -9000
	if visible:
		var vcell := state.nearest_virtual_cell(cell, Vector2i(state.depot_x, state.local_surface_y_at(state.depot_x)))
		var center := _dig.cell_world_center(vcell)
		var half := float(GameStateStore.TILE_SIZE) * 0.5
		## Centre of the two-tile footprint, standing on the ground line.
		global_position = Vector2(center.x + half, center.y - half + float(_support_offset(vcell)) * float(GameStateStore.TILE_SIZE))
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused or not event.is_action_pressed("depot") or event.is_echo():
		return
	var state := GameStateStore.get_state()
	if state == null or not state.at_surface:
		return ## Underground, B is the blast charge.
	get_viewport().set_input_as_handled()
	press_depot()


## B on the surface: build, burn the hold, or point at the incinerator. Returns what happened.
func press_depot() -> String:
	var state := GameStateStore.get_state()
	var cell := _player_cell()
	if state == null or cell.x < -9000:
		return ""
	if not state.has_depot():
		var left := build_site(cell)
		if left == NO_SITE:
			_say("NEEDS TWO SOLID BLOCKS UNDER IT. STAND ON FLAT GROUND.")
			return "no_site"
		state.set_depot_x(posmod(left, state.world_width_tiles))
		Sfx.play("ui_confirm")
		_flash = 0.6
		_say("INCINERATOR BUILT. FEED IT CARGO. B.")
		built.emit()
		return "built"
	var dx := _dx_to_depot(state, cell)
	if absf(float(dx)) > reach_tiles:
		_say("INCINERATOR %d TILES %s." % [absi(dx), "EAST" if dx > 0 else "WEST"])
		return "far"
	var units := state.deposit_cargo()
	if units <= 0:
		_say("HOLD EMPTY.")
		return "empty"
	var credits: int = state.last_deposit_credits
	_flash = 1.0
	Sfx.play("ui_confirm")
	_say("INCINERATED %d UNITS. +%d CREDITS. STOCK UPDATED." % [units, credits] if credits > 0 else "INCINERATED %d UNITS. STOCK UPDATED." % units)
	incinerated.emit(units, credits)
	return "burned"


const NO_SITE := -99999


## Rows to shift from the column's surface line so the stand-point rests on the first row where
## both footprint tiles are solid (the hill may differ a little between the two columns).
func _support_offset(vcell: Vector2i) -> int:
	for dy in range(-3, 4):
		var ok := true
		for i in WIDTH_TILES:
			if not _dig.is_diggable_cell(Vector2i(vcell.x + i, vcell.y + dy)):
				ok = false
				break
		if ok:
			return dy
	return 0


## Left tile of a legal incinerator spot beside the rig, or NO_SITE. It needs two solid blocks
## directly under it and open air in the two tiles it fills, so it never floats.
func build_site(cell: Vector2i) -> int:
	if _dig == null or cell.x < -9000:
		return NO_SITE
	for left in [cell.x, cell.x - 1]:
		var ok := true
		for i in WIDTH_TILES:
			if not _dig.is_diggable_cell(Vector2i(left + i, cell.y + 1)) \
					or _dig.is_diggable_cell(Vector2i(left + i, cell.y)):
				ok = false
				break
		if ok:
			return left
	return NO_SITE


## Signed whole-tile distance from the cell to the depot (wrap aware).
func _dx_to_depot(state: GameStateStore, cell: Vector2i) -> int:
	var half := state.world_width_tiles / 2
	return posmod(state.depot_x - cell.x + half, state.world_width_tiles) - half


func _say(text: String) -> void:
	_notice.text = text
	_notice_left = NOTICE_SEC
	_notice.modulate.a = 1.0


func _draw() -> void:
	var state := GameStateStore.get_state()
	if state == null or not state.has_depot():
		return
	## Origin: bottom centre on the ground. 32 px wide (two tiles), 40 px tall. 1 px outline.
	var o := ArtPalette.OUTLINE
	var heat := clampf(0.35 + _flash * 0.65 + 0.1 * sin(_time * 5.0), 0.0, 1.0)
	## Stack and chimney cap.
	_r(Rect2(8, -40, 8, 18), o)
	_r(Rect2(9, -39, 6, 16), ArtPalette.tone("iron", 1))
	_r(Rect2(9, -39, 2, 16), ArtPalette.tone("iron", 2))
	_r(Rect2(7, -41, 10, 4), o)
	_r(Rect2(8, -40, 8, 2), ArtPalette.tone("brass", 2))
	_r(Rect2(8, -38, 8, 1), ArtPalette.tone("brass", 0))
	## Boiler drum.
	_r(Rect2(-14, -30, 28, 24), o)
	_r(Rect2(-13, -29, 26, 22), ArtPalette.tone("iron", 1))
	_r(Rect2(-13, -29, 26, 3), ArtPalette.tone("iron", 3))
	_r(Rect2(-13, -9, 26, 2), ArtPalette.tone("iron", 0))
	## Brass bands with rivets.
	for bx in [-9, 6]:
		_r(Rect2(bx, -29, 3, 22), ArtPalette.tone("brass", 1))
		_r(Rect2(bx, -29, 1, 22), ArtPalette.tone("brass", 3))
		_r(Rect2(bx + 1, -26, 1, 1), ArtPalette.tone("brass", 3))
		_r(Rect2(bx + 1, -12, 1, 1), ArtPalette.tone("brass", 3))
	## Furnace door: black frame, glowing mouth, grate bars.
	_r(Rect2(-6, -25, 12, 14), o)
	_r(Rect2(-5, -24, 10, 12), ArtPalette.tone("ember", 0 if heat < 0.5 else 1))
	_r(Rect2(-4, -22, 8, 8), ArtPalette.tone("ember", 2 if heat < 0.8 else 3))
	_r(Rect2(-3, -20, 6, 4), ArtPalette.tone("gold", 3) if heat > 0.7 else ArtPalette.tone("ember", 3))
	for gx in [-3, 0, 3]:
		_r(Rect2(gx, -24, 1, 12), o)
	_r(Rect2(-6, -25, 12, 1), ArtPalette.tone("iron", 3))
	## Pressure gauge and feed hopper.
	_r(Rect2(-12, -27, 5, 5), o)
	_r(Rect2(-11, -26, 3, 3), ArtPalette.tone("cyan", 2 if heat > 0.6 else 1))
	_r(Rect2(-10, -25, 1, 1), ArtPalette.tone("cyan", 3))
	## Base plinth and feet.
	_r(Rect2(-16, -6, 32, 6), o)
	_r(Rect2(-15, -5, 30, 4), ArtPalette.tone("iron", 0))
	_r(Rect2(-15, -5, 30, 1), ArtPalette.tone("iron", 2))
	for fx in [-13, 11]:
		_r(Rect2(fx, -4, 2, 2), ArtPalette.tone("brass", 1))
	## Ember glow on the ground when burning.
	if _flash > 0.0:
		_r(Rect2(-8, -1, 16, 1), ArtPalette.tone("ember", 3, _flash * 0.7))
	## Smoke: stepped squares rising from the stack.
	for i in 3:
		var t := fposmod(_time * 0.5 + float(i) / 3.0, 1.0)
		var sz := 3.0 + t * 4.0
		var at := Vector2(12.0 + sin(t * 6.0 + float(i)) * 3.0 - sz * 0.5, -42.0 - t * 30.0)
		var col := ArtPalette.tone("stone", 2, (1.0 - t) * (0.45 + _flash * 0.4))
		draw_rect(Rect2(at.round(), Vector2(sz, sz).round()), col)


func _r(r: Rect2, color: Color) -> void:
	draw_rect(r, color)
