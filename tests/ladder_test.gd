extends TestCase
## Ladders: the authored steps, how a child climbs them, what staff can do, and what help does on them.

const FIND := preload("res://trials/find/find.tres")
const TIDY := preload("res://trials/tidy/tidy.tres")
const CATCH := preload("res://trials/butterfly/butterfly.tres")
const DESK := preload("res://trials/desk/desk.tres")
const BOOKSHELF := preload("res://trials/bookshelf/bookshelf.tres")
const SANDWICH := preload("res://trials/sandwich/sandwich.tres")
const TASKS: Array[Task] = [preload("res://content/tasks/tidy_shelf.tres"), preload("res://content/tasks/break_wall.tres"),
	preload("res://content/tasks/catch_butterflies.tres"), preload("res://content/tasks/hidden_shapes.tres"),
	preload("res://content/tasks/play_ball.tres")]


func _levels() -> Array[TaskLevel]:
	var levels: Array[TaskLevel] = []
	for task in TASKS:
		levels.append_array(task.levels)
	return levels


func _round_running() -> bool:
	return App.session.trial != null and App.session.trial.is_running()


func _next_round(index: int) -> bool:
	return await until(func() -> bool: return _round_running() and App.session.trial.condition.round_index == index, 15.0)


func _answer() -> void:
	await select((App.session.trial.get("_target") as Target).global_position)


func _clutter(steps := 4, help_after := 8.0) -> Ladder:
	return ladder_of("find_clutter", range(steps).map(func(i: int) -> Array: return [{&"clutter": 2.0 + i}, help_after]))


func _plan(def: TrialDef, ladder: Ladder, rounds := 1) -> SessionPlan:
	var plan := plan_of(def, rounds)
	plan.blocks[0].ladder = ladder
	return plan


# -- the authored ladders ------------------------------------------------------

func test_fixed_assignment_never_reads_or_moves_the_childs_ladder() -> void:
	await boot()
	var ladder := _clutter()
	var plan := _plan(FIND, ladder, 2)
	var block := plan.blocks[0]
	block.fixed_step = 3
	App.session.play(plan, false, false)
	expect(await _next_round(0), "started")
	expect_eq(App.session.trial.condition.step, 3, "assigned step")
	block.fixed_step = 4
	expect_eq(App.session.trial.condition.step, 3, "a change leaves this round alone")
	await _answer()
	expect(await _next_round(1), "next")
	expect_eq(App.session.trial.condition.step, 4, "new step")
	await _answer()
	expect_eq(Ladders.rounds(ladder), 0, "no ordinary play recorded")
	expect_eq(Ladders.step(ladder), 1, "original step")


func test_every_menu_level_has_a_ladder_of_its_own() -> void:
	var used: Array[Ladder] = []
	for level in _levels():
		expect(level.ladder() != null, "%s has a ladder" % level.title)
		expect(not level.ladder() in used, "%s has its own" % level.title)
		used.append(level.ladder())
	expect_eq(used.size(), Ladders.all.size(), "no ladder without a level")


func test_every_step_is_sound() -> void:
	for level in _levels():
		var ladder := level.ladder()
		var trial := level.plan.blocks[0].trial
		expect(ladder.steps.size() > 1 and not ladder.label.is_empty() and not ladder.group.is_empty(), "%s is filled in" % ladder.id)
		expect(ladder.steps[0].help_after >= 0.0, "%s: help comes by itself on the first step" % ladder.id)
		var axes := trial.axes.map(func(axis: TrialAxis) -> StringName: return axis.name)
		var pins := level.plan.blocks[0].pins
		var before: LadderStep = null
		for step in ladder.steps:
			var name_ := "%s, %s" % [ladder.id, step.label]
			expect(not step.label.is_empty(), "%s: staff can read it" % name_)
			expect(step.values.keys().all(func(axis: StringName) -> bool: return axis in axes and not pins.has(axis)),
				"%s: its values are axes this block leaves free" % name_)
			if before:
				var changed := step.values.keys().filter(func(axis: StringName) -> bool: return step.values[axis] != before.values.get(axis))
				changed.append_array(before.values.keys().filter(func(axis: StringName) -> bool: return not step.values.has(axis)))
				expect(changed.size() <= 1, "%s changes one thing: %s" % [name_, changed])
				expect(changed.size() == 1 or step.help_after != before.help_after, "%s differs from the step before" % name_)
			before = step


