extends Node
## Pictures of the Hidden Shapes game (trials/stir) to build/stir: still, waved, wrong, helped, right.

var _out := ProjectSettings.globalize_path("res://build/stir")


func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	Engine.max_fps = 60
	DirAccess.make_dir_recursive_absolute(_out)
	Profile.wipe()
	var app: Node3D = load("res://main.tscn").instantiate()
	app.autostart = false
	add_child(app)
	await get_tree().process_frame
	await app.change_scene(&"global_motion")
	await get_tree().create_timer(1.0).timeout
	var task: Task = load("res://content/tasks/hidden_shapes.tres")
	var ladder := task.levels[0].ladder()
	Ladders.move(ladder, 4)
	App.session.play(task.levels[0].plan)
	while App.session.trial == null or not App.session.trial.is_running():
		await get_tree().process_frame
	var trial := App.session.trial
	var head := App.head()
	head.look_at(trial.focus_point() + Vector3.UP * 0.07)
	await _shot("1_still", 0.6)
	var board: Vector3 = trial.focus_point()
	var side := head.global_basis.x
	Events.sweeping.emit(&"right", board - side * 0.2 + Vector3.UP * 0.02, board + side * 0.15, 0.05)
	await _shot("2_waved", 0.42)
	trial.escalate()
	await _shot("3_help_1", 1.2)
	trial.escalate()
	await _shot("4_help_2", 1.2)
	var asked: StirShape = trial.get("_asked")
	for thing: StirShape in trial.get("_things"):
		if thing != asked:
			trial.call("_pick", thing)
			break
	await _shot("5_wrong", 0.5)
	trial.call("_pick", asked)
	await _shot("6_right", 0.6)
	get_tree().quit()


func _shot(title: String, after: float) -> void:
	await get_tree().create_timer(after).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(title + ".png"))
	print("SHOT ", title)
