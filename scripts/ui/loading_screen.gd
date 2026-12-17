extends CanvasLayer
class_name LoadingScreen
## Boot loading screen: loads PreloadCatalog behind a blocky progress bar, then fades and frees itself.
## Sits above the main menu, so it finishes before any intro can start. Swallows input meanwhile.

signal finished

const WARM_FRAMES := 3
const FADE_SEC := 0.25
const BLOCKS := 24
const BLOCK := Vector2(20, 28)
const GAP := 4.0

var _root: Control
var _bar: Control
var _status: Label
var _percent: Label
var _progress := 0.0


func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_run.call_deferred()


func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	DigMenuChrome.apply_theme(_root)
	add_child(_root)

	var back := ColorRect.new()
	back.color = ArtPalette.OUTLINE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", DigTokens.SPACE_LG)
	center.add_child(column)

	_status = _line(DigTokens.BRASS_HOT, DigTokens.FONT_HEADING)
	column.add_child(_status)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(BLOCKS * (BLOCK.x + GAP) - GAP, BLOCK.y)
	_bar.draw.connect(_draw_bar)
	column.add_child(_bar)
	_percent = _line(DigTokens.TEXT_MUTED, DigTokens.FONT_BODY)
	column.add_child(_percent)
	_show("BOOT SEQUENCE.", 0.0)


func _line(color: Color, size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", size)
	return label


func _draw_bar() -> void:
	var lit := int(_progress * BLOCKS)
	for i in BLOCKS:
		var color: Color = DigTokens.BRASS if i < lit else DigTokens.IRON_BORDER.darkened(0.5)
		_bar.draw_rect(Rect2(Vector2(i * (BLOCK.x + GAP), 0), BLOCK), color)


func _show(status: String, progress: float) -> void:
	_status.text = status
	_progress = progress
	_percent.text = "%d%%" % roundi(progress * 100.0)
	_bar.queue_redraw()


func _run() -> void:
	var started := Time.get_ticks_msec()
	await get_tree().process_frame
	await _warm_shaders()
	await _load_game_scene()
	_show("SYSTEMS ONLINE.", 1.0)
	PreloadCatalog.loaded = true
	print("LoadingScreen: ready in %d ms" % (Time.get_ticks_msec() - started))
	await get_tree().process_frame
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, FADE_SEC)
	await tween.finished
	finished.emit()
	queue_free()


## Tiny rects under the opaque backdrop: never seen, but the GPU builds each pipeline now.
func _warm_shaders() -> void:
	_show("CHECKING SENSORS.", 0.0)
	var rects: Array[ColorRect] = []
	for path in PreloadCatalog.WARM_SHADERS:
		var shader := load(path) as Shader
		PreloadCatalog.hold_resource(shader)
		var material := ShaderMaterial.new()
		material.shader = shader
		var rect := ColorRect.new()
		rect.size = Vector2(4, 4)
		rect.material = material
		_root.add_child(rect)
		_root.move_child(rect, 0)
		rects.append(rect)
	for i in WARM_FRAMES:
		await get_tree().process_frame
	for rect in rects:
		rect.queue_free()


func _load_game_scene() -> void:
	var path := PreloadCatalog.GAME_SCENE
	_show("MAPPING TERRAIN.", 0.1)
	if ResourceLoader.load_threaded_request(path) != OK:
		PreloadCatalog.hold(path)
		return
	var part: Array = []
	while ResourceLoader.load_threaded_get_status(path, part) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_show("MAPPING TERRAIN.", 0.1 + 0.89 * float(part[0]))
		await get_tree().process_frame
	PreloadCatalog.hold_resource(ResourceLoader.load_threaded_get(path))
