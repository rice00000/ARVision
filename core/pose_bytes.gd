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
static func millimetres(point: Vector3) -> Vector3i:
	var extent := point.abs()
	if not point.is_finite() or maxf(extent.x, maxf(extent.y, extent.z)) > 32.767:
		return Vector3i(-32768, -32768, -32768)
	return Vector3i((point * 1000.0).round())
