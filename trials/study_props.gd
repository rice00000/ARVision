extends RefCounted

const MODELS := {
	"mug": preload("res://trials/desk/assets/mug.glb"),
	"notebook": preload("res://trials/desk/assets/notebook.glb"),
	"pencil": preload("res://trials/desk/assets/pencil.glb"),
	"headphones": preload("res://trials/desk/assets/headphones.glb"),
	"plant": preload("res://trials/desk/assets/plant.glb"),
	"car": preload("res://trials/desk/assets/car.glb"),
	"glasses": preload("res://trials/desk/assets/glasses.glb"),
	"scissors": preload("res://trials/desk/assets/scissors.glb"),
	"banana": preload("res://trials/desk/assets/banana.glb"),
	"kettle": preload("res://trials/desk/assets/kettle.glb"),
	"cap": preload("res://trials/desk/assets/cap.glb"),
	"spoon": preload("res://trials/desk/assets/spoon.glb"),
}
const SIZES := {
	"mug": Vector3(0.105, 0.083519, 0.087112),
	"notebook": Vector3(0.105305, 0.012506, 0.17),
	"pencil": Vector3(0.008176, 0.009374, 0.145),
	"headphones": Vector3(0.135, 0.047157, 0.12314),
	"plant": Vector3(0.135608, 0.112251, 0.14),
	"car": Vector3(0.105, 0.046, 0.058),
	"glasses": Vector3(0.12, 0.013, 0.05),
	"scissors": Vector3(0.076, 0.012, 0.125),
	"banana": Vector3(0.135, 0.032, 0.072),
	"kettle": Vector3(0.135, 0.108, 0.094),
	"cap": Vector3(0.112, 0.064, 0.14),
	"spoon": Vector3(0.03, 0.013, 0.145),
}
## The things that can take each other's place, each group in the room its first one needs: a round draws one of them,
## so a child learns to compare shapes and not five things by heart. Things with
## much the same outline from above (mug, kettle, cap) share a group: they never come together.
const KINDS := {
	"car": ["car", "glasses"],
	"headphones": ["headphones", "scissors", "banana"],
	"plant": ["plant", "mug", "kettle", "cap"],
	"pencil": ["pencil", "spoon"],
	"notebook": ["notebook"],
}
const WOOD := preload("res://trials/tidy/assets/plywood_diff_1k.jpg")


static func one_of(kind: String) -> String:
	return KINDS[kind].pick_random()


## The kind whose place [param key] takes.
static func kind_of(key: String) -> String:
	return KINDS.keys().filter(func(kind: String) -> bool: return key in KINDS[kind])[0]


static func size_of(key: String) -> Vector3:
	return SIZES[key]


## The meshes rest on Y = 0. Move the pivot to the centre for carrying and placing them.
static func centred_model(key: String, factor: float) -> Node3D:
	var model: Node3D = MODELS[key].instantiate()
	model.name = "Model"
	model.scale = Vector3.ONE * factor
	model.position.y = -size_of(key).y * factor * 0.5
	return model


static func material(colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.9
	return mat


## A box whose edges are rounded a little and catch the light: a corner has a point for each of its three faces, and the
## normals turn from face to face across the narrow strips between them.
static func _board(size: Vector3) -> ArrayMesh:
	var edge := minf(0.0025, size[size.min_axis_index()] * 0.3)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for corner in 8:
		var way := Vector3(1 if corner & 1 else -1, 1 if corner & 2 else -1, 1 if corner & 4 else -1)
		for axis in 3:
			var normal := Vector3.ZERO
			normal[axis] = way[axis]
			points.append(way * (size * 0.5 - Vector3.ONE * edge) + normal * edge)
			normals.append(normal)
	var corners := PackedInt32Array()   # three a triangle, any way round
	for corner in 8:
		corners.append_array([corner * 3, corner * 3 + 1, corner * 3 + 2])
	for axis in 3:
		var b := (axis + 1) % 3
		var c := (axis + 2) % 3
		var along := 1 << axis
		var quads := []
		for from: int in [0, 1 << b, 1 << c, (1 << b) + (1 << c)]:   # the strips along this axis
			quads.append([from * 3 + b, from * 3 + c, (from + along) * 3 + b, (from + along) * 3 + c])
		for from: int in [0, along]:   # the faces across it
			quads.append([from, from + (1 << b), from + (1 << c), from + (1 << b) + (1 << c)].map(
				func(corner: int) -> int: return corner * 3 + axis))
		for quad: Array in quads:
			corners.append_array([quad[0], quad[1], quad[2], quad[1], quad[3], quad[2]])
	for i in range(0, corners.size(), 3):   # clockwise from outside
		var way_out := normals[corners[i]] + normals[corners[i + 1]] + normals[corners[i + 2]]
		var side := (points[corners[i + 1]] - points[corners[i]]).cross(points[corners[i + 2]] - points[corners[i]])
		if side.dot(way_out) > 0.0:
			var swap := corners[i]
			corners[i] = corners[i + 1]
			corners[i + 1] = swap
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = _board(size)
	part.material_override = mat
	parent.add_child(part)
	part.position = at
	return part
