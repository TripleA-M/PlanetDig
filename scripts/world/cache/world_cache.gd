extends RefCounted
class_name WorldCache
## Versioned generation cache under user://worlds/world_0/.


const WORLD_ID := "world_0"
const ROOT_REL := "worlds/%s" % WORLD_ID
const MANIFEST_PATH := "user://%s/world_manifest.json" % ROOT_REL
const CAVES_PATH := "user://%s/generation/caves.bin" % ROOT_REL
const STRATA_PATH := "user://%s/generation/strata.bin" % ROOT_REL
const GENERATION_DIR := "user://%s/generation" % ROOT_REL
const CHUNKS_DIR := "user://%s/chunks" % ROOT_REL


static func ensure_dirs() -> void:
	var da := DirAccess.open("user://")
	if da == null:
		push_error("WorldCache: cannot open user:// (err %d)" % DirAccess.get_open_error())
		return
	da.make_dir_recursive("%s/generation" % ROOT_REL)
	da.make_dir_recursive("%s/chunks" % ROOT_REL)


static func unlock_fingerprint(state: GameStateStore) -> String:
	var ids: Array[String] = []
	for id in state.unlocked_features:
		ids.append(str(id))
	ids.sort()
	## Strata order matters — do not sort the layer stack.
	var strata_fp := StrataLayerCatalog.fingerprint(state.strata_layers)
	return "%d|%s|%s" % [state.world_level, ",".join(ids), strata_fp]


static func read_manifest() -> Dictionary:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return {}
	var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if f == null:
		push_error("WorldCache: open manifest failed (err %d)" % FileAccess.get_open_error())
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


static func write_manifest(fields: Dictionary) -> bool:
	ensure_dirs()
	var payload := {
		"WORLD_GEN_VERSION": GenerationVersion.WORLD_GEN_VERSION,
		"seed": int(fields.get("seed", 0)),
		"width": int(fields.get("width", 0)),
		"height": int(fields.get("height", 0)),
		"surface_y": int(fields.get("surface_y", 0)),
		"unlock_fingerprint": str(fields.get("unlock_fingerprint", "")),
		"written_at": Time.get_datetime_string_from_system(true, true),
	}
	var tmp := MANIFEST_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("WorldCache: write manifest failed (err %d)" % FileAccess.get_open_error())
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return _replace_file(tmp, MANIFEST_PATH)


static func is_valid_for(state: GameStateStore, width: int, height: int) -> bool:
	var m := read_manifest()
	if m.is_empty():
		return false
	if not GenerationVersion.matches(int(m.get("WORLD_GEN_VERSION", -1))):
		return false
	if int(m.get("seed", -1)) != state.world_seed:
		return false
	if int(m.get("width", -1)) != width or int(m.get("height", -1)) != height:
		return false
	if int(m.get("surface_y", -1)) != WorldTiles.SURFACE_Y:
		return false
	if str(m.get("unlock_fingerprint", "")) != unlock_fingerprint(state):
		return false
	if not FileAccess.file_exists(CAVES_PATH) or not FileAccess.file_exists(STRATA_PATH):
		return false
	return true


static func clear_generation_and_chunks() -> void:
	_remove_tree("user://%s/generation" % ROOT_REL)
	_remove_tree("user://%s/chunks" % ROOT_REL)
	if FileAccess.file_exists(MANIFEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MANIFEST_PATH))
	print("WorldCache: cleared generation + chunks for %s" % WORLD_ID)


static func save_strata(data: Dictionary) -> bool:
	return _store_var_atomic(STRATA_PATH, data)


static func load_strata() -> Dictionary:
	var v: Variant = _load_var(STRATA_PATH)
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	return v as Dictionary


static func save_caves(data: Dictionary) -> bool:
	return _store_var_atomic(CAVES_PATH, data)


static func load_caves() -> Dictionary:
	var v: Variant = _load_var(CAVES_PATH)
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	return v as Dictionary


static func cave_plan_to_dict(plan: CavePlan) -> Dictionary:
	var nodes: Array = []
	for n in plan.nodes:
		if typeof(n) != TYPE_DICTIONARY:
			continue
		var nd: Dictionary = n
		nodes.append({
			"id": int(nd.get("id", 0)),
			"cell": _cell_to_arr(nd.get("cell", Vector2i.ZERO)),
			"type": int(nd.get("type", 0)),
			"system": int(nd.get("system", 0)),
			"depth": int(nd.get("depth", 0)),
			"major": bool(nd.get("major", false)),
		})
	var edges: Array = []
	for e in plan.edges:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = e
		edges.append({
			"a": int(ed.get("a", 0)),
			"b": int(ed.get("b", 0)),
			"shaft": bool(ed.get("shaft", false)),
		})
	var markers: Array = []
	for m in plan.spawn_markers:
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var md: Dictionary = m
		markers.append({
			"cell": _cell_to_arr(md.get("cell", Vector2i.ZERO)),
			"kind": str(md.get("kind", "")),
			"depth": int(md.get("depth", 0)),
		})
	return {
		"width": plan.width,
		"height": plan.height,
		"map_seed": plan.map_seed,
		"surface_base": plan.surface_base,
		"mask": plan.mask,
		"entrance_cell": _cell_to_arr(plan.entrance_cell),
		"deepest_cell": _cell_to_arr(plan.deepest_cell),
		"carved_count": plan.carved_count,
		"used_fallback": plan.used_fallback,
		"valid": plan.valid,
		"starter_system": plan.starter_system,
		"nodes": nodes,
		"edges": edges,
		"spawn_markers": markers,
		"wall_ores": _atlas_meta_list(plan.get_meta("wall_ores", []) if plan.has_meta("wall_ores") else []),
		"features": _atlas_meta_list(plan.get_meta("features", []) if plan.has_meta("features") else []),
		"secrets": _atlas_meta_list(plan.get_meta("secrets", []) if plan.has_meta("secrets") else []),
	}


