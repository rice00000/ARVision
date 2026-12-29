extends TestCase
## Staff requests travel through the same boundary as the phone. No direct state edits.

const STIR := "motion_parsing.stir"
const MOTION := "global_motion.steady_flow"
const SANDWICH := "sandwich_spatial_order.sandwich"
const TEMPLATE := preload("res://content/sessions/stir.tres")
var page: Facilitator


func _request(action: String, args := {}) -> Dictionary:
	var r: Dictionary = page.state().research
	return {do = "research", action = action, profile = String(Profile.id), run = r.run, group = r.group}.merged(args)


func _do(action: String, args := {}) -> Dictionary:
	# Requests on the wire use JSON numbers.
	return page.act(JSON.parse_string(JSON.stringify(_request(action, args)))).research


func _ready_for_round() -> bool:
	return App.session.trial != null and App.session.trial.is_running()


func _enter() -> void:
	await boot(null, &"intro")
	page = App.module(&"Facilitator")
	expect_eq(page.state().research.phase, "off", "no automatic research")
	expect_eq(_do("enter").phase, "wait", "staff opens the waiting room")
	expect_eq(App.main.current_scene, &"research", "dedicated scene")
	expect(not App.session.running, "no task without a request")


func test_repeat_then_restart_without_another_save() -> void:
	await _enter()
	var saves := Profile.saves()
	var first: String = Log.research
	var original := TEMPLATE.blocks[0]
	var journal := FileAccess.get_file_as_string(Profile.path("save.json"))
	var args := {game = STIR, rounds = 2, step = 4}
	expect_eq(_do("send", args).phase, "running", "sent")
	expect(await until(_ready_for_round), "first round")
	expect_eq(App.session.trial.condition.step, 4, "selected difficulty")
	expect_eq(_do("step", {step = 5}).step, 4, "adjustment waits")
	App.session.trial.finish(true)
	expect(await until(_ready_for_round), "second round")
	expect_eq(App.session.trial.condition.step, 5, "next step")
	App.session.trial.finish(false)
	expect(await until(func() -> bool: return page.state().research.phase == "wait"), "waits again")
	expect_eq(page.state().research.completed, 2, "finished rounds, including misses")
	expect_eq(_do("send", args).group, 2, "repeat in same run")
	var stale := _request("stop")
	var second := _do("restart")
	expect(first != second.run and second.group == 0 and second.phase == "wait", "new experiment")
	_do("send", args)
	page.act(stale)
	expect_eq(page.state().research.phase, "running", "previous request cannot stop new experiment")
	expect_eq(_do("finish").phase, "ended", "stays in room after finish")
	expect_eq(_do("exit").phase, "off", "back to ordinary play")
	expect_eq(Log.research, "", "ordinary log")
	expect_eq(Profile.saves(), saves, "same list of children")
	expect_eq([original.fixed_step, original.rounds], [0, 6], "normal content untouched")
	Save.write()
	expect_eq(FileAccess.get_file_as_string(Profile.path("save.json")), journal, "ordinary save unchanged")
	expect_eq(App.main.current_scene, &"intro", "normal scene")


func test_pause_reconfirm_and_block_stale_staff_actions() -> void:
	await _enter()
	var initial := Profile.id
	for args in [{game = STIR, step = 10, rounds = 1}, {game = STIR, step = 2.5, rounds = 2},
			{game = "invalid", step = 1, rounds = 1}, {game = STIR, step = 1, rounds = 101}]:
		expect_eq(_do("send", args).group, 0, "reject invalid assignment")
	var args := {game = STIR, step = 2, rounds = 3}
	var delayed := _request("send", args)
	page.act(delayed.merged({profile = "another"}, true))
	expect_eq(page.state().research.group, 0, "different participant")
	page.act(delayed)
	expect(await until(_ready_for_round), "child is playing")
	page.act({do = "new_child"})
	page.act({do = "harder"})
	page.act({do = "hub"})
	expect_eq(Profile.id, initial, "cannot change child")
	expect_eq(Ladders.step(TEMPLATE.blocks[0].ladder), 1, "cannot edit ordinary difficulty")
	var id := App.session.trial.condition.round_id
	await frames(3)
	var rest := page.research.find_child("research_pause", true, false) as UITarget
	await select(rest.global_position)
	expect_eq(page.state().research.phase, "paused", "child can pause with a pinch")
	expect(not App.module(&"Home").is_open, "no game selection")
	_do("resume")
	Events.headset_off.emit()
	expect_eq(_do("resume").phase, "paused", "cannot restart off-head")
	Events.headset_worn.emit()
	expect(get_tree().paused and not App.stage.visible, "waiting for confirmation")
	_do("resume")
	expect(not get_tree().paused and App.stage.visible, "resumed")
	expect_eq(App.session.trial.condition.round_id, id, "resume same round")
	page.server.last_seen = Time.get_ticks_msec()
	await frames(2)
	page.server.last_seen = 0
	await frames(2)
	expect_eq(page.state().research.phase, "paused", "staff disconnected")
	_do("stop")
	page.act(delayed)
	expect_eq(page.state().research.phase, "wait", "no duplicate dispatch")
	expect(not get_tree().paused, "no pause leak")
	_do("finish")
	_do("exit")


