extends RefCounted
class_name RigWake
## After the crash: the rig lies in the crater, comes back on, gets up and checks itself over.
## The player node is held (disabled) meanwhile, so its sprite frame is ours to set.

const ROW := 8 ## "wake" row of the robot sheet (RobotAnimator.ANIMS)
const LINE := "HULL DENTED. SERVOS ANSWER. ACCEPTABLE."
## [column, seconds]. Columns 0/1 alternating is the visor flickering back on.
const BEATS := [
	[0, 1.0], [1, 0.12], [0, 0.18], [1, 0.08], [0, 0.3], [1, 0.6],
	[2, 0.7], [5, 0.4], [3, 0.9], [4, 0.9], [5, 1.0],
]
## The thought appears as the first hand comes up and stays to the end.
const LINE_BEAT := 8


func lie(player: Node2D) -> void:
	_frame(player, 0)


## Returns when the rig is up, or as soon as `skip` says so.
func play(player: Node2D, thoughts: CrashTutorial, skip: Callable) -> void:
	if player == null:
		return
	var tree := player.get_tree()
	for i in BEATS.size():
		_frame(player, int(BEATS[i][0]))
		if i == LINE_BEAT:
			thoughts.say(player, LINE)
		var left := float(BEATS[i][1])
		while left > 0.0 and not skip.call():
			await tree.process_frame
			left -= minf(tree.root.get_process_delta_time(), 0.05)
		if skip.call():
			break
	thoughts.hush()
	_frame(player, 5)


func _frame(player: Node2D, column: int) -> void:
	var sprite := player.get_node_or_null("Sprite") as Sprite2D if player != null else null
	if sprite != null:
		sprite.frame = ROW * sprite.hframes + column
