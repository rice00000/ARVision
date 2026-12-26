class_name NetDemo
extends Node3D
## Teaches the swing: a pale hand sweeps a pale net to where butterflies come from, a few times over. What a net does
## cannot be told in words a child with little English knows.

const TIMES := 3
const SWING := 1.6
const REST := 0.8
## Radians to each side of straight ahead.
const ARC := 0.45
## How far aside of where the child looks a swing's middle may lie.
const ASIDE := 0.25
const LOOK := Color(1.0, 0.95, 0.82, 0.55)

var _net := ButterflyNet.new()
var _hand := DemoHand.new()
var _frame := Transform3D.IDENTITY
var _radius := 0.0
var _height := 0.0
var _spin := 1.0
var _aim := Callable()
var _at := 0.0


func _ready() -> void:
	add_child(_net)
	add_child(_hand)
	_net.hold(&"demo")
	var pale := StandardMaterial3D.new()
	pale.albedo_color = LOOK
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for part: String in ["Handle", "Hoop"]:
		(_net.find_child(part, true, false) as MeshInstance3D).material_override = pale
	stop()


## [param aim] is asked before each swing: the frame whose -Z is where the swing's middle goes, the circle's radius, how
## high over the frame, and which way round the butterflies fly there.
func play(aim: Callable) -> void:
	_aim = aim
	_at = 0.0
	_begin()
	set_physics_process(true)


func stop() -> void:
	_net.hide()
	_hand.stop()
	set_physics_process(false)


func playing() -> bool:
	return is_physics_processing()


func _begin() -> void:
	var where: Array = _aim.call()
	_frame = where[0]
	_radius = where[1]
	_height = where[2]
	_spin = where[3]
	_net.reset_motion()
	_net.show()
	_hand.hold(_grip)


func _physics_process(delta: float) -> void:
	var before := fposmod(_at, SWING + REST)
	_at += delta
	var now := fposmod(_at, SWING + REST)
	if _at >= TIMES * (SWING + REST) - REST:
		stop()
	elif now < before:
		_begin()
	elif before < SWING and now >= SWING:
		_net.hide()
		_hand.stop()
	if _net.visible:
		_net.follow(_grip(), _out(), delta)


## From the side the butterflies fly to, to the side they come from.
func _out() -> Vector3:
	var along := smoothstep(0.0, 1.0, minf(fposmod(_at, SWING + REST) / SWING, 1.0))
	return _frame.basis * Vector3.FORWARD.rotated(Vector3.UP, lerpf(ARC, -ARC, along) * _spin)


func _grip() -> Vector3:
	return _frame.origin + Vector3.UP * _height + _out() * (_radius - ButterflyNet.HANDLE)
