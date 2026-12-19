extends CanvasLayer
## Status HUD: only what the rig needs right now (hazards, prompts, notices).
## The tool and usable items live in the hotbar; skill points in the upgrades screen.

var _save_label: Label
var _save_flash_left: float = 0.0

var _prompt_row: PanelContainer
var _prompt_label: Label
var _hint_label: Label
var _warning_row: HBoxContainer
var _warn_chips: Dictionary = {} ## id -> Label
var _cargo_label: Label
var _cargo_chip: PanelContainer


var _edge_root: Control
var _edge_top: ColorRect
var _edge_bottom: ColorRect
var _edge_left: ColorRect
var _edge_right: ColorRect

var _was_dmg_critical: bool = false


func _ready() -> void:
	add_to_group("ore_hud")
	_apply_theme()
	_build_chip_layout()
	_build_edge_warnings()
	var state := GameStateStore.get_state()
	state.prestige_unlock_gained.connect(_on_prestige_unlock)
	state.cargo_overflow.connect(_on_cargo_overflow)
	state.cargo_deposited.connect(func(_n: int, _c: int) -> void: _refresh_cargo())
	state.cargo_changed.connect(_refresh_cargo)
	state.inventory_changed.connect(_refresh_cargo)
	_save_label = Label.new()
	_save_label.add_theme_font_size_override("font_size", DigTokens.FONT_BODY)
	_save_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_save_label.add_theme_constant_override("outline_size", 4)
	_save_label.modulate = Color(DigTokens.OK.r, DigTokens.OK.g, DigTokens.OK.b, 0.0)
	$Panel/Margin/VBox.add_child(_save_label)
	_refresh_hint()
	_refresh_prompt()
	_refresh_cargo()
	call_deferred("_bind_dig_loot_fx")


func _bind_dig_loot_fx() -> void:
	var dig := get_tree().get_first_node_in_group("dig_system")
	if dig == null:
		dig = get_node_or_null("../DigSystem")
	if dig == null:
		return
	if dig.has_signal("dug") and not dig.dug.is_connected(_on_dug_loot_fx):
		dig.dug.connect(_on_dug_loot_fx)
	if dig.has_signal("dig_blocked") and not dig.dig_blocked.is_connected(_on_dig_blocked):
		dig.dig_blocked.connect(_on_dig_blocked)


func _on_dig_blocked(_cell: Vector2i, atlas_x: int, hardness: int) -> void:
	if _save_label == null or atlas_x == WorldTiles.VAULT_SEAL:
		return ## DiscoverySystem explains vault seals
	var state := GameStateStore.get_state()
	var msg := "Need stronger tool"
	if hardness <= 0:
		msg = "Can't dig here"
	_save_label.text = msg
	_save_label.modulate = DigTokens.WARNING
	var tw := create_tween()
	tw.tween_property(_save_label, "modulate:a", 1.0, 0.05)
	tw.tween_interval(1.1)
	tw.tween_property(_save_label, "modulate:a", 0.0, 0.45)


## Hold and credits readout (always on: the loop is dig, fill, return, incinerate).
func _refresh_cargo() -> void:
	var state := GameStateStore.get_state()
	if state == null or _cargo_label == null:
		return
	var used := state.cargo_total()
	var cap := state.cargo_capacity()
	_cargo_label.text = "%s   %d CR" % [CargoCatalog.readout(used, cap), state.item_count(ItemCatalog.CREDITS)]
	var col := DigTokens.DANGER if used >= cap else (DigTokens.WARNING if used * 5 >= cap * 4 else DigTokens.OK)
	_cargo_label.add_theme_color_override("font_color", col)
	_cargo_chip.add_theme_stylebox_override("panel", DigTokens.make_chip_style(col))


func _on_cargo_overflow(_lost: int) -> void:
	if _save_label == null:
		return
	_save_label.text = "CARGO FULL. LOOT DROPPED. RETURN TO INCINERATOR."
	_save_label.modulate = DigTokens.DANGER
	var tw := create_tween()
	tw.tween_property(_save_label, "modulate:a", 1.0, 0.05)
	tw.tween_interval(1.1)
	tw.tween_property(_save_label, "modulate:a", 0.0, 0.45)


