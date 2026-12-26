extends TestCase
## Hidden shapes: a wave moves one whole shape, a pinch picks the shape on the card.

const STIR := preload("res://trials/stir/stir.tres")


func _start(rounds := 1, pins: Dictionary[StringName, float] = {&"things": 4.0, &"sway": 0.02}) -> Trial:
	var plan := plan_of(STIR, rounds, false, 0.0)
	plan.blocks[0].ray = false
	plan.blocks[0].pins = pins
	await boot(plan)
	App.session.run()
	await _running()
	return App.session.trial


func _running() -> void:
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())


func _wave(trial: Trial, to_the := 1.0) -> void:
	var across := App.head().global_basis.x * to_the
	var at := App.head().global_position + Vector3(0.0, -0.2, 0.0) - App.head().global_basis.z * 0.3
	for i in 6:
		input.point(&"right", at + across * (i * 0.04 - 0.1), at + across * (i * 0.04 - 0.1) - App.head().global_basis.z)
		await wait(0.04)
	await until(func() -> bool: return trial.layout().moving != "", 1.0)


func _pinch(point: Vector3) -> void:
	var along := (point - (App.head().global_position + Vector3.DOWN * 0.2)).normalized()
	input.point(&"right", point - along * App.rig.pointer(&"right").tip_reach, point)
	await frames(2)
	input.press(&"right", &"trigger_click", true)
	await frames(2)
	input.press(&"right", &"trigger_click", false)
	await frames(2)


func _spot(trial: Trial, asked: bool) -> Vector3:
	var layout: Dictionary = trial.layout()
	for thing: Dictionary in layout.things:
		if (thing.key == layout.asked) == asked:
			return thing.clear
	return Vector3.ZERO


func test_the_board_stands_clear_of_the_table_and_every_shape_crosses_another() -> void:
	var trial := await _start()
	var board: Node3D = trial.get("_board")
	var things: Array[StirShape] = trial.get("_things")
	expect_eq(things.size(), 4, "four shapes")
	expect_eq(things.map(func(thing: StirShape) -> StringName: return thing.kind).filter(
			func(kind: StringName) -> bool: return kind == trial.layout().asked).size(), 1, "one of them is asked for")
	expect_eq((trial.get("_sample") as StirShape).kind, StringName(trial.layout().asked), "the card shows it alone")
	var lowest := board.to_global(Vector3(0.0, -0.13, 0.0)).y
	expect(lowest > App.reality.work_surface().transform.origin.y, "above the table")
	for thing in things:
		var crossed := things.filter(func(other: StirShape) -> bool:
			return other != thing and not Geometry2D.intersect_polygons(thing.outline_on_board(), other.outline_on_board()).is_empty())
		expect(not crossed.is_empty(), "%s crosses another" % thing.kind)
		for corner in thing.outline_on_board():
			expect(absf(corner.x) < 0.17 and absf(corner.y) < 0.13, "%s lies on the board" % thing.kind)


func test_a_beginner_is_shown_a_wave_until_waving() -> void:
	var trial := await _start()
	var demo: DemoHand = trial.get("_demo")
	expect_eq(trial.condition.value(&"taught"), true, "the log says so")
	expect(await until(func() -> bool: return trial.layout().moving != "", 3.0), "a shape goes with the shown wave")
	expect(demo.visible, "a hand waves")
	expect_eq(trial.layout().waves, 0, "it is not the child's")
	var shown: String = trial.layout().moving
	await _wave(trial)
	expect_eq([trial.layout().waves, trial.layout().moving], [1, shown], "the child's own does the same at once")
	expect(await until(func() -> bool: return not demo.visible, 1.0), "and the hand is gone")


func test_a_pinch_on_the_card_is_no_answer_and_points_down() -> void:
	var trial := await _start()
	var said := record(Events.said)
	var card: Vector3 = (trial.get("_sample") as Node3D).global_position
	expect(trial.at_hand(card), "nothing behind the card takes it")
	await _pinch(card)
	expect_eq([trial.answers, trial.fumbles], [0, 1], "no answer")
	expect(not said.is_empty() and said.back()[0].contains("down here"), "the guide says where to look")


func test_a_child_who_waves_is_left_to_find_out() -> void:
	var trial := await _start()
	trial.wait_for_help(2.5)
	await wait(1.5)
	await _wave(trial)
	expect_eq(trial.layout().waves, 1, "a wave")
	await wait(1.8)
	expect_eq(trial.hint_level, 0, "a new shape moved puts help off")
	expect(await until(func() -> bool: return trial.hint_level == 1, 3.0), "then it comes")


func test_a_wave_moves_one_whole_shape_and_the_next_wave_another() -> void:
	var trial := await _start()
	await wait(0.6)
	var things: Array[StirShape] = trial.get("_things")
	var home := things.map(func(thing: StirShape) -> Vector3: return thing.position)
	await _wave(trial)
	var first: String = trial.layout().moving
	expect(first != "", "the wind took one")
	await wait(0.35)
	var moved := range(4).filter(func(i: int) -> bool: return not things[i].position.is_equal_approx(home[i]))
	expect_eq(moved.size(), 1, "one alone")
	expect(await until(func() -> bool: return trial.layout().moving == "", 4.0), "it settles")
	expect(things.all(func(thing: StirShape) -> bool: return thing.position.distance_to(home[things.find(thing)]) < 0.001), "where it was")
	await _wave(trial, -1.0)
	expect(not trial.layout().moving in ["", first], "then another")
	expect_eq(trial.layout().waves, 2, "two waves")


