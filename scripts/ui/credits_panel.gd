extends PanelContainer
class_name CreditsPanel
## Credits screen for the main menu. Entries come from resources/credits.json; the full
## licence texts ship as THIRD_PARTY_NOTICES.md beside the build.

signal closed

const DATA_PATH := "res://resources/credits.json"
const AI_LINE := "Made with AI assistance from Claude (Anthropic): code, art and sound effects."
const OWNER_LINE := "Planet Dig (c) 2026 SinaxDx. All rights reserved."

var _back: Button


func _ready() -> void:
	custom_minimum_size = Vector2(760, 0)
	add_theme_stylebox_override("panel", DigTokens.make_panel_style())
	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, DigTokens.SPACE_XL)
	add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	margin.add_child(v)

	var title := Label.new()
	title.text = "CREDITS"
	DigMenuChrome.style_title(title)
	v.add_child(title)

	for section: Dictionary in _load_sections():
		v.add_child(DigMenuChrome.category_header(str(section.get("title", "")).to_upper()))
		for entry: Dictionary in section.get("entries", []):
			_add_entry(v, entry)

	v.add_child(DigMenuChrome.muted_caption("Full licence texts: THIRD_PARTY_NOTICES.md"))
	v.add_child(DigMenuChrome.muted_caption(AI_LINE))
	v.add_child(DigMenuChrome.muted_caption(OWNER_LINE))

	_back = Button.new()
	_back.text = "Back"
	_back.custom_minimum_size = Vector2(440, 64)
	_back.pressed.connect(close)
	v.add_child(_back)
	visible = false


func open() -> void:
	visible = true
	UiJuice.open_panel(self)
	_back.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _add_entry(parent: Control, entry: Dictionary) -> void:
	var line := Label.new()
	line.text = "%s  -  %s  -  %s" % [entry.get("name", ""), entry.get("author", ""), entry.get("license", "")]
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	parent.add_child(line)
	var url := str(entry.get("url", ""))
	if not url.is_empty():
		parent.add_child(DigMenuChrome.muted_caption(url))


func _load_sections() -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if data is Dictionary:
		return (data as Dictionary).get("sections", [])
	push_error("CreditsPanel: cannot read %s" % DATA_PATH)
	return []
