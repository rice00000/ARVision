extends RefCounted
## Seven little-endian float32 values per rigid pose: xyz metres, quaternion xyzw.

static func write(bytes: PackedByteArray, offset: int, pose: Transform3D) -> void:
	var q := pose.basis.get_rotation_quaternion()
	bytes.encode_float(offset, pose.origin.x)
	bytes.encode_float(offset + 4, pose.origin.y)
	bytes.encode_float(offset + 8, pose.origin.z)
	bytes.encode_float(offset + 12, q.x)
	bytes.encode_float(offset + 16, q.y)
	bytes.encode_float(offset + 20, q.z)
	bytes.encode_float(offset + 24, q.w)


static func values(pose: Transform3D) -> Array:
	var q := pose.basis.get_rotation_quaternion()
	return [pose.origin.x, pose.origin.y, pose.origin.z, q.x, q.y, q.z, q.w]
