class_name StirShape
extends Node3D
## One flat see-through shape: a tint that darkens what is under it, and a dark edge. Where two lie over each other
## the crossing looks like a third thing, which is what newly sighted children see too. Its middle is the node's
## origin and it faces +Z.

const NAMES: Array[StringName] = [&"circle", &"square", &"triangle", &"star", &"heart", &"moon"]
const EDGE := Color(0.10, 0.13, 0.22)
## The edge's width, in shape sizes.
const EDGE_WIDTH := 0.055

var kind: StringName
var size := 0.0
## Its outline in metres, round the origin.
var outline: PackedVector2Array

var _fill := MeshInstance3D.new()
var _tint := StandardMaterial3D.new()


func _init(shape: StringName, metres: float, colour: Color) -> void:
	kind = shape
	size = metres
	name = String(shape)
	outline = Transform2D().scaled(Vector2.ONE * metres) * _points(shape)
	_tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tint.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	_tint.albedo_color = colour
	_fill.mesh = _mesh(outline, Geometry2D.triangulate_polygon(outline))
	_fill.material_override = _tint
	add_child(_fill)
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.albedo_color = EDGE
	var edge := MeshInstance3D.new()
	edge.mesh = _edge(outline, metres * EDGE_WIDTH)
	edge.material_override = ink
	edge.position.z = 0.0004
	add_child(edge)


## Solid [param colour] and in front of the others, so the whole of it is seen.
func stand_out(colour: Color) -> void:
	var solid := StandardMaterial3D.new()
	solid.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	solid.cull_mode = BaseMaterial3D.CULL_DISABLED
	solid.albedo_color = colour
	_fill.material_override = solid
	position.z = 0.012


## See-through again, back at [param depth].
func lie_down(depth: float) -> void:
	_fill.material_override = _tint
	position.z = depth


## Its outline where it lies on the board.
func outline_on_board() -> PackedVector2Array:
	return Transform2D(0.0, Vector2(position.x, position.y)) * outline


## How far [param point] (metres, from its middle) is outside its edge. 0 inside.
func gap(point: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(point, outline):
		return 0.0
	var nearest := INF
	for i in outline.size():
		nearest = minf(nearest, point.distance_to(
				Geometry2D.get_closest_point_to_segment(point, outline[i], outline[(i + 1) % outline.size()])))
	return nearest


## The shape about one unit across, round its middle.
static func _points(shape: StringName) -> PackedVector2Array:
	match shape:
		&"square":
			return [Vector2(-0.43, -0.43), Vector2(0.43, -0.43), Vector2(0.43, 0.43), Vector2(-0.43, 0.43)]
		&"triangle":
			return [Vector2(-0.52, -0.4), Vector2(0.52, -0.4), Vector2(0.0, 0.5)]
		&"star":
			return _round(10, func(i: int, angle: float) -> Vector2: return Vector2.from_angle(angle) * (0.56 if i % 2 == 0 else 0.25))
		&"heart":
			return _round(48, func(_i: int, angle: float) -> Vector2:
				var t := angle - PI * 0.5
				return Vector2(16.0 * pow(sin(t), 3), 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t) + 2.5) / 31.0)
		&"moon":
			var bite := Transform2D(0.0, Vector2(0.27, 0.0)) * _round(48, func(_i: int, angle: float) -> Vector2: return Vector2.from_angle(angle) * 0.42)
			return Transform2D(0.0, Vector2(0.12, 0.0)) * Geometry2D.clip_polygons(_points(&"circle"), bite)[0]
		_:
			return _round(48, func(_i: int, angle: float) -> Vector2: return Vector2.from_angle(angle) * 0.5)


## [param count] points round the middle from the top.
static func _round(count: int, at: Callable) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in count:
		points.append(at.call(i, PI * 0.5 + TAU * i / count))
	return points


static func _mesh(points: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var corners := PackedVector3Array()
	for point in points:
		corners.append(Vector3(point.x, point.y, 0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A line [param width] wide along [param points], round at the corners.
static func _edge(points: PackedVector2Array, width: float) -> ArrayMesh:
	const CORNER := 8
	var band := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in points.size():
		var next := points[(i + 1) % points.size()]
		var side := (next - points[i]).orthogonal().normalized() * width * 0.5
		var first := band.size()
		band.append_array([points[i] - side, next - side, next + side, points[i] + side])
		indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		for corner in CORNER:
			band.append(points[i] + Vector2.from_angle(TAU * corner / CORNER) * width * 0.5)
			if corner > 1:
				indices.append_array([first + 4, first + 3 + corner, first + 4 + corner])
	return _mesh(band, indices)
