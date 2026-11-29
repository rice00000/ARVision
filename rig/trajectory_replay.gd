extends RefCounted
## Applies decoded trajectory input to the PC rig. Recorded game state is
## provenance; the live app computes its own contacts and outcomes.

const SIDES: Array[StringName] = [&"left", &"right"]
const AIM := 4
const MAX_HOLD_US := 100_000
const APP_PAUSES: Array[StringName] = [&"scene", &"cauldron", &"player_menu", &"facilitator"]

var _input: SimInput
var _alignment: Transform3D
var _segment: Transform3D
var _external_pauses: Array[StringName] = []
var _last_sample := -1
var _recenter_pending := false
var _result := {frames = 0, gaps = 0, segments = 0, source = "", complete = false}


func _init(input: SimInput, alignment: Transform3D) -> void:
	_input = input
	_alignment = alignment
	_segment = alignment


## Times are relative to the first row and quantized to the fixed engine tick.
## All edges in a tick retain their original order.
func play(file: FileAccess, tree: SceneTree, tick_seconds: float, valid: Callable) -> Dictionary:
	var start := -1
	var last := -1
	var line_number := 0
	var tick_us := tick_seconds * 1e6
	var tick := 0
	while file.get_position() < file.get_length():
		line_number += 1
		var line := file.get_line()
		if line.strip_edges().is_empty():
			continue
		var row: Variant = JSON.parse_string(line)
		if not row is Dictionary or not row.get("event") is String or not _number(row.get("t_us")) or row.t_us < last:
			return {error = "invalid trajectory event at line %d" % line_number}
		if row.get("encoding") == "compact" or (row.event == "start" and row.get("mode") == "compact"):
			return {error = "compact trajectories omit full input poses; record in Full mode for replay"}
		if not valid.call(row):
			return {error = "invalid trajectory %s at line %d" % [row.event, line_number]}
		var t := int(row.t_us)
		if start < 0:
			start = t
			_input.replaying = true
			_lose_hands()
		var gap_start := t
		var explicit_gap: bool = row.event == "gap"
		if explicit_gap:
			gap_start = clampi(int(row.get("since_us", t)), start, t)
		elif _last_sample >= 0 and t > _last_sample + MAX_HOLD_US:
			gap_start = _last_sample + MAX_HOLD_US
		if explicit_gap or gap_start < t:
			var gap_tick := roundi((gap_start - start) / tick_us)
			while tick < gap_tick:
				await tree.process_frame
				tick += 1
			_gap()
		var target := roundi((t - start) / tick_us)
		while tick < target:
			await tree.process_frame
			tick += 1
		last = t
		match row.event:
			"start":
				_result.source = row.source
				if row.has("recording_id"):
					_result.recording_id = row.recording_id
				_input.replaying_xr = row.source == "openxr"
				for reason in row.get("pause_reasons", []):
					_pause(StringName(reason), true)
			"segment":
				_lose_hands()
				_last_sample = -1
				_segment = _alignment * pose(row.pose)
				_recenter_pending = _result.segments > 0
				_result.segments += 1
			"frame":
				_frame(row)
				_last_sample = t
				_result.frames += 1
			"button":
				_button(row)
			"pause":
				_pause(StringName(row.get("reason", "external")), bool(row.get("held", row.paused)))
			"suspend", "resume":
				_pause(&"application", row.event == "suspend")
				if row.event == "suspend":
					_lose_hands()
					_last_sample = -1
			"stop":
				_result.complete = true
	if _result.frames == 0:
		return {error = "trajectory has no frames"}
	await tree.process_frame
	_result.duration_us = last - start
	return _result


func clear() -> void:
	if not _input.replaying:
		return
	_lose_hands()
	for side in SIDES:
		for action in SimInput.ACTIONS:
			_input.press(side, action, false)
		_input.track(side, true)
	_input.press(&"menu", &"menu_pressed", false)
	for reason in _external_pauses.duplicate():
		_pause(reason, false)
	_input.clear_replay()


func _frame(row: Dictionary) -> void:
	_input.set_head(_segment * pose(row.head))
	var rig := _input.rig.global_transform
	var scaled := (rig * XRServer.get_reference_frame()).affine_inverse() * _segment
	for i in SIDES.size():
		var side := SIDES[i]
		var bits := int(row.input[i])
		if bits & AIM:
			_input.set_hand(side, _segment * pose(row.aim[i]))
		else:
			_input.track(side, false)
		var joints: Array = row.hands[i]
		var tracker := _input.joint_tracker(side)
		var tracked := false
		for joint in XRHandTracker.HAND_JOINT_MAX:
			var flags := int(joints[joint][0]) if not joints.is_empty() else 0
			if flags != 0:
				var local := scaled * pose(joints[joint], 1)
				local.origin /= XRServer.world_scale
				tracker.set_hand_joint_transform(joint, local)
				tracked = true
			tracker.set_hand_joint_flags(joint, flags)
		tracker.has_tracking_data = tracked
	if _recenter_pending:
		_recenter_pending = false
		Events.tracking_recentered.emit()
	# Snapshots recover state at the start of a clipped capture or after a gap.
	# The controller deduplicates repeated input states.
	for i in SIDES.size():
		var bits := int(row.input[i])
		for index in SimInput.ACTIONS.size():
			_input.press(SIDES[i], SimInput.ACTIONS[index], (bits & (1 << index)) != 0)


func _button(row: Dictionary) -> void:
	var side := StringName(row.hand)
	var action := StringName(row.action)
	if action == &"menu_pressed":
		_input.press(&"menu", action, row.pressed)
	elif side in SIDES and action in SimInput.ACTIONS:
		if row.has("aim"):
			_input.set_hand(side, _segment * pose(row.aim))
		_input.press(side, action, row.pressed)


func _gap() -> void:
	_lose_hands()
	_last_sample = -1
	_result.gaps += 1


func _lose_hands() -> void:
	for side in SIDES:
		_input.track(side, false)
		_input.joint_tracker(side).has_tracking_data = false


func _pause(reason: StringName, held: bool) -> void:
	# The live app opens and closes its own panels via the replayed buttons.
	if reason in APP_PAUSES:
		return
	App.hold_pause(StringName("replay_" + reason), held)
	if held and reason not in _external_pauses:
		_external_pauses.append(reason)
	elif not held:
		_external_pauses.erase(reason)


static func pose(values: Array, offset := 0) -> Transform3D:
	var origin := Vector3(values[offset], values[offset + 1], values[offset + 2])
	var q := Quaternion(values[offset + 3], values[offset + 4], values[offset + 5], values[offset + 6])
	return Transform3D(Basis(q.normalized()), origin)


static func _number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))
