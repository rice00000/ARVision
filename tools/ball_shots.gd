extends Node
## Plays a level of Play Ball with a simulated hand and takes a picture of every moment, to build/ball/:
##
##   godot --xr-mode off --path . res://tools/ball_shots.tscn -- --profile=test_ball_shots --mode=play --level=ball_roll --step=1
##
## --write-movie build/ball.avi --fixed-fps 30 before the scene records it.

const TASK := preload("res://content/tasks/play_ball.tres")

var _out := ProjectSettings.globalize_path("res://build/ball")
var _name := ""


func _ready() -> void:
	if not String(Profile.id).begins_with("test"):
		push_error("Use a test profile to take pictures.")
		get_tree().quit(1)
		return
	get_window().size = Vector2i(1280, 800)
	DirAccess.make_dir_recursive_absolute(_out)
	Profile.wipe()
	var options := {level = "ball_roll", step = "1"}
	for option in OS.get_cmdline_user_args():
		var parts := option.trim_prefix("--").split("=")
		if parts.size() == 2:
			options[parts[0]] = parts[1]
	var app: Main = load("res://main.tscn").instantiate()
	app.autostart = false
	app.initial_scene = "global_motion"
	add_child(app)
	App.sim_input.replaying = true
	await get_tree().process_frame
	var level := TASK.level_by_id(StringName(options.level))
	Ladders.move(level.ladder(), int(options.step) - Ladders.step(level.ladder()))
	_name = "%s_s%s" % [options.level, options.step]
	App.session.play(level.plan, false)
	while App.session.trial == null or not App.session.trial.is_running():
		await get_tree().process_frame
	var head := App.head()
	head.fov = 80.0
	head.look_at(_at().home.lerp(_at().stones, 0.45))
	_park()
	await _shot("1_take", 0.9)
	await _take(_at().ball + Vector3.UP * _at().radius)
	await _shot("2_held", 0.5)
	await _throw()
	await _shot("3_throw", 0.12)
	await _until(func() -> bool: return _at().standing == 5)
	await _shot("4_hit", 0.22)
	await _until(func() -> bool: return _at().phase == "CATCH")
	await _shot("5_coming", 0.84 + 0.45 * float(App.session.trial.condition.value(&"seconds")))
	App.sim_input.set_hand(&"right", Transform3D(Basis.IDENTITY, _at().to + Vector3.UP * _at().radius * 0.6))
	await _until(func() -> bool: return _at().phase == "THROW")
	await _shot("6_caught", 0.25)
	await _throw()
	await _until(func() -> bool: return _at().standing == 3)
	await _until(func() -> bool: return _at().phase == "CATCH")
	App.sim_input.set_hand(&"right", Transform3D(Basis.IDENTITY, _at().to))
	await _until(func() -> bool: return _at().phase == "THROW")
	await _throw()
	await _until(func() -> bool: return _at().standing == 0)
	await _shot("7_all_down", 0.75)
	await _until(func() -> bool: return _at().standing == 7)
	await _shot("8_up_again", 0.45)
	await get_tree().create_timer(1.0).timeout
	App.session.stop()
	app.queue_free()
	for i in 3:
		await get_tree().process_frame
	get_tree().quit()


func _at() -> Dictionary:
	return (App.session.trial as BallTrial).layout()


func _until(done: Callable) -> void:
	while not done.call():
		await get_tree().process_frame


func _park() -> void:
	App.sim_input.set_hand(&"right", Transform3D(Basis.IDENTITY, App.head().global_position + Vector3(0.45, -0.35, 0.1)))
	App.sim_input.set_hand(&"left", Transform3D(Basis.IDENTITY, App.head().global_position + Vector3(-0.45, -0.35, 0.1)))


func _take(at: Vector3) -> void:
	App.sim_input.set_hand(&"right", Transform3D(Basis.IDENTITY, at))
	await _until(func() -> bool: return _at().state == "HELD")


func _throw() -> void:
	await get_tree().create_timer(0.35).timeout
	var from := App.rig.hand(&"right").global_position
	var way: Vector3 = _at().stones - _at().ball
	way = Vector3(way.x, 0.0, way.z).normalized() * 0.26
	var time := 0.0
	while time < 0.35 and _at().state == "HELD":
		time += get_process_delta_time()
		App.sim_input.set_hand(&"right", Transform3D(Basis.IDENTITY, from + way * time / 0.35))
		await get_tree().process_frame
	await get_tree().create_timer(0.08).timeout   # the hand stops: the ball goes
	_park()


func _shot(title: String, after: float) -> void:
	await get_tree().create_timer(after).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("%s_%s.png" % [_name, title]))
	print("SHOT ", title, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
