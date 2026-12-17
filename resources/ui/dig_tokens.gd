class_name DigTokens
extends Object
## Central visual tokens for Planet Dig UI (steampunk industrial).
## Font face slots are PLACEHOLDER until a licensed UI font is added under art/ or resources/ui/fonts/.


## --- Palette (charcoal / iron / brass / amber / pale cyan) ---
const BG_DEEP := Color(0.06, 0.05, 0.07, 1.0)
const BG_PANEL := Color(0.12, 0.11, 0.13, 0.96)
const BG_PANEL_RAISED := Color(0.16, 0.14, 0.15, 0.98)
const BG_DIMMER := Color(0.0, 0.0, 0.0, 0.5)
const IRON_BORDER := Color(0.32, 0.28, 0.26, 1.0)
const BRASS := Color(0.78, 0.58, 0.28, 1.0)
const BRASS_HOT := Color(0.95, 0.78, 0.45, 1.0)
const COPPER := Color(0.72, 0.42, 0.28, 1.0)
const AMBER := Color(0.92, 0.72, 0.35, 1.0)
const CYAN_PALE := Color(0.55, 0.82, 0.85, 1.0)
const TEXT_PRIMARY := Color(0.92, 0.88, 0.82, 1.0)
const TEXT_MUTED := Color(0.65, 0.58, 0.52, 0.9)
const TEXT_DIM := Color(0.55, 0.5, 0.48, 0.75)
const DANGER := Color(0.85, 0.32, 0.28, 1.0)
const OK := Color(0.55, 0.78, 0.48, 1.0)
const WARNING := Color(0.9, 0.75, 0.35, 1.0)

## --- Spacing ---
const SPACE_XS := 4
const SPACE_SM := 8
const SPACE_MD := 12
const SPACE_LG := 16
const SPACE_XL := 24
const PANEL_MARGIN := 14
const HUD_INSET := 12

## --- Font: generated pixel font (tools/gen_ui_kit.py). Sizes must be multiples of 8. ---
const FONT_TITLE := 48
const FONT_HEADING := 24
const FONT_BODY := 16
const FONT_CAPTION := 16
const FONT_HUD := 16
const FONT_MICRO := 16
const FONT_PATH := "res://art/ui/kit/pixel_font.fnt"
const KIT := "res://art/ui/kit/%s.png"

## Icon texture keys — HUD / survival chips (Gemini sheet, sliced under art/ui/icons/)
const ICON_ORE := "res://art/ui/icons/icon_ore.png"
const ICON_SCRAP := "res://art/ui/icons/icon_scrap.png"
const ICON_RATION := "res://art/ui/icons/icon_ration.png"
const ICON_FLARE := "res://art/ui/icons/icon_flare.png"
const ICON_TOOL := "res://art/ui/icons/icon_tool.png"
const ICON_SKILL := "res://art/ui/icons/icon_skill.png"
const ICON_HEAT := "res://art/ui/icons/icon_heat.png"
const ICON_COLD := "res://art/ui/icons/icon_cold.png"
const ICON_TOXIC := "res://art/ui/icons/icon_toxic.png"
const ICON_DARK := "res://art/ui/icons/icon_dark.png"
const ICON_SP := "res://art/ui/icons/icon_sp.png" ## skill points chip


static func load_icon(path: String) -> Texture2D:
	if path.is_empty():
		return null
	return load(path) as Texture2D

## HUD edge-warning accent alphas
const EDGE_WARN_ALPHA := 0.55

## 9-slice frame from the UI kit. `edge` is the texture margin in screen pixels.
static func make_frame(id: String, edge: int, pad_x: int, pad_y: int) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(KIT % id) as Texture2D
	sb.set_texture_margin_all(float(edge))
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.content_margin_left = float(pad_x)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_bottom = float(pad_y)
	return sb


## Riveted iron panel.
static func make_panel_style(_raised: bool = false) -> StyleBoxTexture:
	return make_frame("panel", 14, PANEL_MARGIN, SPACE_MD)


## Small translucent HUD backing; a BRASS accent gives a keycap.
static func make_chip_style(accent: Color = IRON_BORDER) -> StyleBoxTexture:
	if accent == BRASS:
		return make_frame("keycap", 6, SPACE_SM, SPACE_XS)
	var sb := make_frame("chip", 6, SPACE_SM, SPACE_XS)
	if accent != IRON_BORDER:
		sb.modulate_color = Color.WHITE.lerp(accent.lightened(0.5), 0.35)
	return sb


static func make_slot_style(selected: bool) -> StyleBoxTexture:
	return make_frame("slot_selected" if selected else "slot", 8, SPACE_XS, SPACE_XS)


static func make_button_style(state: StringName) -> StyleBoxTexture:
	var id := "button" if state == &"normal" else "button_%s" % state
	return make_frame(id, 8, SPACE_LG, SPACE_SM)


