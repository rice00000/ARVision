extends Module
## Hands and task objects share one monotonic timeline and one fixed frame per segment.

const Writer := preload("res://modules/trajectory/trajectory_writer.gd")
const PoseBytes := preload("res://core/pose_bytes.gd")
const BLOCK_BYTES := 64 * 1024
const BLOCK_US := 250000
const FRAME_PREFIX := 12 + Rig.TRAJECTORY_BYTES + 2

## The lockstep simulator supplies its game clock; the headset uses monotonic capture time.
var clock_usec: Callable = Time.get_ticks_usec
var file_path := ""
var recording_id := ""
var mode: StringName = &"compact"
var _preference: StringName = &"compact"
var _force_full := "--trajectory" in OS.get_cmdline_user_args()
var _last_flags := -1
var _compact := false
var _next_sample_us := 0
const COMPACT_HZ := 12
const COMPACT_PREFIX := 12 + 6 + 6 * 7 + 2

var _writer := Writer.new()
var _active := false
var _status := "Ready"
var _start_us := 0
var _segment := 0
var _from_world := Transform3D.IDENTITY
var _round: TrialCondition
var _objects: Dictionary[StringName, Dictionary] = {}
var _dynamic: Array[Dictionary] = []
var _next_id := 0

var _bytes := PackedByteArray()
var _used := 0
var _last_flush := 0
var _seq := 0
var _skipped := 0
var _gap_count := 0
var _gap_since := 0
var _costs := PackedInt32Array()
var _max_cost_us := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	set_process(false)
	Events.trajectory_static.connect(_static_object)
	Events.trajectory_dynamic.connect(_dynamic_object)
	Events.trajectory_remove.connect(_remove)
	Events.trajectory_marker.connect(_marker)
	Events.round_preparing.connect(_round_open)
	Events.trial_started.connect(func(_trial: StringName, condition: Dictionary) -> void:
		_event("condition", {condition = condition}))
	Events.trial_ended.connect(func(_skill: StringName, success: bool, data: Dictionary) -> void:
		_round_end({scored = true, success = success, result = data}))
	Events.reported.connect(_report)
	Events.scene_changing.connect(_scene_leaving)
	Events.profile_closing.connect(_profile_leaving)
	Events.tracking_recentered.connect(_new_segment.bind("recenter"))
	Events.raw_hand_button.connect(_button)
	Events.pause_changed.connect(func(reason: StringName, held: bool, paused: bool) -> void:
		_event("pause", {reason = reason, held = held, paused = paused}))
	Events.hand_tracking.connect(func(hand: StringName, tracked: bool) -> void:
		if _active and _compact and _playing():
			_event("aim_tracking", {hand = hand, tracked = tracked}))
	Events.feedback.connect(func(kind: StringName, at: Vector3) -> void:
		if _active and _compact and kind in [&"good", &"bad"] and at.is_finite():
			_marker(kind, {target_position = _from_world * at}))
	Events.picked.connect(func(data: Dictionary) -> void:
		if _active and _compact:
			_marker(&"pick", data))


func save_state() -> Dictionary:
	return {mode = _preference}


func load_state(data: Dictionary) -> void:
	_preference = StringName(data.get("mode", "compact"))
	mode = &"full" if _force_full else _preference
	if mode == &"full":
		_apply_mode.call_deferred()
	else:
		_apply_mode()


func set_mode(choice: StringName) -> void:
	_force_full = false
	mode = choice
	_preference = choice
	_apply_mode()
	Save.request()


func _apply_mode() -> void:
	if mode == &"full":
		start()
	elif mode == &"compact" and _round:
		_start(true)
	else:
		stop()


func _playing() -> bool:
	return _round != null and not get_tree().paused


func start() -> bool:
	return _start(false)


func _start(compact: bool, preparing := false) -> bool:
	if _active and _compact == compact:
		return true
	stop()
	_compact = compact
	_next_sample_us = 0
	_last_flags = -1
	recording_id = Crypto.new().generate_random_bytes(12).hex_encode()
	file_path = Profile.path("trajectory/%s.arvtrj" % recording_id)
	var error := _writer.open(file_path)
	if error != OK:
		_status = "Open failed: " + error_string(error)
		return false
	_active = true
	_status = "Recording"
	_start_us = clock_usec.call()
	_seq = 0
	_segment = -1
	_gap_count = 0
	_skipped = 0
	_used = 0
	_last_flush = 0
	_costs.resize(501)
	_costs.fill(0)
	_max_cost_us = 0
	_bytes.resize(BLOCK_BYTES)
	if not _compact:
		Log.write({type = "trajectory_start", recording_id = recording_id, round_id = _round_id()})
	_event("start", {mode = "compact" if _compact else "full", recording_id = recording_id, profile = Profile.id, log = Log.file_path.get_file(),
		utc_unix = Time.get_unix_time_from_system(), source = "sim" if App.sim_input else "openxr",
		scene = App.main.current_scene, paused = get_tree().paused, pause_reasons = App.pause_reasons()})
	_new_segment("start")
	if _round:
		_event("round_start", {condition = _round.to_log(), already_running = not preparing})
	for entry in _objects.values():
		_write_registration(entry)
	set_process(true)
	return true


