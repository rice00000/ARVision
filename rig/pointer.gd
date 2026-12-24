class_name Pointer
extends Node3D
## One tracked hand's pointing ray and fingertip, turned into [Events]: every
## button, [signal Events.selected] on a pinch (the OpenXR action
## trigger_click), [signal Events.touched] when the moving fingertip enters a
## [Target], [signal Events.sweeping] and [signal Events.swept] as it sweeps,
## [signal Events.help_requested] when the hand is raised, and tracking
## changes. A resting hand touches nothing: a toy that appears under
## it, or hops into it, was not reached for. In blocks without the ray
## ([member Block.ray]) a pinch or a closed hand on a Target takes it, like a touch.
##
## The ray only hits Targets (physics layer "targets"): real surfaces never block
## it, so pointing works the same over passthrough and in the simulated room.

const TARGET_LAYER := 1
## Modal panels and their furniture; these own input while a menu is open.
const MENU_LAYER := 4
## In-world UI (setup, level choices, replay), excluded by modal panels.
const UI_LAYER := 16
## Side menus yield to world targets during play and own their own layer while open.
const SIDE_MENU_LAYER := 32
## Radius of the fingertip's contact area, metres.
const TIP_RADIUS := 0.02
## How close the fingertip must be to a Target to grab it, metres.
const GRAB_RADIUS := 0.07
## A hand rising or falling more steeply than this (the sine of 50 degrees) is not sweeping.
const VERTICAL := 0.77

@export var length := 4.0
## How far in front of the hand's aim point the fingertip sits.
@export var tip_reach := 0.05
## The fingertip rests once it has stayed within [member rest_radius] metres
## for [member rest_seconds].
@export var rest_radius := 0.015
@export var rest_seconds := 0.3
## A hand held [member raise_height] metres above the eyes for
## [member raise_seconds] asks for help, like a raised hand in class. It asks
## again only after coming down. Raised in front, it stays in the cameras' view.
@export var raise_height := 0.1
@export var raise_seconds := 0.4
## A sweep: the hand going faster than [member sweep_speed] at least
## [member sweep_distance] sideways, toward or away. It sets off where the hand
## was last slower, or moving mostly up or down (a hand raised for help sweeps
## nothing; one lifted on its way sweeps from where it levels out), or where it
## turned back [member sweep_return] metres from its farthest point. Every tick it goes on, [signal Events.sweeping] says how far
## it has got, so a trial can answer the moment the hand goes the right way.
## Once the hand has been slower again for [member sweep_stop_seconds] (a turn
## is quicker), [signal Events.swept] says it is done. No pinch is involved: hand
## tracking drops a pinch as the hand moves. A step too long for a hand in one
## tick is tracking finding the hand again, never a sweep, and a pause drops one
## in progress.
## Lowered from 0.3 to 0.2 with Megan's OK (Oct 31): a seated child's slow, careful sweep peaks near 0.35 m/s
## and any tracking jitter took it under 0.3 (by simulation, see entry/DEV_NOTES.md); a resting or slowly
## drifting hand still makes no sweep at 0.2, and Wei's 0.15 m/s "creep" test still holds.
@export var sweep_speed := 0.2
@export var sweep_distance := 0.12
@export var sweep_return := 0.06
@export var sweep_stop_seconds := 0.4
@export var sweep_jump := 0.08
## Seconds the speed is smoothed over.
@export var sweep_smoothing := 0.05

## &"left" or &"right".
var side: StringName
## The Target the ray points at now, or null.
var aimed: Target
## An interaction can occupy this hand while its pose continues to update.
var ui_available := true