static func cave_plan_from_dict(data: Dictionary) -> CavePlan:
	var w := int(data.get("width", 0))
	var h := int(data.get("height", 0))
	var plan := CavePlan.new()
	plan.allocate(w, h)
	plan.map_seed = int(data.get("map_seed", 0))
	plan.surface_base = int(data.get("surface_base", WorldTiles.SURFACE_Y))
	var mask: Variant = data.get("mask", null)
	if mask is PackedByteArray and (mask as PackedByteArray).size() == w * h:
		plan.mask = mask
	plan.entrance_cell = _arr_to_cell(data.get("entrance_cell", [-1, -1]))
	plan.deepest_cell = _arr_to_cell(data.get("deepest_cell", [-1, -1]))
	plan.carved_count = int(data.get("carved_count", 0))
	plan.used_fallback = bool(data.get("used_fallback", false))
	plan.valid = bool(data.get("valid", false))
	plan.starter_system = int(data.get("starter_system", 0))
	plan.nodes.clear()
	for n in data.get("nodes", []):
		if typeof(n) != TYPE_DICTIONARY:
			continue
		var nd: Dictionary = n
		plan.nodes.append({
			"id": int(nd.get("id", 0)),
			"cell": _arr_to_cell(nd.get("cell", [0, 0])),
			"type": int(nd.get("type", 0)),
			"system": int(nd.get("system", 0)),
			"depth": int(nd.get("depth", 0)),
			"major": bool(nd.get("major", false)),
		})
	plan.edges.clear()
	for e in data.get("edges", []):
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = e
		plan.edges.append({
			"a": int(ed.get("a", 0)),
			"b": int(ed.get("b", 0)),
			"shaft": bool(ed.get("shaft", false)),
		})
	plan.spawn_markers.clear()
	for m in data.get("spawn_markers", []):
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var md: Dictionary = m
		plan.spawn_markers.append({
			"cell": _arr_to_cell(md.get("cell", [0, 0])),
			"kind": str(md.get("kind", "")),
			"depth": int(md.get("depth", 0)),
		})
	plan.set_meta("wall_ores", _atlas_meta_from_list(data.get("wall_ores", [])))
	plan.set_meta("features", _atlas_meta_from_list(data.get("features", [])))
	plan.set_meta("secrets", _atlas_meta_from_list(data.get("secrets", [])))
	return plan


static func _cell_to_arr(cell: Variant) -> Array:
	if cell is Vector2i:
		var c: Vector2i = cell
		return [c.x, c.y]
	if cell is Array and (cell as Array).size() >= 2:
		return [int(cell[0]), int(cell[1])]
	return [0, 0]


static func _arr_to_cell(v: Variant) -> Vector2i:
	if v is Vector2i:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i.ZERO


static func _atlas_meta_list(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		out.append({
			"cell": _cell_to_arr(d.get("cell", Vector2i.ZERO)),
			"atlas": int(d.get("atlas", -1)),
		})
	return out


static func _atlas_meta_from_list(items: Variant) -> Array:
	var out: Array = []
	if typeof(items) != TYPE_ARRAY:
		return out
	for item in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		out.append({
			"cell": _arr_to_cell(d.get("cell", [0, 0])),
			"atlas": int(d.get("atlas", -1)),
		})
	return out


static func _store_var_atomic(path: String, value: Variant) -> bool:
	ensure_dirs()
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("WorldCache: open write %s failed (err %d)" % [path, FileAccess.get_open_error()])
		return false
	f.store_32(GenerationVersion.WORLD_GEN_VERSION)
	f.store_var(value)
	f.close()
	return _replace_file(tmp, path)


static func _load_var(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("WorldCache: open read %s failed (err %d)" % [path, FileAccess.get_open_error()])
		return null
	var ver := int(f.get_32())
	if not GenerationVersion.matches(ver):
		f.close()
		push_warning("WorldCache: version mismatch in %s (got %d)" % [path, ver])
		return null
	var value: Variant = f.get_var()
	f.close()
	return value


static func _replace_file(tmp_path: String, final_path: String) -> bool:
	var g_tmp := ProjectSettings.globalize_path(tmp_path)
	var g_final := ProjectSettings.globalize_path(final_path)
	if FileAccess.file_exists(final_path):
		DirAccess.remove_absolute(g_final)
	var err := DirAccess.rename_absolute(g_tmp, g_final)
	if err != OK:
		push_error("WorldCache: rename %s -> %s failed (err %d)" % [tmp_path, final_path, err])
		DirAccess.remove_absolute(g_tmp)
		return false
	return true


static func _remove_tree(user_path: String) -> void:
	var global := ProjectSettings.globalize_path(user_path)
	var da := DirAccess.open(user_path)
	if da == null:
		return
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		if name == "." or name == "..":
			name = da.get_next()
			continue
		var child := user_path.path_join(name)
		if da.current_is_dir():
			_remove_tree(child)
		else:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(child))
		name = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(global)