func test_every_game_plays_its_first_and_last_step() -> void:
	for level in _levels():
		var ladder := level.ladder()
		await boot(level.plan)
		App.session.run()
		expect(await until(_round_running, 15.0), "%s starts" % level.title)
		expect_eq(App.session.trial.condition.step, 1, "%s: a new child is on the first step" % level.title)
		await wait(0.5)
		Ladders.move(ladder, ladder.steps.size())
		App.session.restart_round()
		expect(await until(_round_running, 15.0), "%s starts again" % level.title)
		expect_eq(App.session.trial.condition.step, ladder.steps.size(), "%s: on its last step" % level.title)
		await wait(0.5)
		await shutdown()
		Profile.wipe()


# -- climbing ------------------------------------------------------------------

func test_a_child_climbs_quickly_until_the_first_miss_then_after_two_in_a_row() -> void:
	var ladder := _clutter(8)
	var steps := []
	for outcome in [&"right", &"right", &"wrong", &"right", &"right", &"right", &"neutral", &"right", &"wrong", &"wrong", &"wrong", &"wrong"]:
		steps.append(Ladders.climb(ladder, outcome))
	expect_eq(steps, [2, 3, 2, 2, 3, 3, 3, 4, 3, 2, 1, 1], "never below the first step; help that came by itself moves nothing")
	expect_eq(Ladders.rounds(ladder), 12, "every scored round counts")


func test_the_last_step_is_the_top() -> void:
	var ladder := _clutter(3)
	for i in 5:
		Ladders.climb(ladder, &"right")
	expect_eq([Ladders.step(ladder), Ladders.climbed(ladder)], [3, 1.0], "stays there")


func test_a_child_who_got_far_on_one_ladder_starts_higher_on_its_relatives_only() -> void:
	var shadow := TASKS[0].level_by_id(&"shadow").ladder()
	var size := TASKS[0].level_by_id(&"size").ladder()
	for i in shadow.steps.size():
		Ladders.climb(shadow, &"right")
	expect_eq(Ladders.step(size), 1 + floori(0.5 * (size.steps.size() - 1)), "half way up the next matching game")
	expect_eq(Ladders.rounds(size), 0, "not played yet")
	expect_eq(Ladders.step(TASKS[1].levels[0].ladder()), 1, "moving dots start at the beginning")
	Ladders.climb(size, &"wrong")
	expect_eq(Ladders.step(size), floori(0.5 * (size.steps.size() - 1)), "and one miss takes them down from there")


func test_the_next_game_waits_until_the_ladder_has_found_the_child() -> void:
	var ladder := _clutter(8)
	Ladders.climb(ladder, &"right")
	expect(not Ladders.ready(ladder), "still climbing")
	for i in Ladders.FOUND_AFTER:
		Ladders.climb(ladder, &"wrong")
	expect(Ladders.ready(ladder), "low on the ladder, but this is their step: they are not kept from the next game")
	var other := ladder_of("find_other", range(8).map(func(i: int) -> Array: return [{&"clutter": 2.0 + i}, 8.0]))
	for i in 5:
		Ladders.climb(other, &"right")
	expect(Ladders.ready(other), "or once they are most of the way up")


func test_staff_can_move_a_child_and_keep_them_there_and_it_is_saved() -> void:
	var ladder := _clutter(6)
	var reports := record(Events.reported)
	Ladders.move(ladder, 3)
	expect_eq(Ladders.step(ladder), 4, "three up")
	Ladders.climb(ladder, &"right")
	expect_eq(Ladders.step(ladder), 4, "no quick start past where staff put them")
	Ladders.hold(ladder, true)
	for i in 3:
		Ladders.climb(ladder, &"right")
	Ladders.climb(ladder, &"wrong")
	expect_eq(Ladders.step(ladder), 4, "held")
	Save.write()
	Save.reload()
	expect_eq([Ladders.step(ladder), Ladders.held(ladder), Ladders.rounds(ladder)], [4, true, 5], "read back")
	Ladders.hold(ladder, false)
	Ladders.climb(ladder, &"wrong")
	expect_eq(Ladders.step(ladder), 3, "climbing and falling again")
	expect_eq(reports.map(func(args: Array) -> Array: return [args[0], args[1].before, args[1].after, args[1].held]),
		[[&"step_set", 1, 4, false], [&"step_set", 4, 4, true], [&"step_set", 4, 4, false]], "logged")
	Profile.wipe()
	expect_eq(Ladders.step(ladder), 1, "forgotten with the save")


