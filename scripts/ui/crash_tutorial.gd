extends CanvasLayer
class_name CrashTutorial
## The tutorial disguised as the rig restoring itself after the first crash: a manga "!",
## one line, then diagnostics the player completes by doing them. CrashIntro starts it;
## `wake` runs while gameplay is held, the steps run while the player has control.

## Robot voice: terse and machine-like; where there is feeling, calm, disciplined, honourable.
const WAKE_LINE := "IMPACT SURVIVED. MUST RESTORE CORE FUNCTION."
## [thought, [input actions shown as keycaps], what completes it, how much of it].
const STEPS := [
	["RUN DIAGNOSTIC: LEGS.", ["move_left", "move_right"], "move", 48.0],
	["RUN DIAGNOSTIC: JUMP SYSTEM.", ["jump"], "jump", 1.0],
	["RUN DIAGNOSTIC: DRILL. BREAK GROUND.", ["action", "cursor_left", "cursor_down", "cursor_right"], "dig", 3.0],
	["CARGO HOLD IS LIMITED. FILL IT.", ["action"], "load", 6.0],
	["SALVAGE IS FUEL. CHECK CARGO.", ["inventory"], "cargo", 1.0],
	["RETURN TO SURFACE.", [], "surface", 1.0],
	["BUILD INCINERATOR HERE.", ["depot"], "build", 1.0],
	["FEED INCINERATOR. CARGO BECOMES STOCK AND CREDITS.", ["depot"], "deposit", 1.0],
]
const LAST_LINE := "FABRICATE ON SURFACE ONLY. CREDITS BUY UPGRADES AT HOWTODIG."
const LAST_SEC := 6.0
## Beat between a finished diagnostic and the next one.
const STEP_GAP_SEC := 0.6
const ALERT_SEC := 0.9
## A thought cannot be dismissed faster than this, so a held key does not eat them all.
const MIN_PAGE_SEC := 0.35
const PIXEL := 4.0
## Kept outside the save slots: finishing once changes the title screen.
const SETTINGS_PATH := "user://settings.cfg"

var _anchor: Node2D
var _root: Control
var _count: Label
var _alert: Control
var _bubble: PanelContainer
var _box: VBoxContainer
var _page_age := 0.0
var _advance := false
## Bumped by abort and by each new run, so an older coroutine stops.
var _run := 0
var _goal := ""
var _waking := false
var _need := 0.0
var _done := 0.0
var _last_x := 0.0
var _deposited := false


func _ready() -> void:
	## Under the tip cards, inventory and pause menu.
	layer = 29
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_alert = Control.new()
	_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert.draw.connect(_draw_alert)
	_root.add_child(_alert)

	_bubble = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = ArtPalette.tone("bone", -1)
	style.border_color = ArtPalette.OUTLINE
	style.set_border_width_all(int(PIXEL))
	style.set_content_margin_all(16.0)
	_bubble.add_theme_stylebox_override("panel", style)
	_bubble.draw.connect(_draw_trail)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	_bubble.add_child(_box)
	_root.add_child(_bubble)


static func completed() -> bool:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	return bool(cfg.get_value("progress", "tutorial_done", false))


