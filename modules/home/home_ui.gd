class_name HomeUI
extends RefCounted
## Chunky world objects and generous ray hit areas; labels only supplement speech.

const INK := Color(0.07, 0.10, 0.15)
const CREAM := Color(0.95, 0.91, 0.78)
const CORNER := 0.028
const CORNER_STEPS := 5
const BEVEL_STEPS := 3
const GOLD := Color(1.0, 0.68, 0.15)


static func material(colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.85
	return mat


static func box(parent: Node3D, size: Vector3, at: Vector3, colour: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _slab(size)
	mesh.material_override = material(colour)
	mesh.position = at
	parent.add_child(mesh)
	return mesh


## A slab of [param size] facing +Z, with round corners and a soft front edge.
static func _slab(size: Vector3) -> ArrayMesh:
	var half := Vector2(size.x, size.y) * 0.5
	var corner := minf(minf(half.x, half.y), CORNER)
	var bevel := minf(corner, size.z) * 0.4
	var ways: PackedVector2Array = []
	var middles: PackedVector2Array = []
	for quarter in 4:
		for step in CORNER_STEPS + 1:
			var way := Vector2.from_angle((quarter + float(step) / CORNER_STEPS) * PI * 0.5)
			ways.append(way)
			middles.append(Vector2(signf(cos((quarter + 0.5) * PI * 0.5)), signf(sin((quarter + 0.5) * PI * 0.5))) * (half - Vector2.ONE * corner))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := ways.size()
	for ring in BEVEL_STEPS + 2:   # the back edge, then the side rolling over to the front
		var roll := maxf(ring - 1.0, 0.0) / BEVEL_STEPS * PI * 0.5
		var depth := -size.z * 0.5 if ring == 0 else size.z * 0.5 - bevel * (1.0 - sin(roll))
		for i in count:
			var at := middles[i] + ways[i] * (corner - bevel * (1.0 - cos(roll)))
			tool.set_normal(Vector3(ways[i].x * cos(roll), ways[i].y * cos(roll), sin(roll)))
			tool.add_vertex(Vector3(at.x, at.y, depth))
	for ring in BEVEL_STEPS + 1:
		for i in count:
			var a := ring * count + i
			var b := ring * count + (i + 1) % count
			for corner_index in [a, a + count, b, b, a + count, b + count]:
				tool.add_index(corner_index)
	var front := (BEVEL_STEPS + 1) * count
	for i in range(1, count - 1):
		for corner_index in [front, front + i + 1, front + i]:
			tool.add_index(corner_index)
	return tool.commit()


static func label(parent: Node3D, text: String, at: Vector3, font_size := 36) -> Label3D:
	var node := Label3D.new()
	node.text = text
	node.position = at
	node.font_size = font_size
	node.pixel_size = 0.00065
	node.outline_size = 6
	node.modulate = CREAM
	parent.add_child(node)
	return node


static func button(parent: Node3D, id: StringName, caption: String, speech: String, at: Vector3, icon := "") -> UITarget:
	var node := UITarget.new()
	node.collision_layer = Pointer.MENU_LAYER
	node.id = id
	node.name = String(id)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var face_size := Vector2(0.23, 0.064) if icon.is_empty() else Vector2(0.115, 0.105)
	box.size = Vector3(face_size.x + 0.02, face_size.y + 0.02, 0.04)
	shape.shape = box
	node.add_child(shape)
	node.speech = speech
	node.position = at
	parent.add_child(node)
	var face := box(node, Vector3(face_size.x, face_size.y, 0.025), Vector3.ZERO, CREAM)
	face.name = "Face"
	if icon.is_empty():
		var words := label(node, caption, Vector3(0, 0, 0.018))
		words.modulate = INK
		words.outline_size = 0
		return node
	elif icon == "chair":
		var item: Node3D = load("res://content/items/visuals/chair.tscn").instantiate()
		item.scale = Vector3.ONE * 0.09
		item.position = Vector3(0, -0.038, 0.04)
		item.rotation.y = -0.4
		node.add_child(item)
	elif icon == "back":
		arrow(node, Vector3(-0.02, 0, 0.03), 0.045)
		box(node, Vector3(0.045, 0.022, 0.025), Vector3(0.022, 0, 0.03), INK)
	elif icon == "check":
		check(node, Vector3(0, 0, 0.025), 1.0)
	elif icon == "cross":
		for turn in [PI / 4, -PI / 4]:
			box(node, Vector3(0.08, 0.02, 0.02), Vector3(0, 0, 0.025), INK).rotation.z = turn
	else:
		var glyph := label(node, icon, Vector3(0, 0, 0.018), 68)
		glyph.modulate = INK
		glyph.outline_size = 0
	label(node, caption, Vector3(0, -0.078, 0.02), 27)
	return node


## A solid triangle pointing left.
static func arrow(parent: Node3D, at: Vector3, size: float) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = PrismMesh.new()
	(mesh.mesh as PrismMesh).size = Vector3(size, size * 0.8, 0.025)
	mesh.material_override = material(INK)
	mesh.position = at
	mesh.rotation.z = PI / 2
	parent.add_child(mesh)


## A thick check mark.
static func check(parent: Node3D, at: Vector3, size: float, colour := INK) -> void:
	box(parent, Vector3(0.036, 0.02, 0.02) * size, at + Vector3(-0.024, -0.012, 0) * size, colour).rotation.z = -PI / 4
	box(parent, Vector3(0.072, 0.02, 0.02) * size, at + Vector3(0.012, 0.002, 0) * size, colour).rotation.z = PI / 3.6


static func bounds_of(node: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var local := node.global_transform.affine_inverse() * mesh.global_transform * mesh.mesh.get_aabb()
		bounds = local if first else bounds.merge(local)
		first = false
	return bounds
