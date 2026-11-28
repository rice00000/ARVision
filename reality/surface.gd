class_name Surface
extends RefCounted
## A flat real surface: a table top, the floor, a wall. The frame's origin is the
## centre of the top face, +Y its normal; [member size] is the extent along X
## (width) and Z (depth). A scanned surface follows its anchor node, so it stays
## right when the headset recentres.

var kind: StringName
var size: Vector2
var anchor: Node3D
var transform: Transform3D:
	get:
		return anchor.global_transform * _offset if anchor else _offset

var _offset: Transform3D


func _init(surface_kind: StringName, frame: Transform3D, extent: Vector2, tracking_anchor: Node3D = null) -> void:
	kind = surface_kind
	size = extent
	anchor = tracking_anchor
	_offset = anchor.global_transform.affine_inverse() * frame if anchor else frame


## A world point on the top; [param u] and [param v] run -1..1 across width and depth.
func point(u: float, v: float) -> Vector3:
	return transform * Vector3(u * size.x * 0.5, 0.0, v * size.y * 0.5)


## Closest point on the bounded top face, including its edges.
func closest_point(at: Vector3) -> Vector3:
	var local := transform.affine_inverse() * at
	var half := size * 0.5
	return transform * Vector3(clampf(local.x, -half.x, half.x), 0.0, clampf(local.z, -half.y, half.y))


## Nearest sampled point on a plane accepted by [param free], or Vector2.INF.
static func nearest_free(wanted: Vector2, distance: float, free: Callable) -> Vector2:
	if free.call(wanted):
		return wanted
	const STEP := 0.025
	const DIRECTIONS := 24
	for ring in range(1, ceili(distance / STEP) + 1):
		var radius := minf(ring * STEP, distance)
		for direction in DIRECTIONS:
			var spot := wanted + Vector2.from_angle(direction * TAU / DIRECTIONS) * radius
			if free.call(spot):
				return spot
	return Vector2.INF


## Up to [param count] random points on the top, at least [param spacing] apart,
## [param margin] from the edges and where [param free] (a point -> bool) allows,
## e.g. not on a real cup. Fewer when they do not fit.
func scatter(count: int, spacing: float, margin: float, rng: RandomNumberGenerator,
		free: Callable = func(_point: Vector3) -> bool: return true) -> Array[Vector3]:
	var half := (size * 0.5 - Vector2.ONE * margin).max(Vector2.ZERO)
	var points: Array[Vector3] = []
	for attempt in count * 200:
		if points.size() == count:
			break
		var candidate := transform * Vector3(rng.randf_range(-half.x, half.x), 0.0, rng.randf_range(-half.y, half.y))
		if points.all(func(other: Vector3) -> bool: return other.distance_to(candidate) >= spacing) and free.call(candidate):
			points.append(candidate)
	return points