# -- in a session --------------------------------------------------------------

func test_each_round_plays_the_childs_step_and_moves_them() -> void:
	var ladder := _clutter()
	var plan := _plan(FIND, ladder, 3)
	plan.blocks[0].pins.assign({&"size": 0.06})
	await boot(plan)
	var reports := record(Events.reported)
	App.session.run()
	for index in 3:
		expect(await _next_round(index), "round %d" % index)
		var condition := App.session.trial.condition
		expect_eq([condition.step, condition.steps, condition.ladder, condition.value(&"clutter")],
			[index + 1, 4, ladder.id, 2.0 + index], "on step %d" % (index + 1))
		expect_eq(condition.value(&"size"), 0.06, "the block's pin holds on every step")
		await _answer()
	await until(func() -> bool: return not App.session.running)
	var steps := reports.filter(func(args: Array) -> bool: return args[0] == &"step")
	expect_eq(steps.map(func(args: Array) -> Array: return [args[1].before, args[1].after, args[1].outcome]),
		[[1, 2, &"right"], [2, 3, &"right"], [3, 4, &"right"]], "logged")
	expect(Profile.skills().is_empty(), "the skill's staircase stays where it was")


func test_a_session_plan_can_pin_a_level_over_the_ladder() -> void:
	var ladder := _clutter()
	await boot(_plan(FIND, ladder))
	App.session.run()
	await _next_round(0)
	App.session.pin(1.0)
	App.session.restart_round()
	await _next_round(0)
	expect_eq([App.session.trial.condition.step, App.session.trial.condition.value(&"clutter")], [0, 9.0], "the trial's own axis")
	await _answer()
	expect_eq(Ladders.rounds(ladder), 0, "a pinned round moves nobody")


func test_a_round_that_ends_just_after_staff_moved_the_child_moves_nobody() -> void:
	var ladder := _clutter()
	await boot(_plan(FIND, ladder, 2))
	App.session.run()
	await _next_round(0)
	Ladders.move(ladder, 1)
	await _answer()
	await _next_round(1)
	expect_eq([Ladders.step(ladder), Ladders.rounds(ladder)], [2, 0], "where staff put them")
	expect_eq(App.session.trial.condition.step, 2, "and the next round is there")


func test_how_a_round_moves_the_child() -> void:
	await boot()
	var session := App.session
	expect_eq(session.outcome(true, 0, 0, false), &"right", "first time, no help")
	expect_eq(session.outcome(true, 0, 1, false), &"neutral", "first time with help that came by itself: no move")
	expect_eq(session.outcome(true, 0, 1, true), &"wrong", "help the child asked for")
	expect_eq(session.outcome(true, 1, 0, false), &"wrong", "a wrong try")
	expect_eq(session.outcome(false, 0, 0, false), &"wrong", "not solved")


func test_an_answer_before_the_help_of_the_step_shows_is_still_a_helped_step() -> void:
	var ladder := _clutter(4, 0.0)
	await boot(_plan(FIND, ladder))
	var ended := record(Events.trial_ended)
	App.session.run()
	await _next_round(0)
	await _answer()
	expect_eq([ended[0][1], ended[0][2].hint, ended[0][2].first_try], [true, 0, false], "solved, before the help came")


func test_a_slow_child_is_not_pushed_down_by_help_that_came_by_itself() -> void:
	var ladder := _clutter()
	Ladders.move(ladder, 1)
	await boot(_plan(FIND, ladder, 2))
	var reports := record(Events.reported)
	App.session.run()
	await until(_round_running)
	var trial := App.session.trial
	await until(func() -> bool: return trial.hint_level > 0, 10.0)
	await _answer()
	var steps := reports.filter(func(args: Array) -> bool: return args[0] == &"step")
	expect_eq(steps.size(), 1, "the round was scored")
	expect_eq([steps[0][1].outcome, steps[0][1].after], [&"neutral", 2], "the step stays")
	expect(not steps[0][1].first_try, "the research log still says it had help")


func test_a_game_is_finished_when_half_its_rounds_are_solved() -> void:
	await boot(_plan(FIND, _clutter(), 2))
	App.session.run()
	await until(_round_running)
	App.session.trial.finish(false)
	await _next_round(1)
	await _answer()
	await until(func() -> bool: return not App.session.running, 10.0)
	expect(App.session.won, "one of two solved: finished")


# -- help ----------------------------------------------------------------------

