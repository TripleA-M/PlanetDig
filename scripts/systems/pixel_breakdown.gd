extends Node2D
class_name PixelBreakdown
## One-shot death effect: the sprite's current frame falls apart into its own square pixels.
## Pixels are drawn as axis-aligned squares at the sprite's pixel size (stays pixelated).

const LIFE := 1.6
const GRAVITY := 260.0
## Sample every Nth texel (sheet is 2x density; 2 keeps one square per screen pixel).
const STEP := 2

var _bits: Array = []
var _t: float = 0.0


## Spawns the breakdown at `sprite`'s place in the world. Returns the effect node (or null).
static func spawn(sprite: Sprite2D) -> PixelBreakdown:
	if sprite == null or not sprite.is_inside_tree() or sprite.texture == null:
		return null
	var img := sprite.texture.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	var fw := img.get_width() / maxi(sprite.hframes, 1)
	var fh := img.get_height() / maxi(sprite.vframes, 1)
	var fx := (sprite.frame % maxi(sprite.hframes, 1)) * fw
	var fy := (sprite.frame / maxi(sprite.hframes, 1)) * fh
	var fx_node := PixelBreakdown.new()
	fx_node.add_to_group(&"pixel_breakdown")
	fx_node.z_index = 30
	var tree := sprite.get_tree()
	var parent: Node = tree.current_scene if tree.current_scene != null else sprite.get_parent()
	parent.add_child(fx_node)
	fx_node.global_position = sprite.global_position
	var sc := sprite.global_scale
	var px := absf(sc.x) * float(STEP)
	var origin := sprite.offset - Vector2(fw, fh) * 0.5
	for y in range(0, fh, STEP):
		for x in range(0, fw, STEP):
			var c := img.get_pixel(fx + x, fy + y)
			if c.a < 0.5:
				continue
			var lx := float(fw - 1 - x) if sprite.flip_h else float(x)
			var local := (origin + Vector2(lx, float(y))) * sc
			var out := local.normalized() if local.length() > 0.1 else Vector2.UP
			fx_node._bits.append({
				"pos": local,
				"vel": out * randf_range(10.0, 55.0) + Vector2(randf_range(-15.0, 15.0), randf_range(-70.0, -20.0)),
				"delay": randf_range(0.0, 0.35) + (1.0 - float(y) / float(fh)) * 0.2,
				"size": px,
				"color": Color(c, 1.0),
			})
	return fx_node


func bit_count() -> int:
	return _bits.size()


func _process(delta: float) -> void:
	_t += delta
	for b in _bits:
		if _t < float(b["delay"]):
			continue
		b["vel"] = b["vel"] + Vector2(0.0, GRAVITY) * delta
		b["pos"] = b["pos"] + b["vel"] * delta
	queue_redraw()
	if _t >= LIFE:
		queue_free()


func _draw() -> void:
	var fade := clampf((LIFE - _t) / 0.5, 0.0, 1.0)
	for b in _bits:
		var c: Color = b["color"]
		## Hot flicker as each pixel breaks loose, then cools to its own colour.
		var since := _t - float(b["delay"])
		if since > 0.0 and since < 0.08:
			c = Color(1.0, 0.9, 0.6)
		c.a = fade
		var s: float = b["size"]
		var p: Vector2 = (b["pos"] as Vector2).round()
		draw_rect(Rect2(p, Vector2(s, s)), c, true)
