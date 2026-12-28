class_name WallBreak
extends Node3D
## A piece of wall that takes hits. The first ones crack it; the last breaks it along those cracks, into Voronoi
## pieces animated together on the GPU. The pieces' own jagged outline is the hole: a dark patch of the same shape
## lies behind them, with no rim. Everything starts on the frame of the hit. The shatter's left and right
## channels play from the hole's left and right edges, falling with the pieces.
## See docs/home.md for sources.

enum Style {CRACK, SPACE}
const HOLE_SIZE := Vector2(2.4, 1.7)
const FULL_SIZE_AT := 3.0
## Fixed seating disables surface hits. Keep the virtual wall in front of the
## simulated back wall (2.95 m), with the same apparent size as a measured wall.
const FALLBACK_DISTANCE := 2.8
## A ball released 12 cm to the side, 32 cm ahead, is already 21 degrees off centre.
## Hold the landing angle even on a distant wall where the opening has stopped growing.
const SIDE_ANGLE := 30.0
## Keep the blow inside the leading edge of the opening.
const IMPACT_INSET := 0.21
const DOT_FOOTPRINT := 0.36
const STAY_SECONDS := {Style.CRACK: 3.0, Style.SPACE: 6.0}
## In a game the hole is gone before the next round's dots.
const GAME_STAY_SECONDS := 1.9
## How far each hit's cracks reach, as a share of the hole.
const CRACKS: Array[float] = [0.55, 1.0]
const CRACK_SECONDS := 0.12
const HEAL_SECONDS := 0.6
const FADE_SECONDS := 0.3
const SHARDS := preload("res://trials/motion/wall_shatter.gdshader")
const IMPACT := preload("res://trials/motion/wall_impact.gdshader")
const CRACKING := preload("res://trials/motion/sounds/wall_crack.ogg")
const SHATTER: Array[AudioStream] = [preload("res://trials/motion/sounds/wall_shatter_left.ogg"),
	preload("res://trials/motion/sounds/wall_shatter_right.ogg")]
## The hole's outline: points around an ellipse, each pushed in or out.
const RIM_POINTS := 28
const RIM_JAG := Vector2(0.84, 1.06)
var piece_count := 0
## Hits it has cracked under.
var cracks := 0
var broken := false
var _target := {}
var _right := Vector3.RIGHT
var _shards: MeshInstance3D
var _rim_points: PackedVector2Array
## Cuts the pieces beside the game, while the dots are on their way: too long for one frame.
var _cutting := -1
var _pieces := SurfaceTool.new()
var _style := Style.CRACK
var _stay_seconds := 0.0
var _age := 0.0
var _fading: Tween
var _material := ShaderMaterial.new()
var _impact := ShaderMaterial.new()


## The wall in front of [param eye] along [param look], whole: nothing shows yet.
static func stand(eye: Vector3, look: Vector3, style := Style.CRACK) -> WallBreak:
	var wall := WallBreak.new()
	wall._style = style
	wall._stay_seconds = GAME_STAY_SECONDS
	wall._target = aim(eye, look)
	wall._right = look.cross(Vector3.UP).normalized()
	App.stage.add_child(wall)
	wall.global_transform = _surface_frame(wall._target)
	return wall


## Breaks the wall in front of [param eye] along [param look] at once; pieces fly along [param flow] (world).
static func burst(eye: Vector3, look: Vector3, flow: Vector3, style := Style.CRACK) -> void:
	var wall := stand(eye, look, style)
	wall._stay_seconds = STAY_SECONDS[style]
	wall.hit(flow, true)


## A shared world destination for the ball, dots and crack. Read lateral motion in the
## child's frame, then travel along the wall even if it is at an angle to the child.
func impact_point(way: Vector3) -> Vector3:
	var unit := way.normalized()
	var side := unit.dot(_right)
	var reach := smoothstep(0.18, 0.5, absf(side))
	var size: Vector2 = _target.hole
	var across := float(_target.distance) * tan(deg_to_rad(SIDE_ANGLE))
	return to_global(Vector3(signf(side) * across, unit.y * size.y * 0.2, 0.0) * reach)


## Bring the moving dots to the blow, then [method hit].
func strike(cloud: MotionCloud, flow: Vector3, breaks: bool, log := true) -> Tween:
	_cut()
	var surface := Transform3D(global_basis, impact_point(flow))
	var flight := cloud.fly_to(surface, _target.hole * DOT_FOOTPRINT)
	flight.tween_callback(hit.bind(flow, breaks, log))
	return flight


