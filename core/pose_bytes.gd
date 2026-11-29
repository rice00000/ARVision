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


## Signed millimetres in the segment frame; -32768 marks an unavailable point.
static func write_point(bytes: PackedByteArray, offset: int, point: Vector3) -> bool:
	var extent := point.abs()
	var valid := point.is_finite() and maxf(extent.x, maxf(extent.y, extent.z)) <= 32.767
	for axis in 3:
		bytes.encode_s16(offset + axis * 2, roundi(point[axis] * 1000.0) if valid else -32768)
	return valid
