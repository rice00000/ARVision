class_name FlatHands
extends RefCounted
## Watches for hands lying still on a table and says how high its top is. Tracked hands are the one
## thing every headset gives us, so this needs no room scan, no depth and no permission.

const ASK := "If there's a table in front of you, put both hands flat on it."
const FOUND := "Got it. That's your table."
## Saying [constant ASK] takes this long, seconds. Hands that lie still before it ends may lie anywhere.
const QUESTION := 4.5

## Held this long, the hands mark the table.
const SECONDS := 1.0
## The fingertip joint sits inside the finger, this far above what it touches, metres.
const FINGER := 0.01
## Two hands on one table are this level, metres.
const LEVEL := 0.06
## A table top is this far below the eyes, and the hands on it at least this far ahead, metres. A child alone
## may answer with their hands on their knees: those are lower than any table they can work at.
const HIGHEST := 0.25
const LOWEST := 0.5
const LOWEST_WATCHED := 0.8
const AHEAD := 0.25

## The middle of the fingertips, on the table top. Set once [method watch] returns true.
var top: Vector3

var _question := QUESTION
var _held := 0.0


## Call every frame from the question on. True once the hands have lain still long enough. A child alone needs
## both; when a grown-up is looking on ([param watched]) one is enough, and the table may be lower.
func watch(delta: float, watched := false) -> bool:
	_question -= delta
	if _question >= 0.0:
		return false
	var tips := _tips(LOWEST_WATCHED if watched else LOWEST)
	var level := tips.size() == 2 and absf(tips[0].y - tips[1].y) < LEVEL
	if watched and tips.size() == 2 and not level:   # the other hand is in their lap
		tips.remove_at(0 if tips[0].y < tips[1].y else 1)
	_held = _held + delta if level or (watched and not tips.is_empty()) else 0.0
	if _held < SECONDS:
		return false
	_held = 0.0
	top = tips.reduce(func(sum: Vector3, tip: Vector3) -> Vector3: return sum + tip) / tips.size() + Vector3.DOWN * FINGER
	return true


## The fingertips resting where a table could be.
func _tips(lowest: float) -> Array[Vector3]:
	var eye := App.head().global_position
	var tips: Array[Vector3] = []
	for side: StringName in [&"left", &"right"]:
		var pointer := App.rig.pointer(side)
		var tip := pointer.tip()
		var ahead := Vector2(tip.x - eye.x, tip.z - eye.z).length()
		var below := eye.y - tip.y
		if pointer.tracked() and pointer.resting() and ahead > AHEAD and below > HIGHEST and below < lowest:
			tips.append(tip)
	return tips