func test_help_that_shows_from_the_start_is_part_of_the_step() -> void:
	var ladder := _clutter(4, 0.0)
	Vision.set_help_scale(2.0)
	await boot(_plan(FIND, ladder))
	var reports := record(Events.reported)
	App.session.run()
	await until(_round_running)
	var trial := App.session.trial
	await until(func() -> bool: return trial.hint_level > 0)
	expect(trial.seconds() < trial.SHOW_HELP_AFTER + 0.1, "at once, however patient the child's profile is: %.2f s" % trial.seconds())
	expect_eq(trial.hint_level, FIND.max_hint, "all of it")
	await _answer()
	var steps := reports.filter(func(args: Array) -> bool: return args[0] == &"step")
	expect_eq([steps[0][1].outcome, steps[0][1].after], [&"right", 2], "so a round solved with it moves the child up")


func test_a_child_who_keeps_guessing_gets_help_soon() -> void:
	await boot(_plan(FIND, _clutter(4, 30.0)))
	App.session.run()
	await until(_round_running)
	var trial := App.session.trial
	trial.count_try()
	await wait(trial.HELP_AFTER_WRONG + 0.5)
	expect_eq(trial.hint_level, 0, "one wrong try is just a try")
	trial.count_try()
	await wait(trial.HELP_AFTER_WRONG + 0.5)
	expect_eq(trial.hint_level, 1, "two bring help")
	trial.count_try()
	trial.count_try()
	await wait(trial.HELP_AFTER_WRONG + 0.5)
	expect_eq(trial.hint_level, 2, "two more, all of it")


func test_on_the_last_steps_help_only_comes_when_asked_and_the_child_is_told_how() -> void:
	await boot(_plan(TIDY, ladder_of("tidy_asked", [[{&"things": 3.0}, -1.0], [{&"things": 4.0}, -1.0]])))
	App.session.run()
	await until(_round_running)
	var trial := App.session.trial
	var said := record(Events.said)
	await wait(40.0)
	expect_eq(trial.hint_level, 0, "not by itself")
	expect(said.any(func(args: Array) -> bool: return args[0] == Trial.REMINDER), "reminded how to ask")
	await raise_hand()
	expect_eq(trial.hint_level, 1, "a raised hand brings it")


func test_the_desk_and_the_bookshelf_show_where_a_thing_goes() -> void:
	for def: TrialDef in [DESK, BOOKSHELF]:
		await boot(plan_of(def, 1, false, 0.0))
		App.session.run()
		expect(await until(_round_running, 10.0), "a round")
		var trial := App.session.trial
		await wait(0.6)
		trial.escalate()
		await wait(1.0)
		var guides: Dictionary = trial.get("_guides")
		expect(guides.values().all(func(guide: Node3D) -> bool: return guide.scale.is_equal_approx(Vector3.ONE)), "the first help is only a tip")
		trial.escalate()
		var sizes: Dictionary = trial.get("_sizes")
		var thing: Target = sizes.keys().reduce(func(a: Target, b: Target) -> Target: return b if sizes[b].length() > sizes[a].length() else a)   # the easiest to follow
		var guide: Node3D = guides[trial.get("_keys")[thing]]
		var home: Vector3 = trial.get("_homes")[thing].origin
		var grown := 1.0
		var highest := 0.0
		for i in 60:
			await wait(0.03)
			grown = maxf(grown, guide.scale.x)
			highest = maxf(highest, thing.position.y - home.y)
		expect(grown > 1.1 and highest > 0.03, "%s: the thing hops and its place beats (x%.2f, %.3f m)" % [def.title, grown, highest])
		expect(guides.values().all(func(other: Node3D) -> bool: return other == guide or other.scale.is_equal_approx(Vector3.ONE)), "only its own place")
		var light: MeshInstance3D = trial.get("_light")
		var off := (guide.position - light.position).abs()
		var half := light.get_aabb().size * 0.5
		expect(off[off.max_axis_index()] < 0.1 and int(off.x < half.x) + int(off.y < half.y) + int(off.z < half.z) >= 2,
			"%s: a light behind that place: %s" % [def.title, off])
		await shutdown()


func test_the_first_bookshelf_things_are_easy_to_see() -> void:
	await boot(_plan(BOOKSHELF, ladder_of("bookshelf_two", [[{&"objects": 2.0}, 0.0], [{&"objects": 3.0}, 0.0]])))
	App.session.run()
	var seen: Array[TrialCondition] = []
	for i in 8:
		expect(await until(func() -> bool: return _round_running() and not App.session.trial.condition in seen, 10.0), "a round")
		seen.append(App.session.trial.condition)
		expect(not "pencil" in seen[i].value(&"chosen"), "no thin pencil")
		App.session.restart_round()


