extends TestCase
## Staff requests travel through the same boundary as the phone. No direct state edits.

const STIR := "motion_parsing.stir"
const MOTION := "global_motion.steady_flow"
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
