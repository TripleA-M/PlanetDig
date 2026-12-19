extends CanvasLayer
## Core break → explosion eject → unlock popup → prestige (rebirth) menu.
## Target 1920×1080: compact unlock card, no ScrollContainer; FXLibrary flash hooks.


@export var rebirth_panel_path: NodePath = NodePath("../RebirthPanel")

var _busy: bool = false
var _root: Control
var _flash: ColorRect
var _label: Label
var _unlock_panel: PanelContainer
var _unlock_title: Label
var _unlock_body: Label
var _continue_btn: Button
var _rebirth: CanvasLayer
var _pending_unlock: Dictionary = {}


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()
	_rebirth = get_node_or_null(rebirth_panel_path) as CanvasLayer


func begin() -> void:
	if _busy:
		return
	_busy = true
	visible = true
	_unlock_panel.visible = false
	_flash.visible = true
	_flash.color = Color(1, 0.55, 0.2, 0.0)
	_label.visible = true
	_label.text = "CORE CRITICAL"
	_label.modulate.a = 1.0
	## Lock gameplay without freezing the whole tree (MCP / tools stay alive).
	_set_gameplay_locked(true)
	_play_eject()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	DigMenuChrome.apply_theme(_root)
	add_child(_root)

	## PLACEHOLDER full-screen flash (FXLibrary.prestige_screen_flash).
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 0.4, 0.1, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash)

	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", DigTokens.FONT_TITLE)
	_label.add_theme_color_override("font_color", DigTokens.BRASS_HOT)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_label)

	## Compact unlock card — fits 1080p without scroll.
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(420, 220)
	holder.size = Vector2(420, 220)
	holder.set_anchors_preset(Control.PRESET_CENTER)
	holder.position = Vector2(-210, -110)
	holder.clip_contents = true
	_root.add_child(holder)

	_unlock_panel = DigMenuChrome.make_iron_panel(Vector2.ZERO)
	_unlock_panel.visible = false
	_unlock_panel.custom_minimum_size = Vector2.ZERO
	holder.add_child(_unlock_panel)
	_unlock_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, DigTokens.PANEL_MARGIN)
	_unlock_panel.add_child(margin)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", DigTokens.SPACE_SM)
	margin.add_child(v)

	var head := DigMenuChrome.category_header("WORLD UNLOCK")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	_unlock_title = Label.new()
	_unlock_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_unlock_title.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	_unlock_title.add_theme_color_override("font_color", DigTokens.BRASS_HOT)
	v.add_child(_unlock_title)

	_unlock_body = Label.new()
	_unlock_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unlock_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_unlock_body.add_theme_font_size_override("font_size", DigTokens.FONT_CAPTION)
	_unlock_body.add_theme_color_override("font_color", DigTokens.TEXT_PRIMARY)
	v.add_child(_unlock_body)

	_continue_btn = Button.new()
	_continue_btn.text = "Continue"
	_continue_btn.focus_mode = Control.FOCUS_ALL
	_continue_btn.pressed.connect(_on_unlock_continue)
	v.add_child(_continue_btn)


## The popup is modal: no menu may open over it and take the keyboard focus.
func _input(event: InputEvent) -> void:
	if not visible or not _unlock_panel.visible:
		return
	if (event.is_action_pressed("inventory") or event.is_action_pressed("skill_tree")
			or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()


func _play_eject() -> void:
	## PLACEHOLDER: ColorRect rupture via FXLibrary; no final particles/SFX.
	var tw := FXLibrary.prestige_screen_flash(self, _flash)
	if tw == null:
		_show_unlock_popup()
		return
	tw.tween_callback(func():
		_label.text = "PLANET RUPTURE"
	)
	tw.tween_callback(func():
		_label.text = "Ejected into void…"
	)
	tw.tween_property(_flash, "color", Color(0.02, 0.02, 0.05, 0.92), 0.55)
	tw.tween_interval(0.3)
	tw.tween_callback(_show_unlock_popup)


func _show_unlock_popup() -> void:
	var state := GameStateStore.get_state()
	if state != null:
		_pending_unlock = state.roll_prestige_unlock()
	else:
		_pending_unlock = {"name": "?", "desc": "", "world_level": 0}
	_label.visible = false
	_unlock_title.text = str(_pending_unlock.get("name", "Unlock"))
	## Terse: what was found, nothing more. Shard and essence totals live on the rebirth screen.
	_unlock_body.text = str(_pending_unlock.get("desc", ""))
	_unlock_panel.visible = true
	_continue_btn.grab_focus()


func _on_unlock_continue() -> void:
	_unlock_panel.visible = false
	visible = false
	_busy = false
	_set_gameplay_locked(false)
	if _rebirth != null and _rebirth.has_method("open_panel"):
		_rebirth.call("open_panel")


func _set_gameplay_locked(locked: bool) -> void:
	var tree := get_tree()
	if tree == null:
		return
	for path in ["Player", "DigSystem", "World"]:
		var n := tree.root.find_child(path, true, false)
		if n != null:
			n.process_mode = (
				Node.PROCESS_MODE_DISABLED if locked else Node.PROCESS_MODE_INHERIT
			)