func _on_dug_loot_fx(_cell: Vector2i, ore: int, atlas_x: int) -> void:
	if _save_label == null:
		return
	var bits: PackedStringArray = []
	if ore > 0:
		bits.append("+%d ore" % ore)
	match atlas_x:
		WorldTiles.MINERAL:
			bits.append(ItemCatalog.display_name(ItemCatalog.MINERAL))
		WorldTiles.ARTIFACT:
			bits.append(ItemCatalog.display_name(ItemCatalog.ARTIFACT))
		WorldTiles.CRYSTAL:
			bits.append(ItemCatalog.display_name(ItemCatalog.CRYSTAL))
		WorldTiles.VOID:
			bits.append(ItemCatalog.display_name(ItemCatalog.VOID_FRAGMENT))
		_:
			pass
	if bits.is_empty():
		return
	FXLibrary.loot_popup_feedback(self, _save_label, " · ".join(bits))
	_save_flash_left = 1.4


func _apply_theme() -> void:
	var panel := $Panel as PanelContainer
	if panel == null:
		return
	## Invisible holder: each HUD group brings its own small backing.
	panel.theme = DigTokens.theme()
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	panel.offset_left = float(DigTokens.HUD_INSET)
	panel.offset_top = float(DigTokens.HUD_INSET)
	for side in ["left", "right", "top", "bottom"]:
		$Panel/Margin.add_theme_constant_override("margin_" + side, 0)


func _build_chip_layout() -> void:
	var vbox := $Panel/Margin/VBox as VBoxContainer
	vbox.add_theme_constant_override("separation", 6)
	_warning_row = _make_row(vbox)
	_hint_label = _make_chip_label("", DigTokens.WARNING)
	var hint_chip := _wrap_chip(_hint_label, DigTokens.WARNING)
	hint_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hint_chip.visible = false
	vbox.add_child(hint_chip)

	_cargo_label = _make_chip_label("", DigTokens.OK)
	_cargo_chip = _wrap_chip(_cargo_label, DigTokens.OK, "res://art/ui/icons/items/icon_credits.png")
	_cargo_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	vbox.add_child(_cargo_chip)

	_prompt_label = _make_chip_label("", DigTokens.OK)
	_prompt_row = _wrap_chip(_prompt_label, DigTokens.OK)
	_prompt_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_prompt_row.visible = false
	vbox.add_child(_prompt_row)


func _make_row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	parent.add_child(row)
	return row


func _make_chip_label(text: String, color: Color) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_size_override("font_size", DigTokens.FONT_BODY)
	lab.add_theme_color_override("font_color", color)
	return lab


func _wrap_chip(lab: Label, border: Color, icon_path: String = "") -> PanelContainer:
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override("panel", DigTokens.make_chip_style(border))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	var tex := DigTokens.load_icon(icon_path)
	if tex != null:
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = tex
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
	row.add_child(lab)
	wrap.add_child(row)
	return wrap


func _build_edge_warnings() -> void:
	_edge_root = Control.new()
	_edge_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_edge_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_edge_root)
	## Draw under panel chrome.
	move_child(_edge_root, 0)
	_edge_top = _make_edge(true, true)
	_edge_bottom = _make_edge(true, false)
	_edge_left = _make_edge(false, true)
	_edge_right = _make_edge(false, false)
	_edge_root.add_child(_edge_top)
	_edge_root.add_child(_edge_bottom)
	_edge_root.add_child(_edge_left)
	_edge_root.add_child(_edge_right)


func _make_edge(horizontal: bool, start: bool) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = Color(1, 1, 1, 0)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	const THICK := 6.0
	if horizontal:
		if start:
			r.anchor_bottom = 0.0
			r.offset_bottom = THICK
		else:
			r.anchor_top = 1.0
			r.offset_top = -THICK
	else:
		if start:
			r.anchor_right = 0.0
			r.offset_right = THICK
		else:
			r.anchor_left = 1.0
			r.offset_left = -THICK
	return r


func _threat_system() -> Node:
	return get_tree().get_first_node_in_group("layer_threats")


## What is hurting the rig and what counters it.
func _refresh_hint() -> void:
	if _hint_label == null:
		return
	var threats := _threat_system()
	var kind := str(threats.call("current_kind")) if threats != null else ""
	_hint_label.get_parent().get_parent().visible = kind != ""
	if kind != "":
		_hint_label.text = "%s! %s" % [LayerThreatCatalog.label(kind), LayerThreatCatalog.counter_hint(kind)]


func _process(delta: float) -> void:
	if _save_flash_left > 0.0 and _save_label != null:
		_save_flash_left = maxf(0.0, _save_flash_left - delta)
		_save_label.modulate.a = clampf(_save_flash_left / 0.4, 0.0, 0.85)
	if Engine.get_process_frames() % 15 == 0:
		_refresh_hint()
		_refresh_warnings()
		_refresh_prompt()