func test_motion_assignment_does_not_consume_the_first_visit_lesson() -> void:
	await _enter()
	MotionTutorial.forget()
	_do("send", {game = MOTION, step = 2, rounds = 1})
	expect(await until(_ready_for_round), "wall launched")
	expect(not App.session.trial.layout().teaching, "no workshop lesson")
	expect_eq(App.session.trial.log_stamp().level_source, "fixed", "correct motion data source")
	_do("finish")
	_do("exit")
	expect(MotionTutorial.needed(), "first visit still has its lesson")


func test_sandwich_observation_without_motion_recording() -> void:
	await _enter()
	App.module(&"Trajectory").set_mode(&"off")
	var args := {game = SANDWICH, step = 3, rounds = 1, sample = "multi_angle"}
	expect_eq(_do("send", args.merged({observation = "invalid"})).group, 0, "reject unknown viewing condition")
	var ids := []
	for mode in ["fixed", "preset", "free"]:
		var sent := _do("send", args if mode == "fixed" else args.merged({observation = mode}))
		expect_eq(sent.observation, mode, "fixed unless explicitly changed")
		expect(await until(_ready_for_round), "sandwich is ready")
		var trial := App.session.trial
		ids.append(trial.condition.round_id)
		var l: Dictionary = trial.layout()
		expect_eq(l.turn_button != null, mode == "free", "only free play offers a turn")
		input.look_at(App.head().global_position + Vector3(0.7, -0.1, -1))
		await wait(0.32)
		input.look_at(l.sample)
		await wait(0.32)
		if mode == "free":
			await select(l.turn_button)
		await wait(1.7)
		var item: Dictionary = l.things[0]
		await _tip(item.centre)
		input.press(&"right", &"trigger_click", true)
		await _tip(l.plate)
		input.press(&"right", &"trigger_click", false)
		await wait(0.42)
		expect_eq(trial.answers, 1, "one real release")
		_do("stop")
		await frames(2)
	_do("finish")
	_do("exit")
	var data := DataExport.of_this_headset(Profile.id)
	data.path = "user://test_views_%d.zip" % OS.get_process_id()
	expect_eq(data.pack(), OK, "export with MCAP off")
	var zip := ZIPReader.new()
	expect_eq(zip.open(data.path), OK, "archive opens")
	var csv := zip.read_file("research/sandwich_views.csv").get_string_from_utf8()
	for i in ids.size():
		var rows := Array(csv.split("\r\n")).filter(func(row: String) -> bool: return row.contains(ids[i]))
		expect(rows.any(func(r: String) -> bool: return r.contains(",start,")), "round start")
		expect(rows.any(func(r: String) -> bool: return r.contains(",head,")), "head motion even when fixed")
		expect(rows.any(func(r: String) -> bool: return r.contains(",answer,1,")), "release linked to round")
		for r: String in rows:
			if i == 0:
				expect(r.contains(",fixed,none,0,"), "sample stayed still")
		if i > 0:
			var source := "preset,preset" if i == 1 else "free,child"
			expect(rows.any(func(r: String) -> bool: return r.contains(",turn,,multi_angle," + source)), "turn source")
			expect(rows.any(func(r: String) -> bool: return r.contains(",settled,,multi_angle," + source + ",53.3,")), "actual angle")
	zip.close()
	DirAccess.remove_absolute(data.path)


func _tip(point: Vector3) -> void:
	input.point(&"right", point + Vector3.UP * App.rig.pointer(&"right").tip_reach, point)
	await frames(2)


