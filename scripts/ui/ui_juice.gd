extends Object
class_name UiJuice
## Menu motion: focus pop, panel slide-in and scene fades. Sounds come from the Sfx autoload.

const FOCUS_SCALE := 1.04
const FOCUS_SEC := 0.09
const OPEN_SEC := 0.18
const FADE_SEC := 0.22


## Buttons under `root` grow a little while they hold keyboard focus.
static func wire_focus(root: Node) -> void:
	if root is Button:
		var b := root as Button
		if not b.has_meta("juiced"):
			b.set_meta("juiced", true)
			b.focus_entered.connect(_scale.bind(b, FOCUS_SCALE))
			b.focus_exited.connect(_scale.bind(b, 1.0))
	for child in root.get_children():
		wire_focus(child)


static func _scale(b: Button, to: float) -> void:
	if not b.is_inside_tree():
		return
	b.pivot_offset = b.size * 0.5
	var tw := b.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(b, "scale", Vector2.ONE * to, FOCUS_SEC)


## Fade and grow a panel in (safe inside containers: only scale and alpha move).
static func open_panel(panel: Control) -> void:
	if panel == null or not panel.is_inside_tree():
		return
	panel.modulate.a = 0.0
	panel.scale = Vector2.ONE * 0.96
	var tw := panel.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_interval(0.01)
	tw.tween_callback(func() -> void: panel.pivot_offset = panel.size * 0.5)
	tw.tween_property(panel, "modulate:a", 1.0, OPEN_SEC)
	tw.parallel().tween_property(panel, "scale", Vector2.ONE, OPEN_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Fade to black, swap scene, fade back in. The overlay lives on the root so it survives the swap.
static func change_scene(tree: SceneTree, path: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 120
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var black := ColorRect.new()
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.color = Color(ArtPalette.OUTLINE, 0.0)
	layer.add_child(black)
	tree.root.add_child(layer)
	var tw := layer.create_tween()
	tw.tween_property(black, "color:a", 1.0, FADE_SEC)
	tw.tween_callback(tree.change_scene_to_file.bind(path))
	tw.tween_interval(0.1)
	tw.tween_property(black, "color:a", 0.0, FADE_SEC)
	tw.tween_callback(layer.queue_free)
