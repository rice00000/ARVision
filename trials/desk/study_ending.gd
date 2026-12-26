extends Node3D
## A short, pausable ending, local to this trial: a small friend hops up behind the tidy desk, the notebook opens, the
## pencil writes, the friend reads along and is glad.

const Props := preload("res://trials/study_props.gd")
const FRIENDS: Array[StringName] = [&"pet_panda", &"pet_cat"]   # the second when the first is the child's own pet
const TALL := 0.17
const SEAT := Vector3(-0.015, -0.01, -0.53)   # x from the notebook's middle
const COMES_FROM := Vector3(0.62, -0.01, -0.60)
const HOPS := 3
const HOP_HEIGHT := 0.07
const TIP := Vector3(0, 0, 0.0725) # The graphite end of the centred model is +Z.
const ARRIVED_AT := 1.8
const WRITE_AT := 2.8
const GLAD_AT := 4.4
const ENDS_AT := 5.6

signal completed

var phase := "waiting"
var _actor: Node3D
var _anim: AnimationPlayer
var _voice: StringName
var _clock := 0.0
var _cover: Node3D
var _notebook: Target
var _seat := Vector3.ZERO
var _pencil: Target
var _pencil_rest: Transform3D
var _paper_point := Vector3.ZERO


func start(keys: Dictionary[Target, String]) -> void:
	phase = "settling"
	_clock = -0.35
	_notebook = keys.find_key("notebook")
	_seat = SEAT + Vector3.RIGHT * _notebook.position.x
	_pencil = keys.find_key("pencil")
	# The model has its front cover apart (tools/models/desk.py).
	var top := _notebook.get_node(^"Model").find_child("Cover", true, false) as Node3D
	_cover = Node3D.new()
	_notebook.add_child(_cover)
	_cover.position = Vector3(-Props.size_of("notebook").x * 0.5, 0, 0)
	top.reparent(_cover)
	var companion := App.module(&"Companion")
	var friend := FRIENDS[1] if companion != null and companion.pet == FRIENDS[0] else FRIENDS[0]
	_voice = StringName("%s_glad" % friend)
	_actor = ItemDef.find(friend).scene.instantiate()
	_actor.name = "Friend"
	_actor.hide()
	add_child(_actor)
	_anim = _actor.get_node(^"AnimationPlayer")
	for clip in _anim.get_animation_list():
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	ContactShadow.under(_actor, TALL * 0.8)


func _process(delta: float) -> void:
	if phase == "waiting" or phase == "done":
		return
	_clock += delta
	if _clock < 0.0:
		return
	if phase == "settling":
		# The last item may still have been moving to its outline when start ran.
		_pencil_rest = _pencil.transform
		var model := _notebook.get_node(^"Model") as Node3D
		_paper_point = _notebook.transform * (model.position + Vector3(0.003, 0.010, 0.012))
	var next_phase := "arriving" if _clock < ARRIVED_AT else "opening" if _clock < WRITE_AT else "studying"
	if next_phase != phase:
		phase = next_phase
		_anim.play(&"idle" if phase == "arriving" else &"ask", 0.2)
		Events.report(&"desk_ending", {phase = phase})
	if _clock >= GLAD_AT and _clock - delta < GLAD_AT:
		_anim.play(&"glad", 0.2)
		Events.play(_voice, _actor.global_position)
	_actor.show()
	_hop(minf(1.0, _clock / ARRIVED_AT) * HOPS)
	var open := smoothstep(ARRIVED_AT + 0.1, WRITE_AT, _clock)
	_cover.rotation.z = 2.7 * open
	_write(smoothstep(ARRIVED_AT + 0.4, WRITE_AT, _clock))
	if _clock >= ENDS_AT:
		completed.emit()


## [param along]: how many of the [constant HOPS] are done. Long in the air, flat as it lands.
func _hop(along: float) -> void:
	var t := fposmod(along, 1.0) if along < HOPS else 1.0
	_actor.position = COMES_FROM.lerp(_seat, (floorf(along) + smoothstep(0.0, 1.0, t)) / HOPS if along < HOPS else 1.0) \
		+ Vector3.UP * sin(t * PI) * HOP_HEIGHT
	var since := _clock - ARRIVED_AT
	var tall := 1.0 + 0.14 * absf(sin(TAU * t)) if since < 0.0 else 1.0 - 0.35 * exp(-7.0 * since) * sin(22.0 * since)
	var way := (_seat - COMES_FROM).normalized().slerp(Vector3.BACK, smoothstep(-0.5, 0.1, since))
	var bow := 0.22 * smoothstep(0.2, 0.7, since) * (1.0 - smoothstep(GLAD_AT, GLAD_AT + 0.3, _clock))   # over the page
	_actor.basis = Basis(Vector3.UP, atan2(way.x, way.z)) * Basis(Vector3.RIGHT, bow) \
		* Basis.from_scale(Vector3(1.0 / sqrt(tall), tall, 1.0 / sqrt(tall)) * TALL)


## The pencil rises off the desk ([param up] 0 to 1) and writes on the open page by itself.
func _write(up: float) -> void:
	var stroke := maxf(0.0, minf(_clock, GLAD_AT) - WRITE_AT)
	var tip := _paper_point + Vector3(sin(stroke * 8.0) * 0.012, 0, sin(stroke * 5.0) * 0.008)
	var writing := Basis.looking_at(Vector3(0.34, -0.79, 0.51), Vector3.UP, true)
	var attitude := _pencil_rest.basis.slerp(writing, up)
	_pencil.transform = Transform3D(attitude, _pencil_rest.origin.lerp(tip - writing * TIP, up) + Vector3.UP * 0.05 * sin(PI * up))


func stop() -> void:
	phase = "done"
