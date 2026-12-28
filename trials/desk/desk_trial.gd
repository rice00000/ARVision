extends "res://trials/prop_match_trial.gd"
## Everyday outline matching. No target changes appearance while a thing hovers over it.

const Visuals := preload("res://trials/desk/desk_visuals.gd")
const StudyEnding := preload("res://trials/desk/study_ending.gd")
const Lesson := preload("res://entry/desk_lesson.gd")
const LESSON_SCALE := 1.35
const TOP := 0.008
## Where each kind of thing goes (Props.KINDS).
const SPOTS := {
	"car": Vector3(0.245, TOP, -0.17),
	"notebook": Vector3(0.065, TOP, -0.315),
	"pencil": Vector3(0.155, TOP, -0.30),
	"headphones": Vector3(0.07, TOP, -0.12),
	"plant": Vector3(0.26, TOP, -0.375),
}
const HOMES := {
	"car": Vector3(-0.11, TOP, -0.10),
	"notebook": Vector3(-0.265, TOP, -0.30),
	"pencil": Vector3(-0.07, TOP, -0.20),
	"headphones": Vector3(-0.25, TOP, -0.12),
	"plant": Vector3(-0.10, TOP, -0.38),
}

## The middle of the paper the pictures are on.
const PAPER_X := 0.17

var _ending: Node3D
var _pictures_mirrored := false
var _lesson: Lesson


func _setup(round_condition: TrialCondition) -> void:
	var table := App.reality.work_surface()
	var seat := App.reality.facing_surface(table)
	var height := seat.origin.y - App.rig.global_position.y
	var reach_scale := clampf(height / 1.22, 0.83, 1.0)
	var below := seat.origin.y - table.transform.origin.y - 0.012
	var setback := clampf(0.4 * (height - 1.0), 0.01, 0.07)
	_start_layout("Desk", seat.translated_local(Vector3(0, -below, -setback)).scaled_local(Vector3.ONE * reach_scale))
	Visuals.build_table(_board)
	_ending = StudyEnding.new()
	_board.add_child(_ending)
	_ending.completed.connect(_study_finished)
	if use_progress and Lesson.needed(round_condition):
		_teach_notebook(round_condition)
		return

	# Mirror the packed tray between rounds; the narrow pieces never hide beneath a bigger prop.
	# Fewer props are easier; the notebook and pencil always come, for the ending.
	var extras := ["car", "headphones", "plant"]
	extras.shuffle()
	var count := roundi(round_condition.value(&"props"))
	if _lesson:
		# Even a head start from other matching games introduces just one more object here.
		_lesson = null
		if round_condition.round_index == 1 and not Ladders.held(App.session.block.ladder):
			count = 2
			round_condition.set_value(&"props", count)
			say("Put each thing on its picture. Pinch it, move it, open your fingers.")
	var order: Array = ["notebook", "pencil"] + extras.slice(0, count - 2).map(Props.one_of)
	order.shuffle()
	var mirror := randf() < 0.5
	_pictures_mirrored = randf() < 0.5   # apart from the tray, so a thing's place cannot be learned by heart
	round_condition.set_value(&"pictures_mirrored", _pictures_mirrored)
	round_condition.set_value(&"tray_order", ",".join(order))
	round_condition.set_value(&"tray_mirrored", mirror)
	for key: String in order:
		var home: Vector3 = HOMES[Props.kind_of(key)] + Vector3.UP * Props.size_of(key).y * 0.5
		if mirror:
			home.x = -0.39 - home.x
		# Small turns make the tray look casually scattered; matching never checks precision of rotation.
		_add_thing(key, Transform3D(Basis(Vector3.UP, randf_range(-0.08, 0.08)), home))
	for key: String in order:
		var line := Visuals.outline(key)
		line.position = _picture(key)
		_board.add_child(line)
		_guides[key] = line
		_spots[key] = Transform3D(Basis.IDENTITY, _picture(key) + Vector3.UP * Props.size_of(key).y * 0.5)
	instruct("Put each thing on its picture. Pinch it, move it, open your fingers.")


