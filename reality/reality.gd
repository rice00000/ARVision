class_name Reality
extends Node3D
## The real world as the app sees it. Trials use only this API, so they run
## unchanged on a Quest ([PassthroughReality]) and in a simulated room
## ([SimReality]).
##
## Reality gives three things: a work plane to put stimuli on, how the real
## world is shown (a [View]: passthrough filter, dimming, focus) and camera
## frames for computer vision.
##
## The work plane is fixed in front of the child's seat ([method take_seat]).
## Moving it moves the rig, so the virtual world shifts as one against the real
## room and nothing on the plane has to be placed again.

## Whether the headset looks for the real table (room scan, live depth, the setup steps).
## OFF FOR NOW (Dec 2026); the code stays, unused, behind this one switch:
## * Quest refuses the room scan to a build it does not trust (ERROR_PACKAGE_UNTRUSTED), and nothing Meta
##   writes says that registering the app is enough to change that.
## * The scan has to be made again in every room; children should be able to play anywhere, without staff.
## * The live depth has taken laps, beds and floors for tables, and a wrong table is worse than none.
## The fixed plane needs none of this, and two flat hands put it at the real table's height.
## Turn it on once a registered build has read a scanned table on a real headset. On the PC, -- --read-tables
## does (tests/xrsim/).
static var reads_tables := OS.get_cmdline_user_args().has("--read-tables")

## Physics layer of real things: room-scan colliders, simulated furniture and objects.
const REALITY_LAYER := 2
## The fixed plane is this far in front of the seated eyes and below them, metres.
const REACH := 0.4
const BELOW_EYE := 0.4
## A table farther than this from the eyes is out of reach, metres.
const TABLE_REACH := 1.2
## [method hit] looks this far along a ray, metres.
const HIT_RANGE := 6.0

## The work surface is decided: the child has taken their seat, or a real table was found.
signal settled
## The world moved against the room: [param how] is &"seat", &"hands" or &"nudge".
signal plane_moved(how: StringName)
## A fresh table measurement is ready to place the activity again.
signal work_surface_reset

## How the real world is shown now. Change it with [method apply_view].
var view := View.new()
## Until true, [method work_surface] may still change; the session waits for [signal settled].
var is_settled := true
## Whether the discovery of a work surface is announced. Intro has its own setup prompts.
var announce_table := true

var _surfaces: Array[Surface] = []
var _pinned: Surface
## Play uses the fixed plane in front of [member seat], not a measured table.
var fixed_plane := false
## Where the child sits: the eyes, level, facing the plane.
var seat: Transform3D
## Flat hands or a grown-up have set the plane's height: it stays when the child sits again.
var height_set := false
var _focus := Vector3.ZERO
## Leisure rooms are separate from measured AR surfaces; training is paused.
var home_room: Node3D
var room_frame := Transform3D.IDENTITY
var room_size := Vector2(4.8, 4.8)
var room_walk_enabled := false
var room_walk_blocked := false
const LANDING_RADIUS := 0.32


func home_landing(origin: Vector3, direction: Vector3, reach: float) -> Vector3:
	if not room_walk_enabled or room_walk_blocked or direction.y >= -0.08:
		return Vector3.INF
	var distance := (room_frame.origin.y - origin.y) / direction.y
	if distance <= 0.0 or distance > reach:
		return Vector3.INF
	var at := origin + direction * distance
	var local := room_frame.affine_inverse() * at
	var half := room_size * 0.5 - Vector2.ONE * LANDING_RADIUS
	if absf(local.x) > half.x or absf(local.z) > half.y:
		return Vector3.INF
	var eye := App.head().global_position
	if Vector2(at.x - eye.x, at.z - eye.z).length() < 0.25:
		return Vector3.INF
	var shape := CylinderShape3D.new()
	shape.radius = LANDING_RADIUS
	shape.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = at + Vector3.UP * 0.9
	query.collision_mask = Pointer.MENU_LAYER
	query.collide_with_areas = true
	query.collide_with_bodies = false
	return at if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty() else Vector3.INF