## Takes a hit: cracks, or, with [param breaks], breaks and is gone after a while.
func hit(flow: Vector3, breaks: bool, log := true) -> void:
	_cut()
	if _cutting >= 0:
		_finish_cutting()
		_stand_pieces()
	if _fading:
		_fading.kill()
	# Only move the opening on impact. The wall's original frame never shifts between throws.
	var point := to_local(impact_point(flow))
	var offset := point.limit_length(_target.hole.x * IMPACT_INSET)
	_shards.position = point - offset
	_material.set_shader_parameter(&"impact", Vector2(offset.x, offset.y))
	_material.set_shader_parameter(&"strength", 1.0)
	if not breaks:
		cracks = mini(cracks + 1, CRACKS.size())
		_show_cracks(0.0)
		create_tween().tween_method(_show_cracks, 0.0, CRACKS[cracks - 1], CRACK_SECONDS)
		_play(CRACKING, point)
		return
	broken = true
	_material.set_shader_parameter(&"broken", true)
	var drift := point.normalized() if not point.is_zero_approx() else global_basis.inverse() * flow.normalized()
	_material.set_shader_parameter(&"flow", drift)
	_open(_target.hole)
	_shatter(_target.hole)
	if log:
		Events.report(&"wall_break", _target.merged({impact = to_global(point), style = Style.keys()[_style].to_lower(),
			pieces = piece_count, renderer = "gpu_voronoi"}))


## Fade between rounds. A quick pickup clears any remaining cracks before the first dot appears.
func fade(seconds := FADE_SECONDS) -> void:
	if _fading:
		_fading.kill()
	if seconds <= 0.0:
		_material.set_shader_parameter(&"strength", 0.0)
		return
	_fading = create_tween()
	_fading.tween_property(_material, ^"shader_parameter/strength", 0.0, seconds)


## Its cracks close and it is gone, unbroken.
func heal() -> void:
	var tween := create_tween()
	tween.tween_method(_show_cracks, CRACKS[cracks - 1] if cracks > 0 else 0.0, 0.0, HEAL_SECONDS)
	tween.tween_callback(queue_free)


func _show_cracks(reach: float) -> void:
	_material.set_shader_parameter(&"cracks", reach)


## Where the wall is: a point straight along [param look], its normal and how big a hole suits the distance.
static func aim(eye: Vector3, look: Vector3) -> Dictionary:
	var surface := App.reality.hit(eye, look)
	var at: Vector3 = surface.position if surface else eye + look * FALLBACK_DISTANCE
	var normal: Vector3 = surface.normal if surface else -look
	var distance := eye.distance_to(at)
	var hole := HOLE_SIZE * clampf(distance / FULL_SIZE_AT, 0.4, 1.0)
	return {at = at, normal = normal, distance = distance, found = not surface.is_empty(), hole = hole}


static func _surface_frame(target: Dictionary) -> Transform3D:
	var normal: Vector3 = target.normal
	var basis := Basis.looking_at(-normal, Vector3.UP if absf(normal.y) < 0.9 else Vector3.FORWARD)
	return Transform3D(basis, target.at + normal * 0.025)


func _exit_tree() -> void:
	if _cutting >= 0:
		_finish_cutting()


## Starts cutting the wall into its pieces, with the picture of it that the camera has now.
func _cut() -> void:
	if not _rim_points.is_empty():
		return
	_rim_points = _rim(_target.hole)
	_material.shader = SHARDS
	# Draw both transparent surfaces after the simulated room's filter, shards last.
	_impact.render_priority = 1
	_material.render_priority = 2
	# The simulated camera sees the game itself, including the dots and the menu.
	# Only a real camera supplies wall texture without duplicating those overlays.
	var frame: CameraFrame = null if App.reality is SimReality else App.reality.camera_frame()
	if frame:
		# Project the original picture at the final opening, which may be on the opposite
		# side of the wall from the first crack. One cut and one texture for all hits.
		var aspect := float(frame.image.get_width()) / frame.image.get_height()
		var scale_uv := Vector2(1.0 / aspect, -1.0) * (0.5 / tan(deg_to_rad(frame.fov_y) * 0.5))
		_material.set_shader_parameter(&"camera_from_world", Projection(frame.pose.affine_inverse()))
		_material.set_shader_parameter(&"uv_scale", scale_uv)
		_material.set_shader_parameter(&"has_picture", true)
		_material.set_shader_parameter(&"picture", ImageTexture.create_from_image(frame.image))
	_cutting = WorkerThreadPool.add_task(_cut_pieces.bind(_target.hole, _rim_points),
		true, "wall_pieces")


func _finish_cutting() -> void:
	WorkerThreadPool.wait_for_task_completion(_cutting)
	_cutting = -1


## The pieces, whole and unseen: the cracks run between them.
func _stand_pieces() -> void:
	_material.set_shader_parameter(&"gravity", global_basis.inverse() * Vector3(0, -2.6, 0))
	_material.set_shader_parameter(&"size", _target.hole)
	_shards = MeshInstance3D.new()
	_shards.name = "Shards"
	_shards.mesh = _pieces.commit()
	_shards.material_override = _material
	_shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shards.extra_cull_margin = 4.0
	add_child(_shards)


