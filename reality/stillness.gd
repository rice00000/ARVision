class_name Stillness
extends RefCounted
## Says when a head has settled into a seat: someone who has just put the headset on (or handed it over) is
## still moving, and where they end up is where they sit.

## Near one spot and heading for this long is still.
const SECONDS := 1.0
const WITHIN := 0.03
const TURN := deg_to_rad(8.0)
## Some children never hold still: after this long, where they are is good enough.
const LONG_ENOUGH := 6.0

var _at: Transform3D
var _still := 0.0
var _waited := 0.0


func restart() -> void:
	_still = 0.0
	_waited = 0.0


## Call every frame with the head, level. True once it has settled.
func watch(delta: float, head: Transform3D) -> bool:
	_waited += delta
	if apart(head, _at) > WITHIN or turned(head, _at) > TURN:
		_at = head
		_still = 0.0
	else:
		_still += delta
	return _still >= SECONDS or _waited >= LONG_ENOUGH


static func apart(a: Transform3D, b: Transform3D) -> float:
	return a.origin.distance_to(b.origin)


static func turned(a: Transform3D, b: Transform3D) -> float:
	return a.basis.z.angle_to(b.basis.z)
