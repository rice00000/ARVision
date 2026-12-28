class_name ThrowBall
extends Node3D
## The ball that answers the dots. It waits in front of the child's chest, humming so it can be found by ear. A
## hand resting on it, or closing on it, takes it. It lights up on contact and stays in that hand, pinched or
## not. Only the palm's travel after pickup counts, even while the ball settles against the palm.

signal taken(hand: StringName)
## [param way] is the palm's displacement since pickup (world).
signal thrown(hand: StringName, way: Vector3)
## The hand was lost, or play paused: it is on its way back.
signal slipped(hand: StringName)

enum State { AWAY, SHOWN, WAITING, ARMED, GONE }

const HUM := preload("res://trials/motion/sounds/ball_hum.ogg")
const RADIUS := 0.05
## A child who needs bigger things gets a bigger ball, up to this many times.
const LARGEST := 1.5
## Its place: this far ahead of the eyes and below them, metres. A small child's arm still has room to throw it
## to every side.
const AHEAD := 0.32
const BELOW := 0.22
## A hand this close to its surface is on it, metres.
const REACH := 0.06
## Brief contact with a steady hand. A sweep straight through the ball cannot pick it up.
const REST_SECONDS := 0.12
const REST_RADIUS := 0.035
## Preserve wind-up room in the four-way task. The wall also accepts a shorter sideways push.
const SPACE := 0.15
const WALL_SPACE := 0.115
## How long it waits in the air for a hand that tracking has lost, seconds.
const LOST_SECONDS := 1.0
const BACK_SECONDS := 0.25
const SETTLE_SPEED := 0.5
const DULL := Color(0.93, 0.36, 0.05)
const BRIGHT := Color(1.0, 0.93, 0.25)
const RIM := Color(0.03, 0.03, 0.05)
const RIM_WIDTH := 0.006

var state := State.AWAY
## The hand that has it, or had it last.
var hand: StringName = &""

var _home := Vector3.ZERO
var _palm_start := Vector3.ZERO
var _across := Vector3.ZERO
## The ball from the palm that has it; it settles against the palm at [constant SETTLE_SPEED].
var _offset := Vector3.ZERO
var _lost_for := 0.0
## Per hand, how long it has been on the ball, and whether it was closed on the last tick.
var _on_for: Dictionary[StringName, float] = {&"left": 0.0, &"right": 0.0}
var _rest_at: Dictionary[StringName, Vector3] = {}
var _closed: Dictionary[StringName, bool] = {&"left": false, &"right": false}
var _tween: Tween
var _body := MeshInstance3D.new()
var _material := StandardMaterial3D.new()
var _hum := AudioStreamPlayer3D.new()
var _trail := SweepTrail.new()


## Its place in [param frame] (at the eyes, facing the dots).
static func home(frame: Transform3D) -> Vector3:
	return frame * Vector3(0.0, -BELOW, -AHEAD)


func _ready() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_material.emission_enabled = true
	_material.roughness = 0.6
	# A dark rim keeps it clear in front of a bright wall, its own light in a dimmed room.
	var rim := StandardMaterial3D.new()
	rim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim.albedo_color = RIM
	rim.cull_mode = BaseMaterial3D.CULL_FRONT
	rim.grow = true
	rim.grow_amount = RIM_WIDTH
	_material.next_pass = rim
	_body.mesh = sphere
	_body.material_override = _material
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body)
	_hum.stream = HUM
	_hum.bus = &"SFX"
	_hum.unit_size = 1.0
	_hum.max_db = 0.0
	add_child(_hum)
	_trail.top_level = true
	add_child(_trail)
	put_away()


func radius() -> float:
	return RADIUS * _size()


func held() -> bool:
	return state == State.ARMED


## The simulator needs the same displacement that decides the throw, even after an off-centre pickup.
func palm_travel() -> Vector3:
	if not held():
		return Vector3.ZERO
	var palm := App.rig.pointer(hand).palm()
	return palm.origin - _palm_start if palm.is_finite() else Vector3.ZERO


func within_reach(at: Vector3) -> bool:
	return (state == State.WAITING or held()) and at.distance_to(global_position) <= radius() + REACH


## Which of [param ways] (unit) a throw [param way] goes, or -1 when it goes none of them within
## [param tolerance] degrees: a hand raised for help or dropped to the lap is no answer.
static func side(way: Vector3, ways: Array[Vector3], tolerance: float) -> int:
	var nearest := 0
	for i in ways.size():
		if way.angle_to(ways[i]) < way.angle_to(ways[nearest]):
			nearest = i
	return nearest if rad_to_deg(way.angle_to(ways[nearest])) <= tolerance else -1