func test_a_hand_catches_a_hopping_thing_wherever_it_closes() -> void:
	for def: TrialDef in [TIDY, DESK, BOOKSHELF, SANDWICH]:
		for up: float in [0.0, Hop.HEIGHT]: # where the thing lies while it is up, and the other way round
			await boot(plan_of(def, 1, false, 0.0))
			App.session.run()
			expect(await until(_round_running, 10.0), "a round")
			App.session.trial.escalate()
			App.session.trial.escalate()
			var hop: Hop = App.session.trial.get("_hop")
			var thing := hop._thing
			var lies := hop._home
			var pinch := lies + Vector3.UP * up
			input.point(&"right", pinch + Vector3.UP * App.rig.pointer(&"right").tip_reach, pinch)
			await wait(0.6)
			expect(await until(func() -> bool: return absf(thing.global_position.y - lies.y - Hop.HEIGHT + up) < 0.004), "at the other end")
			var log_ := record(Events.reported)
			input.press(&"right", &"trigger_click", true)
			await frames(3)
			var what := "%s, pinched %.2f m up" % [def.title, up]
			expect(log_.any(func(args: Array) -> bool: return args[0] in [&"taken", &"sandwich_taken"]), "%s: taken" % what)
			expect(absf(thing.global_position.y - pinch.y) < 0.012, "%s: it meets the hand: %.3f" % [what, thing.global_position.y - pinch.y])
			await shutdown()


func test_the_sandwich_shows_which_piece_comes_next() -> void:
	await boot(plan_of(SANDWICH, 1, false, 0.0))
	App.session.run()
	expect(await until(_round_running, 10.0), "a round")
	var trial := App.session.trial
	await wait(0.6)
	trial.escalate()
	trial.escalate()
	var next: String = trial.get("_recipe")[0]
	var things: Dictionary = trial.get("_things")
	var highest := {}
	for i in 60:
		await wait(0.03)
		for key: String in things:
			highest[key] = maxf(highest.get(key, 0.0), things[key].position.y - trial.get("_homes")[key].origin.y)
	for key: String in things:
		expect((highest[key] > 0.03) == (key == next), "%s %s" % [key, "hops" if key == next else "rests"])


# -- what a step can ask of a game -----------------------------------------------

func test_butterflies_speed_up_after_a_catch_and_slow_after_a_miss() -> void:
	await boot(_plan(CATCH, ladder_of("catch_speed", [[{&"speed": 0.12}, 10.0], [{&"speed": 0.3}, 10.0]])))
	App.session.run()
	await until(_round_running)
	var trial := App.session.trial
	var swarm: ButterflySwarm = trial.get("_swarm")
	expect(is_equal_approx(swarm.speed, 0.12), "starts at the step's speed")
	trial.call("_score_circle_contact", 0, Vector3.ZERO, 180.0, true)
	expect(is_equal_approx(swarm.speed, 0.12 * trial.SPEED_UP), "a catch: a little faster")
	trial.set("_quiet_until", 0.0)
	trial.call("_score_circle_contact", 1, Vector3.ZERO, 180.0, false)
	expect(is_equal_approx(swarm.speed, 0.12 * trial.SPEED_UP * trial.SPEED_DOWN), "a chase: slower")
	for i in 30:
		trial.set("_quiet_until", 0.0)
		trial.call("_score_circle_contact", 1, Vector3.ZERO, 180.0, false)
	expect(is_equal_approx(swarm.speed, trial.SPEED_RANGE.x), "never slower than the floor")


func test_the_desk_can_ask_for_two_props_and_keeps_the_notebook_and_pencil() -> void:
	await boot(plan_of(DESK, 1, false, 0.0, null, {&"props": 2.0}))
	App.session.run()
	expect(await until(_round_running, 10.0), "a round")
	var keys: Array = (App.session.trial.get("_keys") as Dictionary).values()
	keys.sort()
	expect_eq(keys, ["notebook", "pencil"], "what the ending needs")
	expect_eq((App.session.trial.get("_guides") as Dictionary).size(), 2, "and only their outlines")


