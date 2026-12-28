extends TestCase

const TASK := preload("res://content/tasks/tidy_shelf.tres")
const DESK := preload("res://trials/desk/desk.tres")
const Lesson := preload("res://entry/desk_lesson.gd")


func _plan() -> SessionPlan:
	var plan := plan_of(DESK, 2)
	plan.blocks[0].ray = false
	plan.blocks[0].ladder = TASK.level_by_id(&"outline").ladder()
	return plan


func _reach(point: Vector3) -> void:
	var along := (point - App.head().global_position).normalized()
	input.point(&"right", point - along * App.rig.pointer(&"right").tip_reach, point)
	await frames(2)


func test_first_desk_shows_one_notebook_even_after_a_head_start() -> void:
	var plan := _plan()
	await boot(plan)
	var other := TASK.level_by_id(&"bookshelf").ladder()
	Ladders.move(other, other.steps.size())
	Ladders.climb(other, &"right")
	var desk := plan.blocks[0].ladder
	expect(Ladders.step(desk) > 1, "other matching games gave this child a head start")
	var lines := record(Events.said)
	var picks := record(Events.picked)
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var trial := App.session.trial
	expect_eq(trial.choices(), 1, "just the notebook")
	expect_eq(trial.layout().things[0].key, "notebook", "one familiar object")
	expect(trial.condition.value(&"prop_scale") > 1.0, "a larger target")
	expect([Lesson.WATCH] in lines, "the guide introduces the gesture")
	expect(await until(func() -> bool: return [Lesson.TURN] in lines, 10.0), "the child gets a turn")
	expect(picks.is_empty() and Ladders.rounds(desk) == 0, "the demonstration does not play for the child")
	await _reach(trial.layout().things[0].home)
	input.press(&"right", &"trigger_click", true)
	await frames(2)
	expect([Lesson.RELEASE] in lines, "the next instruction follows the child's pickup")
	await _reach(trial.layout().cells[0].position)
	input.press(&"right", &"trigger_click", false)
	expect(await until(func() -> bool: return trial.condition.round_index == 1), "one correct drop starts a fresh desk")
	expect_eq(trial.choices(), 2, "the pencil joins the notebook")
	expect_eq(Ladders.rounds(desk), 1, "only the child's completed round counts")
	expect_eq(picks.size(), 1, "one real placement")


func test_fixed_assignment_never_teaches_or_spends_the_first_lesson() -> void:
	var plan := _plan()
	plan.blocks[0].fixed_step = 3
	await boot(plan)
	var lines := record(Events.said)
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	expect_eq(App.session.trial.choices(), 3, "the assigned step is unchanged")
	expect([Lesson.WATCH] not in lines, "no workshop instruction")
	App.session.trial.finish(true)
	await until(func() -> bool: return App.session.trial.condition.round_index == 1)
	expect_eq(Ladders.rounds(plan.blocks[0].ladder), 0, "ordinary lesson still available")
