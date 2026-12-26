extends "res://trials/prop_match_trial.gd"
## Everyday outline matching. No target changes appearance while a thing hovers over it.

const Visuals := preload("res://trials/desk/desk_visuals.gd")
const StudyEnding := preload("res://trials/desk/study_ending.gd")
const TOP := 0.008
const SPOTS := {
	"mug": Vector3(0.245, TOP, -0.17),
	"notebook": Vector3(0.065, TOP, -0.315),
	"pencil": Vector3(0.155, TOP, -0.30),
	"headphones": Vector3(0.07, TOP, -0.12),
	"plant": Vector3(0.26, TOP, -0.375),
}
const HOMES := {
	"mug": Vector3(-0.11, TOP, -0.10),
	"notebook": Vector3(-0.265, TOP, -0.30),
	"pencil": Vector3(-0.07, TOP, -0.20),
	"headphones": Vector3(-0.25, TOP, -0.12),
	"plant": Vector3(-0.10, TOP, -0.38),
}

## The middle of the paper the pictures are on.
const PAPER_X := 0.17

var _ending: Node3D
var _pictures_mirrored := false


func _setup(round_condition: TrialCondition) -> void:
	var table := App.reality.work_surface()
	var seat := App.reality.facing_surface(table)
	var height := seat.origin.y - App.rig.global_position.y
	var reach_scale := clampf(height / 1.22, 0.83, 1.0)
	var below := seat.origin.y - table.transform.origin.y - 0.012
	var setback := clampf(0.4 * (height - 1.0), 0.01, 0.07)
	_start_layout("Desk", seat.translated_local(Vector3(0, -below, -setback)).scaled_local(Vector3.ONE * reach_scale))
	Visuals.build_table(_board)

	# Mirror the packed tray between rounds; the narrow pieces never hide beneath a bigger prop.
	# Fewer props are easier; the notebook and pencil always come, for the ending.
	var extras := ["mug", "headphones", "plant"]
	extras.shuffle()
	var count := roundi(round_condition.value(&"props"))
	var order: Array = ["notebook", "pencil"] + extras.slice(0, count - 2)
	order.shuffle()
	var mirror := randf() < 0.5
	_pictures_mirrored = randf() < 0.5   # apart from the tray, so a thing's place cannot be learned by heart
	round_condition.set_value(&"pictures_mirrored", _pictures_mirrored)
	round_condition.set_value(&"tray_order", ",".join(order))
	round_condition.set_value(&"tray_mirrored", mirror)
	for key: String in order:
		var home: Vector3 = HOMES[key] + Vector3.UP * Props.size_of(key).y * 0.5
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
	_ending = StudyEnding.new()
	_board.add_child(_ending)
	_ending.completed.connect(_study_finished)
	instruct("Put each thing on its picture. Pinch, carry, then let go.")


## Where the outline of [param key] lies this round.
func _picture(key: String) -> Vector3:
	var at: Vector3 = SPOTS[key]
	return Vector3(2.0 * PAPER_X - at.x, at.y, at.z) if _pictures_mirrored else at


## The nearest outline underneath the released object, independent of the held object's identity.
func _slot_at(point: Vector3) -> String:
	var closest := ""
	var distance := INF
	for key: String in SPOTS:
		if not _guides.has(key) or not _guides[key].visible:
			continue
		var delta: Vector3 = point - _picture(key)
		var size := Props.size_of(key)
		var half := Vector2(size.x, size.z) * 0.5 + Vector2.ONE * 0.025
		if absf(delta.x) > half.x or absf(delta.z) > half.y or delta.y < -0.025 or delta.y > 0.17:
			continue
		var gap := Vector2(delta.x, delta.z).length()
		if gap < distance:
			distance = gap
			closest = key
	return closest


func _wrong_match() -> void:
	say("Those shapes are different. Look at the outlines and try again.")


func _all_placed() -> void:
	_celebrating = true
	_hint_at = 0.0
	say("All tidy! Now a friend can study here.")
	_ending.start(_keys)


func _study_finished() -> void:
	say("The desk is ready. Time to learn!")
	finish(true, {puts = _puts.duplicate(), ending = "studying"})


## The mat under the outline.
func _backdrop(key: String) -> AABB:
	var size := Props.size_of(key)
	var patch := Vector3(size.x + 0.03, 0.003, size.z + 0.03)
	return AABB(_picture(key) - Vector3(patch.x * 0.5, 0.006, patch.z * 0.5), patch)


func _tip() -> void:
	say("Compare the whole shape, including handles and openings. You can turn a thing in your hand before choosing an outline.")


func _teardown() -> void:
	super._teardown()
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