func test_the_bookshelf_can_ask_for_one_object() -> void:
	await boot(plan_of(BOOKSHELF, 1, false, 0.0, null, {&"objects": 1.0}))
	App.session.run()
	expect(await until(_round_running, 10.0), "a round")
	expect_eq((App.session.trial.get("_keys") as Dictionary).size(), 1, "one object")
	expect_eq((App.session.trial.get("_guides") as Dictionary).size(), 1, "one glass shape")


func test_the_sandwich_can_ask_for_one_filling() -> void:
	await boot(plan_of(SANDWICH, 1, false, 0.0, null, {&"fillings": 1.0}))
	App.session.run()
	expect(await until(_round_running, 10.0), "a round")
	var recipe: Array = App.session.trial.get("_recipe")
	expect_eq(recipe.size(), 2, "one filling and the top slice: %s" % [recipe])
	expect_eq(recipe.back(), "bread", "toast closes it")


func test_look_alikes_can_come_even_with_two_things() -> void:
	await boot(plan_of(TIDY, 1, false, 0.0, null, {&"things": 2.0, &"alike": 1.0}))
	App.session.run()
	expect(await until(_round_running, 10.0), "a round")
	var keys: Array = (App.session.trial.get("_key") as Dictionary).values().map(func(key: Variant) -> String: return str(key))
	keys.sort()
	expect(keys in [["ball", "egg"], ["block", "drum"]], "a pair that looks alike: %s" % [keys])


# -- the staff page --------------------------------------------------------------

func test_staff_steer_the_child_from_their_page() -> void:
	var level := TASKS[0].level_by_id(&"shadow")
	await boot(level.plan)
	App.session.run()
	await _next_round(0)
	await wait(1.0)
	var game: Dictionary = (await staff("pause")).game
	expect_eq([game.step, game.steps, game.held, game.about], [1, level.ladder().steps.size(), false, "1 thing, big, help showing"],
		"where the child is")
	game = (await staff("easier")).game
	expect_eq([game.step, Ladders.step(level.ladder())], [1, 1], "nothing below the first step")
	for i in 3:
		await staff("harder")
	game = (await staff("stay")).game
	expect_eq([game.step, game.held], [4, true], "three steps up, and staying")
	expect_eq((App.session.trial.get("_things") as Array).size(), 1, "the paused round waits")
	await staff("resume")
	expect(await until(func() -> bool: return _round_running() and App.session.trial.condition.step == 4), "the round starts again")
	expect_eq([App.session.trial.condition.round_index, (App.session.trial.get("_things") as Array).size()],
		[0, 3], "on the new step, not counted as played")
	App.session.trial.finish(true)
	expect_eq(Ladders.step(level.ladder()), 4, "and stays there")
	await _next_round(1)
	var trial := App.session.trial
	await staff("pause")
	await staff("resume")
	await wait(Facilitator.STEP_SETTLES + 0.3)
	expect(_round_running() and App.session.trial == trial, "a pause alone restarts nothing")
	await staff("adapt")
	expect(not Ladders.held(level.ladder()), "climbing and falling again")


func test_staff_can_set_any_game_before_it_is_played() -> void:
	await boot()
	var page := App.module(&"Facilitator") as Facilitator
	var ordinary := Ladders.all.filter(func(ladder: Ladder) -> bool:
		return String(ladder.id).get_slice(".", 0) not in ["visual_matching", "colour_discrimination"])
	expect_eq(page.more().ladders.map(func(row: Dictionary) -> StringName: return row.id),
		ordinary.map(func(ladder: Ladder) -> StringName: return ladder.id), "only normal game ladders")
	var retired := TASKS[0].level_by_id(&"shadow").ladder()
	await staff("ladder", {id = retired.id, by = 1})
	await staff("ladder_stay", {id = retired.id, on = true})
	expect_eq([Ladders.step(retired), Ladders.held(retired)], [1, false], "retired ladders cannot be changed by a stale page")
	var ladder: Ladder = ordinary[2]
	await staff("ladder", {id = ladder.id, by = 1})
	await staff("ladder_stay", {id = ladder.id, on = true})
	var row: Dictionary = page.more().ladders[2]
	expect_eq([row.step, row.held, row.rounds, Ladders.step(ladder)], [2, true, 0, 2], "the one asked for moves, and stays")
	expect_eq(Ladders.step(ordinary[0]), 1, "no other does")
	await staff("ladder_stay", {id = ladder.id, on = false})
	expect(not Ladders.held(ladder), "and adapts again")