@onready var _controller := get_parent() as XRController3D
var _finger: Area3D
var _marker: MeshInstance3D
var _beam := MeshInstance3D.new()
var _dot := MeshInstance3D.new()
var _landing_ring := MeshInstance3D.new()
var _ray_material := StandardMaterial3D.new()
var _hit_at := Vector3.ZERO
var _side_menu_pinch := false
var _side_menu_target: Target
var _last_tip := Vector3.INF
var _tip_moved := false
## Where the fingertip last moved to, and for how long it has stayed near it.
var _rest_at := Vector3.INF
var _rest_for := 0.0
var _raised_for := 0.0
var _asked := false
var _last_position := Vector3.INF
var _velocity := Vector3.ZERO
## Seconds of this hand's clock (pauses do not count).
var _clock := 0.0
## The sweep in progress: where it set off and when, its farthest point and when.
var _from := Vector3.ZERO
var _from_at := 0.0
var _far := Vector3.ZERO
var _far_at := 0.0
## The hand has swept and not stopped since; how long it has been slow.
var _swept := false
var _slow_for := 0.0


func _ready() -> void:
	side = &"left" if _controller.name == &"LeftHand" else &"right"
	_controller.button_pressed.connect(_on_button.bind(true))
	_controller.button_released.connect(_on_button.bind(false))
	_controller.tracking_changed.connect(func(tracked: bool) -> void: Events.hand_tracking.emit(side, tracked))
	_build()


func _process(_delta: float) -> void:
	_finger.collision_mask = 0 if App.menu_active() or _side_menu_pinch else TARGET_LAYER
	_set_aim(cast() if ui_available and tracked() else null)
	_marker.visible = App.xr == null and tracked()
	_draw_ui_ray()


func _set_aim(target: Target) -> void:
	if is_instance_valid(aimed) and aimed is UITarget and aimed != target:
		aimed.focus(side, false)
	aimed = target
	if aimed is UITarget:
		aimed.focus(side, true)


func _exit_tree() -> void:
	if is_instance_valid(aimed) and aimed is UITarget:
		aimed.focus(side, false)


func _draw_ui_ray() -> void:
	var on_ui := aimed is UITarget or (aimed != null and aimed.collision_layer == SIDE_MENU_LAYER)
	var show := on_ui or App.menu_active()
	if not show:
		for target: UITarget in get_tree().get_nodes_in_group(UITarget.GROUP):
			if target.show_ray and target.is_visible_in_tree() and target.collision_layer != 0:
				show = true
				break
	show = show and ui_available and tracked() and (App.xr != null or side == &"right")
	_beam.visible = show
	_dot.visible = show and on_ui
	_landing_ring.visible = false
	if not show: return
	var from := global_position
	var direction := -global_basis.z
	var distance := minf(length, 1.0)
	var landing := App.reality.home_landing(from, direction, length) if aimed == null and App.reality else Vector3.INF
	if on_ui:
		distance = from.distance_to(_hit_at)
	elif landing.is_finite():
		distance = from.distance_to(landing)
		_landing_ring.global_transform = Transform3D(Basis.IDENTITY, landing + Vector3.UP * 0.044)
		_landing_ring.visible = true
	var end := from + direction * distance
	if App.xr == null:
		from = App.head().global_transform * Vector3(0.22, -0.3, -0.2)
		distance = from.distance_to(end)
		direction = (end - from).normalized()
	_ray_material.albedo_color = Color(1.0, 0.9, 0.45) if on_ui or landing.is_finite() else Color(0.75, 0.85, 1.0)
	var across := direction.cross(Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT).normalized()
	_beam.global_transform = Transform3D(Basis(across, direction * distance, across.cross(direction)), from + direction * distance * 0.5)
	_dot.global_position = end


## The ray points: while a menu is open, and in blocks that use it.
func ray_on() -> bool:
	if App.menu_active():
		return true
	return App.session == null or App.session.block == null or App.session.block.ray


func _physics_process(delta: float) -> void:
	_finger.monitoring = tracked()
	var fingertip := tip()
	_tip_moved = _last_tip.is_finite() and not fingertip.is_equal_approx(_last_tip)
	_last_tip = fingertip
	_finger.global_position = fingertip
	if tip().distance_to(_rest_at) > rest_radius:
		_rest_at = tip()
		_rest_for = 0.0
	else:
		_rest_for += delta
	var up := not _side_menu_pinch and _controller.get_has_tracking_data() and global_position.y > App.head().global_position.y + raise_height
	_raised_for = _raised_for + delta if up else 0.0
	_asked = _asked and up
	if _raised_for >= raise_seconds and not _asked:
		_asked = true
		Events.help_requested.emit()
	_track_sweep(delta)