static var _cached_theme: Theme


static func theme() -> Theme:
	if _cached_theme == null:
		_cached_theme = build_theme()
	return _cached_theme


static func make_slider_style(part: StringName) -> StyleBoxTexture:
	var sb := make_frame("track" if part == &"slider" else "track_fill", 4, 0, 4)
	if part == &"grabber_area_highlight":
		sb.modulate_color = Color(1.2, 1.15, 1.05)
	return sb


static func build_theme() -> Theme:
	## Runtime Theme from tokens.
	var t := Theme.new()
	t.default_font = load(FONT_PATH) as Font
	t.default_font_size = FONT_BODY
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.75))
	t.set_constant("shadow_offset_x", "Label", 2)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_icon("checked", "CheckButton", load(KIT % "toggle_on"))
	t.set_icon("unchecked", "CheckButton", load(KIT % "toggle_off"))
	t.set_icon("grabber", "HSlider", load(KIT % "grabber"))
	t.set_icon("grabber_highlight", "HSlider", load(KIT % "grabber_lit"))
	t.set_stylebox("panel", "PanelContainer", make_panel_style(false))
	t.set_stylebox("normal", "Button", make_button_style(&"normal"))
	t.set_stylebox("hover", "Button", make_button_style(&"hover"))
	t.set_stylebox("pressed", "Button", make_button_style(&"pressed"))
	t.set_stylebox("disabled", "Button", make_button_style(&"disabled"))
	t.set_stylebox("focus", "Button", make_button_style(&"focus"))
	t.set_color("font_color", "Button", TEXT_PRIMARY)
	t.set_color("font_hover_color", "Button", BRASS_HOT)
	t.set_color("font_pressed_color", "Button", AMBER)
	t.set_color("font_disabled_color", "Button", TEXT_DIM)
	t.set_color("font_focus_color", "Button", BRASS_HOT)
	t.set_color("font_focus_color", "CheckButton", BRASS_HOT)
	t.set_color("font_hover_pressed_color", "CheckButton", BRASS_HOT)
	## CheckButton reuses button chrome + brass accents
	t.set_stylebox("normal", "CheckButton", make_button_style(&"normal"))
	t.set_stylebox("hover", "CheckButton", make_button_style(&"hover"))
	t.set_stylebox("pressed", "CheckButton", make_button_style(&"normal"))
	t.set_stylebox("hover_pressed", "CheckButton", make_button_style(&"hover"))
	t.set_stylebox("disabled", "CheckButton", make_button_style(&"disabled"))
	t.set_stylebox("focus", "CheckButton", make_button_style(&"focus"))
	t.set_color("font_color", "CheckButton", TEXT_PRIMARY)
	t.set_color("font_hover_color", "CheckButton", BRASS_HOT)
	t.set_color("font_pressed_color", "CheckButton", AMBER)
	t.set_color("font_disabled_color", "CheckButton", TEXT_DIM)
	t.set_stylebox("slider", "HSlider", make_slider_style(&"slider"))
	t.set_stylebox("grabber_area", "HSlider", make_slider_style(&"grabber_area"))
	t.set_stylebox("grabber_area_highlight", "HSlider", make_slider_style(&"grabber_area_highlight"))
	t.set_color("font_color", "Label", TEXT_PRIMARY)
	t.set_color("font_color", "RichTextLabel", TEXT_PRIMARY)
	t.set_color("font_color", "OptionButton", TEXT_PRIMARY)
	t.set_stylebox("normal", "OptionButton", make_button_style(&"normal"))
	t.set_stylebox("hover", "OptionButton", make_button_style(&"hover"))
	t.set_stylebox("pressed", "OptionButton", make_button_style(&"pressed"))
	t.set_stylebox("disabled", "OptionButton", make_button_style(&"disabled"))
	t.set_stylebox("focus", "OptionButton", make_button_style(&"focus"))
	t.set_constant("separation", "VBoxContainer", SPACE_SM)
	t.set_constant("separation", "HBoxContainer", SPACE_SM)
	t.set_constant("margin_left", "MarginContainer", PANEL_MARGIN)
	t.set_constant("margin_right", "MarginContainer", PANEL_MARGIN)
	t.set_constant("margin_top", "MarginContainer", SPACE_MD)
	t.set_constant("margin_bottom", "MarginContainer", SPACE_MD)
	## PLACEHOLDER fonts: leave default until FONT_* paths are set
	return t


## Pixel text with a hard dark rim (bitmap fonts have no outline pass).
static func draw_text(canvas: CanvasItem, pos: Vector2, text: String, col: Color, size: int = FONT_BODY) -> void:
	var font := ThemeDB.fallback_font
	var rim := Color(0, 0, 0, 0.85 * col.a)
	for off in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2), Vector2(2, 2)]:
		canvas.draw_string(font, pos + off, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, rim)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
