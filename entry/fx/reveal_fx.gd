class_name RevealFx
extends Node3D
## The reveal's light (Effects chat, Nov 16; Megan picked direction A and asked for walls and floor).
##
## A soft front of warm light leaves the socket and fades out before it reaches the edges of the
## work plane, which may be an invisible patch in passthrough. Where a scan gave the floor and walls, the
## same front spills on over them: wider, fainter, slower-looking, never above [constant WALL_CAP]
## over the floor, and the floor under the table stays dark (the scan's flat planes cannot know a
## real table stands over the floor). Without a scan it is the table only.
##
## Comfort rules (children, nystagmus, Megan's queasiness): nothing flashes (peak alpha 0.35 on the
## table, the room at most [member room_strength] of that), no camera change, the front only ever
## slows down (sine ease), and the room part is a wide soft band, not a sharp line, in the edge of
## the view where moving lines most easily feel like self-motion. GPU: one unshaded alpha plane per
## surface (about 6), a few ALU per pixel; no particles, no textures.

const FRONT := preload("res://entry/fx/ripple_front.gdshader")

## How bright the walls and floor get, 0..1 of the table's light (0 = table only). One knob, for
## the staff page later and for tuning on the headset.
static var room_strength := 0.0   # table only (Megan, Nov 17); 0.6 was the Nov 16 headset start
## Room-scan kinds the light spills over (Meta's semantic labels, lower case).
const ROOM_KINDS: Array[StringName] = [&"floor", &"wall_face", &"wall"]
## Walls: no light higher than this over the floor (furniture in front of a wall is not in the scan).
const WALL_CAP := 0.9
## The room front goes no farther than this from the socket, metres.
const ROOM_FAR := 4.0
## The table's light starts fading this long after the table front has arrived.
const TABLE_LINGER := 0.4
const FADE_SECONDS := 1.4
const TINT := Color(1.0, 0.86, 0.55)
## Light specks where the band passes (Megan, Nov 18: "speckle effects during the reveal, to make it feel
## like magic"): tiny warm motes lift off the table just behind the front, drift up 6-14 cm and fade. Only
## over the table (none in the air past its edge), only while the front is moving; then they settle out.
static var specks := true
const SPECKS_PER_SECOND := 90.0
const SPECK_LIFE := 1.8
const SPECK_SIZE := 0.014
const SPECK_COLOUR := Color(1.0, 0.93, 0.72)   # paler than the band, so they read on warm wood

## The front on the table, and on the room (metres from the socket), as last stepped.
var table_radius := 0.0
var room_radius := 0.0
## How many surfaces the light is drawn on (1 = the table only).
var planes := 0

var _origin := Vector3.ZERO
var _reach := 1.0
var _extra := 0.0
var _seconds := 5.0
var _table_materials: Array[ShaderMaterial] = []
var _room_materials: Array[ShaderMaterial] = []
var _on_radius := Callable()
var _motes: MultiMeshInstance3D
var _mote_at: Array[Vector3] = []
var _mote_vel: Array[Vector3] = []
var _mote_age: Array[float] = []
var _mote_size: Array[float] = []
var _table: Surface
var _owed := 0.0
var _last_t := 0.0   # [body, its process mode], out of the physics world while something rises


## Starts the light from [param origin]: the table front reaches [param reach] metres in
## [param seconds] (a sine ease, as the old rings did); [param on_radius] (table_radius,
## room_radius) is called every frame so the caller shows what the front has reached.
func play(origin: Vector3, reach: float, seconds: float, on_radius: Callable) -> void:
	_origin = origin
	_reach = reach
	_seconds = seconds
	_on_radius = on_radius
	var table: Surface = App.reality.work_surface() if App.reality else null
	if table:
		_table_materials.append(_plane(table, &"table", null))
		if specks:
			_table = table
			_motes = _make_motes()
			add_child(_motes)
	if room_strength > 0.0 and App.reality:
		var floor_y := (table.transform.origin.y - 0.72) if table else origin.y - 0.72
		var floors := App.reality.surfaces(&"floor")
		if not floors.is_empty():
			floor_y = floors[0].transform.origin.y
		var far := reach
		for kind in ROOM_KINDS:
			for surface in App.reality.surfaces(kind):
				if surface == table:
					continue
				var material := _plane(surface, kind, table)
				if kind != &"floor":
					material.set_shader_parameter(&"cap_y", floor_y + WALL_CAP)
				_room_materials.append(material)
				far = maxf(far, _farthest(surface))
		_extra = clampf(far, reach, ROOM_FAR) - reach
	planes = _table_materials.size() + _room_materials.size()
	print("REVEAL fx: light on ", planes, " surfaces (", _room_materials.size(), " of the room), room reach ",
			snappedf(_reach + _extra, 0.01), " m")
	var total := _seconds * 1.3 + FADE_SECONDS
	var tween := create_tween()
	tween.tween_method(_step, 0.0, total, total)
	tween.tween_callback(queue_free)


## One frame of the light, [param t] seconds in.
func _step(t: float) -> void:
	table_radius = _reach * sin(PI * 0.5 * minf(t / _seconds, 1.0))
	room_radius = table_radius + _extra * smoothstep(0.35 * _seconds, 1.3 * _seconds, t)
	var table_fade := 1.0 - clampf((t - _seconds - TABLE_LINGER) / FADE_SECONDS, 0.0, 1.0)
	var room_fade := 1.0 - clampf((t - 1.3 * _seconds) / FADE_SECONDS, 0.0, 1.0) if _extra > 0.0 else table_fade
	for material in _table_materials:
		material.set_shader_parameter(&"radius", table_radius)
		material.set_shader_parameter(&"fade", table_fade)
	for material in _room_materials:
		material.set_shader_parameter(&"radius", room_radius)
		material.set_shader_parameter(&"fade", room_fade)
	if _on_radius.is_valid():
		_on_radius.call(table_radius, room_radius)
	_speckle(t)


