extends TestCase
## Exercise failure and lifecycle paths at the real recorder/writer boundary.

const Writer := preload("res://modules/trajectory/trajectory_writer.gd")

class StalledWriter extends "res://modules/trajectory/trajectory_writer.gd":
	var stalled := false

	func push(bytes: PackedByteArray) -> bool:
		return false if stalled else super.push(bytes)


func _events(path: String, codecs := PackedStringArray()) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var file := FileAccess.open(path, FileAccess.READ)
	var magic := "894d434150300d0a".hex_decode()
	expect_eq(file.get_buffer(8), magic, "versioned MCAP header")
	file.seek_end(-8)
	expect_eq(file.get_buffer(8), magic, "clean MCAP trailer")
	file.seek(8)
	var origin := -1
	while file.get_position() < file.get_length():
		var opcode := file.get_8()
		var size := file.get_64()
		if opcode == 0x0f:
			break
		if opcode != 0x06:
			file.seek(file.get_position() + size)
			continue
		var chunk := file.get_buffer(size)
		var compression_size := chunk.decode_u32(28)
		var compression := chunk.slice(32, 32 + compression_size).get_string_from_ascii()
		codecs.append(compression)
		var block := chunk.slice(40 + compression_size)
		if compression == "zstd":
			block = block.decompress(chunk.decode_u64(16), FileAccess.COMPRESSION_ZSTD)
		expect_eq(block.size(), chunk.decode_u64(16), "complete MCAP chunk")
		var offset := 0
		while offset < block.size():
			var fields := offset + 9
			var end := fields + block.decode_u64(offset + 1)
			var stamp := block.decode_u64(fields + 6)
			if origin < 0:
				origin = stamp
			var row: Dictionary
			if block.decode_u16(fields) == 1:
				row = JSON.parse_string(block.slice(fields + 22, end).get_string_from_utf8())
			else:
				row = {event = "frame", seq = block.decode_u32(fields + 2)}
			row.t_us = (stamp - origin) / 1000
			result.append(row)
			offset = end
	return result


func test_writer_uses_uncompressed_chunks_when_zstd_would_grow_them() -> void:
	var writer := Writer.new()
	var path := Profile.path("writer_chunks.mcap")
	expect_eq(writer.open(path), OK, "opens a test MCAP")
	var stamp := 1715436621100040704
	var small := PackedByteArray()
	Writer.append_message(small, Writer.FULL_CHANNEL, 0xf2836153, stamp, PackedByteArray())
	var large := PackedByteArray()
	var text := JSON.stringify({event = "marker", t_us = 1, label = "sample".repeat(200)})
	Writer.append_message(large, Writer.EVENT_CHANNEL, 0, stamp + 1000, text.to_utf8_buffer())
	expect(writer.push(small), "queues a short chunk")
	writer.close(large)
	expect_eq(writer.error(), OK, "both chunks written")
	var codecs := PackedStringArray()
	var rows := _events(path, codecs)
	expect_eq(codecs, PackedStringArray(["", "zstd"]), "small chunk is raw and repeated payload compresses")
	expect_eq(rows.map(func(row: Dictionary) -> String: return row.event), ["frame", "marker"], "both encodings are readable")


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


func test_a_new_seat_is_a_new_frame_of_reference() -> void:
	await boot()
	var recorder := App.module(&"Trajectory")
	expect(recorder.start(), "recording before the child has a seat")
	input.set_head(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(1, 1, 2)))
	await frames(2)
	App.reality.take_seat()
	recorder.stop()
	var segments := _events(recorder.file_path).filter(func(r: Dictionary) -> bool: return r.event == "segment")
	expect_eq(segments.size(), 2, "measured from the seat")
	expect(Vector3(segments[1].pose[0], 0, segments[1].pose[2]).is_equal_approx(Vector3(1, 0, 2)), "where the child sits: %s" % [segments[1].pose])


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
