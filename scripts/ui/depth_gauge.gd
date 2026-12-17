extends CanvasLayer
class_name DepthGauge
## Right-edge strata column: one band per prestige layer, player marker, Core at the bottom.

const WIDTH := 14.0
const MARGIN_RIGHT := 18.0
const MARGIN_TOP := 200.0
const MARGIN_BOTTOM := 90.0

var _canvas: Control
var _player: Node2D
var _marker_y: float = -1.0


func _ready() -> void:
	layer = 6
	_canvas = Control.new()
	_canvas.name = "GaugeCanvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)


func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
	_canvas.queue_redraw()


func _on_draw() -> void:
	var vp := _canvas.size
	var height := WorldTiles.active_world_height()
	var surface := WorldTiles.SURFACE_Y
	var layers := StrataLayerCatalog.sanitize(WorldTiles.active_strata_layers())
	var ends := StrataLayerCatalog.end_depths(layers, height, surface)
	var total := float(maxi(1, height - surface))
	var x := vp.x - MARGIN_RIGHT - WIDTH
	var top := MARGIN_TOP
	var h := vp.y - MARGIN_TOP - MARGIN_BOTTOM
	if h < 60.0:
		return
	var font := ThemeDB.fallback_font
	_canvas.draw_style_box(DigTokens.make_frame("chip", 6, 0, 0), Rect2(x - 8, top - 8, WIDTH + 16, h + 16))
	var prev := 0
	for i in layers.size():
		var y0 := top + h * float(prev) / total
		var y1 := top + h * float(ends[i]) / total
		var col := TerrainLook.gauge_color(StrataLayerCatalog.primary_tile(layers[i]))
		_canvas.draw_rect(Rect2(x, y0, WIDTH, maxf(1.0, y1 - y0)), col)
		_canvas.draw_line(Vector2(x, y1), Vector2(x + WIDTH, y1), Color(0, 0, 0, 0.5), 1.0)
		prev = ends[i]
	# Core band.
	var core_y := top + h * float(prev) / total
	_canvas.draw_rect(Rect2(x, core_y, WIDTH, top + h - core_y), Color(1.0, 0.45, 0.15))
	_canvas.draw_rect(Rect2(x - 2, top - 2, WIDTH + 4, h + 4), ArtPalette.tone("iron", 1), false, 2.0)
	_label(font, Vector2(x - 6, top + h + 18), "CORE", Color(1.0, 0.6, 0.3))
	if _player == null:
		return
	var cell_y := floori(_player.global_position.y / float(GameStateStore.TILE_SIZE))
	var d := cell_y - surface
	var frac := clampf(float(d) / total, 0.0, 1.0)
	var target := top + h * frac
	_marker_y = target if _marker_y < 0.0 else lerpf(_marker_y, target, 0.25)
	var m := Vector2(x - 4, _marker_y)
	_canvas.draw_colored_polygon(PackedVector2Array([m, m + Vector2(-9, -6), m + Vector2(-9, 6)]), DigTokens.BRASS_HOT)
	_canvas.draw_line(Vector2(x, _marker_y), Vector2(x + WIDTH, _marker_y), Color.WHITE, 2.0)
	var name := "Surface"
	if d > 0:
		var lid := WorldTiles.layer_id_for_cell_y(cell_y, surface)
		name = StrataLayerCatalog.display_name(lid) if lid != "" else "Dirt"
	_label(font, Vector2(x - 16, _marker_y + 5), "%s  %dm" % [name, maxi(0, d)], DigTokens.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_RIGHT)


func _label(font: Font, pos: Vector2, text: String, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var fs := DigTokens.FONT_BODY
	var p := pos
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		p.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	DigTokens.draw_text(_canvas, p, text, col, fs)
