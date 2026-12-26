class_name PalmOffer
extends RefCounted
## Finds an open palm held out in front of the child, for a pet to stand on, and follows it until the hand is
## withdrawn, turned over or closed. A short loss of tracking keeps it. A hand that let the pet go has to come
## back to rest before it can call again.

const SIDES: Array[StringName] = [&"left", &"right"]
const CALL_SECONDS := 0.36
const REARM_SECONDS := 0.16
const RELEASE_SECONDS := 0.12
const TRACKING_GRACE := 0.16
## How much the palm faces up (the y of its normal) to call the pet, and to keep it.
const OFFER_UP := 0.52
const KEEP_UP := 0.25
## How far ahead of the eyes the palm is, metres.
const OFFER_AHEAD := 0.24
const OFFER_FAR := 0.74
const KEEP_AHEAD := 0.15
const OFFER_ASIDE := 0.46
## The palm this far below the eyes, metres.
const LOW := -0.75
const HIGH := -0.1
## A palm wandering further than this while it is held out is only passing by.
const DRIFT := 0.085
const RETRACT := 0.14
## A step too long for a hand in one frame is tracking finding it again.
const MAX_STEP := 0.22

## The hand the pet is called to, or &"".
var side: StringName = &""
## The smoothed palm, and whether it is still enough to land on.
var at := Vector3.ZERO
var steady := false

var _origin: Dictionary[StringName, Vector3] = {}   # where each held-out palm began
var _held: Dictionary[StringName, float] = {}
var _spent: Dictionary[StringName, float] = {}      # hands that must rest first -> how long they have
var _last := Vector3.ZERO
var _axis := Vector3.ZERO
var _reach := 0.0
var _missing_for := 0.0
var _changed_for := 0.0
var _steady_for := 0.0


func update(delta: float) -> void:
	if side == &"":
		_find(delta)
	else:
		_follow(delta)


## Lets go of the hand; it has to rest before it calls again.
func stop() -> void:
	if side != &"":
		App.rig.pointer(side).ui_available = true
		_spent[side] = 0.0
	side = &""
	steady = false
	_held.clear()


func _find(delta: float) -> void:
	var eye := App.head().global_position
	var ahead := -App.head().global_basis.z.slide(Vector3.UP).normalized()
	for hand in SIDES:
		var pointer := App.rig.pointer(hand)
		var palm := pointer.palm()
		var reach := palm.origin - eye
		var out := reach.dot(ahead)
		var offered := palm.origin.is_finite() and palm.basis.z.y >= OFFER_UP and out >= OFFER_AHEAD and out <= OFFER_FAR \
				and absf(reach.dot(ahead.cross(Vector3.UP))) <= OFFER_ASIDE and reach.y >= LOW and reach.y <= HIGH \
				and not pointer.hand_closed() and not pointer.aimed is UITarget
		if _spent.has(hand):
			_spent[hand] = 0.0 if offered or not palm.origin.is_finite() else _spent[hand] + delta
			if _spent[hand] >= REARM_SECONDS:
				_spent.erase(hand)
			continue
		if not offered:
			_held.erase(hand)
			continue
		if not _held.has(hand) or _origin[hand].distance_to(palm.origin) > DRIFT:
			_origin[hand] = palm.origin
			_held[hand] = 0.0
		_held[hand] += delta
		if _held[hand] >= CALL_SECONDS:
			side = hand
			at = palm.origin
			_last = at
			_axis = reach.slide(Vector3.UP).normalized()
			_reach = reach.dot(_axis)
			_missing_for = 0.0
			_changed_for = 0.0
			_steady_for = 0.0
			pointer.ui_available = false   # its ray stays out of the pet
			return


func _follow(delta: float) -> void:
	var pointer := App.rig.pointer(side)
	var palm := pointer.palm()
	if not palm.origin.is_finite() or _last.distance_to(palm.origin) > MAX_STEP:
		_missing_for += delta
		steady = false
		_steady_for = 0.0
		if _missing_for >= TRACKING_GRACE:
			stop()
		return
	_missing_for = 0.0
	_last = palm.origin
	var reach := palm.origin - App.head().global_position
	var out := reach.dot(_axis)   # along the first reach, so turning the head to look keeps the pet
	if palm.basis.z.y >= KEEP_UP and not pointer.hand_closed() and out >= maxf(KEEP_AHEAD, _reach - RETRACT) and reach.y <= -0.05:
		_changed_for = 0.0
		_reach = maxf(out, _reach)
		var next := at.lerp(palm.origin, 1.0 - exp(-24.0 * delta))
		_steady_for = _steady_for + delta if next.distance_to(at) <= 0.32 * delta else 0.0
		steady = _steady_for >= 0.08
		at = next
	else:
		_changed_for += delta
		if _changed_for >= RELEASE_SECONDS:
			stop()