## Lifts a few motes off the table just inside the front (only where the table is), and moves the rest.
func _speckle(t: float) -> void:
	var dt := maxf(t - _last_t, 0.0)
	_last_t = t
	if _motes == null or _table == null:
		return
	var frame := _table.transform
	var up := frame.basis.y.normalized()
	if t <= _seconds and table_radius > 0.02:
		_owed += dt * SPECKS_PER_SECOND * (0.4 + 0.6 * table_radius / maxf(_reach, 0.01))
		var inverse := frame.affine_inverse()
		# Keep only the fractional remainder. Once the wave leaves the table, missed
		# sparks must not queue up or bunch together on the last sliver of light.
		var count := int(_owed)
		_owed -= count
		for attempt in mini(count * 4, 40):
			if count == 0:
				break
			var angle := randf() * TAU
			var r := table_radius * randf_range(0.82, 1.0)
			var at := _origin + (frame.basis.x.normalized() * cos(angle) + frame.basis.z.normalized() * sin(angle)) * r
			var local := inverse * at
			# Follow the wave's elliptical falloff. Thin the sparks out before they trace the plane.
			var radius_sq := (Vector2(local.x, local.z) * 2.0 / _table.size).length_squared()
			if radius_sq >= 1.0 or randf() < smoothstep(0.3, 1.0, radius_sq):
				continue
			count -= 1
			_mote_at.append(frame * Vector3(local.x, 0.004, local.z))
			_mote_vel.append(up * randf_range(0.035, 0.08) + Vector3(randf_range(-0.01, 0.01), 0.0, randf_range(-0.01, 0.01)))
			_mote_age.append(0.0)
			_mote_size.append(randf_range(0.45, 1.25))
	var mesh := _motes.multimesh
	var shown := 0
	var k := 0
	while k < _mote_at.size():
		_mote_age[k] += dt
		if _mote_age[k] >= SPECK_LIFE:
			_mote_at.remove_at(k); _mote_vel.remove_at(k); _mote_age.remove_at(k); _mote_size.remove_at(k)
			continue
		_mote_vel[k] *= 1.0 - dt * 0.5
		_mote_at[k] += _mote_vel[k] * dt
		if shown < mesh.instance_count:
			var u := _mote_age[k] / SPECK_LIFE   # in, a soft glow, out: a twinkle, never a flash
			var alpha := smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.55, 1.0, u)) * 0.95
			var size := _mote_size[k] * (1.0 - 0.5 * u)
			mesh.set_instance_transform(shown, Transform3D(Basis().scaled(Vector3.ONE * size), _mote_at[k]))
			mesh.set_instance_color(shown, Color(SPECK_COLOUR.lerp(TINT, u), alpha))
			shown += 1
		k += 1
	mesh.visible_instance_count = shown


func _make_motes() -> MultiMeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = Onion.soft_dot()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * SPECK_SIZE
	quad.material = mat
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.mesh = quad
	mesh.instance_count = int(SPECKS_PER_SECOND * SPECK_LIFE * 1.3)
	mesh.visible_instance_count = 0
	var motes := MultiMeshInstance3D.new()
	motes.name = "motes"
	motes.multimesh = mesh
	motes.top_level = true   # instance positions are world positions
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.extra_cull_margin = 4.0
	return motes


## A plane of light lying on [param surface]; the floor gets [param table]'s footprint left dark.
func _plane(surface: Surface, kind: StringName, table: Surface) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FRONT
	var is_table := kind == &"table"
	var room := room_strength
	material.set_shader_parameter(&"origin", _origin)
	material.set_shader_parameter(&"tint", TINT)
	material.set_shader_parameter(&"half_size", surface.size * 0.5)
	material.set_shader_parameter(&"band", 0.09 if is_table else 0.2)
	material.set_shader_parameter(&"strength", 0.35 if is_table else 0.3 * room)
	material.set_shader_parameter(&"afterglow", 0.10 if is_table else 0.05 * room)
	if is_table:
		material.set_shader_parameter(&"table_wave", true)
	else:
		material.set_shader_parameter(&"edge_strength", 0.15 * room)
		material.set_shader_parameter(&"edge_width", 0.06)
		material.set_shader_parameter(&"far_from", _reach)
		material.set_shader_parameter(&"far_to", _reach + 2.0)
		material.set_shader_parameter(&"far_alpha", 0.45)
	if kind == &"floor" and table:
		material.set_shader_parameter(&"has_hole", true)
		material.set_shader_parameter(&"hole_inverse", Projection(table.transform.affine_inverse()))
		material.set_shader_parameter(&"hole_half", table.size * 0.5 + Vector2.ONE * 0.05)
	var mesh := PlaneMesh.new()
	mesh.size = surface.size
	mesh.material = material
	var plane := MeshInstance3D.new()
	plane.name = "reveal_light_%s" % kind
	plane.mesh = mesh
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plane)
	plane.global_transform = surface.transform.translated_local(Vector3.UP * (0.003 if is_table else 0.006))
	return material


## The farthest corner of [param surface] from the socket.
func _farthest(surface: Surface) -> float:
	var far := 0.0
	for u: float in [-1.0, 1.0]:
		for v: float in [-1.0, 1.0]:
			far = maxf(far, surface.point(u, v).distance_to(_origin))
	return far
