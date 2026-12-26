extends Node
## The motion game's ball, the lesson, the cracks and the shatter, seen from a seated child's eyes. In build/throw/.
##   godot --xr-mode off --path . res://tools/throw_shots.tscn -- --profile=test_capture

var _out := ProjectSettings.globalize_path("res://build/throw")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	get_window().size = Vector2i(1280, 960)
	Profile.wipe()
	var app: Node3D = load("res://main.tscn").instantiate()
	app.autostart = false
	app.initial_scene = "find_object"
	app.plan = (load("res://content/tasks/break_wall.tres") as Task).level_by_id(&"steady_flow").plan
	add_child(app)
	await _pause(0.5)
	(App.rig.head as Camera3D).fov = 90.0
	App.session.run()
	await _until(func() -> bool: return App.session.trial != null and App.session.trial.get_node_or_null(^"MotionTutorial") != null)
	var lesson: MotionTutorial = App.session.trial.get_node(^"MotionTutorial")
	await _until(func() -> bool: return lesson.ball.state == ThrowBall.State.SHOWN)
	await _pause(1.0)
	await _save("1_lesson_hand_comes")
	await _until(func() -> bool: return (lesson.get("_cloud") as Node3D).visible)
	await _pause(0.7)
	await _save("2_lesson_hand_on_ball")
	await lesson.effect_started
	await _pause(0.4)
	await _save("3_lesson_thrown")
	MotionTutorial.mark_taught()
	lesson.stop()
	for i in 3:
		var trial := App.session.trial
		var ball: ThrowBall = trial.get_node(^"Ball")
		await _until(func() -> bool: return ball.state == ThrowBall.State.WAITING)
		await _pause(0.4)
		if i == 0:
			await _save("4_ball_waits")
		App.sim_input.set_hand(&"right", Transform3D(Basis.IDENTITY, ball.global_position))
		await _until(func() -> bool: return ball.state == ThrowBall.State.ARMED)
		await _pause(0.3)
		if i == 0:
			await _save("5_ball_lit")
		var side := 1.0 if trial.condition.value(&"heading") == "right" else -1.0
		var from := ball.global_position
		for step in 18:
			App.sim_input.set_hand(&"right", Transform3D(Basis.IDENTITY, from + App.head().global_basis.x * side * 0.3 * step / 17.0))
			await get_tree().physics_frame
		await _pause(MotionCloud.FLIGHT_SECONDS + 0.35)
		await _save("6_hit_%d" % (i + 1))
		await _pause(0.7)
		await _save("6_hit_%d_later" % (i + 1))
	get_tree().quit()


func _until(done: Callable) -> void:
	while not done.call():
		await get_tree().process_frame


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot + ".png"))
	print("SHOT ", shot)
