extends Node
## Pictures of the workshop hub with the child's pet (docs/workshop.md, docs/pet.md), to build/hub_flow/:
##   xvfb-run -a -s "-screen 0 1280x800x24" godot --rendering-driver opengl3 --xr-mode off --path . \
##       res://tools/hub_shots.tscn -- --profile=test_capture --mode=play [--later]
## A first visit, from choosing the pet to the goodbye. With --later: a child with many presents, a paused game, the
## dots and the handover question. --mat: the paw, stored presents and trying out the bed.

var _out := ProjectSettings.globalize_path("res://build/hub_flow")
var _n := 0
var _line := ""
var _hub: WorkshopController


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	get_window().size = Vector2i(1280, 800)
	Engine.max_fps = 60   # the waits below count frames
	Profile.wipe()
	var app: Node3D = load("res://main.tscn").instantiate()
	app.autostart = false
	add_child(app)
	await get_tree().process_frame
	(App.rig.head as Camera3D).fov = 80.0
	Events.said.connect(func(text: String) -> void: _line = text)
	app.autostart = true
	var mat := OS.get_cmdline_user_args().has("--mat")
	var later := mat or OS.get_cmdline_user_args().has("--later")
	if mat:
		_out = _out.path_join("mat")
		DirAccess.make_dir_recursive_absolute(_out)
		_companion().load_state({pet = &"pet_dog", presents = Companion.PRESENTS, slots = [&"bowl", &"bed", &"plant", &"lamp"]})
		HubMemory.get_or_make().played.assign([&"real_life", &"shelf", &"dots"])
	elif later:
		_companion().load_state({pet = &"pet_cat", presents = [&"toy_ball", &"plant", &"bowl", &"toy_chest", &"lamp"]})
		HubMemory.get_or_make().played.append_array([&"real_life", &"shelf", &"butterflies"])
	var entry: Entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false   # plan the room now (as the tests do), then hand over to the workshop
	entry.run()
	await _until(func() -> bool: return entry.tools_ready and entry.zones_available() and entry.get("_layout") != null, 2400)
	_look(-0.6)
	entry.call(&"_to_workshop", later)
	await _until(func() -> bool: return App.hub != null and App.main.current_scene == &"first_visit" and not App.main.switching)
	_hub = App.hub
	if mat:
		await _mat()
	elif later:
		await _later()
	else:
		await _first_visit()
	get_tree().quit()


func _mat() -> void:
	await _menu()
	await _pause(5.5)
	var centre := _hub._mouth().lerp(_hub.mat.global_position, 0.42) + Vector3.UP * 0.14
	App.rig.head.look_at(centre)
	await _shot("games", "Game bubbles and the paw")
	_look_at_pet()
	await _shot("paw", "Four places")
	var mat := _hub.mat
	Events.selected.emit(&"right", mat.paw, Vector3.ZERO, Vector3.FORWARD)
	App.rig.head.look_at(centre)
	await _pause(1.0)
	await _shot("stock", "Three presents at a time")
	_look_at_pet()
	await _shot("places", "Places on the mat")
	Events.selected.emit(&"right", mat.paw, Vector3.ZERO, Vector3.FORWARD)
	await _pause(1.0)
	Events.selected.emit(&"right", mat.spots[1], Vector3.ZERO, Vector3.FORWARD)
	await _pause(0.85)
	await _shot("sleep", "Trying the bed")


