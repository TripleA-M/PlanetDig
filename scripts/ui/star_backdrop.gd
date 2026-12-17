extends Control
class_name StarBackdrop
## Title backdrop for a new player: the same starfield StarCover and the crash intro show.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ArtPalette.tone("void", 0))
	StarCover.paint(self, size, 0.0)
