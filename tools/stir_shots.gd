extends Node
## Godot --xr-mode off --path . res://tools/stir_shots.tscn -- --profile=test_stir_shots --mode=play
## Use --step=1..9 for another layout. --write-movie build/stir.avi --fixed-fps 30 before the scene records it.

var _out := ProjectSettings.globalize_path("res://build/stir")
var _eye: Transform3D
var _focus: Vector3


func _ready() -> void:
	if not String(Profile.id).begins_with("test"):
		push_error("Use a test profile to take pictures.")
		get_tree().quit(1)
		return
	get_window().size = Vector2i(1280, 800)
	DirAccess.make_dir_recursive_absolute(_out)
	Profile.wipe()
	var app: Main = load("res://main.tscn").instantiate()
	app.autostart = false
	app.initial_scene = "global_motion"
	add_child(app)
	App.sim_input.replaying = true
	await get_tree().process_frame
	var level: TaskLevel = load("res://content/tasks/hidden_shapes.tres").levels[0]
	var step := 7
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--step="):
			step = clampi(int(option.trim_prefix("--step=")), 1, level.ladder().steps.size())
	Ladders.move(level.ladder(), step - Ladders.step(level.ladder()))
	App.session.play(level.plan, false)
	while App.session.trial == null or not App.session.trial.is_running():
		await get_tree().process_frame
	var trial := App.session.trial
	_eye = App.head().global_transform
	_focus = trial.focus_point()
	App.head().fov = 86.0
	_lean(0.0)
	for hand: StringName in [&"left", &"right"]:
		App.rig.pointer(hand).hide()
	await _shot("1_still", 0.8)
	var look := create_tween().set_trans(Tween.TRANS_SINE)
	look.tween_method(_lean, 0.0, 0.105, 1.05)
	await look.finished
	await _shot("2_peek", 0.25)
	await create_tween().tween_method(_lean, 0.105, 0.0, 0.9).set_trans(Tween.TRANS_SINE).finished
	var side := _eye.basis.x
	var hand_at := _focus + _eye.basis * Vector3(0, -0.045, 0.14)
	Events.sweeping.emit(&"right", hand_at - side * 0.1, hand_at + side * 0.1, 0.32)
	await _shot("3_turn", 0.26)
	await _shot("4_turned", 0.59)
	var asked: StirShape = trial.get("_asked")
	for toy: StirShape in trial.get("_things"):
		if toy != asked and toy.position.z > 0:
			await _pinch(toy)
			break
	await _shot("5_wrong", 0.32)
	await get_tree().create_timer(1.7).timeout
	trial.escalate()
	await _shot("6_help", 1.0)
	await get_tree().create_timer(1.2).timeout
	await _pinch(asked)
	await _shot("7_caught", 0.26)
	await _shot("8_won", 0.54)
	await get_tree().create_timer(0.26).timeout
	App.session.stop()
	app.queue_free()
	for i in 3:
		await get_tree().process_frame
	get_tree().quit()


func _lean(metres: float) -> void:
	App.head().global_position = _eye.origin + _eye.basis.x * metres
	App.head().look_at(_focus + Vector3.UP * 0.052)


func _pinch(toy: StirShape) -> void:
	var at := toy.global_position
	var along := (at - App.head().global_position).normalized()
	var origin := at - along * App.rig.pointer(&"right").tip_reach
	App.sim_input.point(&"right", origin, at)
	await get_tree().create_timer(0.17).timeout
	App.sim_input.press(&"right", &"trigger_click", true)
	await get_tree().create_timer(0.1).timeout
	App.sim_input.press(&"right", &"trigger_click", false)


func _shot(title: String, after: float) -> void:
	await get_tree().create_timer(after).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(title + ".png"))
	print("SHOT ", title, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