func _first_visit() -> void:
	await _menu()
	await _pause(1.0)
	await _shot("pets", "The first visit: who will you look after?")
	_press(&"pet_dog")
	await _until(func() -> bool: return _companion().pet == &"pet_dog")
	await _pause(0.25)
	await _shot("pet_hops", "The dog hops from its bubble to the table")
	await _pause(1.2)
	await _shot("pet_home", "At its place")
	await _until(func() -> bool: return _line == _hub._activity(&"real_life").next_level().wish)
	await _pause(0.5)
	await _shot("first_wish", "What the dog needs; then the first game starts by itself")
	await _playing()
	await _pause(1.0)
	await _shot("game", "Ready to Study: no pet in sight")
	await _finish_rounds()
	await _menu()
	await _pause(0.6)
	await _shot("presents", "Thanks, and a present to choose")
	HubMemory.get_or_make().played.append_array([&"shelf", &"butterflies"])   # past the games that come by themselves
	_press(&"bowl")
	await _until(func() -> bool: return _companion().presents.size() == 1)
	await _pause(0.35)
	await _shot("present_flies", "The food bowl on its way")
	await _menu()
	await _pause(1.0)
	await _shot("next_wish", "The next game opened, with what the dog needs now")
	_look_at_pet()
	await _pause(0.5)
	await _shot("pet_looked_at", "Looking at the dog and its bowl")
	_look(-0.6)
	_hub.carry.picked_up.emit()
	await _pause(1.0)
	_hub.carry.released.emit(false)
	await _until(func() -> bool: return _line == WorkshopController.SLEEPY)
	await _pause(0.5)
	await _shot("sleepy", "The goodbye: the dog lies down")
	Engine.time_scale = 3.0
	await _until(func() -> bool: return _hub.state == &"closed", 1800)
	Engine.time_scale = 1.0
	await _shot("closed", "After the goodbye")


func _later() -> void:
	await _menu()
	await _pause(1.0)
	await _shot("later_menu", "Many visits later: three games, the cat and its last four presents")
	_look_at_pet()
	await _pause(0.5)
	await _shot("later_pet", "Looking at the cat")
	_look(-0.6)
	_press(&"shelf")
	await _playing()
	Events.selected.emit(&"right", _hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)
	await _until(func() -> bool: return _hub.stop_bubble != null)
	await _pause(0.6)
	await _shot("pause", "The shelf paused: ▶ and ✕ over the cauldron")
	Events.selected.emit(&"right", _hub.stop_bubble.target, Vector3.ZERO, Vector3.FORWARD)
	await _menu()
	_press(&"dots")
	await _playing()
	_look(-0.25)
	await _pause(3.0)
	await _shot("dots", "The dots, the room dimmed, subtitles under the cloud")
	_hub.stop_game()
	await _menu()
	_look(-0.35)
	var handover := App.module(&"Handover") as Handover
	handover.enabled = true
	handover.same_child()
	await _pause(1.0)
	await _shot("handover", "The headset is back on: is this your pet?")
	handover.answer(true)
	_companion().load_state({})
	handover.same_child()
	await _pause(1.0)
	await _shot("handover_no_pet", "The same for a child without a pet")
	handover.answer(true)


func _companion() -> Companion:
	return App.module(&"Companion")


## The hub waits with its menu open.
func _menu() -> void:
	await _until(func() -> bool: return _hub.state == &"hub" and _hub.ring.opened and not _hub.ring.turning, 2400)


func _playing() -> void:
	await _until(func() -> bool: return App.session.running and App.session.trial != null and App.session.trial.is_running(), 2400)


func _press(kind: StringName) -> void:
	for impression in _hub.ring.impressions:
		if impression.kind == kind:
			Events.selected.emit(&"right", impression.target, Vector3.ZERO, Vector3.FORWARD)


func _finish_rounds() -> void:
	Engine.time_scale = 3.0
	while App.session.running:
		if App.session.trial != null and App.session.trial.is_running():
			App.session.trial.finish(true)
		await get_tree().process_frame
	Engine.time_scale = 1.0


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(cond: Callable, frames := 900) -> void:
	var n := 0
	while not cond.call() and n < frames:
		await get_tree().process_frame
		n += 1


func _look(pitch: float) -> void:
	App.rig.head.rotation = Vector3(pitch, 0.0, 0.0)


func _look_at_pet() -> void:
	App.rig.head.look_at((_companion().find_child("Nook", true, false) as Node3D).global_position + Vector3.UP * 0.06)


func _shot(file: String, what: String) -> void:
	await RenderingServer.frame_post_draw
	_n += 1
	var name := "%02d_%s.png" % [_n, file]
	get_viewport().get_texture().get_image().save_png(_out.path_join(name))
	print("SHOT ", name, " | ", what, " | line: ", _line, " | draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