func move_home_view(at: Vector3) -> void:
	var offset := App.head().global_position - at
	offset.y = 0.0
	room_frame.origin += offset
	home_room.global_transform = room_frame
	Events.room_repositioned.emit()


func show_home_room(scene: PackedScene) -> void:
	if home_room:
		home_room.free()
		home_room = null
	if scene:
		home_room = scene.instantiate()
		add_child(home_room)
		home_room.global_transform = room_frame
		room_size = home_room.get_meta(&"size")
	_home_visibility_changed()


func _home_visibility_changed() -> void:
	pass


## &"passthrough" or &"sim", for the log.
func kind() -> String:
	return ""


## Measured surfaces available for placement, nearest first; none on the fixed plane.
func surfaces(surface_kind: StringName) -> Array[Surface]:
	var found: Array[Surface] = []
	if fixed_plane:
		return found
	var eye := App.head().global_position
	found.assign(_surfaces.filter(func(surface: Surface) -> bool: return surface.kind == surface_kind))
	found.sort_custom(func(a: Surface, b: Surface) -> bool:
		return a.transform.origin.distance_to(eye) < b.transform.origin.distance_to(eye))
	return found


## Where tabletop stimuli go: the fixed plane, else the nearest measured table in
## reach, else a virtual patch in front of the child.
func work_surface() -> Surface:
	if _pinned:
		return _pinned
	var eye := App.head().global_position
	for table in surfaces(&"table"):
		if table.transform.origin.distance_to(eye) < TABLE_REACH:
			return table
	return patch()


## Level placement frame at the eyes: the seat, whichever way the child looks now.
func placement_frame() -> Transform3D:
	return seat if fixed_plane else _live_frame()


func _live_frame() -> Transform3D:
	var eye := App.head().global_transform
	return Transform3D(Basis(Vector3.UP, eye.basis.get_euler().y), eye.origin)


func in_front(distance: float, below := 0.0) -> Transform3D:
	return placement_frame().translated_local(Vector3(0, -below, -distance))


## In front of the seat, resting on the chosen work plane.
func on_work_plane(distance: float) -> Transform3D:
	var frame := in_front(distance)
	frame.origin.y = work_surface().transform.origin.y
	return frame


## Eye-height frame facing the work surface for boards that scale to the child's reach.
func facing_surface(surface: Surface) -> Transform3D:
	var frame := placement_frame()
	var toward := surface.transform.origin - frame.origin
	toward.y = 0.0
	if not toward.is_zero_approx():
		frame.basis = Basis.looking_at(toward.normalized())
	return frame


func patch() -> Surface:
	return Surface.new(&"table", in_front(REACH, BELOW_EYE), Vector2(0.8, 0.5))


## No real thing inside a ball of [param radius] resting on [param point]: room
## for something virtual of that size, e.g. a toy on the table between real objects.
func is_free(point: Vector3, radius: float) -> bool:
	if fixed_plane:
		return true
	var ball := SphereShape3D.new()
	ball.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * (radius + 0.005))
	query.collision_mask = REALITY_LAYER
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## The first real thing along the ray from [param from]: {position, normal}, the
## normal facing [param from]. Empty when nothing real is known there.
func hit(from: Vector3, direction: Vector3) -> Dictionary:
	return {} if fixed_plane else _room_hit(from, direction)


func _room_hit(from: Vector3, direction: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * HIT_RANGE, REALITY_LAYER)
	var found := get_world_3d().direct_space_state.intersect_ray(query)
	return {position = found.position, normal = found.normal} if found else {}


## A calibration ray hit, including whether the point can be used as a tabletop.
func table_hit(from: Vector3, direction: Vector3) -> Dictionary:
	var result := hit(from, direction)
	if result.is_empty():
		return result
	var at: Vector3 = result.position
	var eye_y := App.head().global_position.y
	var drop := eye_y - at.y
	result.usable = drop > 0.2 and drop < 0.9 and (result.normal.y > 0.8 or _flat_top(at, eye_y))
	return result


