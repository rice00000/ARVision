extends RefCounted
## Full and Compact protobuf frames share one tracking and coordinate pipeline.
## Field numbers and packed vector order come from the embedded frame schema.

const PoseBytes := preload("res://core/pose_bytes.gd")


static func varint(out: PackedByteArray, value: int) -> void:
	while value >= 128:
		out.append((value & 127) | 128)
		value >>= 7
	out.append(value)


static func scalar(out: PackedByteArray, field: int, value: int) -> void:
	out.append(field << 3)
	varint(out, value)


static func packed(out: PackedByteArray, field: int, body: PackedByteArray) -> void:
	out.append((field << 3) | 2)
	varint(out, body.size())
	out.append_array(body)


static func pose(out: PackedByteArray, field: int, value: Transform3D) -> void:
	out.append((field << 3) | 2)
	out.append(28)
	var offset := out.size()
	out.resize(offset + 28)
	PoseBytes.write(out, offset, value)


static func append_mm(out: PackedByteArray, point: Vector3i) -> void:
	for axis in 3:
		var value := point[axis]
		varint(out, (value << 1) ^ (value >> 31))


static func key_points(rig: Rig, from_world: Transform3D, flags: PackedByteArray) -> Array[Vector3i]:
	var points: Array[Vector3i] = []
	rig.tracked_hand(&"left").append_key_points(flags, points, from_world)
	rig.tracked_hand(&"right").append_key_points(flags, points, from_world)
	return points


static func _full_frame(rig: Rig, from_world: Transform3D) -> PackedByteArray:
	var body := PackedByteArray()
	pose(body, 1, from_world * rig.head.global_transform)
	pose(body, 2, from_world * rig.left.global_transform)
	pose(body, 3, from_world * rig.right.global_transform)
	scalar(body, 4, rig.input_bits(&"left"))
	scalar(body, 5, rig.input_bits(&"right"))
	var flags := PackedByteArray()
	var poses := PackedByteArray()
	flags.resize(52)
	poses.resize(52 * 28)
	rig.tracked_hand(&"left").write_joints(flags, poses, 0, from_world)
	rig.tracked_hand(&"right").write_joints(flags, poses, 26, from_world)
	packed(body, 6, flags)
	packed(body, 7, poses)
	return body


static func _compact_frame(rig: Rig, from_world: Transform3D) -> PackedByteArray:
	var body := PackedByteArray()
	var coords := PackedByteArray()
	append_mm(coords, PoseBytes.millimetres(from_world * rig.head.global_position))
	packed(body, 1, coords)
	coords.clear()
	var flags := PackedByteArray()
	for point in key_points(rig, from_world, flags):
		append_mm(coords, point)
	packed(body, 2, flags)
	packed(body, 3, coords)
	return body


static func sample(rig: Rig, from_world: Transform3D, objects: Array[Dictionary], compact: bool) -> PackedByteArray:
	var body := _compact_frame(rig, from_world) if compact else _full_frame(rig, from_world)
	var ids := PackedByteArray()
	var poses := PackedByteArray()
	for entry in objects:
		if compact and not entry.meta.get("compact", false):
			continue
		var read_pose: Callable = entry.source
		if not read_pose.is_valid():
			continue
		var value: Variant = read_pose.call()
		var transform: Transform3D = Transform3D(Basis.IDENTITY, value) if value is Vector3 else value
		if not transform.origin.is_finite():
			continue
		varint(ids, entry.id)
		if compact:
			append_mm(poses, PoseBytes.millimetres(from_world * transform.origin))
		else:
			var offset := poses.size()
			poses.resize(offset + 28)
			PoseBytes.write(poses, offset, from_world * transform)
	if not ids.is_empty():
		packed(body, 4 if compact else 8, ids)
		packed(body, 5 if compact else 9, poses)
	return body