func _track_sweep(delta: float) -> void:
	var here := global_position
	var step := here - _last_position
	_last_position = here
	if get_tree().paused or _side_menu_pinch or not _controller.get_has_tracking_data() or step.length() > sweep_jump:
		_velocity = Vector3.ZERO
		_set_off(here, _clock)
		return
	_clock += delta
	_velocity = _velocity.lerp(step / delta, minf(1.0, delta / sweep_smoothing))
	if _velocity.length() < sweep_speed:
		_set_off(here, _clock)
		_slow_for += delta
		if _swept and _slow_for >= sweep_stop_seconds:
			_swept = false
			Events.swept.emit(side)
		return
	_slow_for = 0.0
	if absf(_velocity.y) > _velocity.length() * VERTICAL:
		_set_off(here, _clock)
		return
	if here.distance_to(_from) > _far.distance_to(_from):
		_far = here
		_far_at = _clock
	elif here.distance_to(_far) > sweep_return:
		_set_off(_far, _far_at)
	var way := here - _from
	if Vector2(way.x, way.z).length() >= sweep_distance:
		_swept = true
		Events.sweeping.emit(side, _from, here, _clock - _from_at)


## A sweep sets off from [param at], at [param time] of this hand's clock.
func _set_off(at: Vector3, time: float) -> void:
	_from = at
	_from_at = time
	_far = at
	_far_at = time


## The fingertip has not moved for [member rest_seconds].
func resting() -> bool:
	return _rest_for >= rest_seconds


## The Target under the ray, or null.
func cast() -> Target:
	var modal := App.menu_layer()
	var world_layer := UI_LAYER | MENU_LAYER | (TARGET_LAYER if ray_on() else 0)
	var query := PhysicsRayQueryParameters3D.create(global_position,
		global_position - global_basis.z * length, modal if modal != 0 else world_layer | SIDE_MENU_LAYER)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.hit_from_inside = modal == SIDE_MENU_LAYER
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	if modal == 0 and hit and hit.collider.collision_layer == SIDE_MENU_LAYER:
		var side_hit := hit
		query.collision_mask = world_layer
		hit = space.intersect_ray(query)
		# Check reach even in ray-off rounds. Hand grabs have priority over the side menu.
		if not hit and _nearest_target(grip().origin) == null:
			hit = side_hit
	if hit: _hit_at = hit.position
	return hit.collider as Target if hit else null


## Where the fingertip is.
func tip() -> Vector3:
	var hand := App.rig.tracked_hand(side)
	if hand.has_joints():
		return hand.fingertip()
	return global_position - global_basis.z * tip_reach


## The pinch between thumb and index, oriented with the palm. Desktop uses its synthetic tip.
func grip() -> Transform3D:
	var hand := App.rig.tracked_hand(side)
	if hand.has_joints():
		return hand.pinch()
	return Transform3D(global_basis, tip())


## The palm surface. As with fingertip input, the synthetic hand supplies a pose
## on desktop. A missing XR palm cannot be inferred from the aiming ray.
func palm() -> Transform3D:
	if _uses_tracked_joints():
		return App.rig.tracked_hand(side).palm()
	if not tracked(): return TrackedHand.UNTRACKED
	var axes := global_basis
	return Transform3D(Basis(axes.x, axes.z, -axes.y), global_position)


func hand_closed() -> bool:
	return _controller.is_button_pressed(&"trigger_click") or _controller.is_button_pressed(&"grip_click")


func tracked() -> bool:
	return App.rig.tracked_hand(side).has_joints() if _uses_tracked_joints() else _controller.get_has_tracking_data()


func _uses_tracked_joints() -> bool:
	return App.xr != null or (App.sim_input != null and App.sim_input.uses_tracked_joints())


