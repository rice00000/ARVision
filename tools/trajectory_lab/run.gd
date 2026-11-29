extends Node
## Standalone QA scene. Runs on the headset with dedicated in-memory skeletons.
## The production recorder, XR frame timing, filesystem and writer remain active.

class InjectedHand extends TrackedHand:
	var skeleton := XRHandTracker.new()

	func joints() -> XRHandTracker:
		return skeleton


var _step := 0
var _hands: Array[TrackedHand] = []
var _recorder: Node


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var main := preload("res://main.tscn").instantiate()
	main.autostart = false
	add_child(main)
	for side: StringName in [&"left", &"right"]:
		var hand := App.rig.tracked_hand(side)
		hand.set_script(InjectedHand)
		hand.side = side
		hand.joints().has_tracking_data = true
		_hands.append(hand)
	_recorder = App.module(&"Trajectory")
	Events.trajectory_static.emit(&"net", Transform3D.IDENTITY, {})
	Events.trajectory_dynamic.emit(&"ball", func() -> Vector3: return Vector3(_step * 0.001, 1, -0.5), {})
	_recorder.start()
	print("TRAJECTORY_QA_START ", _recorder.file_path)


func _process(_delta: float) -> void:
	_step += 1
	for hand in _hands:
		var tracker := hand.joints()
		for joint in XRHandTracker.HAND_JOINT_MAX:
			var x := 0.1 * sin(_step * 0.03) + joint * 0.001
			var p := Vector3(x if hand.side == &"left" else -x, 1, -0.4)
			tracker.set_hand_joint_transform(joint, Transform3D(Basis.IDENTITY, p))
			tracker.set_hand_joint_flags(joint, 0 if hand.side == &"left" and joint == 10 and _step % 100 < 10 else 15)
	if _step == 1000:
		Events.tracking_recentered.emit()
	if _step == 2161:
		_recorder.stop()
		print("TRAJECTORY_QA_END ", _recorder.status_text())
		get_tree().quit()
