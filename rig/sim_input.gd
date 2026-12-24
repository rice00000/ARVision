class_name SimInput
extends RefCounted
## Synthetic head and hands for running without a headset. The desktop driver
## and the simulation tests move the real Rig through these, so every input
## reaches trials along the same path a Quest's does. Side &"menu" is the
## left-hand menu pinch ([member Rig.menu]).

## Per hand: the pinch (trigger_click) and the grasp (grip_click).
const ACTIONS: Array[StringName] = [&"trigger_click", &"grip_click"]

var rig: Rig
var replaying := false
var replaying_xr := false
var tracked_joints := false
var _trackers: Dictionary[StringName, XRControllerTracker] = {}
var _joints: Dictionary[StringName, XRHandTracker] = {}


func _init(target: Rig) -> void:
	rig = target
	for side: StringName in [&"left", &"right"]:
		var tracker := XRControllerTracker.new()
		tracker.name = StringName("/sim/%s" % side)
		tracker.type = XRServer.TRACKER_CONTROLLER
		tracker.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == &"left" else XRPositionalTracker.TRACKER_HAND_RIGHT
		for action in ACTIONS:
			tracker.set_input(action, false)
		XRServer.add_tracker(tracker)
		_trackers[side] = tracker
		rig.hand(side).tracker = tracker.name
		var x := -0.2 if side == &"left" else 0.2
		set_hand(side, rig.global_transform * Transform3D(Basis.IDENTITY, Vector3(x, 0.85, -0.3)))
	var menu := XRControllerTracker.new()
	menu.name = &"/sim/menu"
	menu.type = XRServer.TRACKER_CONTROLLER
	menu.set_input(&"menu_pressed", false)
	XRServer.add_tracker(menu)
	_trackers[&"menu"] = menu
	rig.menu.tracker = menu.name


## Moves a hand to [param world] at once.
func set_hand(side: StringName, world: Transform3D) -> void:
	var local := rig.global_transform.affine_inverse() * world
	for pose: StringName in [&"default", &"aim"]:
		_trackers[side].set_pose(pose, local, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	rig.hand(side).transform = local


## Puts a hand at [param from], pointing at [param at].
func point(side: StringName, from: Vector3, at: Vector3) -> void:
	set_hand(side, Transform3D(Basis.looking_at(at - from), from))


func press(side: StringName, action: StringName, pressed: bool) -> void:
	_trackers[side].set_input(action, pressed)


## Press and release.
func click(side: StringName, action: StringName) -> void:
	press(side, action, true)
	press(side, action, false)


## Moves the head to [param world] at once.
func set_head(world: Transform3D) -> void:
	rig.head.global_transform = world


## The left-hand menu pinch.
func menu() -> void:
	click(&"menu", &"menu_pressed")


## Turns the head to look at [param at] from where it is.
func look_at(at: Vector3) -> void:
	var eye := rig.head.global_position
	set_head(Transform3D(Basis.looking_at(at - eye), eye))


## The hand loses (or regains) tracking.
func track(side: StringName, on: bool) -> void:
	if on:
		set_hand(side, rig.hand(side).global_transform)
	else:
		_trackers[side].invalidate_pose(&"default")
		_trackers[side].invalidate_pose(&"aim")
		if _joints.has(side):
			_joints[side].has_tracking_data = false


func uses_tracked_joints() -> bool:
	return replaying_xr or tracked_joints


## Sets the 26-joint OpenXR hand skeleton from [param from_frame] (world space by default).
func set_hand_joints(side: StringName, joints: Array, from_frame := Transform3D.IDENTITY) -> void:
	if not replaying:
		tracked_joints = true
	var tracker := joint_tracker(side)
	var to_local := (rig.global_transform * XRServer.get_reference_frame()).affine_inverse() * from_frame
	var tracked := false
	for joint in XRHandTracker.HAND_JOINT_MAX:
		var flags := int(joints[joint][0]) if not joints.is_empty() else 0
		if flags != 0:
			var row: Array = joints[joint]
			var pose := Transform3D(Basis(Quaternion(row[4], row[5], row[6], row[7]).normalized()),
				Vector3(row[1], row[2], row[3]))
			var local := to_local * pose
			local.origin /= XRServer.world_scale
			tracker.set_hand_joint_transform(joint, local)
			if joint == TrackedHand.PALM:
				tracker.set_hand_joint_radius(joint, 0.025)
			tracked = true
		tracker.set_hand_joint_flags(joint, flags)
	tracker.has_tracking_data = tracked


## Replay registers the same skeleton trackers that TrackedHand reads on Quest.
func joint_tracker(side: StringName) -> XRHandTracker:
	if not _joints.has(side):
		var tracker := XRHandTracker.new()
		tracker.name = StringName("/user/hand_tracker/%s" % side)
		tracker.type = XRServer.TRACKER_HAND
		tracker.hand = _trackers[side].hand
		XRServer.add_tracker(tracker)
		_joints[side] = tracker
	return _joints[side]


func clear_replay() -> void:
	for tracker in _joints.values():
		XRServer.remove_tracker(tracker)
	_joints.clear()
	replaying = false
	replaying_xr = false
	tracked_joints = false


## Removes the trackers. Called when the rig goes away.
func release() -> void:
	clear_replay()
	for tracker in _trackers.values():
		XRServer.remove_tracker(tracker)
	_trackers.clear()
