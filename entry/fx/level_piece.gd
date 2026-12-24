class_name LevelPiece
extends RefCounted
## A level's flat drawing (Wanchun's cards, [member TaskLevel.picture]) as a solid piece: cut round and set on a disc
## that says which game it is (the desk games: a dark wood ring round a cream disc; butterflies: a navy disc), facing
## the child (+Z). The games without a piece of their own wear it in the workshop's menu ([method Impression.make_drawn]).

const NAVY := Color(0.10, 0.14, 0.34)
const INK := Impression.INK
const TILE := Impression.TILE
const WOOD := Impression.WOOD

## The sketch's units: its disc was 44 units in radius; ours is 7.5 cm (Megan's 6 cm minimum, grown to
## match the other pieces, which are 12-16 cm across).
const U := 0.075 / 44.0
## The picture's middle: the impression's middle, so it sits in the middle of its bubble.
const MIDDLE := Impression.MIDDLE
const FACE := 0.008     # the front of the disc (z)

## [param picture] (a level's flat drawing, Wanchun's cards) cut round on [param game]'s disc: navy for the
## butterflies, wood for the rest. Its middle at [constant MIDDLE].
static func drawn(picture: Texture2D, game: StringName) -> Node3D:
	var root := Node3D.new()
	root.name = "drawn_%s" % game
	var p := LevelPiece.new()
	p._root = root
	if game == &"butterflies":
		p._navy_frame()
	else:
		p._wood_frame()
	var face := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 72.0 * U   # the frame's inner disc
	var paint := ShaderMaterial.new()
	paint.shader = ROUND
	paint.set_shader_parameter(&"picture", picture)
	quad.material = paint
	face.mesh = quad
	face.position = MIDDLE + Vector3(0, 0, FACE - 0.002)
	root.add_child(face)
	return root


## The card cut to a circle just inside its own square border (0.93 of the card).
const ROUND := preload("res://entry/fx/round_picture.gdshader")

var _root: Node3D


# --- Frames ------------------------------------------------------------------------------------------------

func _wood_frame() -> void:
	_disc(46.0, INK, -0.006)
	_disc(44.0, WOOD, -0.002)
	_disc(36.0, TILE, 0.002)


func _navy_frame() -> void:
	_disc(47.0, INK, -0.006)
	_disc(44.0, NAVY, -0.002)


func _disc(radius_units: float, colour: Color, z: float) -> MeshInstance3D:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius_units * U
	mesh.bottom_radius = radius_units * U
	mesh.height = 0.006
	mesh.radial_segments = 64
	disc.mesh = mesh
	disc.material_override = _lit(colour)
	disc.rotation.x = PI * 0.5
	disc.position = MIDDLE + Vector3(0, 0, z)
	_root.add_child(disc)
	return disc


static func _lit(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.6
	return material
