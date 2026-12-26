class_name TrackedHand
extends Node
## Joint data for fingertip contact and pinch. No rendered hand: in passthrough
## the real hand is seen, and [method reveal_real_hand] keeps it in front of
## virtual things it is in front of.

const Reveal := preload("res://rig/hand_reveal.gdshader")
## The reveal's second pass comes after every menu and subtitle (those are drawn
## over everything at lower priorities), and before the scene fade (127).
const OVER_MENUS := 126
const INDEX := XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP
const THUMB := XRHandTracker.HAND_JOINT_THUMB_TIP
const PALM := XRHandTracker.HAND_JOINT_PALM
const UNTRACKED := Transform3D(Basis.IDENTITY, Vector3.INF)
const PoseBytes := preload("res://core/pose_bytes.gd")

@export var side: StringName = &"right"


func joints() -> XRHandTracker:
	return XRServer.get_tracker(_tracker()) as XRHandTracker


## Append one hand to parallel flags and xyz/quaternion arrays in joint order.
func write_joints(flags: PackedByteArray, poses: PackedByteArray, first: int, from_world: Transform3D) -> void:
	var tracker := joints()
	var tracked := tracker != null and tracker.has_tracking_data
	var frame := from_world * App.rig.global_transform * XRServer.get_reference_frame()
	var scale := XRServer.world_scale
	for joint in XRHandTracker.HAND_JOINT_MAX:
		var pose := Transform3D.IDENTITY
		var state := 0
		if tracked:
			state = tracker.get_hand_joint_flags(joint)
			pose = tracker.get_hand_joint_transform(joint)
			if not (state & XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID):
				pose.basis = Basis.IDENTITY
			if not (state & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID):
				pose.origin = Vector3.ZERO
			pose.origin *= scale
			pose = frame * pose
		flags[first + joint] = state
		PoseBytes.write(poses, (first + joint) * 28, pose)


const KEY_POINTS := [PALM, INDEX, THUMB]
const POSITION_FLAGS := XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID | XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED


## Two bits per point (valid, tracked), in palm / index / thumb order.
func key_point_flags() -> int:
	var tracker := joints()
	var bits := 0
	if tracker != null and tracker.has_tracking_data:
		for i in KEY_POINTS.size():
			bits |= ((tracker.get_hand_joint_flags(KEY_POINTS[i]) & POSITION_FLAGS) >> 2) << (2 * i)
	return bits


func append_key_points(flags: PackedByteArray, points: Array[Vector3i], from_world: Transform3D) -> void:
	var tracker := joints()
	var tracked := tracker != null and tracker.has_tracking_data
	var frame := from_world * App.rig.global_transform * XRServer.get_reference_frame()
	for joint: int in KEY_POINTS:
		var state := (tracker.get_hand_joint_flags(joint) & POSITION_FLAGS) if tracked else 0
		var point := Vector3.INF
		if state & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID:
			point = frame * (tracker.get_hand_joint_transform(joint).origin * XRServer.world_scale)
		var mm := PoseBytes.millimetres(point)
		flags.append(state if mm.x != -32768 else 0)
		points.append(mm)


## Passthrough only: the headset's mesh of this hand, posed by its joints and
## drawn with [method reveal_material], so the real hand is not covered by
## virtual things behind it, nor by menus.
func reveal_real_hand() -> void:
	var follow := XRNode3D.new()
	follow.name = "%sRealHand" % side.capitalize()
	follow.tracker = _tracker()
	var mesh := OpenXRFbHandTrackingMesh.new()
	mesh.hand = 0 if side == &"left" else 1
	mesh.material = reveal_material()
	var modifier := XRHandModifier3D.new()
	modifier.hand_tracker = _tracker()
	mesh.add_child(modifier)
	follow.add_child(mesh)
	get_parent().add_child(follow)


## [constant Reveal] twice. First it clears the world behind the hand and
## writes the hand's depth, so later virtual things behind it stay hidden.
## Then, after the menus, it clears them too; its depth test still keeps any
## virtual thing in front of the hand. Menus never depth test, so they never
## flicker or get cut by depth.
static func reveal_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Reveal
	material.next_pass = ShaderMaterial.new()
	material.next_pass.shader = Reveal
	material.next_pass.render_priority = OVER_MENUS
	return material


func _tracker() -> StringName:
	return StringName("/user/hand_tracker/%s" % side)


func has_joints() -> bool:
	var hand := joints()
	return hand != null and hand.has_tracking_data and _valid(hand, INDEX) and _valid(hand, THUMB) and _valid(hand, PALM)


func fingertip() -> Vector3:
	return _world_pose(joints().get_hand_joint_transform(INDEX)).origin


## Where [param joint] is, or null while the headset does not see it. Asks for nothing else of the hand, unlike
## [method has_joints].
func joint_position(joint: int) -> Variant:
	var hand := joints()
	if hand == null or not hand.has_tracking_data \
			or not hand.get_hand_joint_flags(joint) & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID:
		return null
	return _world_pose(hand.get_hand_joint_transform(joint)).origin


func pinch() -> Transform3D:
	var hand := joints()
	var pose := hand.get_hand_joint_transform(PALM)
	pose.origin = (hand.get_hand_joint_transform(INDEX).origin + hand.get_hand_joint_transform(THUMB).origin) * 0.5
	return _world_pose(pose)


## The palm surface, with +Z pointing out of the palm in Godot's hand skeleton.
## Its pose is independent of the fingertip joints used for pinching and touch.
func palm() -> Transform3D:
	var hand := joints()
	if hand == null or not hand.has_tracking_data or not _valid(hand, PALM):
		return UNTRACKED
	var pose := _world_pose(hand.get_hand_joint_transform(PALM))
	pose.origin += pose.basis.z * clampf(hand.get_hand_joint_radius(PALM) * XRServer.world_scale, 0.012, 0.035)
	return pose


func _world_pose(pose: Transform3D) -> Transform3D:
	pose.origin *= XRServer.world_scale
	return App.rig.global_transform * XRServer.get_reference_frame() * pose


func _valid(hand: XRHandTracker, joint: int) -> bool:
	var flags := hand.get_hand_joint_flags(joint)
	return (flags & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID) != 0 \
		and (flags & XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID) != 0
