extends CanvasLayer
## Ore / dig / survival HUD — Phase 3: chips, tool indicator, biome card, prompts, edge warnings.


## Soft preload so HUD does not fight seasons-agent class_name churn.
const _SeasonCatalogScript := preload("res://scripts/meta/season_catalog.gd")

@onready var ore_label: Label = $Panel/Margin/VBox/OreLabel
@onready var dig_label: Label = $Panel/Margin/VBox/DigLabel
@onready var help_label: Label = $Panel/Margin/VBox/HelpLabel

var _seed_label: Label
var _objective_label: Label
var _save_label: Label
var _save_flash_left: float = 0.0

var _resource_row: HBoxContainer
var _chip_ore: Label
var _chip_scrap: Label
var _chip_rations: Label
var _chip_flares: Label
var _chip_sp: Label
var _tool_chip: Label
var _status_row: HBoxContainer
var _chip_season: Label
var _prompt_row: PanelContainer
var _prompt_label: Label
var _goal_bar: ProgressBar
var _hint_label: Label
var _warning_row: HBoxContainer
var _warn_chips: Dictionary = {} ## id -> Label

var _biome_card: PanelContainer
var _biome_card_label: Label
var _biome_fade_left: float = 0.0
var _last_biome_id: String = ""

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
	_build_biome_card()
	_build_edge_warnings()
	var state := GameStateStore.get_state()
	state.ore_changed.connect(_on_ore)
	state.dig_level_changed.connect(_on_dig)
	state.scrap_changed.connect(_on_survival)
	state.rations_changed.connect(_on_survival)
	state.flares_changed.connect(_on_survival)
	state.world_seed_changed.connect(_on_seed)
	state.world_regenerated.connect(_on_world_regen)
	state.autosaved.connect(_on_autosaved)
	state.world_level_changed.connect(_on_world_level)
	state.prestige_unlock_gained.connect(_on_prestige_unlock)
	if state.has_signal("season_changed"):
		state.season_changed.connect(func(_s): _refresh_status())
	_seed_label = Label.new()
	_seed_label.add_theme_font_size_override("font_size", DigTokens.FONT_MICRO)
	_seed_label.add_theme_color_override("font_color", DigTokens.TEXT_DIM)
	$Panel/Margin/VBox.add_child(_seed_label)
	_save_label = Label.new()
	_save_label.add_theme_font_size_override("font_size", DigTokens.FONT_BODY)
	_save_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_save_label.add_theme_constant_override("outline_size", 4)
	_save_label.modulate = Color(DigTokens.OK.r, DigTokens.OK.g, DigTokens.OK.b, 0.0)
	$Panel/Margin/VBox.add_child(_save_label)
	_on_ore(state.ore)
	_on_dig(state.dig_level)
	_on_survival(0)
	_on_seed(state.world_seed)
	_on_world_level(state.world_level)
	state.skill_points_changed.connect(_on_skill_points)
	_on_skill_points(state.skill_points)
	_refresh_objective()
	_refresh_status()
	_refresh_prompt()
	_last_biome_id = state.current_surface_biome
	_show_biome_card(state.current_surface_biome, true)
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


func _on_dig_blocked(_cell: Vector2i, _atlas_x: int, hardness: int) -> void:
	if _save_label == null:
		return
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
	## Hide legacy dense labels; keep nodes for path stability.
	ore_label.visible = false
	dig_label.visible = false
	help_label.visible = false

	_resource_row = _make_row(vbox)
	_chip_ore = _make_chip_label("Ore 0", DigTokens.AMBER)
	_chip_scrap = _make_chip_label("Scrap 0", DigTokens.COPPER)
	_chip_rations = _make_chip_label("Rations 0", DigTokens.OK)
	_chip_flares = _make_chip_label("Flares 0", DigTokens.BRASS)
	_chip_sp = _make_chip_label("SP 0", DigTokens.CYAN_PALE)
	_resource_row.add_child(_wrap_chip(_chip_ore, DigTokens.AMBER, DigTokens.ICON_ORE))
	_resource_row.add_child(_wrap_chip(_chip_scrap, DigTokens.COPPER, DigTokens.ICON_SCRAP))
	_resource_row.add_child(_wrap_chip(_chip_rations, DigTokens.OK, DigTokens.ICON_RATION))
	_resource_row.add_child(_wrap_chip(_chip_flares, DigTokens.BRASS, DigTokens.ICON_FLARE))
	_resource_row.add_child(_wrap_chip(_chip_sp, DigTokens.CYAN_PALE, DigTokens.ICON_SP))

	_status_row = _make_row(vbox)
	_tool_chip = _make_chip_label("Hands Lv0", DigTokens.BRASS_HOT)
	_status_row.add_child(_wrap_chip(_tool_chip, DigTokens.BRASS, DigTokens.ICON_TOOL))
	_chip_season = _make_chip_label("—", DigTokens.TEXT_PRIMARY)
	_status_row.add_child(_wrap_chip(_chip_season, DigTokens.IRON_BORDER))

	_build_goal(vbox)
	_warning_row = _make_row(vbox)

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