func test_a_hand_reaching_out_is_no_wave() -> void:
	var trial := await _start()
	await wait(0.6)
	var at := App.head().global_position + Vector3(0.05, -0.3, 0.0)
	var ahead := -App.head().global_basis.z
	for i in 8:
		input.point(&"right", at + ahead * i * 0.04, at + ahead * (i * 0.04 + 1.0))
		await wait(0.04)
	await wait(0.3)
	expect_eq([trial.layout().waves, trial.layout().moving], [0, ""], "nothing stirs")


func test_pinching_the_right_shape_ends_the_round_and_the_wrong_one_does_not() -> void:
	var trial := await _start()
	var ended := record(Events.trial_ended)
	await _pinch(_spot(trial, false))
	expect_eq(trial.tries, 1, "a wrong try")
	expect(trial.is_running(), "still playing")
	await wait(1.1)
	await _pinch(trial.layout().board + App.head().global_basis.x * 0.16)
	expect_eq(trial.tries, 1, "a pinch on the bare board is no answer")
	await _pinch(_spot(trial, true))
	expect_eq(ended.size(), 1, "found")
	var data: Dictionary = ended[0][2]
	expect_eq([data.waves, data.tries, data.first_try, data.picks.size()], [0, 1, false, 2], "the log")


func test_help_moves_the_asked_shape_and_then_turns_it_gold() -> void:
	var trial := await _start()
	Events.help_requested.emit()
	expect_eq(trial.layout().moving, trial.layout().asked, "it sways on its own")
	await wait(3.5)
	expect_eq(trial.layout().moving, trial.layout().asked, "on and on")
	Events.help_requested.emit()
	await frames(1)
	var asked: StirShape = trial.get("_asked")
	expect(asked.position.z > 0.01, "in front of the others")
	await _pinch(_spot(trial, false))
	await wait(1.1)
	expect_eq(trial.layout().moving, trial.layout().asked, "help goes on after a wrong try")


func test_the_child_hears_about_waving_once_it_is_needed() -> void:
	var ladder := ladder_of("stir", [[{&"things": 2.0}, 0.0], [{&"things": 2.0}, 8.0], [{&"things": 3.0}, 8.0]])
	var plan := plan_of(STIR, 3)
	plan.blocks[0].ladder = ladder
	plan.blocks[0].ray = false
	await boot(plan)
	var said := record(Events.said)
	App.session.run()
	for index in 3:
		await until(func() -> bool:
			var trial := App.session.trial
			return trial != null and trial.is_running() and trial.condition.round_index == index, 6.0)
		var line: String = said.filter(func(args: Array) -> bool: return String(args[0]).begins_with("Find the")).back()[0]
		expect_eq(line.contains("Wave your hand"), index == 1, "step %d: %s" % [App.session.trial.condition.step, line])
		await _pinch(_spot(App.session.trial, true))


func test_the_next_round_starts_with_a_fresh_heap() -> void:
	var trial := await _start(2)
	await _pinch(_spot(trial, true))
	expect(await until(func() -> bool: return trial.is_running() and trial.condition.round_index == 1, 6.0), "round two")
	await frames(2)
	expect_eq((trial.get("_heap") as Node3D).get_child_count(), 4, "only its own shapes")
	expect_eq([trial.layout().waves, trial.layout().moving], [0, ""], "nothing left over")


func test_a_pinch_at_a_shape_never_presses_the_button_behind_it() -> void:
	var trial := await _start()
	var spot := _spot(trial, false)
	var along := (spot - (App.head().global_position + Vector3.DOWN * 0.2)).normalized()
	var button: Node3D = trial.get("_tutorial_button")
	button.global_transform = Transform3D(Basis.looking_at(along), spot + along * 0.3)
	await wait(0.1)
	var pressed := record(Events.selected)
	await _pinch(spot)
	expect(pressed.all(func(what: Array) -> bool: return not what[1] is UITarget), "no button")
	expect_eq(trial.answers, 1, "the shape")
	await _pinch(spot - along * 0.15)
	expect(pressed.any(func(what: Array) -> bool: return what[1] is UITarget), "pointed at from this side of the board, the button works")
	expect_eq(trial.answers, 1, "and picks no shape")
	button.hide()
	button.position.y -= 10.0
	var cauldron := Target.sphere(&"side_menu", 0.06)
	cauldron.collision_layer = Pointer.SIDE_MENU_LAYER
	app.add_child(cauldron)
	cauldron.global_position = spot + along * 0.3
	var paused := record(Events.side_menu_pinch)
	await _pinch(spot)
	expect(paused.is_empty() and trial.answers == 2, "nor does the cauldron behind the board take it")
	await shutdown()