func test_sandwich_sample_is_independent_of_difficulty_and_progress() -> void:
	await _enter()
	var args := {game = SANDWICH, step = 4, rounds = 2}
	expect_eq(_do("send", args.merged({sample = "unknown"})).group, 0, "invalid sample rejected")
	for mode in ["layered", "whole", "multi_angle"]:
		var sent := _do("send", args.merged({sample = mode, observation = "free"}))
		expect_eq(sent.sample, mode, "sample shown to staff")
		expect(await until(_ready_for_round), "sample ready")
		var trial := App.session.trial
		expect_eq(trial.condition.value(&"sample_mode"), mode, "record actual sample")
		expect_eq(trial.condition.value(&"fillings"), 2.0, "same ingredient count")
		expect_eq(trial.condition.help_after, 20.0, "same hint conditions")
		expect(not trial.condition.value(&"sample_demo"), "no automatic tour in a study")
		if mode == "multi_angle":
			var layout: Dictionary = trial.layout()
			var pose: Vector3 = layout.turn_button
			await frames(2)
			await select(pose)
			await wait(0.8)
			expect_eq(trial.layout().sample_turns, 1, "a pinch turns the sample")
			expect_eq([trial.tries, trial.answers, trial.hint_level], [0, 0, 0], "observation is free")
			expect_eq(trial.layout().recipe, layout.recipe, "same order after the turn")
		_do("step", {step = 5})
		trial.finish(true)
		expect(await until(_ready_for_round), "second round")
		expect_eq(trial.condition.value(&"sample_mode"), mode, "mode stays pinned")
		expect_eq(trial.condition.value(&"fillings"), 3.0, "step change took effect")
		_do("stop")
		await frames(2)
	_do("finish")
	_do("exit")
	var block: Block = FirstVisit.SHELF_TASK.level_by_id(&"sandwich").plan.blocks[0]
	expect(not block.pins.has(&"sample"), "shared plan not modified")
	expect_eq(block.condition().value(&"sample"), 0.0, "ordinary start unaffected")


func test_each_assignment_opens_and_can_be_stopped() -> void:
	await _enter()
	var titles := []
	for game: Dictionary in page.more().research_games:
		expect(game.title not in titles, "unambiguous task name")
		titles.append(game.title)
		_do("send", {game = game.id, step = game.steps, rounds = 100})
		expect(await until(_ready_for_round), game.title)
		expect_eq(App.session.trial.condition.step, game.steps, "highest step")
		await frames(2)
		expect_eq(_do("stop").phase, "wait", "early stop")
		await frames(2)
	expect(titles.has("Hidden Shapes") and titles.has("Steady Flow"), "core assignments available")
	_do("finish")
	_do("exit")


func test_a_ball_group_plays_the_ball_that_staff_describe() -> void:
	await _enter()
	var args := {game = "ball_catch.bounce", step = 3, rounds = 2}
	for wrong: Variant in [{size = "900"}, {weight = "7"}, "big"]:
		expect_eq(_do("send", args.merged({ball = wrong})).group, 0, "reject what the ball does not have")
	var sent := _do("send", args.merged({ball = {size = "10", colour = "green", pattern = "plain", speed = "3", sound = "off"}}))
	expect_eq([sent.ball.size, sent.ball.sound], ["10", "off"], "shown to staff")
	expect(await until(_ready_for_round), "the ball is ready")
	var condition := App.session.trial.condition
	expect_eq([condition.value(&"size"), condition.value(&"seconds"), condition.value(&"colour_name"), condition.value(&"pattern_name"),
		condition.value(&"rattle"), condition.value(&"way_name")], [0.1, 3.0, "green", "plain", 0.0, "bounce"], "exactly as described")
	expect_eq(condition.value(&"set_by_staff", ""), "", "an assignment, not a change to ordinary play")
	_do("step", {step = 8})
	App.session.trial.finish(true)
	expect(await until(func() -> bool: return _ready_for_round() and App.session.trial.condition.round_index == 1), "second round")
	expect_eq(App.session.trial.condition.value(&"size"), 0.1, "a new step leaves the size alone")
	_do("stop")
	_do("send", args)
	expect(await until(_ready_for_round), "without a description")
	expect(App.session.trial.condition.value(&"size") != 0.1, "the size follows the step again")
	expect_eq(Ladders.rounds(load("res://content/ladders/ball_catch.bounce.tres")), 0, "ordinary progress is untouched")
	_do("finish")
	_do("exit")
