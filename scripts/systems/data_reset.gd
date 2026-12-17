extends Object
class_name DataReset
## Erases everything the game has saved (slots, settings, progress flags, world cache) so the
## next launch is a first launch. Logs and shader caches are left alone.

const FILES := ["meta_save.json", "settings.cfg"]
const FOLDERS := ["saves", "worlds"]


## Erase, stop anything from writing it back, then close and relaunch.
static func erase_and_restart(tree: SceneTree) -> void:
	var state := GameStateStore.get_state()
	if state != null:
		state.saving_blocked = true
	erase()
	## A game played from the editor just closes; the editor cannot take the new process back.
	if not OS.has_feature("editor"):
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
	tree.quit()


static func erase(base: String = "user://") -> void:
	for file: String in FILES:
		if FileAccess.file_exists(base.path_join(file)):
			DirAccess.remove_absolute(base.path_join(file))
	for folder: String in FOLDERS:
		_remove_tree(base.path_join(folder))


static func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		_remove_tree(path.path_join(sub))
	for file in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
