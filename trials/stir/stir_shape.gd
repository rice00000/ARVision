class_name StirShape
extends Node3D
## A solid toy, one draw, front towards +Z. The example and the playable pieces share
## their unit meshes. Their colours can change independently during play.

const NAMES: Array[StringName] = [&"circle", &"square", &"triangle", &"star", &"heart", &"moon"]
const HALF_DEPTH := {&"circle": 0.5, &"square": 0.44, &"triangle": 0.31, &"star": 0.23, &"heart": 0.31, &"moon": 0.48}
const RINGS := 26
const ENAMEL := """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform vec4 paint : source_color;

void fragment() {
	// A soft window above the player and a strip light on the other side. These
	// slide over the rounded edges as the child moves, even in an unlit room.
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float light = smoothstep(-0.72, 0.96, dot(n, vec3(-0.46, 0.75, 0.47)));
	vec3 body = paint.rgb * mix(vec3(0.24, 0.20, 0.31), vec3(1.15, 1.11, 1.05), light);
	body += vec3(0.009, 0.012, 0.034) + vec3(0.048, 0.066, 0.1) * (1.0 - facing);
	vec3 reflection = reflect(-VIEW, n);
	float window = dot(reflection, vec3(-0.52, 0.73, 0.44));
	float strip = dot(reflection, vec3(0.93, 0.23, -0.285));
	body += vec3(1.0, 0.94, 0.80) * (0.16 * smoothstep(0.66, 1.0, window)
			+ 0.73 * smoothstep(0.93, 0.982, window));
	body += vec3(0.56, 0.82, 1.0) * 0.38 * smoothstep(0.90, 0.98, strip);
	ALBEDO = mix(vec3(0.012, 0.007, 0.042), body, smoothstep(0.17, 0.43, facing));
}
"""

static var _shader: Shader
static var _meshes: Dictionary[StringName, ArrayMesh] = {}
static var _outlines: Dictionary[StringName, PackedVector2Array] = {}
static var _sections: Dictionary[StringName, PackedVector2Array] = {}

var kind: StringName
var size: float
var _paint := ShaderMaterial.new()


func _init(shape: StringName, metres: float, colour: Color) -> void:
	kind = shape
	size = metres
	name = String(shape)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = ENAMEL
	if not _meshes.has(kind):
		_outlines[kind] = _outline(kind)
		_sections[kind] = _meridian(kind)
		_meshes[kind] = _solid(kind, _outlines[kind], _sections[kind])
	_paint.shader = _shader
	set_colour(colour)
	var toy := MeshInstance3D.new()
	toy.mesh = _meshes[kind]
	toy.scale = Vector3.ONE * metres
	toy.material_override = _paint
	toy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(toy)


func set_colour(colour: Color) -> void:
	_paint.set_shader_parameter(&"paint", colour)


## Distance outside the toy, in metres. Work in the actual pose, including the
## animated scale. Approximate the nearest surface in the pinch's radial section.
func gap_at(world: Vector3) -> float:
	var stretch := global_basis.get_scale()
	var unit := size * stretch[stretch.min_axis_index()]
	if unit <= 0.0:
		return INF
	var p := to_local(world) / size
	if kind == &"circle":
		return maxf(0.0, p.length() - 0.5) * unit
	if kind == &"moon":
		# Undo the bend in the ellipsoid. The hollow side stays open for pinches.
		p.x -= _bend(clampf(p.y / HALF_DEPTH[kind], -1.0, 1.0))
		p.y *= 0.5
		return maxf(0.0, p.length() - 0.24) * unit
	var xy := Vector2(p.x, p.y)
	var depth: float = HALF_DEPTH[kind]
	if xy.is_zero_approx():
		return maxf(0.0, absf(p.z) - depth) * unit
	var silhouette := _outlines[kind]
	var edge := 0.0
	for i in silhouette.size():
		var a := silhouette[i - 1]
		var b := silhouette[i]
		if a.cross(xy) >= 0.0 and xy.cross(b) >= 0.0:
			edge = a.cross(b) / maxf(0.000001, xy.normalized().cross(b - a))
			break
	var at := Vector2(xy.length(), absf(p.z))
	var last := Vector2(edge, 0.0)
	var nearest := INF
	var profile := _sections[kind]
	for i in range(RINGS / 2 + 1, RINGS + 1):
		var point := profile[i] * Vector2(edge, depth)
		if (point - last).cross(at - last) < 0.0:
			nearest = minf(nearest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, last, point)))
		last = point
	return 0.0 if nearest == INF else nearest * unit