func stop() -> void:
	if not _active:
		return
	_close_gap(_time())
	_event("stop", {samples = _seq - _skipped, dropped = _skipped, sample_p95_us = _p95(),
		sample_max_us = _max_cost_us})
	_active = false
	set_process(false)
	_bytes.resize(_used)
	_writer.close(_bytes)
	_bytes = PackedByteArray()
	var error := _writer.error()
	_status = "Saved (%d dropped)" % _skipped if error == OK else "Write failed: " + error_string(error)
	if not _compact:
		Log.write({type = "trajectory_stop", recording_id = recording_id, dropped = _skipped, error = error})


func is_recording() -> bool:
	return _active


func status_text() -> String:
	return "Recording (%d dropped)" % _skipped if _active else _status


func _exit_tree() -> void:
	stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and _active:
		_event("suspend")
		_flush(_time())
	elif what == NOTIFICATION_APPLICATION_RESUMED and _active:
		_event("resume")


func _round_id() -> String:
	return _round.round_id if _round else ""


func _round_open(condition: TrialCondition) -> void:
	_round = condition
	if mode == &"compact" and not _active:
		_start(true, true)
		return
	_event("round_start", {trial = condition.trial, index = condition.round_index})


func _round_end(data: Dictionary) -> void:
	_event("round_end", data)
	_clear_objects()
	if _compact:
		stop()
	_round = null


func _scene_leaving() -> void:
	_event("scene_leaving", {scene = App.main.current_scene})
	_clear_objects()


func _profile_leaving() -> void:
	stop()
	_clear_objects()
	_round = null


func _report(what: StringName, data: Dictionary) -> void:
	if what == &"round_abandoned":
		_round_end({scored = false})
	elif what == &"scene_changed":
		_event("scene_changed", data)


func _clear_objects() -> void:
	for key: StringName in _objects.keys():
		_remove(key)


func _new_segment(reason: String) -> void:
	if not _active:
		return
	_segment += 1
	var frame := App.reality.placement_frame().orthonormalized()
	_from_world = frame.affine_inverse()
	_event("segment", {segment = _segment, reason = reason, pose = PoseBytes.values(frame)})
	if _segment > 0:
		for entry in _objects.values():
			if not entry.dynamic:
				_write_registration(entry)


func _static_object(key: StringName, pose: Transform3D, metadata: Dictionary) -> void:
	_register(key, {dynamic = false, pose = pose, meta = metadata})


func _dynamic_object(key: StringName, source: Callable, metadata: Dictionary) -> void:
	_register(key, {dynamic = true, source = source, meta = metadata})


func _register(key: StringName, entry: Dictionary) -> void:
	if _objects.has(key):
		var previous := _objects[key]
		entry.id = previous.id
		if previous.dynamic:
			_dynamic.erase(previous)
	else:
		entry.id = _next_id
		_next_id += 1
	entry.key = key
	_objects[key] = entry
	if entry.dynamic:
		_dynamic.append(entry)
	_write_registration(entry)


func _write_registration(entry: Dictionary) -> void:
	if not _active or (_compact and not entry.meta.get("compact", not entry.dynamic)):
		return
	var data := {key = entry.key, id = entry.id, dynamic = entry.dynamic, meta = entry.meta}
	if not entry.dynamic:
		data.pose = PoseBytes.values(_from_world * (entry.pose as Transform3D))
	_event("register", data)


func _remove(key: StringName) -> void:
	if not _objects.has(key):
		return
	var entry := _objects[key]
	if not _compact or entry.meta.get("compact", not entry.dynamic):
		_event("remove", {id = entry.id, key = key})
	if entry.dynamic:
		_dynamic.erase(entry)
	_objects.erase(key)


func _marker(label: StringName, data: Dictionary) -> void:
	if not _active or (_compact and not _playing()):
		return
	var fields := data.duplicate()
	for key: Variant in fields:
		if fields[key] is Transform3D:
			fields[key] = PoseBytes.values(_from_world * (fields[key] as Transform3D))
	if _compact:
		var points := PackedByteArray()
		points.resize(42)
		_write_hands(points, 0)
		var snapshot := []
		for i in 6:
			var at := i * 7
			snapshot.append([points.decode_s16(at+1), points.decode_s16(at+3), points.decode_s16(at+5)] if points[at] & 4 else null)
		fields.hand_points_mm = snapshot
	_event("marker", {label = label, data = fields})


