extends TestCase
## Hidden shapes: solid bodies, rotation, reaching, help and scoring.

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
	expect(trial.layout().turning, "a turn started")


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


func test_six_solid_meshes_and_depth_sensitive_pinches() -> void:
	for kind in StirShape.NAMES:
		var toy := StirShape.new(kind, 0.1, Color.RED)
		add_child(toy)
		toy.transform = Transform3D(Basis.from_euler(Vector3(-0.3, 0.7, 0.1)), Vector3(2, 1, 1))
		var box := (toy.get_child(0) as MeshInstance3D).get_aabb()
		expect(box.size.z > 0.4, "%s has volume" % kind)
		expect_eq(toy.gap_at(toy.global_position), 0.0, "%s at its centre" % kind)
		expect(toy.gap_at(toy.to_global(Vector3(0, 0, 0.1))) > 0.04, "%s in front of it" % kind)
		expect(toy.gap_at(toy.to_global(Vector3(0.09, 0, 0))) > 0.025, "%s to the side" % kind)
		if kind == &"moon":
			expect(toy.gap_at(toy.to_global(Vector3(0.031, 0, 0))) > 0.015, "empty part of the crescent")
		toy.free()


func test_toys_stand_apart_in_depth_and_turn_with_the_table_not_the_head() -> void:
	var trial := await _start(1, {&"things": 5.0, &"size": 0.116, &"sway": 0.004})
	var things: Array[StirShape] = trial.get("_things")
	expect_eq(things.size(), 5, "five solids")
	expect_eq(things.filter(func(t: StirShape) -> bool: return t.kind == trial.layout().asked).size(), 1, "one match")
	expect_eq((trial.get("_sample") as StirShape).kind, StringName(trial.layout().asked), "same shape in the locket")
	var near := -INF
	var far := INF
	var where := things[0].global_position
	for toy in things:
		near = maxf(near, toy.position.z)
		far = minf(far, toy.position.z)
		expect(toy.global_position.y - 0.07 > App.reality.work_surface().transform.origin.y, "above table")
		expect_eq(trial.call("_pinched", toy.global_position), toy, "each body can be picked")
		for other in things:
			if other != toy:
				expect(toy.position.distance_to(other.position) > toy.size, "separate sockets")
	expect(near - far > 0.18, "real depth between rows")
	input.set_head(App.head().global_transform.translated_local(Vector3.RIGHT * 0.09))
	await frames(3)
	expect_eq(things[0].global_position, where, "leaning changes the view, not the toy")


func test_a_beginner_is_shown_a_wave_until_waving() -> void:
	var trial := await _start()
	var demo: DemoHand = trial.get("_demo")
	expect_eq(trial.condition.value(&"taught"), true, "the log says so")
	await wait(1.9)
	expect(demo.visible, "a hand waves")
	expect_eq(trial.layout().waves, 0, "it is not the child's")
	await _wave(trial)
	expect_eq(trial.layout().waves, 1, "the child's own counts at once")
	expect(await until(func() -> bool: return not demo.visible, 1.0), "the hand is gone")


func test_a_probe_has_no_demo_even_on_the_first_visit() -> void:
	var plan := plan_of(STIR, 1, true)
	plan.blocks[0].ray = false
	await boot(plan)
	App.session.run()
	await _running()
	var trial := App.session.trial
	var where := _spot(trial, true)
	await wait(2.0)
	Events.help_requested.emit()
	expect(not (trial.get("_demo") as DemoHand).visible, "no hand")
	expect_eq(trial.hint_level, 0, "no help")
	expect_eq(_spot(trial, true), where, "no automatic rotation")


func test_a_pinch_on_the_sample_is_no_answer_and_points_down() -> void:
	var trial := await _start()
	var said := record(Events.said)
	var sample: Vector3 = (trial.get("_sample") as Node3D).global_position
	expect(trial.at_hand(sample), "nothing behind the sample takes it")
	await _pinch(sample)
	expect_eq([trial.answers, trial.fumbles], [0, 1], "no answer")
	expect(not said.is_empty() and said.back()[0].contains("down here"), "the guide says where to look")