## Looked at once, on the first title screen with this check: anyone who already has a save
## then played before the tutorial existed, and counts as having finished it.
static func adopt_old_saves(has_saves: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	if cfg.has_section_key("progress", "old_saves_checked"):
		return
	cfg.set_value("progress", "old_saves_checked", true)
	if has_saves:
		cfg.set_value("progress", "tutorial_done", true)
	cfg.save(SETTINGS_PATH)


static func _mark_completed() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("progress", "tutorial_done", true)
	cfg.save(SETTINGS_PATH)


## "!" and the first line over `anchor` (the player). Returns once it is dismissed.
func wake(anchor: Node2D) -> void:
	abort()
	var run := _run
	_anchor = anchor
	if _anchor == null:
		return
	visible = true
	_bubble.visible = false
	_show_alert()
	await _wait(ALERT_SEC)
	if run != _run:
		return
	_alert.visible = false
	## A keycap so a first-time player knows the line waits on them.
	_show_page(WAKE_LINE, ["action"])
	_waking = true
	while run == _run and not _advance:
		await get_tree().process_frame
	_waking = false
	_bubble.visible = false


## A thought outside the diagnostics (the damage check). `hush` puts it away.
func say(anchor: Node2D, text: String) -> void:
	abort()
	_anchor = anchor
	visible = true
	_alert.visible = false
	_show_page(text, [])


func hush() -> void:
	visible = false


## The diagnostics. Call after gameplay is unlocked; does not block it.
func run_steps(dig: DigSystem) -> void:
	if _anchor == null or not visible:
		return
	var run := _run
	## The cargo diagnostic replaces the first-loot tip.
	TipCatalog.mark_seen("inventory")
	if dig != null and not dig.dug.is_connected(_on_dug):
		dig.dug.connect(_on_dug)
	var gs := GameStateStore.get_state()
	if gs != null and not gs.cargo_deposited.is_connected(_on_deposited):
		gs.cargo_deposited.connect(_on_deposited)
	_deposited = false
	for step in STEPS:
		await _wait(STEP_GAP_SEC)
		if run != _run:
			return
		_goal = str(step[2])
		_need = float(step[3])
		_done = 0.0
		_last_x = _anchor.global_position.x
		_show_page(str(step[0]), step[1])
		while run == _run and _done < _need:
			await get_tree().process_frame
		if run != _run:
			return
		_goal = ""
		_bubble.visible = false
		Sfx.play("ui_confirm")
		## Let the player close the cargo screen before the next thought.
		var inventory := get_tree().get_first_node_in_group("inventory_ui")
		while run == _run and (get_tree().paused or (inventory != null and inventory.call("is_open"))):
			await get_tree().process_frame
	await _wait(STEP_GAP_SEC)
	if run != _run:
		return
	_show_page(LAST_LINE, [])
	_mark_completed()
	await _wait(LAST_SEC)
	if run == _run:
		visible = false


func abort() -> void:
	_run += 1
	_goal = ""
	_waking = false
	visible = false


## Seconds of unpaused time.
func _wait(seconds: float) -> void:
	var run := _run
	var left := seconds
	while left > 0.0 and run == _run:
		await get_tree().process_frame
		if not get_tree().paused:
			left -= get_process_delta_time()


func _on_dug(_cell: Vector2i, _ore: int, _atlas: int) -> void:
	if _goal == "dig":
		_done += 1.0
		_count.text = "%d / %d" % [mini(int(_done), int(_need)), int(_need)]


func _on_deposited(_units: int, _credits: int) -> void:
	_deposited = true


func _track_goal() -> void:
	var gs := GameStateStore.get_state()
	match _goal:
		"load":
			if gs != null:
				_done = float(gs.cargo_total())
				_count.text = "%d / %d" % [mini(int(_done), int(_need)), int(_need)]
		"surface":
			if gs != null and gs.at_surface:
				_done = _need
		"build":
			if gs != null and gs.has_depot():
				_done = _need
		"deposit":
			if _deposited:
				_done = _need
		"move":
			var x := _anchor.global_position.x
			## Ignore the jump when the looping world wraps.
			if absf(x - _last_x) < 32.0:
				_done += absf(x - _last_x)
			_last_x = x
		"jump":
			var body := _anchor as CharacterBody2D
			if body != null and not body.is_on_floor() and body.velocity.y < -1.0:
				_done = _need
		"cargo":
			if Input.is_action_just_pressed("inventory"):
				_done = _need


func _process(delta: float) -> void:
	if not visible or _anchor == null or not is_instance_valid(_anchor):
		return
	_track_goal()
	## Menus sit on top; the thought waits behind them.
	_root.visible = not get_tree().paused
	_page_age += delta
	var head := _anchor.get_global_transform_with_canvas().origin + Vector2(0, -24)
	_alert.position = head + Vector2(0, -8)
	var size_now := _bubble.size
	var view := _root.get_viewport_rect().size
	_bubble.position = (head + Vector2(-size_now.x * 0.5, -size_now.y - 48.0)).clamp(
		Vector2(16, 16), view - size_now - Vector2(16, 16)
	).snappedf(2.0)
	_bubble.queue_redraw()


## Only the first line is dismissed by a key; the diagnostics are done by playing.
func _unhandled_input(event: InputEvent) -> void:
	if not _waking or get_tree().paused:
		return
	if event.is_action_pressed("action") or event.is_action_pressed("jump") or event.is_action_pressed("ui_accept"):
		if _bubble.visible and _page_age >= MIN_PAGE_SEC:
			_advance = true
			get_viewport().set_input_as_handled()


func _show_alert() -> void:
	_alert.visible = true
	_alert.scale = Vector2.ZERO
	_alert.queue_redraw()
	Sfx.play("ui_open")
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_alert, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _show_page(text: String, actions: Array) -> void:
	_advance = false
	_page_age = 0.0
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", ArtPalette.OUTLINE)
	_box.add_child(label)
	if not actions.is_empty():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 8)
		for action in actions:
			row.add_child(DigMenuChrome.keycap(str(action)))
		_box.add_child(row)
	_count = Label.new()
	_count.visible = _goal == "dig" or _goal == "load"
	_count.text = "0 / %d" % int(_need)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.add_theme_font_size_override("font_size", 16)
	_count.add_theme_color_override("font_color", ArtPalette.OUTLINE)
	_box.add_child(_count)
	_bubble.visible = true
	_bubble.reset_size()
	UiJuice.open_panel(_bubble)


## Pixel "!" with comic burst strokes; origin is the bottom centre.
func _draw_alert() -> void:
	var p := PIXEL
	var bar := Rect2(-2.0 * p, -13.0 * p, 4.0 * p, 8.0 * p)
	var dot := Rect2(-2.0 * p, -3.0 * p, 4.0 * p, 3.0 * p)
	for r in [bar, dot]:
		_alert.draw_rect((r as Rect2).grow(p), ArtPalette.OUTLINE)
		_alert.draw_rect(r, ArtPalette.tone("ember", 2))
	var centre := Vector2(0, -7.0 * p)
	for dir in [Vector2(-1, -0.6), Vector2(-1, 0.2), Vector2(1, -0.6), Vector2(1, 0.2)]:
		var d: Vector2 = (dir as Vector2).normalized()
		_alert.draw_line(centre + d * 5.0 * p, centre + d * 9.0 * p, ArtPalette.OUTLINE, p * 2.0)
		_alert.draw_line(centre + d * 5.5 * p, centre + d * 8.5 * p, ArtPalette.tone("bone", -1), p)


## Small squares trailing from the bubble toward the robot: it is thinking, not speaking.
func _draw_trail() -> void:
	if _anchor == null or not is_instance_valid(_anchor):
		return
	var from := Vector2(_bubble.size.x * 0.5, _bubble.size.y)
	for i in 2:
		var side := 12.0 - 4.0 * i
		## Stepped diagonally so the trail never reads as a second "!".
		var at := from + Vector2(16.0 - 14.0 * i, 8.0 + 14.0 * i)
		_bubble.draw_rect(Rect2(at, Vector2(side, side)).grow(PIXEL * 0.5), ArtPalette.OUTLINE)
		_bubble.draw_rect(Rect2(at, Vector2(side, side)), ArtPalette.tone("bone", -1))