## [param across] is the wall game's right axis in world space, zero in the four-way task.
func wait_at(at: Vector3, across := Vector3.ZERO) -> void:
	show_at(at)
	_across = across.normalized()
	_wait()


## There to be seen; no hand can take it.
func show_at(at: Vector3) -> void:
	_still()
	_home = at
	global_position = at
	_look(DULL)
	_body.show()
	_body.scale = Vector3.ONE * _size() * 0.3
	_tween = create_tween()
	_tween.tween_property(_body, ^"scale", Vector3.ONE * _size(), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	state = State.SHOWN


## The same instant pickup cue for the child and the demonstration.
func light() -> void:
	if _tween:
		_tween.kill()
	Events.play(&"ready", global_position)
	_look(BRIGHT)
	_body.scale = Vector3.ONE * _size() * 1.15
	_tween = create_tween()
	_tween.tween_property(_body, ^"scale", Vector3.ONE * _size(), 0.18)


## Springs back to its place and waits there again.
func spring_home() -> void:
	_still()
	_look(DULL)
	Events.play(&"hop", global_position)
	state = State.GONE
	_tween = create_tween()
	_tween.tween_property(self, ^"global_position", _home, BACK_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_wait)


## Flies to [param to] in [param seconds], a streak of wind behind it, and is gone.
func fly_to(to: Vector3, seconds: float) -> void:
	_still()
	state = State.GONE
	var from := global_position
	_tween = create_tween()
	_tween.tween_method(func(way: float) -> void:
		global_position = from.lerp(to, way)
		if way > 0.0:
			_trail.show_sweep(from, global_position), 0.0, 1.0, seconds)
	_tween.tween_callback(put_away)


func put_away() -> void:
	_still()
	_body.hide()
	state = State.AWAY


## Where it is, for the trajectory recording.
func pose() -> Transform3D:
	return Transform3D(global_basis, Vector3.INF) if state == State.AWAY else global_transform


func _wait() -> void:
	state = State.WAITING
	_hum.play()


func _still() -> void:
	if _tween:
		_tween.kill()
	_body.scale = Vector3.ONE * _size()
	_hum.stop()
	_lost_for = 0.0
	_on_for[&"left"] = 0.0
	_on_for[&"right"] = 0.0


func _size() -> float:
	return clampf(Vision.size_scale, 1.0, LARGEST)


func _look(colour: Color) -> void:
	_material.albedo_color = colour
	_material.emission = colour
	_material.emission_energy_multiplier = 0.55 if colour == DULL else 0.9


func _physics_process(delta: float) -> void:
	for side: StringName in _on_for:
		var pointer := App.rig.pointer(side)
		var closed := pointer.hand_closed()
		var closing := closed and not _closed[side]
		_closed[side] = closed
		if state != State.WAITING:
			continue
		if not _is_on(pointer):
			_on_for[side] = 0.0
			continue
		var palm := pointer.palm().origin
		if _on_for[side] == 0.0 or palm.distance_to(_rest_at[side]) > REST_RADIUS:
			_rest_at[side] = palm
			_on_for[side] = 0.0
		_on_for[side] += delta
		if closing or _on_for[side] >= REST_SECONDS:
			_take(pointer)
	if held():
		_follow(delta)


func _is_on(pointer: Pointer) -> bool:
	if not pointer.can_take():
		return false
	return within_reach(pointer.palm().origin) or within_reach(pointer.grip().origin) or within_reach(pointer.tip())


func _take(pointer: Pointer) -> void:
	_still()
	state = State.ARMED
	hand = pointer.side
	_palm_start = pointer.palm().origin
	_offset = global_position - _palm_start
	light()
	taken.emit(hand)


func _follow(delta: float) -> void:
	var pointer := App.rig.pointer(hand)
	if not pointer.can_take():
		_lost_for += delta
		if _lost_for >= LOST_SECONDS:
			_slip()
		return
	_lost_for = 0.0
	if _offset.length() > radius():
		_offset = _offset.move_toward(_offset.limit_length(radius()), SETTLE_SPEED * delta)
	var palm := pointer.palm().origin
	global_position = palm + _offset
	var way := palm - _palm_start
	if absf(way.dot(_across)) >= WALL_SPACE or way.length() >= SPACE:
		state = State.GONE
		thrown.emit(hand, way)


func _slip() -> void:
	spring_home()
	slipped.emit(hand)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and held():
		_slip()
