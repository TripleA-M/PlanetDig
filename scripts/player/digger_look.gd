class_name DiggerLook
extends RefCounted
## Single digger appearance for CrashIntro + gameplay (`art/player/robot_sheet.png`).
## Keep intro and player on this path so styles cannot drift. Frames: RobotAnimator.ANIMS.

const TEXTURE_PATH := "res://art/player/robot_sheet.png"
const TEXTURE: Texture2D = preload("res://art/player/robot_sheet.png")
const SHEET_COLS := 6
const SHEET_ROWS := 9
## Intro uses the "fall" row (antenna whipped up, legs dangling).
const INTRO_FRAME := 3 * SHEET_COLS

## Intro craft local space: head leads toward +Y (fall). Texture head is -Y.
const INTRO_BODY_ROTATION := PI
## Sheet is 2x density (32×40 frames); scaled up for a readable re-entry silhouette
## (craft also scales ~0.95–1.45). In gameplay the sprite is shown at ART_SCALE.
const ART_SCALE := 0.5
const INTRO_BODY_SCALE := 8.5 * ART_SCALE


static func make_intro_body() -> Sprite2D:
	var body := Sprite2D.new()
	body.name = "DiggerBody"
	body.texture = TEXTURE
	body.hframes = SHEET_COLS
	body.vframes = SHEET_ROWS
	body.frame = INTRO_FRAME
	body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body.rotation = INTRO_BODY_ROTATION
	body.scale = Vector2(INTRO_BODY_SCALE, INTRO_BODY_SCALE)
	body.z_index = 1
	return body
