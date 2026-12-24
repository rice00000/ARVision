class_name Hop
extends RefCounted
## Help: a thing hops where it lies. A child's hand may close early or late: anywhere on the hop catches it.

const HEIGHT := 0.04

var _thing: Node3D
var _home := Vector3.ZERO
var _tween: Tween


## [param home] is where [param thing] lies, in the world.
func start(thing: Node3D, home: Vector3) -> void:
	_thing = thing
	_home = home
	_tween = thing.create_tween().set_loops()
	_tween.tween_interval(0.5) # a thing on its way home gets there first
	_tween.tween_property(thing, ^"global_position", home + Vector3.UP * HEIGHT, 0.25)
	_tween.tween_property(thing, ^"global_position", home, 0.25)


## Back down.
func stop() -> void:
	if _thing:
		_tween.kill()
		_thing.global_position = _home
		_thing = null


## [param pinch] as it would meet [param thing] at the nearest point of its hop; unchanged for a thing at rest.
func reach(thing: Node3D, pinch: Vector3) -> Vector3:
	return pinch + Vector3.UP * (thing.global_position.y - _nearest(pinch)) if thing == _thing else pinch


## A hand took [param thing]: if it was hopping, it stays where [param pinch] met it.
func caught(thing: Node3D, pinch: Vector3) -> void:
	if thing == _thing:
		_tween.kill()
		_thing.global_position.y = _nearest(pinch)
		_thing = null


func _nearest(pinch: Vector3) -> float:
	return clampf(pinch.y, _home.y, _home.y + HEIGHT)
