extends Node
## One whole first visit as a film with its sound, for people without a headset: the opening, a pet, its first game, a
## present, the next wish, the goodbye. The simulated child taps, picks up and chooses; nobody is at the computer.
##   godot --xr-mode off --write-movie build/film.avi --fixed-fps 30 --path . res://tools/film.tscn -- \
##       --profile=test_film --mode=play
##   ffmpeg -y -i build/film.avi -crf 21 -pix_fmt yuv420p build/film.mp4

var _entry: Entry
var _line := ""
var _at := Vector3.ZERO   # the right fingertip
var _look: Callable   # what the head turns to, as it moves


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	Profile.wipe()
	var app: Node3D = load("res://main.tscn").instantiate()
	app.autostart = false
	app.initial_scene = "intro"
	add_child(app)
	await get_tree().process_frame
	(App.rig.head as Camera3D).fov = 78.0
	Events.said.connect(func(text: String) -> void:
		_line = text
		print("FILM %.1f s: %s" % [Engine.get_process_frames() / 30.0, text]))
	_entry = app.get_node(^"Intro/Entry")
	app.autostart = true   # the workshop starts by itself after the opening
	_entry.plan_at_start = false
	_entry.simulate_child = true
	_entry.run()
	await _until(func() -> bool: return _entry.tools_ready and _entry.get("_box") != null)
	await _opening()
	await _workshop()
	get_tree().quit()


func _process(delta: float) -> void:
	if _look.is_valid() and App.rig != null:
		for hand: StringName in [&"left", &"right"]:
			App.rig.pointer(hand).hide()
		var head: Node3D = App.rig.head
		var to := head.global_transform.looking_at(_look.call() + Vector3.UP * 0.1).basis.get_rotation_quaternion()
		head.global_basis = Basis(head.global_basis.get_rotation_quaternion().slerp(to, 1.0 - exp(-delta * 2.5)))


func _opening() -> void:
	var pot: Node3D = _entry.get("_box")
	var onion: Node3D = _entry.get("_orb")
	_entry.jump_to(&"hello")
	await _until(func() -> bool: return pot.is_inside_tree() and onion.is_inside_tree())
	_look = func() -> Vector3: return pot.global_position.lerp(onion.global_position, 0.4)
	await _until(func() -> bool: return _line == "Give the cauldron a little tap.")
	await _pause(5.0)
	_entry.call(&"_tap")
	await _until(func() -> bool: return (_entry.get("_gear") as Node3D).visible)
	var gear: Node3D = _entry.get("_gear")
	_look = func() -> Vector3: return gear.global_position.lerp(onion.global_position, 0.4)
	await _until(func() -> bool: return App.hub != null and App.main.current_scene == &"first_visit" and not App.main.switching)


func _workshop() -> void:
	var hub := App.hub
	var companion := App.module(&"Companion") as Companion
	await _menu()
	var menu := func() -> Vector3: return hub.ring.leader().global_position
	_look = menu
	await _until(func() -> bool: return _line == "Who will you look after?")
	await _pause(4.0)
	_press(&"pet_dog")
	await _pause(0.4)
	var nook := companion.find_child("Nook", true, false) as Node3D
	var pet := func() -> Vector3: return nook.global_position + Vector3.UP * 0.1
	_look = pet
	await _until(func() -> bool: return App.session.running and App.session.trial != null and App.session.trial.is_running())
	var board: Vector3 = App.session.trial.focus_point()
	_look = func() -> Vector3: return board
	await _pause(9.0)
	await _tidy(App.session.trial)
	while App.session.running:
		if App.session.trial != null and App.session.trial.is_running():
			App.session.trial.finish(true)
		await get_tree().process_frame
	_look = pet
	await _menu()
	await _pause(5.0)
	_look = menu
	await _pause(2.0)
	_press(&"bowl")
	await _pause(0.5)
	_look = pet
	await _until(func() -> bool: return App.session.running and App.session.trial != null and App.session.trial.is_running())
	var shelf: Vector3 = App.session.trial.focus_point()
	_look = func() -> Vector3: return shelf
	await _until(func() -> bool: return _line == "Pick whichever one you'd like to start with.")
	await _pause(6.0)
	hub.say_goodbye()
	await _pause(0.5)
	_look = pet
	await _until(func() -> bool: return hub.state == &"closed")
	await _pause(1.0)


## The child's hand carries each thing of the desk to its picture.
func _tidy(trial: Trial) -> void:
	var layout: Dictionary = trial.layout()
	for thing: Dictionary in layout.things:
		var cell: Dictionary = layout.cells.filter(func(c: Dictionary) -> bool: return c.key == thing.key)[0]
		_at = App.head().global_position + Vector3(0.1, -0.3, -0.2)
		await _reach(thing.centre, 1.0)
		App.sim_input.press(&"right", &"trigger_click", true)
		await _pause(0.2)
		await _reach(cell.position, 1.4)
		App.sim_input.press(&"right", &"trigger_click", false)
		await _pause(0.6)
	await _until(func() -> bool: return not trial.is_running())


func _reach(to: Vector3, seconds: float) -> void:
	var from := _at
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_method(func(k: float) -> void:
		_at = from.lerp(to, k) + Vector3.UP * 0.05 * sin(k * PI)
		var along := (_at - App.head().global_position - Vector3.DOWN * 0.2).normalized()
		App.sim_input.point(&"right", _at - along * App.rig.pointer(&"right").tip_reach, _at), 0.0, 1.0, seconds)
	await tween.finished


func _menu() -> void:
	await _until(func() -> bool: return App.hub.state == &"hub" and App.hub.ring.opened and not App.hub.ring.turning)


func _press(kind: StringName) -> void:
	for impression in App.hub.ring.impressions:
		if impression.kind == kind:
			Events.selected.emit(&"right", impression.target, Vector3.ZERO, Vector3.FORWARD)


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Gives up on the step after 90 s of film, so a stuck step shows in the film instead of never ending it.
func _until(done: Callable) -> void:
	for i in 90 * 30:
		if done.call():
			return
		await get_tree().process_frame
	push_error("film: waited too long after \"%s\"" % _line)
