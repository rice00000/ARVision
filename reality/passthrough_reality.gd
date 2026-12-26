class_name PassthroughReality
extends Reality
## Reality on a Quest: the passthrough image behind the app, the seat of whoever
## wears the headset, Meta's passthrough filters for the View, and passthrough
## camera frames for CV. Needs a headset; desktop and tests use SimReality.
##
## Reading real tables is OFF ([member Reality.reads_tables] says why). While it is
## on, surfaces come from the Meta room scan or else the live depth ([DepthSensor]).
## The app never opens Space Setup itself. Each step is logged ("room_..." and
## "depth..." events, also printed to logcat).
##
## Meta's extensions are engine singletons: call them by name
## (OpenXRFbPassthroughExtension.set_...). A variable typed with that name
## breaks debug builds ("Internal script error! Opcode: 28").

const SceneAnchor := preload("res://reality/scene_anchor.tscn")
const DimShader := preload("res://reality/dim_sphere.gdshader")
const SCENE_PERMISSION := "com.oculus.permission.USE_SCENE"

var _black_white := Gradient.new()
var _dim := ShaderMaterial.new()
var _sphere := MeshInstance3D.new()
var _camera: QuestCamera
## Someone has just put the headset on or recentred: once they hold still, they get their seat.
var _seating := true
var _stillness := Stillness.new()
## They asked for the world to come to them, however little they moved.
var _recentred := false
var _scan: OpenXRFbSceneManager
var _hands := FlatHands.new()
var _hands_asked := false
var _depth := DepthSensor.new()
var _finder := TableFinder.new()
## The table found without the room scan (depth or hands); null while none.
var _table: Surface
var _rescan_after := 0
var _search_timer := Timer.new()


func kind() -> String:
	return "passthrough"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	is_settled = false
	get_viewport().transparent_bg = true
	var environment := get_world_3d().environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	App.xr.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
	_black_white.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	_black_white.offsets = PackedFloat32Array([0.0, 0.5])
	_black_white.colors = PackedColorArray([Color.BLACK, Color.WHITE])
	_dim.shader = DimShader
	var mesh := SphereMesh.new()
	mesh.radius = 30.0
	mesh.height = 60.0
	mesh.flip_faces = true
	_sphere.mesh = mesh
	_sphere.material_override = _dim
	_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	App.rig.head.add_child(_sphere)
	App.rig.add_child(_depth)
	for side in [&"left", &"right"]:
		App.rig.tracked_hand(side).reveal_real_hand()
	_apply()
	if reads_tables:
		_read_tables()
	else:
		_start_camera()
		App.xr.pose_recentered.connect(func() -> void:
			_recentred = true
			_seat_again())
		App.xr.user_presence_changed.connect(func(worn: bool) -> void:
			if worn:
				_seat_again()
				Events.headset_worn.emit()
			else:
				Events.headset_off.emit())


# -- the seat ------------------------------------------------------------------

## Closer than this to the seat, the child still sits there: nothing moves.
const SAME_SEAT := 0.12
const SAME_HEADING := deg_to_rad(20.0)


func find_seat() -> void:
	is_settled = false
	fixed_plane = false
	_seat_again()
	await settled


func _seat_again() -> void:
	_seating = true
	_stillness.restart()


## The first time the wearer holds still, that is the seat; later the world comes to where they sit now.
func _watch_the_wearer(delta: float) -> void:
	if App.xr.is_user_presence_supported() and not App.xr.is_user_present():
		_stillness.restart()
		return
	var here := _live_frame()
	if not _stillness.watch(delta, here):
		return
	_seating = false
	if not fixed_plane:
		take_seat()
	elif _recentred or Stillness.apart(here, seat) > SAME_SEAT or Stillness.turned(here, seat) > SAME_HEADING:
		sit_again()
	_recentred = false


# -- the real table (off: Reality.reads_tables) ----------------------------------