func test_a_quiet_wave_does_not_rotate_the_toys_or_restart_help() -> void:
	var trial := await _start()
	trial.wait_for_help(30.0)
	await wait(4.0)
	var due := trial._hint_at
	var rotor: Node3D = trial._carousel.rotor
	var start := rotor.rotation.y
	expect(await until(func() -> bool: return trial._demonstrated, 12.0), "a gesture after quiet")
	expect(await until(func() -> bool: return trial._demo.visible), "hand only")
	await wait(DemoHand.FADE_SECONDS + 0.6)
	expect(is_equal_approx(rotor.rotation.y, start), "nothing moves out of reach")
	expect_eq(trial._hint_at, due, "no new deadline")
	await _wave(trial)
	expect_eq(trial._demo._mode, DemoHand.Mode.NONE, "child takes over")


func test_a_long_instruction_does_not_start_just_before_a_spoken_hint() -> void:
	var trial := await _start()
	await wait(4.0)
	Vision.set_language("hi")
	App.module(&"Voice").skip()
	trial.step_changed()
	trial.wait_for_help(Trial.REPEAT_AFTER + 0.5)
	var said := record(Events.said)
	await wait(Trial.REPEAT_AFTER + 0.8)
	expect_eq(trial.hint_level, 1, "hint still on time")
	expect_eq(said.size(), 1, "no second line competing with the hint")
	expect(not said.has([trial._step_line()]), "no clipped target name")


func test_a_child_who_waves_is_left_to_find_out() -> void:
	var trial := await _start()
	trial.wait_for_help(2.5)
	await wait(1.5)
	await _wave(trial)
	expect_eq(trial.layout().waves, 1, "a wave")
	await wait(1.8)
	expect_eq(trial.hint_level, 0, "exploring delays help")
	expect(await until(func() -> bool: return trial.hint_level == 1, 3.0), "then it comes")


func test_one_sweep_turns_the_whole_set_one_slot_and_the_opposite_reverses_it() -> void:
	var trial := await _start()
	await wait(0.6)
	var toys: Array[StirShape] = trial.get("_things")
	# The toy by the fingertips can lift 6 mm above its slot.
	var slot := func(t: StirShape) -> Vector2: return Vector2(t.position.x, t.position.z)
	var home := toys.map(slot)
	await _wave(trial)
	await wait(0.65)
	expect_eq(trial.layout().waves, 1, "a sweep only turns once")
	for i in toys.size():
		expect(slot.call(toys[i]).distance_to(home[(i + 1) % toys.size()]) < 0.001, "one slot right")
	await _wave(trial, -1.0)
	await wait(0.65)
	expect_eq(trial.layout().waves, 2, "two waves")
	for i in toys.size():
		expect(slot.call(toys[i]).distance_to(home[i]) < 0.001, "one slot left")


func test_a_hand_reaching_out_is_no_wave() -> void:
	var trial := await _start()
	await wait(0.6)
	var at := App.head().global_position + Vector3(0.05, -0.3, 0.0)
	var ahead := -App.head().global_basis.z
	for i in 8:
		input.point(&"right", at + ahead * i * 0.04, at + ahead * (i * 0.04 + 1.0))
		await wait(0.04)
	await wait(0.3)
	expect_eq([trial.layout().waves, trial.layout().turning], [0, false], "nothing stirs")


func test_pinching_the_right_shape_ends_the_round_and_the_wrong_one_does_not() -> void:
	var trial := await _start()
	var ended := record(Events.trial_ended)
	await _pinch(_spot(trial, false))
	expect_eq(trial.tries, 1, "a wrong try")
	expect(trial.is_running(), "still playing")
	await wait(1.1)
	await _pinch(trial.focus_point() + App.head().global_basis.x * 0.25)
	expect_eq(trial.tries, 1, "a pinch in empty space is no answer")
	await _pinch(_spot(trial, true))
	expect_eq(ended.size(), 1, "found")
	var data: Dictionary = ended[0][2]
	expect_eq([data.waves, data.tries, data.first_try, data.picks.size()], [0, 1, false, 2], "the log")


