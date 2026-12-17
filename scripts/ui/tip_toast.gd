extends CanvasLayer
class_name TipToast
## Shows TipCatalog first-time tips as a card near the bottom of the screen, one at a time.
## Triggers come from gameplay signals; gameplay never calls this directly.

const SHOW_SEC := 6.0
const FADE_SEC := 0.35

var _queue: Array[String] = []
var _card: PanelContainer
var _label: Label
var _left: float = 0.0
var _shown_this_run: Dictionary = {}


func _ready() -> void:
	layer = 30
	add_to_group("tip_toast")
	_build()
	if not TipCatalog.is_enabled():
		return
	var st := GameStateStore.get_state()
	if st != null:
		st.item_gained.connect(func(_id: String, _n: int) -> void: show_tip("inventory"))
		st.skill_points_changed.connect(func(p: int) -> void:
			if p > 0:
				show_tip("upgrades")
		)
		st.player_hurt.connect(func(_a: float, _s: String) -> void: show_tip("hurt"))
	_connect_later.call_deferred()


func _connect_later() -> void:
	var threats := get_tree().get_first_node_in_group("layer_threats")
	if threats != null and threats.has_signal("threat_changed"):
		threats.connect("threat_changed", func(kind: String, _e: float, _a: bool) -> void:
			if kind != "":
				show_tip("threat")
		)
	var health := get_tree().get_first_node_in_group("health_system") as HealthSystem
	if health != null:
		health.crash_site_changed.connect(func(inside: bool) -> void:
			if inside:
				show_tip("base")
		)


## Queue a tip if it is new for this player (no-op when tips are off).
func show_tip(id: String) -> void:
	if _shown_this_run.has(id) or not TipCatalog.is_enabled() or TipCatalog.is_seen(id):
		return
	_shown_this_run[id] = true
	_queue.append(id)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _left > 0.0:
		_left -= delta
		_card.modulate.a = clampf(minf(_left, SHOW_SEC - _left) / FADE_SEC, 0.0, 1.0)
		if _left <= 0.0:
			_card.visible = false
		return
	if _queue.is_empty():
		return
	var id: String = _queue.pop_front()
	TipCatalog.mark_seen(id)
	_label.text = TipCatalog.text(id)
	_card.visible = true
	UiJuice.open_panel(_card)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.call("play", "ui_open", 0.02)
	_left = SHOW_SEC


func _build() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_card = PanelContainer.new()
	UiPanelStyle.apply_iron_panel(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.offset_bottom = -110.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	root.add_child(_card)
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, DigTokens.SPACE_LG)
	for side in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, DigTokens.SPACE_SM)
	_card.add_child(m)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", DigTokens.FONT_BODY)
	_label.add_theme_color_override("font_color", DigTokens.TEXT_PRIMARY)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.add_child(_label)
