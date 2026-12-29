extends Node
## A picture of every menu game as a child meets it, to build/games/, with its draw calls and triangles:
##   godot --xr-mode off --path . res://tools/game_shots.tscn -- --profile=test_games --mode=play [--only=one_way] [--part=0/2] [--step=9] [--at=1.5,4]
## --only: one game (its level id). --step: the ladder's step (1 = first). --part: a share of the games, so parts can run side by side (own profile each).

const TASKS: Array[String] = ["tidy_shelf", "hidden_shapes", "break_wall", "catch_butterflies", "play_ball"]

var _out := ProjectSettings.globalize_path("res://build/games")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	get_window().size = Vector2i(1280, 800)
	Engine.max_fps = 60
	Profile.wipe()
	var step := int(_option("step", "1"))
	var part := _option("part", "0/1").split("/")
	var app: Node3D = load("res://main.tscn").instantiate()
	app.autostart = false
	add_child(app)
	await get_tree().process_frame
	(App.rig.head as Camera3D).fov = 80.0
	var levels: Array[TaskLevel] = []
	for task in TASKS:
		levels.append_array(load("res://content/tasks/%s.tres" % task).levels.filter(
			func(level: TaskLevel) -> bool: return level.plan != null and not level.wish.is_empty()))
	for i in levels.size():
		if i % int(part[1]) == int(part[0]) and _option("only", levels[i].id) == levels[i].id:
			await _picture(levels[i], step)
	get_tree().quit()


func _picture(level: TaskLevel, step: int) -> void:
	var ladder := level.plan.blocks[0].ladder
	if ladder:
		Ladders.move(ladder, step - Ladders.step(ladder))
	App.session.play(level.plan, false)
	while App.session.trial == null or not App.session.trial.is_running():
		await get_tree().process_frame
	var trial := App.session.trial
	App.head().look_at(trial.focus_point())
	App.head().rotation.x += 0.12   # a child looks a little above it
	var now := 0.0
	for at: String in _option("at", "2.8").split(","):
		await get_tree().create_timer(float(at) - now).timeout
		now = float(at)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_s%d_%s.png" % [_out, level.id, step, at])
		print("GAME ", level.id, " | ", level.title, " | draws ",
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " triangles ",
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	App.session.stop()
	App.head().rotation = Vector3.ZERO
	await get_tree().create_timer(0.3).timeout


func _option(name: String, normal: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.get_slice("=", 1)
	return normal