func test_help_brings_the_target_to_the_front_then_highlights_it() -> void:
	var trial := await _start()
	Events.help_requested.emit()
	await wait(0.7)
	var asked: StirShape = trial.get("_asked")
	var y := asked.position.y
	await wait(0.4)
	expect(asked.position.z > 0.095 and absf(y - asked.position.y) > 0.003, "front, bobbing")
	expect_eq(trial.layout().waves, 0, "help is not a gesture")
	Events.help_requested.emit()
	await _pinch(_spot(trial, false))
	await wait(0.7)
	expect_eq(trial.hint_level, 2, "still helping after a wrong try")
	await _pinch(asked.global_position)
	expect(not trial.is_running(), "the helped toy is still grabbable")


func test_the_match_flies_into_the_locket_even_after_a_short_pinch() -> void:
	var plan := plan_of(STIR, 1)
	plan.blocks[0].ray = false
	plan.blocks[0].pause_between = 1.5
	await boot(plan)
	App.session.run()
	await _running()
	var trial := App.session.trial
	var toy: StirShape = trial.get("_asked")
	var sample: StirShape = trial.get("_sample")
	await _pinch(toy.global_position)
	await wait(0.85)
	expect(not sample.visible, "won toy replaces the sample")
	expect(toy.global_position.distance_to(sample.global_position) < 0.001, "in the locket")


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


func test_the_next_round_starts_with_a_fresh_carousel() -> void:
	var trial := await _start(2)
	await wait(2.0)
	await _pinch(_spot(trial, false))
	await _pinch(_spot(trial, true))
	expect(await until(func() -> bool: return trial.is_running() and trial.condition.round_index == 1, 6.0), "round two")
	await frames(2)
	expect_eq(trial.choices(), 4, "only its own shapes")
	expect_eq([trial.layout().waves, trial.layout().turning], [0, false], "nothing left over")
	await wait(0.6)
	await _wave(trial)
	expect_eq(trial.layout().waves, 1, "last round's wrong pick cannot block a turn")


func test_a_pinch_at_a_shape_never_presses_the_button_behind_it() -> void:
	var trial := await _start()
	var spot := _spot(trial, false)
	for toy: StirShape in trial.get("_things"):
		if toy.kind != trial.layout().asked and toy.position.z > 0.0:
			spot = toy.global_position
			break
	var along := (spot - (App.head().global_position + Vector3.DOWN * 0.2)).normalized()
	var button := EntryButton.new()
	app.add_child(button)
	button.setup("Menu", &"menu", Color.WHITE, Vector2(0.2, 0.06), 0.01)
	button.global_transform = Transform3D(Basis.looking_at(along), spot + along * 0.3)
	await wait(0.1)
	var pressed := record(Events.selected)
	await _pinch(spot)
	expect(pressed.all(func(what: Array) -> bool: return not what[1] is UITarget), "no button")
	expect_eq(trial.answers, 1, "the shape")
	await _pinch(spot - along * 0.15)
	expect(pressed.any(func(what: Array) -> bool: return what[1] is UITarget), "pointed at from this side of the carousel, the button works")
	expect_eq(trial.answers, 1, "and picks no shape")
	button.hide()
	button.position.y -= 10.0
	var cauldron := Target.sphere(&"side_menu", 0.06)
	cauldron.collision_layer = Pointer.SIDE_MENU_LAYER
	app.add_child(cauldron)
	cauldron.global_position = spot + along * 0.3
	var paused := record(Events.side_menu_pinch)
	await _pinch(spot)
	expect(paused.is_empty() and trial.answers == 2, "nor does the cauldron behind the carousel take it")
	await shutdown()