func _flat_top(at: Vector3, eye_y: float) -> bool:
	var heights: Array[float] = []
	for offset: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var found := hit(at + Vector3.UP * 0.1 + offset * 0.08, Vector3.DOWN)
		if found.is_empty() or found.normal.y < 0.95:
			return false
		heights.append(found.position.y)
	var drop := eye_y - heights[0]
	return drop >= 0.25 and drop <= 0.8 and heights.max() - heights.min() <= 0.015


func add_surface(surface: Surface) -> void:
	_surfaces.append(surface)


func is_measured(surface: Surface) -> bool:
	return surface in _surfaces


func remove_surface(surface: Surface) -> void:
	_surfaces.erase(surface)
	if _pinned == surface:
		_pinned = null


func select_table(surface: Surface) -> void:
	if not is_measured(surface):
		add_surface(surface)
	_pinned = surface
	_settle()


func pin_work_surface() -> Surface:
	_pinned = work_surface()
	_settle()
	return _pinned


## A new visit: waits until whoever wears the headset has settled, and gives them their seat.
func find_seat() -> void:
	take_seat()


## The child sits here, facing this way: the plane goes in front of the eyes and stays there.
func take_seat() -> void:
	seat = _live_frame()
	fixed_plane = true
	height_set = false
	_pinned = patch()
	_report_plane(&"seat")
	_settle()


## The child sits somewhere else now (recentred, put the headset back on): the world comes to them.
## A plane whose height was set keeps it; otherwise it goes back to the usual one under the eyes.
func sit_again() -> void:
	var eye := _live_frame()
	var before := seat
	if height_set:
		before.origin.y = eye.origin.y
	App.rig.global_transform = before * eye.affine_inverse() * App.rig.global_transform
	_world_moved(&"seat")


## Puts the plane at [param height], the real table's top.
func align_plane(height: float) -> void:
	_raise_plane(height - work_surface().transform.origin.y)
	_world_moved(&"hands")


## Raises the plane [param by] metres against the room (negative: lowers it).
func nudge_plane(by: float) -> void:
	_raise_plane(by)
	_world_moved(&"nudge")


## The world goes up by [param by]: the child and their hands come down in it.
func _raise_plane(by: float) -> void:
	height_set = true
	App.rig.global_position.y -= by


func _world_moved(how: StringName) -> void:
	seat.origin.y = App.head().global_position.y
	_report_plane(how)
	Events.tracking_recentered.emit()
	plane_moved.emit(how)


func _report_plane(how: StringName) -> void:
	note(&"work_plane", {how = how, below_eye = snappedf(plane_below_eye(), 0.001), height_set = height_set})


## Logs a step of finding where to play, and prints it as one JSON line (adb logcat, tools/xrsim.py).
static func note(what: StringName, data: Dictionary = {}) -> void:
	print("ARVision ", JSON.stringify(Log.plain({what = what, data = data})))
	Events.report(what, data)


## How far the plane is below the seated eyes, metres.
func plane_below_eye() -> float:
	return seat.origin.y - work_surface().transform.origin.y


## A fresh calibration releases the previous visit's placement.
func begin_table_setup() -> void:
	_pinned = null
	fixed_plane = false


func _settle() -> void:
	if is_settled:
		return
	is_settled = true
	settled.emit()


## Shows the real world through [param new_view] from now on.
func apply_view(new_view: View) -> void:
	view = new_view
	_apply()
	Events.view_changed.emit(view.to_log())


## Dimming spares the region around [param point] (radius from the view).
func focus_on(point: Vector3) -> void:
	_focus = point
	_apply()


## The latest camera image of the real world, for CV. Null when there is none.
func camera_frame() -> CameraFrame:
	return null


## Push [member view] and the focus to the platform.
func _apply() -> void:
	pass
