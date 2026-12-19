extends CanvasLayer
## Top-centre card: once per save slot for each surface biome the rig enters, and for
## discoveries (landmarks, vaults, mother lodes, recovered logs) from DiscoverySystem.

const HOLD_SEC := 2.4
const FADE_SEC := 0.8

var _card: PanelContainer
var _label: Label
var _left: float = 0.0


func _ready() -> void:
	layer = 26
	set_process(false)
	_build()
	_connect_tracker.call_deferred()


func _connect_tracker() -> void:
	var tracker := get_tree().get_first_node_in_group("biome_tracker") as BiomeTracker
	if tracker != null:
		tracker.biome_discovered.connect(_show)
	var ds := get_tree().get_first_node_in_group("discovery_system") as DiscoverySystem
	if ds != null:
		ds.discovery_logged.connect(show_text)
	var es := get_tree().get_first_node_in_group("event_system") as EventSystem
	if es != null:
		es.event_message.connect(show_text)


func _build() -> void:
	var root := Control.new()
	root.theme = DigTokens.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_card = PanelContainer.new()
	UiPanelStyle.apply_iron_panel(_card)
	_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.offset_top = 112.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	root.add_child(_card)
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, DigTokens.SPACE_LG)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, DigTokens.SPACE_SM)
	_card.add_child(margin)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	_label.add_theme_color_override("font_color", DigTokens.BRASS_HOT)
	margin.add_child(_label)


func _show(biome_id: String) -> void:
	_label.text = "NEW BIOME LOGGED\n%s" % SurfaceBiomeCatalog.display_name(biome_id).to_upper()
	_card.modulate.a = 1.0
	_card.visible = true
	_left = HOLD_SEC + FADE_SEC
	set_process(true)
	FXLibrary.biome_entry_feedback(self, _card, biome_id)


func show_text(title: String, text: String) -> void:
	_label.text = "%s\n%s" % [title, text]
	_card.modulate.a = 1.0
	_card.visible = true
	_left = HOLD_SEC + FADE_SEC + (1.2 if text.length() > 30 else 0.0)
	set_process(true)


func _process(delta: float) -> void:
	_left -= delta
	_card.modulate.a = clampf(_left / FADE_SEC, 0.0, 1.0)
	if _left <= 0.0:
		_card.visible = false
		set_process(false)
