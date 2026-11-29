class_name Rig
extends XROrigin3D
## The child: a head and two tracked hands (no controllers). On a Quest the
## headset tracks them; without one, SimInput moves them (desktop driver,
## tests). Found everywhere as App.rig.
##
## [member menu] is Meta's left-hand menu pinch (palm facing you, pinch): it
## arrives as [signal Events.button] (&"left", &"menu_pressed") and opens the
## facilitator panel. The right-hand one belongs to the system.

@onready var head: XRCamera3D = $Head
@onready var left: XRController3D = $LeftHand
@onready var right: XRController3D = $RightHand
@onready var menu: XRController3D = $Menu
@onready var _left_joints: TrackedHand = $LeftJoints
@onready var _right_joints: TrackedHand = $RightJoints

const PoseBytes := preload("res://core/pose_bytes.gd")
const HAND_BYTES := 26 * 29
const TRAJECTORY_BYTES := 3 * 28 + 2 + 2 * HAND_BYTES


func _ready() -> void:
	App.rig = self
	if App.xr != null:
		App.xr.pose_recentered.connect(func() -> void: Events.tracking_recentered.emit())
	menu.button_released.connect(func(action: String) -> void:
		if action == "menu_pressed":
			Events.raw_hand_button.emit(&"left", &"menu_pressed", false))
	menu.button_pressed.connect(func(action: String) -> void:
		if action == "menu_pressed":
			Events.raw_hand_button.emit(&"left", &"menu_pressed", true)
			Events.button.emit(&"left", &"menu_pressed", true))


func input_bits(side: StringName) -> int:
	var aim := hand(side)
	return int(aim.is_button_pressed(&"trigger_click")) | (int(aim.is_button_pressed(&"grip_click")) << 1) \
		| (int(aim.get_has_tracking_data()) << 2)


func hand(side: StringName) -> XRController3D:
	return left if side == &"left" else right


## Snapshot the same head, aim inputs and joint trackers that drive gameplay.
func write_trajectory(bytes: PackedByteArray, offset: int, from_world: Transform3D) -> void:
	PoseBytes.write(bytes, offset, from_world * head.global_transform)
	PoseBytes.write(bytes, offset + 28, from_world * left.global_transform)
	PoseBytes.write(bytes, offset + 56, from_world * right.global_transform)
	bytes[offset + 84] = input_bits(&"left")
	bytes[offset + 85] = input_bits(&"right")
	_left_joints.write_joints(bytes, offset + 86, from_world)
	_right_joints.write_joints(bytes, offset + 86 + HAND_BYTES, from_world)


func pointer(side: StringName) -> Pointer:
	return hand(side).get_node(^"Pointer")


func tracked_hand(side: StringName) -> TrackedHand:
	return _left_joints if side == &"left" else _right_joints