## Core goal: percent line, progress bar and the current threat's counter.
func _build_goal(parent: Node) -> void:
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override("panel", DigTokens.make_chip_style())
	wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(wrap)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", DigTokens.SPACE_XS)
	col.custom_minimum_size = Vector2(300, 0)
	wrap.add_child(col)
	_objective_label = _make_chip_label("Break the Core", DigTokens.TEXT_PRIMARY)
	col.add_child(_objective_label)
	_goal_bar = ProgressBar.new()
	_goal_bar.show_percentage = false
	_goal_bar.custom_minimum_size = Vector2(0, 16)
	_goal_bar.add_theme_stylebox_override("background", DigTokens.make_frame("track", 4, 0, 0))
	_goal_bar.add_theme_stylebox_override("fill", DigTokens.make_frame("track_fill", 4, 0, 0))
	col.add_child(_goal_bar)
	_hint_label = _make_chip_label("", DigTokens.WARNING)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.visible = false
	col.add_child(_hint_label)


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


func _build_biome_card() -> void:
	_biome_card = PanelContainer.new()
	_biome_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiPanelStyle.apply_iron_panel(_biome_card)
	_biome_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_biome_card.offset_top = 112.0
	_biome_card.offset_bottom = 112.0
	_biome_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_biome_card.modulate.a = 0.0
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", DigTokens.SPACE_LG)
	margin.add_theme_constant_override("margin_right", DigTokens.SPACE_LG)
	margin.add_theme_constant_override("margin_top", DigTokens.SPACE_SM)
	margin.add_theme_constant_override("margin_bottom", DigTokens.SPACE_SM)
	_biome_card.add_child(margin)
	_biome_card_label = Label.new()
	_biome_card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_biome_card_label.add_theme_font_size_override("font_size", DigTokens.FONT_HEADING)
	_biome_card_label.add_theme_color_override("font_color", DigTokens.BRASS_HOT)
	margin.add_child(_biome_card_label)
	add_child(_biome_card)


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


## Run goal: how far down to the Core and what is hurting the rig.
func _refresh_objective() -> void:
	if _objective_label == null:
		return
	var pct := RunInfo.core_percent(get_tree())
	_objective_label.text = "Break the Core  ·  %d%% down" % pct
	_goal_bar.value = pct
	var threats := _threat_system()
	var kind := str(threats.call("current_kind")) if threats != null else ""
	_hint_label.visible = kind != ""
	if kind != "":
		_hint_label.text = "%s! %s" % [LayerThreatCatalog.label(kind), LayerThreatCatalog.counter_hint(kind)]


func _process(delta: float) -> void:
	if _save_flash_left > 0.0 and _save_label != null:
		_save_flash_left = maxf(0.0, _save_flash_left - delta)
		_save_label.modulate.a = clampf(_save_flash_left / 0.4, 0.0, 0.85)
	if _biome_fade_left > 0.0 and _biome_card != null:
		_biome_fade_left = maxf(0.0, _biome_fade_left - delta)
		## Hold opaque ~1.6s then fade over ~1.0s.
		var a := 1.0
		if _biome_fade_left < 1.0:
			a = clampf(_biome_fade_left / 1.0, 0.0, 1.0)
		_biome_card.modulate.a = a
	if Engine.get_process_frames() % 15 == 0:
		_refresh_objective()
		_refresh_status()
		_refresh_warnings()
		_refresh_prompt()
		_check_biome_enter()


func _check_biome_enter() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	var cur := str(state.current_surface_biome)
	if cur == _last_biome_id:
		return
	_last_biome_id = cur
	_show_biome_card(cur, false)


func _show_biome_card(biome_id: String, instant_hide: bool) -> void:
	if _biome_card_label == null:
		return
	var name_s := SurfaceBiomeCatalog.display_name(biome_id)
	var home := ""
	var state := GameStateStore.get_state()
	if state != null:
		home = SurfaceBiomeCatalog.display_name(state.home_biome_id)
	_biome_card_label.text = name_s
	if home != "" and home != name_s:
		_biome_card_label.text = "%s\n[home %s]" % [name_s, home]
	if instant_hide:
		_biome_card.modulate.a = 0.0
		_biome_fade_left = 0.0
	else:
		_biome_card.modulate.a = 1.0
		_biome_fade_left = 2.6
		## Phase 7: biome-tinted PLACEHOLDER sparkles + flash via FXLibrary.
		FXLibrary.biome_entry_feedback(self, _biome_card, biome_id)


func _on_skill_points(points: int) -> void:
	if _chip_sp != null:
		_set_chip(_chip_sp, "SP %d" % points)
	var state := GameStateStore.get_state()
	if state != null and ore_label != null:
		ore_label.text = "Ore: %d · SP %d" % [state.ore, points]


