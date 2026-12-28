class_name Main
extends Node3D
## Boots the app. Picks the Reality: the Quest's passthrough, or the simulated
## room when the headset has no passthrough, there is no headset, or
## `-- --sim` is given. Without XR it creates the synthetic hands (SimInput)
## and lets the mouse drive them (DesktopDriver).
##
## One activity scene at a time; the room, rig and modules stay across switches.

const SCENES := {
	&"research": {title = "Research", path = "res://scenes/research.tscn"},
	&"intro": {title = "Intro", path = "res://scenes/intro.tscn"},
	&"find_object": {title = "Find the object", path = "res://scenes/find_object.tscn"},
	# On its own it has no cauldron (Megan, Nov 18): it is reached through the Intro.
	&"first_visit": {title = "First visit (Onion)", path = "res://scenes/first_visit.tscn"},
	&"global_motion": {title = "Global motion", path = "res://scenes/global_motion.tscn"},
	&"turn_to_fit": {title = "Turn to fit (real cup)", path = "res://scenes/turn_to_fit.tscn"},
}

@export var sim_room: PackedScene
@export_enum("intro", "find_object", "global_motion") var initial_scene: String = "intro"
@export var plan: SessionPlan
@export var autostart := true

var current_scene: StringName
var switching := false
var progress := TaskProgress.new()
var _scene: Node
var _fade := StandardMaterial3D.new()
var _cover := MeshInstance3D.new()


func _enter_tree() -> void:
	App.main = self
	App.session = null
	App.world = null
	ItemDef.warm_up()


func _ready() -> void:
	add_child(progress)
	App.stage = $Stage
	var reality: Reality
	if App.has_passthrough() and not "--sim" in OS.get_cmdline_user_args():
		reality = PassthroughReality.new()
	else:
		reality = SimReality.new()
		reality.room = sim_room
	reality.name = "Reality"
	App.reality = reality
	reality.work_surface_reset.connect(_restart_for_table, CONNECT_DEFERRED)
	add_child(reality)
	if App.xr == null:
		App.sim_input = SimInput.new(App.rig)
		add_child(DesktopDriver.new())
	_build_fade()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plan="):
			plan = load(arg.trim_prefix("--plan="))
	_load_scene(&"find_object" if plan else StringName(initial_scene))


## Switch after the input event has reached all listeners. Interrupted rounds
## are abandoned, never scored. The brief fade also works inside the headset.
func change_scene(id: StringName, fade := true) -> void:
	if switching or id == current_scene:
		return
	switching = true
	App.hold_pause(&"scene", true)
	if fade:   # the opening hands over to its first visit without a black blink (Megan's scene one)
		Events.play(&"transition")
		await _fade_to(1.0, 0.18)
	Save.write()
	var previous := current_scene
	_clear_scene()
	plan = null
	App.reality.apply_view(View.new())
	_load_scene(id)
	Events.report(&"scene_changed", {from = previous, to = id})
	if fade:
		await _fade_to(0.0, 0.22)
	App.hold_pause(&"scene", false)
	switching = false


## Rebuild the current scene, optionally changing the save between scenes.
func restart(between := Callable(), to_intro := false, from_setup := false) -> void:
	if switching: return
	switching = true
	App.hold_pause(&"scene", true)
	_clear_scene()
	if between.is_valid():
		# Jump requests belong to the outgoing player. Only a new save from
		# the setup panel should go directly to the story without setup.
		Entry.start_at = &"all" if from_setup else &""
		Entry.redo_next = false
		FirstVisit.invite = false
		FirstVisit.start_with = &""
		FirstVisit.start_level = &""
		between.call()
	if to_intro:
		plan = null
	App.reality.apply_view(View.new())
	_load_scene(&"intro" if to_intro else current_scene)
	App.hold_pause(&"scene", false)
	switching = false


func intro() -> Entry:
	return _scene.get_node(^"Entry") if current_scene == &"intro" else null


func _restart_for_table() -> void:
	if switching or App.reality.fixed_plane:
		return # placement may have changed since the deferred measurement
	if current_scene == &"first_visit":
		change_scene(&"intro") # rebuild the workshop and Onion from the new tabletop
	else:
		Save.write()
		restart()


func show_activity(on: bool) -> void:
	App.stage.visible = on
	if _scene is Node3D:
		_scene.visible = on
	for scenery: Node3D in get_tree().get_nodes_in_group(&"activity_scenery"):
		scenery.visible = on


func _load_scene(id: StringName) -> void:
	current_scene = id
	_scene = load(SCENES[id].path).instantiate()
	if plan:
		_scene.get_node(^"Session").plan = plan
	add_child(_scene)
	if autostart:
		_start_scene.call_deferred(_scene.get_instance_id())


func _start_scene(scene_id: int) -> void:
	if _scene.get_instance_id() != scene_id:
		return   # this launch was superseded by a restart in the same frame
	if plan:
		App.session.run()
	elif current_scene == &"intro":
		_scene.get_node(^"Entry").run()
	elif current_scene == &"first_visit":
		_scene.get_node(^"Visit").run()
	elif current_scene == &"turn_to_fit":
		_scene.get_node(^"Fit").run()
	elif App.world:   # A staff-led scene has a Session but waits for a command.
		App.world.run()


func _clear_scene() -> void:
	Events.scene_changing.emit()
	SceneMarker.clear()
	var trial := App.session.trial
	_scene.free() # stop the awaiting Session / World / Entry before ending a round
	App.session = null
	App.world = null
	if trial:
		trial.abandon(&"left")
	for node in App.stage.get_children():
		node.free()


func _build_fade() -> void:
	_fade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fade.cull_mode = BaseMaterial3D.CULL_FRONT
	_fade.no_depth_test = true
	_fade.render_priority = 127
	_fade.albedo_color = Color(0, 0, 0, 0)
	var sphere := SphereMesh.new()
	sphere.radius = 0.15
	sphere.height = 0.3
	sphere.material = _fade
	_cover.name = "SceneFade"
	_cover.mesh = sphere
	_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cover.hide()
	App.head().add_child(_cover)


func _fade_to(alpha: float, seconds: float) -> Signal:
	_cover.show()
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_fade, ^"albedo_color:a", alpha, seconds).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void: _cover.visible = alpha > 0.0)   # unseen, it would still cost a full screen
	return tween.finished


func _exit_tree() -> void:
	App.hold_pause(&"scene", false)
	if App.sim_input:
		App.sim_input.release()
		App.sim_input = null