func _read_tables() -> void:
	set_process(false)
	_scan = OpenXRFbSceneManager.new()
	_scan.default_scene = SceneAnchor
	_scan.scene_setup_method = &"setup_scene"
	_scan.auto_create = not OS.has_feature("android") or OS.request_permission(SCENE_PERMISSION)
	_scan.openxr_fb_scene_data_missing.connect(note.bind(&"room_missing", {}))
	App.rig.add_child(_scan)
	if _scan.auto_create:
		_start_camera()
	else:
		get_tree().on_request_permissions_result.connect(_on_scene_permission)
	_search_timer.one_shot = true
	_search_timer.timeout.connect(_table_search_timeout)
	add_child(_search_timer)
	get_tree().create_timer(ROOM_READY_AFTER).timeout.connect(_room_ready)


func _on_scene_permission(permission: String, granted: bool) -> void:
	if permission != SCENE_PERMISSION:
		return
	get_tree().on_request_permissions_result.disconnect(_on_scene_permission)
	if granted:
		_scan.auto_create = true
		_scan.create_scene_anchors()
	_start_camera()


func _start_camera() -> void:
	_camera = QuestCamera.new()
	add_child(_camera)


## Seconds after start at which the room is summed up ("room_ready").
const ROOM_READY_AFTER := 4.0
## When neither the scan nor the depth gives a table, the child is asked to put
## both hands flat on it ([FlatHands]). Only after asking, and when the depth sees
## the place, only where it sees a surface at hand height (around the hands, which
## the depth leaves out): hands held level in the air are no table.
const HAND_TABLE_SIZE := Vector2(1.0, 0.6)
## Seconds after "room_ready" without a table before the child is asked for the hands.
const ASK_HANDS_AFTER := 6.0
## Seconds after asking for the hands before play starts on the virtual patch;
## a table found later still takes the toys from the next round.
const GIVE_UP_AFTER := 10.0
## The depth looks this far around the hands for the table top, metres.
const HAND_TABLE_RADIUS := 0.35
## Points on the table top around the hands it must see, when it sees the place at all.
const HAND_TABLE_POINTS := 12
## Let the runtime update its poses before accepting a new table measurement.
const RECENTER_SETTLE_MS := 500


func _physics_process(delta: float) -> void:
	if not _hands_asked or _table or _pinned or is_measured(work_surface()):
		return
	if not _hands.watch(delta):
		return
	var top := _hands.top
	if _depth.grid:
		var seen := _depth.grid.around(top, HAND_TABLE_RADIUS)
		if seen.y >= HAND_TABLE_POINTS and seen.x < HAND_TABLE_POINTS:
			note(&"room_hands_in_air", {at = top, on_level = seen.x, around = seen.y})
			return
	var ahead := -App.head().global_basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	_finder.hold(top + ahead * 0.15, HAND_TABLE_SIZE, ahead)
	_set_table(&"room_hand_table")


## The real thing along a ray: the room scan's colliders first, else the live depth.
func _room_hit(from: Vector3, direction: Vector3) -> Dictionary:
	var found := super(from, direction)
	return found if found else _depth.hit(from, direction)


func _rescan_table() -> void:
	if fixed_plane:
		return
	_rescan_after = Time.get_ticks_msec() + RECENTER_SETTLE_MS
	_depth.invalidate()
	_finder.reset()
	set_process(true)
	note(&"room_table_rescan")


func _process(delta: float) -> void:
	# A game paused at the cauldron waits for a pinch there: from another chair the child might not reach it.
	if get_tree().paused and App.pause_reasons() != [&"cauldron"]:
		return
	if not reads_tables:
		if _seating:
			_watch_the_wearer(delta)
		return
	if not _rescan_ready():
		return
	var eye := App.head().global_position
	for surface in surfaces(&"table"):
		var anchor := surface.anchor as XRAnchor3D
		if anchor and anchor.get_has_tracking_data() and eye.distance_to(surface.transform.origin) < TABLE_REACH:
			_table = null
			_finish_rescan(surface)
			return


func _rescan_ready() -> bool:
	return can_process() and Time.get_ticks_msec() >= _rescan_after


