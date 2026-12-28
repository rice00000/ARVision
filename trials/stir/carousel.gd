extends Node3D
## A little enamel turntable. The top, the sample's locket and the plinth are each one mesh.
## Coordinates are relative to the centre of the toys, in metres. Local +Z faces the player.

const NAVY := Color("142043")
const INK := Color("0b1129")
const TEAL := Color("117785")
const MINT := Color("74ffed")
const BRASS := Color("b06429")
const GOLD := Color("ffbd45")
const LIGHT := Color("fff3af")
const DECK := -0.095
const LOCKET := Vector3(0.0, 0.177, -0.075)
const SIDES := 80

var rotor: MeshInstance3D
var locket: MeshInstance3D
var _tool := SurfaceTool.new()
var _vertices := 0
var _enamel := StandardMaterial3D.new()


func build(height: float) -> void:
	_enamel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_enamel.vertex_color_use_as_albedo = true
	_enamel.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Foot and flared drum. Leave a lip above the actual table even at the highest setting.
	_turn([
		[0.117, -height, INK], [0.122, -height + 0.006, BRASS], [0.12, -height + 0.011, GOLD],
		[0.108, -height + 0.015, TEAL], [0.098, -height + 0.022, NAVY],
		[0.082, lerpf(-height, DECK, 0.5), NAVY], [0.139, DECK - 0.038, TEAL],
		[0.166, DECK - 0.031, BRASS], [0.172, DECK - 0.026, LIGHT],
		[0.18, DECK - 0.024, INK], [0.184, DECK - 0.017, TEAL],
		[0.184, DECK - 0.01, TEAL], [0.187, DECK - 0.008, GOLD],
		[0.188, DECK - 0.004, BRASS], [0.186, DECK + 0.001, LIGHT],
		[0.178, DECK + 0.003, GOLD], [0.175, DECK, INK], [0.0, DECK, INK],
	])
	for i in 32:
		var yaw := Basis(Vector3.UP, TAU * i / 32)
		_diamond(yaw * Vector3(0, DECK - 0.015, 0.185), yaw, 0.0045 if i % 4 else 0.007, MINT if i % 4 else GOLD)
	_mesh("Foot")
	_turn([
		[0.174, 0.000, NAVY], [0.171, 0.003, TEAL], [0.163, 0.004, TEAL],
		[0.161, 0.004, MINT], [0.159, 0.004, TEAL], [0.154, 0.003, NAVY],
		[0.113, 0.003, NAVY], [0.077, 0.003, Color("23325c")],
		[0.074, 0.003, GOLD], [0.072, 0.003, NAVY],
		[0.035, 0.003, TEAL], [0.0, 0.003, TEAL],
	])
	for i in 16:
		var yaw := Basis(Vector3.UP, TAU * i / 16)
		_diamond(yaw * Vector3(0, 0.004, 0.149), yaw * Basis(Vector3.RIGHT, -PI / 2),
			0.007 if i % 4 == 0 else 0.003, LIGHT)
	# A compass rose turns with the toys.
	for i in 8:
		var yaw := Basis(Vector3.UP, TAU * i / 8)
		var point := yaw * Vector3(0, 0.004, 0.066 if i % 2 == 0 else 0.046)
		var inner := Vector3(0, 0.007, 0)
		for side in [-1, 1]:
			_triangle(inner, point, yaw * Vector3(side * 0.012, 0.004, 0.021), GOLD if side < 0 else LIGHT)
	rotor = _mesh("Dial")
	rotor.position.y = DECK
	_turn([
		[0.0, -0.014, NAVY], [0.065, -0.014, NAVY], [0.075, -0.009, BRASS],
		[0.079, -0.003, GOLD], [0.079, 0.002, BRASS], [0.077, 0.005, LIGHT],
		[0.072, 0.006, GOLD], [0.070, 0.004, TEAL], [0.068, 0.003, TEAL],
		[0.066, 0.003, MINT], [0.065, 0.001, NAVY], [0.0, 0.001, INK],
	])
	for i in 4:
		var yaw := Basis(Vector3.UP, TAU * i / 4)
		_diamond(yaw * Vector3(0, 0.007, 0.077), yaw * Basis(Vector3.RIGHT, -PI / 2), 0.011, MINT)
	locket = _mesh("StarGate")
	locket.position = LOCKET
	locket.rotation.x = PI / 2
	var slot := Marker3D.new()
	slot.name = "SubtitleSlot"
	slot.position = LOCKET + Vector3.UP * 0.151
	slot.add_to_group(App.SUBTITLE_SLOT)
	add_child(slot)


## A little pool of shadow and a bright rim under each floating toy.
func pad(radius: float) -> MeshInstance3D:
	_turn([[radius, 0.0, TEAL], [radius * 0.94, 0.001, MINT], [radius * 0.88, 0.001, TEAL],
		[radius * 0.8, 0.001, INK], [0.0, 0.001, INK]], 32)
	return _mesh("Pool")


func _mesh(label: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = _tool.commit()
	part.name = label
	part.material_override = _enamel
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_vertices = 0
	return part


## Revolve a radius/height/colour profile around local Y. Bake broad reflections into the enamel.
func _turn(profile: Array, sides := SIDES) -> void:
	var first := _vertices
	for i in sides:
		var angle := TAU * i / sides
		var light := 0.74 + 0.23 * cos(angle + 0.7) + 0.31 * pow(maxf(cos(3.0 * angle - 1.2), 0.0), 8)
		for j in profile.size():
			var band: Array = profile[j]
			var colour: Color = band[2]
			_tool.set_color(colour.srgb_to_linear() * light)
			_tool.add_vertex(Vector3(sin(angle) * band[0], band[1], cos(angle) * band[0]))
			_vertices += 1
			if j == 0:
				continue
			var a := first + i * profile.size() + j
			var b := first + ((i + 1) % sides) * profile.size() + j
			for index: int in [a - 1, b - 1, b, a - 1, b, a]:
				_tool.add_index(index)


func _triangle(a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	_tool.set_color(colour.srgb_to_linear())
	for v: Vector3 in [a, b, c]:
		_tool.add_vertex(v)
		_tool.add_index(_vertices)
		_vertices += 1


func _diamond(at: Vector3, axes: Basis, radius: float, colour: Color) -> void:
	var tip := at + axes.z * radius * 0.52
	var points := [at + axes.x * radius, at + axes.y * radius, at - axes.x * radius, at - axes.y * radius]
	for i in 4:
		_triangle(tip, points[i], points[(i + 1) % 4], colour.lightened(0.42) if i == 1 else colour.darkened(i * 0.09))