func _on_prestige_unlock(info: Dictionary) -> void:
	if _save_label == null:
		return
	_save_label.text = "Unlocked · %s" % str(info.get("name", "?"))
	_save_flash_left = 2.2
	_save_label.modulate.a = 0.9


func _refresh_warnings() -> void:
	var state := GameStateStore.get_state()
	if state == null or _warning_row == null:
		return
	var active: Array[Dictionary] = []
	## Layer threats: rising (warning %) while exposure builds, then HOT/FREEZE/TOXIC.
	var threats := _threat_system()
	for k in [["heat", "heat", "HOT", DigTokens.DANGER], ["cold", "cold", "FREEZE", DigTokens.CYAN_PALE], ["toxic", "tox", "TOXIC", DigTokens.OK], ["dark", "pitch", "PITCH DARK", Color(0.55, 0.5, 0.85)]]:
		if state.active_threats.has(k[0]):
			active.append({"id": k[1], "t": k[2], "c": k[3]})
		elif threats != null and float(threats.call("exposure", k[0])) > 0.05:
			active.append({"id": k[1], "t": LayerThreatCatalog.label(k[0]), "c": DigTokens.WARNING})
	var dmg_critical := false
	for t in state.active_threats:
		if LayerThreatCatalog.deals_damage(t):
			dmg_critical = true
	if dmg_critical:
		active.append({"id": "dmg", "t": "DMG", "c": DigTokens.DANGER})
	if dmg_critical and not _was_dmg_critical:
		var kind := "dmg"
		if state.active_threats.has("cold"):
			kind = "cold"
		elif state.active_threats.has("toxic"):
			kind = "tox"
		FXLibrary.hazard_damage_feedback(self, kind)
	_was_dmg_critical = dmg_critical

	var want: Dictionary = {}
	for e in active:
		want[str(e["id"])] = true
		_ensure_warn_chip(str(e["id"]), str(e["t"]), e["c"] as Color)
	for id in _warn_chips.keys():
		var chip: Control = _warn_chips[id]
		chip.visible = want.has(id)

	_apply_edge_color(active)


func _warn_icon_path(id: String) -> String:
	match id:
		"heat":
			return DigTokens.ICON_HEAT
		"cold":
			return DigTokens.ICON_COLD
		"tox":
			return DigTokens.ICON_TOXIC
		"dark", "pitch":
			return DigTokens.ICON_DARK
		_:
			return String()


func _ensure_warn_chip(id: String, text: String, accent: Color) -> void:
	if _warn_chips.has(id):
		var existing: Label = _warn_chips[id].get_meta("lab") as Label
		if existing != null:
			existing.text = text
		return
	var lab := _make_chip_label(text, accent)
	var wrap := _wrap_chip(lab, accent, _warn_icon_path(id))
	wrap.set_meta("lab", lab)
	_warning_row.add_child(wrap)
	_warn_chips[id] = wrap


func _apply_edge_color(active: Array[Dictionary]) -> void:
	if _edge_top == null:
		return
	var edges: Array = [_edge_top, _edge_bottom, _edge_left, _edge_right]
	if active.is_empty():
		FXLibrary.hazard_edge_feedback(edges, Color(1, 1, 1, 0), false)
		return
	## Dominant warning tint on screen edges — intensity via FXLibrary.
	var col: Color = active[0]["c"] as Color
	var critical := false
	for e in active:
		if str(e["id"]) == "dmg" or str(e["t"]).begins_with("HOT") or str(e["t"]) == "FREEZE" or str(e["t"]) == "TOXIC":
			col = e["c"] as Color
			critical = str(e["id"]) == "dmg" or str(e["t"]).begins_with("HOT") or str(e["t"]) == "FREEZE" or str(e["t"]) == "TOXIC"
			break
	FXLibrary.hazard_edge_feedback(edges, col, critical)


## Shown only while the crash site is repairing the hull; key help lives in pause → Settings.
func _refresh_prompt() -> void:
	if _prompt_row == null:
		return
	var health := get_tree().get_first_node_in_group("health_system") as HealthSystem
	var st := GameStateStore.get_state()
	var inside := health != null and st != null and health.is_at_crash_site()
	_prompt_row.visible = inside and st.hp < st.max_hp()
	_prompt_label.text = "Repairing hull"