func _button(hand: StringName, action: StringName, pressed: bool) -> void:
	if not _active or (_compact and not _playing()):
		return
	var data := {hand = hand, action = action, pressed = pressed}
	if App.rig.input_bits(hand) & 4:
		data.aim = PoseBytes.values(_from_world * App.rig.hand(hand).global_transform)
	_event("button", data)


func _time() -> int:
	return int(clock_usec.call()) - _start_us


func _event(kind: String, fields: Dictionary = {}, time_us := -1) -> void:
	if not _active:
		return
	var row := fields.duplicate()
	row.event = kind
	row.t_us = _time() if time_us < 0 else time_us
	row.round_id = _round_id()
	var payload := JSON.stringify(Log.plain(row), "", false, true).to_utf8_buffer()
	_bytes.resize(_used + 5)
	_bytes[_used] = 1
	_bytes.encode_u32(_used + 1, payload.size())
	_used += 5
	# Events are sparse. Copy the UTF-8 bytes in bulk.
	_bytes.append_array(payload)
	_used += payload.size()


func _reserve(count: int) -> void:
	if _used + count > _bytes.size():
		_bytes.resize(maxi(BLOCK_BYTES, _used + count))


func _flush(now: int) -> bool:
	if _used == 0:
		return true
	_bytes.resize(_used)
	if not _writer.push(_bytes):
		return false
	_bytes = PackedByteArray()
	_used = 0
	_last_flush = now
	return true


func _close_gap(now: int) -> void:
	if _gap_count:
		_event("gap", {first_seq = _seq - _gap_count, count = _gap_count, since_us = _gap_since}, now)
		_gap_count = 0


func _process(_delta: float) -> void:
	var before := Time.get_ticks_usec()
	var now := _time()
	if _compact:
		if not _playing():
			_last_flags = -1
			return
		var left := App.rig.tracked_hand(&"left").key_point_flags()
		var right := App.rig.tracked_hand(&"right").key_point_flags()
		var flags := left | (right << 6)
		if flags != _last_flags:
			_event("key_point_tracking", {left = left, right = right}, now)
			_last_flags = flags
		if now < _next_sample_us:
			return
		var period := 1000000.0 / COMPACT_HZ
		_next_sample_us = ceili((floori(now / period) + 1) * period)
	if _used >= BLOCK_BYTES or now - _last_flush >= BLOCK_US:
		if not _flush(now):
			if _writer.error() != OK:
				stop()
				return
			if _gap_count == 0:
				_gap_since = now
			_gap_count += 1
			_seq += 1
			_skipped += 1
			return
	_close_gap(now)
	_sample(now)
	var cost := Time.get_ticks_usec() - before
	_max_cost_us = maxi(_max_cost_us, cost)
	_costs[mini(cost / 10, _costs.size() - 1)] += 1
	_seq += 1


func _p95() -> int:
	var target := ceili((_seq - _skipped) * 0.95)
	if target == 0:
		return 0
	var total := 0
	for i in _costs.size():
		total += _costs[i]
		if total >= target:
			return mini((i + 1) * 10, _max_cost_us) if i < _costs.size() - 1 else _max_cost_us
	return 0


func _write_hands(bytes: PackedByteArray, offset: int) -> void:
	App.rig.tracked_hand(&"left").write_key_points(bytes, offset, _from_world)
	App.rig.tracked_hand(&"right").write_key_points(bytes, offset + 21, _from_world)


func _sample(now: int) -> void:
	var prefix := COMPACT_PREFIX if _compact else FRAME_PREFIX
	var stride := 10 if _compact else 32
	_reserve(5 + prefix + _dynamic.size() * stride)
	_bytes[_used] = 3 if _compact else 2
	var p := _used + 5
	_bytes.encode_u64(p, now)
	_bytes.encode_u32(p + 8, _seq)
	p += 12
	if _compact:
		PoseBytes.write_point(_bytes, p, _from_world * App.head().global_position)
		_write_hands(_bytes, p + 6)
		p += 48
	else:
		App.rig.write_trajectory(_bytes, p, _from_world)
		p += Rig.TRAJECTORY_BYTES
	var count_at := p
	var count := 0
	p += 2
	for entry in _dynamic:
		if _compact and not entry.meta.get("compact", false):
			continue
		var read_pose: Callable = entry.source
		if not read_pose.is_valid():
			continue
		var value: Variant = read_pose.call()
		var pose: Transform3D = Transform3D(Basis.IDENTITY, value) if value is Vector3 else value
		if not pose.origin.is_finite():
			continue
		_bytes.encode_u32(p, entry.id)
		if _compact:
			PoseBytes.write_point(_bytes, p + 4, _from_world * pose.origin)
		else:
			PoseBytes.write(_bytes, p + 4, _from_world * pose)
		count += 1
		p += stride
	_bytes.encode_u16(count_at, count)
	_bytes.encode_u32(_used + 1, p - _used - 5)
	_used = p