## The hand carries the real model, so a child can take it at any point in the demonstration.
func _teach_notebook(round_condition: TrialCondition) -> void:
	_lesson = Lesson.new()
	round_condition.set_value(&"desk_lesson", true)
	round_condition.set_value(&"props", 1)
	round_condition.set_value(&"prop_scale", LESSON_SCALE)
	round_condition.set_value(&"tray_order", "notebook")
	round_condition.help_after = 0.0
	var y := TOP + Props.size_of("notebook").y * LESSON_SCALE * 0.5
	_add_thing("notebook", Transform3D(Basis.IDENTITY, Vector3(-0.15, y, -0.22)), LESSON_SCALE)
	_spots["notebook"] = Transform3D(Basis.IDENTITY, Vector3(0.15, y, -0.22))
	var line := Visuals.outline("notebook", LESSON_SCALE)
	line.position = _picture("notebook")
	_board.add_child(line)
	_guides["notebook"] = line
	instruct(Lesson.TURN, false)
	_lesson.watch(_things[0].get_node(^"Model"))


func _step_line() -> String:
	return Lesson.RELEASE if _lesson and not _carried.is_empty() else super._step_line()


func _on_button(hand: StringName, action: StringName, pressed: bool) -> void:
	super._on_button(hand, action, pressed)
	if _lesson and pressed and _carried.has(hand):
		_lesson.taken()


## Where the outline of [param key] lies this round.
func _picture(key: String) -> Vector3:
	if _lesson:
		return Vector3(0.15, TOP, -0.22)
	var at: Vector3 = SPOTS[Props.kind_of(key)]
	return Vector3(2.0 * PAPER_X - at.x, at.y, at.z) if _pictures_mirrored else at


## The nearest outline underneath the released object, independent of the held object's identity.
func _slot_at(point: Vector3) -> String:
	var closest := ""
	var distance := INF
	for key: String in _guides:
		if not _guides[key].visible:
			continue
		var delta: Vector3 = point - _picture(key)
		var size := Props.size_of(key) * (LESSON_SCALE if _lesson else 1.0)
		var half := Vector2(size.x, size.z) * 0.5 + Vector2.ONE * 0.025
		if absf(delta.x) > half.x or absf(delta.z) > half.y or delta.y < -0.025 or delta.y > 0.17:
			continue
		var gap := Vector2(delta.x, delta.z).length()
		if gap < distance:
			distance = gap
			closest = key
	return closest


func _all_placed() -> void:
	_celebrating = true
	_hint_at = 0.0
	if _lesson:
		_lesson.cheer()
		finish(true, {puts = _puts.duplicate(), ending = "notebook"})
		return
	say("All tidy! Now a friend can study here.")
	_ending.start(_keys)


func _study_finished() -> void:
	say("The desk is ready. Time to learn!")
	finish(true, {puts = _puts.duplicate(), ending = "studying"})


## The mat under the outline.
func _backdrop(key: String) -> AABB:
	var size := Props.size_of(key) * (LESSON_SCALE if _lesson else 1.0)
	var patch := Vector3(size.x + 0.03, 0.003, size.z + 0.03)
	return AABB(_picture(key) - Vector3(patch.x * 0.5, 0.006, patch.z * 0.5), patch)


func _teardown() -> void:
	super._teardown()
	if _lesson:
		_lesson.stop()
	_ending.stop()


func focus_point() -> Vector3:
	return _board.to_global(Vector3(0, 0.03, -0.25))


func layout() -> Dictionary:
	var state := _match_layout("outline_", true)
	for cell: Dictionary in state.cells:
		cell.outline_visible = not cell.filled
	state.ending = _ending.phase
	state.celebrating = _celebrating
	return state
