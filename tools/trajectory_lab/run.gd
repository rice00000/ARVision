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
var _trial: Trial
var _began := 0
var _phase := 0
var _soak := false
var _run_both := false


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_soak = "--qa-soak" in OS.get_cmdline_user_args()
	_run_both = "--qa-device" in OS.get_cmdline_user_args()
	var compact := _soak or _run_both or "--qa-compact" in OS.get_cmdline_user_args()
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
	if _soak:
		_recorder.clock_usec = func() -> int: return roundi(_step * (1e6 / 60.0))
	_began = Time.get_ticks_usec()
	if compact:
		_trial = Trial.new()
		_trial.def = TrialDef.new()
		_trial.def.max_hint = 0
		App.stage.add_child(_trial)
		var condition := TrialCondition.new()
		condition.trial = &"trajectory_qa"
		condition.skill = &"trajectory_qa"
		_trial.begin(condition)
		_register_objects()
	else:
		_begin_full()


func _begin_full() -> void:
	_recorder.start()
	_register_objects()


func _register_objects() -> void:
	Events.trajectory_static.emit(&"net", Transform3D.IDENTITY, {})
	Events.trajectory_dynamic.emit(&"ball", _ball, {compact = true})
	print("TRAJECTORY_QA_START ", _recorder.file_path)


func _ball() -> Vector3:
	var x := 0.15 * sin(_seconds() * 3.0) if _trial else _step * 0.001
	return Vector3(x, 1, -0.5)


func _seconds() -> float:
	return _step / 60.0 if _soak else (Time.get_ticks_usec() - _began) / 1e6


func _process(_delta: float) -> void:
	_step += 1
	var seconds := _seconds()
	for hand in _hands:
		var tracker := hand.joints()
		for joint in XRHandTracker.HAND_JOINT_MAX:
			var x := 0.1 * sin(_step * 0.03) + joint * 0.001
			var p := Vector3(x if hand.side == &"left" else -x, 1, -0.4)
			tracker.set_hand_joint_transform(joint, Transform3D(Basis.IDENTITY, p))
			var missing := int(seconds) % 2 == 1 if _trial else _step % 100 < 10
			tracker.set_hand_joint_flags(joint, 0 if hand.side == &"left" and joint == TrackedHand.INDEX and missing else 15)
	if _trial:
		_compact_step(seconds)
		return
	if _step == 1000:
		Events.tracking_recentered.emit()
	if _step == 2161:
		_recorder.stop()
		print("TRAJECTORY_QA_END ", _recorder.status_text(), " ", _recorder.file_path)
		get_tree().quit()


func _compact_step(seconds: float) -> void:
	if _phase == 0 and seconds >= 4.0:
		_phase = 1
		App.hold_pause(&"headset", true)
	elif _phase == 1 and seconds >= 5.0:
		_phase = 2
		App.hold_pause(&"headset", false)
	elif _phase == 2 and seconds >= 6.5:
		_phase = 3
		Events.tracking_recentered.emit()
	elif _phase == 3 and seconds >= (1801.0 if _soak else 12.0):
		_phase = 4
		_trial.abandon(&"stopped")
		print("TRAJECTORY_QA_END ", _recorder.status_text(), " ", _recorder.file_path)
		if _run_both:
			_trial.queue_free()
			_trial = null
			_step = 0
			_begin_full.call_deferred()
		else:
			get_tree().quit()
