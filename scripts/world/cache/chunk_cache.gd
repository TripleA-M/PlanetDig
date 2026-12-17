extends RefCounted
class_name ChunkCache
## Lazy per-chunk terrain cache under user://worlds/world_0/chunks/.


static func path_for(ch: Vector2i) -> String:
	return "user://%s/chunks/chunk_%d_%d.bin" % [WorldCache.ROOT_REL, ch.x, ch.y]


static func load_chunk(ch: Vector2i) -> PackedInt32Array:
	var path := path_for(ch)
	if not FileAccess.file_exists(path):
		return PackedInt32Array()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("ChunkCache: open read %s failed (err %d)" % [path, FileAccess.get_open_error()])
		return PackedInt32Array()
	var ver := int(f.get_32())
	if not GenerationVersion.matches(ver):
		f.close()
		return PackedInt32Array()
	var value: Variant = f.get_var()
	f.close()
	if value is PackedInt32Array:
		return value
	return PackedInt32Array()


static func save_chunk(ch: Vector2i, data: PackedInt32Array) -> bool:
	if data.is_empty():
		return false
	WorldCache.ensure_dirs()
	var path := path_for(ch)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("ChunkCache: open write %s failed (err %d)" % [path, FileAccess.get_open_error()])
		return false
	f.store_32(GenerationVersion.WORLD_GEN_VERSION)
	f.store_var(data)
	f.close()
	var g_tmp := ProjectSettings.globalize_path(tmp)
	var g_final := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(g_final)
	var err := DirAccess.rename_absolute(g_tmp, g_final)
	if err != OK:
		push_error("ChunkCache: rename %s failed (err %d)" % [path, err])
		DirAccess.remove_absolute(g_tmp)
		return false
	return true