func _finish_rescan(surface: Surface) -> void:
	var was_settled := is_settled
	for old in surfaces(&"table"):
		if not old.anchor and old != surface:
			remove_surface(old)
	_rescan_after = 0
	set_process(false)
	note(&"room_table_rescanned", {centre = surface.transform.origin, forward = -surface.transform.basis.z, size = surface.size})
	select_table(surface)
	if was_settled:
		work_surface_reset.emit()


## Every depth look: finds the table, or checks the one found ([TableFinder]).
func _look_for_table() -> void:
	if fixed_plane or (_rescan_after != 0 and not _rescan_ready()):
		return
	if _rescan_after == 0 and work_surface().anchor:
		return
	match _finder.look(_depth.grid, App.head().global_transform, _rescan_after != 0):
		&"found":
			_set_table(&"room_depth_table")
		&"lost":
			note(&"room_table_lost", {centre = _table.transform.origin})
			remove_surface(_table)
			_table = null
	if not _table:
		note(&"depth_table", {support = _finder.support})


## The first table found without the room scan (hands or depth).
func _set_table(how: StringName) -> void:
	var found := _finder.table
	_table = Surface.new(&"table", Transform3D(Basis.looking_at(found.forward), found.centre), found.size)
	add_surface(_table)
	if _rescan_after != 0:
		_finish_rescan(_table)
		return
	if announce_table:
		Events.say("Got it. That's your table.")
	note(how, {centre = found.centre, size = found.size})
	_settle()


func _room_ready() -> void:
	var surface := work_surface()
	App.xr.pose_recentered.connect(_rescan_table)
	_depth.refreshed.connect(_look_for_table)
	if not fixed_plane:
		_depth.start()
	_wait_for_table()
	note(&"room_ready", {head = App.head().global_position, surfaces = _surfaces.size(),
		camera = {feeds = CameraServer.get_feed_count(), frame = camera_frame() != null},
		work_surface = {kind = surface.kind, scanned = surface in _surfaces, centre = surface.transform.origin,
			normal = surface.transform.basis.y, size = surface.size}})


func _wait_for_table() -> void:
	if is_measured(work_surface()):
		_settle()
	elif not is_settled:
		_search_timer.start(ASK_HANDS_AFTER)


func _table_search_timeout() -> void:
	if is_settled:
		return
	if _hands_asked or is_measured(work_surface()):
		_settle()
	else:
		_hands_asked = true
		Events.say("Put both hands flat on the table for a moment.")
		_search_timer.start(GIVE_UP_AFTER)


func take_seat() -> void:
	_search_timer.stop()
	_depth.stop()
	_hands_asked = false
	_rescan_after = 0
	if reads_tables:
		set_process(false)
	super()


func begin_table_setup() -> void:
	var resuming := fixed_plane
	super()
	if resuming:
		for table in surfaces(&"table"):
			if not table.anchor:
				remove_surface(table)
		_table = null
		_finder.reset()
		is_settled = false
		if _depth.refreshed.is_connected(_look_for_table):
			_depth.start()
			_wait_for_table()


func camera_frame() -> CameraFrame:
	return _camera.frame() if _camera else null


func _apply() -> void:
	if view.black_and_white:
		OpenXRFbPassthroughExtension.set_color_map(_black_white)
	elif view.is_graded():
		OpenXRFbPassthroughExtension.set_brightness_contrast_saturation(view.brightness, view.contrast, view.saturation)
	else:
		OpenXRFbPassthroughExtension.set_passthrough_filter(OpenXRFbPassthroughExtension.PASSTHROUGH_FILTER_DISABLED)
	OpenXRFbPassthroughExtension.set_edge_color(view.edges)
	_sphere.visible = view.dim > 0.0 # a full-view transparent pass costs frame time on a Quest
	_dim.set_shader_parameter(&"dim", view.dim)
	_dim.set_shader_parameter(&"focus", Vector4(_focus.x, _focus.y, _focus.z, view.focus_radius))