## The equator, counterclockwise. Round the points as well as the edges.
static func _outline(shape: StringName) -> PackedVector2Array:
	var points := PackedVector2Array()
	match shape:
		&"square":
			points = [Vector2(0.44, 0.44), Vector2(-0.44, 0.44), Vector2(-0.44, -0.44), Vector2(0.44, -0.44)]
		&"triangle":
			points = [Vector2(0, 0.57), Vector2(-0.56, -0.40), Vector2(0.56, -0.40)]
		&"star":
			for i in 10:
				points.append(Vector2.from_angle(PI * 0.5 + i * TAU / 10) * (0.59 if i % 2 == 0 else 0.245))
		&"heart":
			var top := Vector2(0.0, 0.245)
			var side := Vector2(-0.49, 0.18)
			var bottom := Vector2(0.0, -0.47)
			for i in 16:
				points.append(top.bezier_interpolate(Vector2(-0.15, 0.59), Vector2(-0.49, 0.44), side, i / 16.0))
			for i in 17:
				points.append(side.bezier_interpolate(Vector2(-0.49, -0.11), Vector2(-0.06, -0.47), bottom, i / 16.0))
			for i in range(points.size() - 2, 0, -1):
				points.append(points[i] * Vector2(-1, 1))
			return points
		_:
			for i in 48:
				points.append(Vector2.from_angle(i * TAU / 48) * (0.24 if shape == &"moon" else 0.5))
			return points
	var amount := 0.23 if shape == &"star" else 0.15
	var rounded := PackedVector2Array()
	for i in points.size():
		var corner := points[i]
		var start := corner.lerp(points[i - 1], amount)
		var end := corner.lerp(points[(i + 1) % points.size()], amount)
		for j in 9:
			var t := j / 8.0
			rounded.append(start.lerp(corner, t).lerp(corner.lerp(end, t), t))
	return rounded


## A meridian from the back pole to the front. The cube and triangle have
## broader faces, with a continuous bevel wrapping around their edges.
static func _meridian(shape: StringName) -> PackedVector2Array:
	var curve := PackedVector2Array([Vector2.UP])
	for ring in range(1, RINGS):
		var p := Vector2.from_angle(PI * (float(ring) / RINGS - 0.5))
		if shape == &"square" or shape == &"triangle":
			p /= sqrt((p * p).length())
		curve.append(p)
	curve.append(Vector2.DOWN)
	return curve


static func _bend(height: float) -> float:
	return -0.11 + 0.4 * height * height


static func _solid(shape: StringName, equator: PackedVector2Array, profile: PackedVector2Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var count := equator.size()
	for section in profile:
		for point in equator:
			var p := Vector3(point.x * section.x, point.y * section.x, HALF_DEPTH[shape] * section.y)
			if shape == &"moon":
				p = Vector3(p.x + _bend(section.y), p.z, -p.y)
			vertices.append(p)
	for ring in RINGS + 1:
		for i in count:
			var here := ring * count + i
			var next := ring * count + (i + 1) % count
			var prev := ring * count + posmod(i - 1, count)
			if ring == 0 or ring == RINGS:
				var axis := Vector3.UP if shape == &"moon" else Vector3.BACK
				normals.append(axis if ring == RINGS else -axis)
			else:
				var tangent := (vertices[here] - vertices[prev]).normalized() + (vertices[next] - vertices[here]).normalized()
				normals.append(tangent.cross(vertices[here + count] - vertices[here - count]).normalized())
			if ring < RINGS:
				if ring > 0:
					indices.append_array([here, here + count, next])
				if ring < RINGS - 1:
					indices.append_array([next, here + count, next + count])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
