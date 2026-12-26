class_name ContactShadow
extends VisualInstance3D
## The soft dark patch where a thing meets what it stands on: without it, things seem to float in the real room, and a
## thing that is lifted does not look lifted. One quad, no lights, no textures.
## (No MeshInstance3D: it is not part of the thing for anyone who measures or lights up its meshes.)

const SHADER := preload("res://core/contact_shadow.gdshader")
const DARK := 0.5
## At this height above the table the shadow is gone (metres).
const GONE_AT := 0.14
## How much wider it is by then.
const SPREAD := 0.7

static var _material: ShaderMaterial
static var _quad: PlaneMesh

var _wide := 0.0
var _above := 0.0


## A shadow for [param thing], [param wide] metres across, on the table it stands on (or on something
## [param above] metres thick lying there).
static func under(thing: Node3D, wide: float, above := 0.001) -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_quad = PlaneMesh.new()
		_quad.size = Vector2.ONE * 1.35   # the soft edge reaches out past the thing
		_quad.material = _material
	var shadow := ContactShadow.new()
	shadow.name = "ContactShadow"
	shadow.top_level = true
	shadow.set_base(_quad.get_rid())
	shadow._wide = wide
	shadow._above = above
	thing.add_child(shadow)


func _process(_delta: float) -> void:
	var at := (get_parent() as Node3D).global_position
	var table := App.reality.work_surface().transform.origin.y + _above
	var up := clampf((at.y - table) / GONE_AT, 0.0, 1.0)
	var wide := _wide * (1.0 + SPREAD * up)
	global_transform = Transform3D(Basis.from_scale(Vector3(wide, 1.0, wide)), Vector3(at.x, table, at.z))
	RenderingServer.instance_geometry_set_shader_parameter(get_instance(), &"dark",
		DARK * (1.0 - up) * (1.0 - up) if at.y > table - 0.005 else 0.0)   # 0: sunk into the table
