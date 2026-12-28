extends RefCounted
## Local, metre-sized source models and their top-view silhouettes share a pivot.

const Props := preload("res://trials/study_props.gd")
const SURFACES := preload("res://trials/desk/assets/surfaces.glb")
const OUTLINES := {
	"mug": preload("res://trials/desk/assets/mug_outline.png"),
	"notebook": preload("res://trials/desk/assets/notebook_outline.png"),
	"pencil": preload("res://trials/desk/assets/pencil_outline.png"),
	"headphones": preload("res://trials/desk/assets/headphones_outline.png"),
	"plant": preload("res://trials/desk/assets/plant_outline.png"),
	"car": preload("res://trials/desk/assets/car_outline.png"),
	"glasses": preload("res://trials/desk/assets/glasses_outline.png"),
	"scissors": preload("res://trials/desk/assets/scissors_outline.png"),
	"banana": preload("res://trials/desk/assets/banana_outline.png"),
	"kettle": preload("res://trials/desk/assets/kettle_outline.png"),
	"cap": preload("res://trials/desk/assets/cap_outline.png"),
}


static func build_table(parent: Node3D) -> void:
	var wood := Props.material(Color("#c7a57c"))
	wood.albedo_texture = Props.WOOD
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3.ONE * 1.5
	Props.box(parent, Vector3(0.82, 0.025, 0.49), Vector3(0, -0.016, -0.245), wood)
	var leg := Props.material(Color("#3e5157"))
	for x in [-0.355, 0.355]:
		for z in [-0.43, -0.07]:
			Props.box(parent, Vector3(0.025, 0.65, 0.025), Vector3(x, -0.35, z), leg)
	parent.add_child(SURFACES.instantiate())   # quiet and contrasting; no labels or colours give away matches


static func outline(key: String, factor := 1.0) -> MeshInstance3D:
	var decal := MeshInstance3D.new()
	decal.name = "Outline_" + key
	var quad := QuadMesh.new()
	var size := Props.size_of(key) * factor
	quad.size = Vector2(size.x, size.z) + Vector2.ONE * 0.016
	decal.mesh = quad
	decal.rotation.x = -PI / 2.0
	var ink := Props.material(Color.WHITE)
	ink.albedo_texture = OUTLINES[key]
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	decal.material_override = ink
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return decal