## The hole the pieces leave.
func _open(size: Vector2) -> void:
	_impact.shader = IMPACT
	_impact.set_shader_parameter(&"space", _style == Style.SPACE)
	var patch := MeshInstance3D.new()
	patch.name = "Impact"
	patch.mesh = _hole(size, _rim_points)
	patch.material_override = _impact
	patch.position = _shards.position + Vector3.FORWARD * 0.008
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch)


## A jagged outline: every other point pushed further in, so it has teeth.
static func _rim(size: Vector2) -> PackedVector2Array:
	var rim := PackedVector2Array()
	for i in RIM_POINTS:
		var a := TAU * (i + randf_range(-0.3, 0.3)) / RIM_POINTS
		var reach := randf_range(RIM_JAG.x, RIM_JAG.y) - (0.08 if i % 2 else 0.0)
		rim.append(Vector2(cos(a), sin(a)) * size * 0.47 * reach)
	return rim


## The dark patch behind the pieces, the rim's shape. Vertex colour runs 1 at the
## centre to 0 at the rim, for the shadow just inside the edge.
static func _hole(size: Vector2, rim: PackedVector2Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rim.size():
		for point: Vector2 in [Vector2.ZERO, rim[(i + 1) % rim.size()], rim[i]]:
			tool.set_color(Color.WHITE if point == Vector2.ZERO else Color.BLACK)
			tool.set_uv(point / size + Vector2.ONE * 0.5)
			tool.set_normal(Vector3.BACK)
			tool.add_vertex(Vector3(point.x, point.y, 0.0))
	return tool.commit()


## In a worker thread.
func _cut_pieces(size: Vector2, rim: PackedVector2Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var seeds: Array[Vector2] = []
	for y in 5:
		for x in 7:
			seeds.append((Vector2(x + rng.randf_range(0.15, 0.85), y + rng.randf_range(0.15, 0.85)) / Vector2(7, 5) - Vector2.ONE * 0.5) * size)
	_pieces.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pieces.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for seed_point in seeds:
		var polygon := rim.duplicate()
		for other in seeds:
			if other == seed_point: continue
			polygon = _clip(polygon, (other + seed_point) * 0.5, other - seed_point)
			if polygon.is_empty(): break
		if polygon.size() < 3: continue
		piece_count += 1
		var centre := Vector2.ZERO
		for p in polygon: centre += p
		centre /= polygon.size()
		var random := rng.randf()
		for i in polygon.size():
			var a := polygon[i]
			var b := polygon[(i + 1) % polygon.size()]
			_vertex(centre, 0, centre, random, 1, 1.0)
			_vertex(b, 0, centre, random, 0, 1.0)
			_vertex(a, 0, centre, random, 0, 1.0)
			for part in [[a, 0.0], [b, 0.0], [b, -0.045], [a, 0.0], [b, -0.045], [a, -0.045]]:
				_vertex(part[0], part[1], centre, random, 0.5, 0.42)


static func _clip(polygon: PackedVector2Array, midpoint: Vector2, normal: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var da := (a - midpoint).dot(normal)
		var db := (b - midpoint).dot(normal)
		if da <= 0: out.append(a)
		if (da <= 0) != (db <= 0): out.append(a.lerp(b, da / (da - db)))
	return out


func _vertex(point: Vector2, z: float, centre: Vector2, random: float, edge: float, shade: float) -> void:
	var p := Vector3(point.x, point.y, z)
	_pieces.set_custom(0, Color(centre.x, centre.y, 0, random))
	_pieces.set_color(Color(shade, shade, shade))
	_pieces.set_uv2(Vector2(edge, 0))
	_pieces.set_normal(Vector3.BACK)
	_pieces.add_vertex(p)


func _process(delta: float) -> void:
	if not broken:
		return
	_age += delta
	_material.set_shader_parameter(&"age", _age)
	_impact.set_shader_parameter(&"opacity", clampf((_stay_seconds + 0.5 - _age) / 0.5, 0, 1))
	if _age > _stay_seconds + 0.5: queue_free()


## Left and right channels at the hole's edges, dropping with the pieces.
func _shatter(size: Vector2) -> void:
	for side in 2:
		var player := _play(SHATTER[side], _shards.position + Vector3(size.x * (side - 0.5), 0.0, 0.0))
		var fall := create_tween().tween_property(player, ^"position:y", player.position.y - size.y * 0.5, player.stream.get_length())
		fall.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _play(stream: AudioStream, at: Vector3) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = &"SFX"
	player.unit_size = 4.0
	player.position = at
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()
	return player