func _on_button(action: String, pressed: bool) -> void:
	Events.raw_hand_button.emit(side, StringName(action), pressed)
	if action == "trigger_click" and not pressed and _side_menu_pinch:
		var held := _side_menu_target
		_side_menu_target = null
		_side_menu_pinch = false
		if is_instance_valid(held):
			Events.side_menu_pinch.emit(side, held, false)
		return
	if not ui_available: return
	var active := pressed and tracked()
	var target := _pinch_target() if active and action == "trigger_click" else null
	if action == "trigger_click":
		_side_menu_pinch = target != null and target.collision_layer == SIDE_MENU_LAYER
		if _side_menu_pinch:
			_side_menu_target = target
			Events.side_menu_pinch.emit(side, target, true)
			return
	if active and action == "trigger_click" and target == null and App.reality:
		var landing := App.reality.home_landing(global_position, -global_basis.z, length)
		if landing.is_finite():
			App.reality.move_home_view(landing)
			return
	var on_ui := target is UITarget
	# A menu opener must pause play before the raw pinch reaches gameplay.
	if not on_ui:
		Events.button.emit(side, StringName(action), pressed)
	if not active:
		return
	if action == "trigger_click" and (on_ui or ray_on()):
		_set_aim(target)
		if on_ui:
			target.confirm()
		Events.selected.emit(side, target, global_position, -global_basis.z)
		if on_ui:
			Events.button.emit(side, StringName(action), pressed)
	elif not ray_on() and action in ["trigger_click", "grip_click"]:
		_grab()


func _pinch_target() -> Target:
	var target := cast()
	if target != null or App.menu_layer() == MENU_LAYER:
		return target
	var at := grip().origin
	var near := _nearest_target(at, SIDE_MENU_LAYER, TIP_RADIUS)
	if near != null and near.near_pinch and (App.menu_active() or _nearest_target(at) == null):
		return near
	return null


## Takes the Target nearest the fingertip, if one is within [constant GRAB_RADIUS].
func _grab() -> void:
	if App.menu_active():
		return
	var near := _nearest_target(tip())
	if near:
		Events.touched.emit(side, near)


func _nearest_target(at: Vector3, layer := TARGET_LAYER, radius := GRAB_RADIUS) -> Target:
	var ball := SphereShape3D.new()
	ball.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, at)
	query.collision_mask = layer
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var near: Target
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 8):
		var target := hit.collider as Target
		if target and (near == null or target.global_position.distance_to(at) < near.global_position.distance_to(at)):
			near = target
	return near


func _build() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.45)
	var finger := Area3D.new()
	finger.name = "Tip"
	finger.position = Vector3(0, 0, -tip_reach)
	finger.collision_layer = 0
	finger.collision_mask = TARGET_LAYER
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	(shape.shape as SphereShape3D).radius = TIP_RADIUS
	finger.add_child(shape)
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	(ball.mesh as SphereMesh).radius = 0.012
	(ball.mesh as SphereMesh).height = 0.024
	(ball.mesh as SphereMesh).material = material
	finger.add_child(ball)
	_finger = finger
	_marker = ball
	finger.area_entered.connect(func(area: Area3D) -> void:
		if area is Target and not _side_menu_pinch and _tip_moved and not resting():
			Events.touched.emit(side, area))
	add_child(finger)
	_ray_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ray_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ray_material.render_priority = 100
	_ray_material.no_depth_test = true
	var line := CylinderMesh.new()
	line.top_radius = 0.0015
	line.bottom_radius = 0.0015
	line.height = 1.0
	line.radial_segments = 6
	_beam.name = "UIRay"
	_beam.mesh = line
	_beam.material_override = _ray_material
	_beam.visible = false
	add_child(_beam)
	var dot := SphereMesh.new()
	dot.radius = 0.006
	dot.height = 0.012
	_dot.name = "UICursor"
	_dot.mesh = dot
	_dot.material_override = _ray_material
	_dot.visible = false
	add_child(_dot)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.135
	ring.outer_radius = 0.175
	ring.rings = 16
	ring.ring_segments = 6
	_landing_ring.mesh = ring
	_landing_ring.material_override = _ray_material
	_landing_ring.visible = false
	add_child(_landing_ring)
