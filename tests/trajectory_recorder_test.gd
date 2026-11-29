extends TestCase
## Exercise failure and lifecycle paths at the real recorder/writer boundary.

class StalledWriter extends "res://modules/trajectory/trajectory_writer.gd":
	var stalled := false

	func push(bytes: PackedByteArray) -> bool:
		return false if stalled else super.push(bytes)


func _events(path: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var file := FileAccess.open(path, FileAccess.READ)
	expect_eq(file.get_buffer(8).get_string_from_ascii(), "ARVTRJ01", "versioned header")
	while file.get_position() < file.get_length():
		var block := file.get_buffer(file.get_32())
		var offset := 0
		while offset < block.size():
			var kind := block[offset]
			var size := block.decode_u32(offset + 1)
			var data := offset + 5
			if kind == 1:
				result.append(JSON.parse_string(block.slice(data, data + size).get_string_from_utf8()))
			else:
				result.append({event = "frame", t_us = block.decode_u64(data), seq = block.decode_u32(data + 8)})
			offset = data + size
	return result


func test_slow_writer_preserves_events_and_accounts_for_every_skipped_frame() -> void:
	await boot()
	var recorder := App.module(&"Trajectory")
	var writer := StalledWriter.new()
	recorder._writer = writer
	var clock := [0]
	recorder.clock_usec = func() -> int: return clock[0]
	expect(recorder.start(), "start")
	writer.stalled = true
	recorder._process(0.0)
	clock[0] += 300000
	recorder._process(0.0)
	Events.trajectory_marker.emit(&"contact", {hand = "left"})
	recorder._process(0.0)
	writer.stalled = false
	clock[0] += 1000
	recorder._process(0.0)
	recorder.stop()
	var rows := _events(recorder.file_path)
	var frames_read := rows.filter(func(r: Dictionary) -> bool: return r.event == "frame")
	expect_eq(frames_read.map(func(r: Dictionary) -> int: return r.seq), [0, 3], "backpressure leaves a sequence gap")
	var gap: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r.event == "gap")[0]
	expect_eq(int(gap.count), 2, "exact gap length")
	expect_eq(int(gap.first_seq), 1, "first missing sequence")
	expect_eq(rows.back().dropped, 2, "summary counts skipped frames")
	expect(rows.any(func(r: Dictionary) -> bool: return r.get("label") == "contact"), "marker retained while saturated")
	var previous := -1
	for row in rows:
		expect(int(row.t_us) >= previous, "timeline is ordered across saturation")
		previous = int(row.t_us)


func test_profiles_and_reference_frames_are_isolated() -> void:
	await boot()
	var recorder := App.module(&"Trajectory")
	var world := Transform3D(Basis.IDENTITY, Vector3(0.2, 1.0, -0.6))
	Events.trajectory_static.emit(&"table", world, {})
	expect(recorder.start(), "record after registration")
	input.set_head(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(1, 1, 2)))
	Events.tracking_recentered.emit()
	App.hold_pause(&"headset", true)
	await frames(3)
	App.hold_pause(&"headset", false)
	var path: String = recorder.file_path
	Profile.switch(Profile.new_save("Other"))
	await frames(4)
	expect(not recorder.is_recording(), "previous child's file is closed")
	var rows := _events(path)
	var segments := rows.filter(func(r: Dictionary) -> bool: return r.event == "segment")
	var anchors := rows.filter(func(r: Dictionary) -> bool: return r.event == "register")
	expect_eq(segments.size(), 2, "recenter splits the reference frame")
	expect_eq(anchors.size(), 2, "static objects are snapshotted in each frame")
	for i in segments.size():
		var f: Array = segments[i].pose
		var p: Array = anchors[i].pose
		var to_world := Transform3D(Basis(Quaternion(f[3], f[4], f[5], f[6])), Vector3(f[0], f[1], f[2]))
		expect((to_world * Vector3(p[0], p[1], p[2])).is_equal_approx(world.origin), "fixed reference recovers world pose")
	expect_eq(rows.back().event, "stop", "profile closes cleanly")
	expect(not DirAccess.dir_exists_absolute(Profile.path("trajectory")), "new profile starts with recording off")