func _on_ore(amount: int) -> void:
	if _chip_ore != null:
		_set_chip(_chip_ore, "Ore %d" % amount)
	var state := GameStateStore.get_state()
	var sp := state.skill_points if state != null else 0
	if ore_label != null:
		ore_label.text = "Ore: %d · SP %d" % [amount, sp]


func _on_dig(_level: int) -> void:
	_refresh_tool()
	_refresh_status()


func _on_survival(_amount: int = 0) -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	if _chip_scrap != null:
		_set_chip(_chip_scrap, "Scrap %d" % state.scrap)
	if _chip_rations != null:
		_set_chip(_chip_rations, "Rations %d" % state.rations)
	if _chip_flares != null:
		_set_chip(_chip_flares, "Flares %d" % state.flares)
	_refresh_tool()
	_refresh_status()


func _on_seed(map_seed: int) -> void:
	_refresh_seed_line(map_seed)


func _on_world_level(_level: int) -> void:
	var state := GameStateStore.get_state()
	if state != null:
		_refresh_seed_line(state.world_seed)


func _refresh_seed_line(map_seed: int) -> void:
	if _seed_label == null:
		return
	var state := GameStateStore.get_state()
	var wl: int = state.world_level if state != null else 0
	var seed_s := str(map_seed) if map_seed != 0 else "(rolling…)"
	_seed_label.visible = BuildMode.enabled()
	_seed_label.text = "W%d · %s" % [wl, seed_s]


func _on_prestige_unlock(info: Dictionary) -> void:
	if _save_label == null:
		return
	_save_label.text = "Unlocked · %s" % str(info.get("name", "?"))
	_save_flash_left = 2.2
	_save_label.modulate.a = 0.9


func _on_world_regen(info: Dictionary) -> void:
	_on_seed(int(info.get("seed", 0)))
	_on_survival(0)
	_refresh_status()
	var state := GameStateStore.get_state()
	if state != null:
		_last_biome_id = state.current_surface_biome
		_show_biome_card(state.current_surface_biome, true)


func _refresh_tool() -> void:
	var state := GameStateStore.get_state()
	if state == null or _tool_chip == null:
		return
	_tool_chip.add_theme_color_override("font_color", DigTokens.BRASS_HOT)
	_tool_chip.text = "%s  Lv%d  ·  %.2fx dig" % [
		state.dig_tool_name(),
		state.dig_level,
		state.dig_speed_multiplier(),
	]
	## Keep dig_label mirrored for any legacy readers.
	if dig_label != null:
		dig_label.text = _tool_chip.text


func _refresh_status() -> void:
	var state := GameStateStore.get_state()
	if state == null:
		return
	_refresh_tool()
	if _chip_season != null:
		var sid := str(state.season_id) if "season_id" in state else ""
		_chip_season.text = _SeasonCatalogScript.display_name(sid) if sid != "" else "—"
	## Compact legacy dig_label for debug/group readers.
	if dig_label != null:
		var cur := SurfaceBiomeCatalog.display_name(state.current_surface_biome)
		dig_label.text = "%s | %s | %s" % [
			_tool_chip.text if _tool_chip else state.dig_tool_name(),
			_chip_season.text if _chip_season else "",
			cur,
		]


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
			var pct := int(float(threats.call("exposure", k[0])) * 100.0)
			active.append({"id": k[1], "t": "%s %d%%" % [LayerThreatCatalog.label(k[0]), pct], "c": DigTokens.WARNING})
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


## Crash-site repair notice only; key help lives in pause → Settings.
func _refresh_prompt() -> void:
	if _prompt_row == null:
		return
	var health := get_tree().get_first_node_in_group("health_system") as HealthSystem
	var st := GameStateStore.get_state()
	var inside := health != null and st != null and health.is_at_crash_site()
	_prompt_row.visible = inside
	if inside:
		_prompt_label.text = "Crash site · repairing hull" if st.hp < st.max_hp() else "Crash site · hull full"


func _on_autosaved(reason: String) -> void:
	if _save_label == null:
		return
	_save_label.text = "Saved · %s" % reason
	_save_flash_left = 1.6
	_save_label.modulate.a = 0.85


## Update a resource chip; it flashes and pops when the value changes.
func _set_chip(label: Label, text: String) -> void:
	if label.text == text:
		return
	label.text = text
	var chip := label.get_parent().get_parent() as Control
	if chip == null or not chip.is_inside_tree():
		return
	chip.pivot_offset = chip.size * 0.5
	chip.scale = Vector2.ONE * 1.15
	chip.modulate = Color(1.6, 1.5, 1.2)
	var tw := chip.create_tween().set_parallel()
	tw.tween_property(chip, "scale", Vector2.ONE, 0.2)
	tw.tween_property(chip, "modulate", Color.WHITE, 0.3)
