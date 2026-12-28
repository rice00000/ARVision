extends TestCase

const SANDWICH := preload("res://trials/sandwich/sandwich.tres")


func test_sandwich_ladder_introduces_the_two_views_without_changing_the_recipe_size() -> void:
	var ladder := FirstVisit.SHELF_TASK.level_by_id(&"sandwich").ladder()
	for i in ladder.steps.size():
		var c := SANDWICH.step_condition(ladder, i + 1, 0, false)
		expect_eq(c.value(&"sample"), [0, 0, 1, 2, 2, 2][i], "sample at step %d" % (i + 1))
		expect_eq(c.value(&"fillings"), [1, 2, 2, 2, 3, 3][i], "fillings preserved")


func test_side_views_reveal_different_overhangs_and_a_tap_does_not_count_as_a_pick() -> void:
	var plan := plan_of(SANDWICH, 2, false, 0.0, null, {&"sample": 2.0})
	plan.blocks[0].ray = false
	await boot(plan)
	App.module(&"Trajectory").set_mode(&"off")
	App.session.play(plan, false, false)
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var trial := App.session.trial
	expect(trial.condition.value(&"sample_demo"), "first time demonstration")
	expect_eq(trial.condition.value(&"observation_mode"), "free", "ordinary games default to free exploration")
	var id := trial.condition.round_id
	var offsets: Array = trial.condition.value(&"sample_offsets_mm")
	expect(offsets[0] * offsets[1] < 0 and offsets[1] * offsets[2] < 0, "staggered left and right")
	await wait(4.0)
	var button: Vector3 = trial.layout().turn_button
	await _move_tip(button + Vector3.UP * 0.12, &"right")
	await _move_tip(button, &"right")
	await frames(4)
	expect_eq(trial.layout().sample_turns, 1, "physical tap")
	expect_eq(trial.answers, 0, "no judgement when looking")
	input.look_at(trial.layout().sample)
	await wait(0.75)
	trial.finish(true)
	await until(func() -> bool: return trial.is_running())
	expect(not trial.condition.value(&"sample_demo"), "no repeated demonstration")
	expect_eq(trial.layout().sample_turns, 0, "no carry-over")
	var data := DataExport.of_this_headset(Profile.id)
	data.path = "user://test_sandwich_%d.zip" % OS.get_process_id()
	expect_eq(data.pack(), OK, "play export without MCAP")
	var zip := ZIPReader.new()
	expect_eq(zip.open(data.path), OK, "play archive")
	var csv := zip.read_file("sandwich_views.csv").get_string_from_utf8()
	expect(csv.contains(id + ",0,start,,multi_angle,free,"), "initial observation linked to round")
	expect(csv.contains(",head,,multi_angle,free,"), "separate head pose changes")
	expect(csv.contains(",turn,,multi_angle,free,demo,"), "introductory rotation")
	expect(csv.contains(",settled,,multi_angle,free,child,53.3,"), "manual rotation")
	zip.close()
	DirAccess.remove_absolute(data.path)


func _start() -> Trial:
	var plan := plan_of(SANDWICH, 1, false, 0.0)
	plan.blocks[0].ray = false
	await boot(plan)
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	return App.session.trial


func _move_tip(point: Vector3, hand: StringName) -> void:
	input.point(hand, point + Vector3.UP * App.rig.pointer(hand).tip_reach, point)
	await frames(2)


func test_only_a_released_layer_is_judged_and_wrong_layers_return() -> void:
	var trial := await _start()
	var layout: Dictionary = trial.layout()
	var wrong: Dictionary = layout.things.filter(func(thing: Dictionary) -> bool: return thing.key != layout.recipe[0])[0]
	var picked := record(Events.picked)
	var feedback := record(Events.feedback)
	var sample: Node3D = trial.get("_sample")
	var sample_poses: Array = sample.find_children("*", "Node3D", true, false).map(func(node: Node3D) -> Transform3D: return node.transform)
	await _move_tip(wrong.centre, &"left")
	input.press(&"left", &"trigger_click", true)
	await _move_tip(layout.plate, &"left")
	trial.escalate()
	await wait(0.17)
	expect_eq(trial.layout().placed, 0, "hover above the plate never auto-places a layer")
	expect(picked.is_empty() and feedback.is_empty(), "pickup, hover and help do not reveal the answer")
	expect_eq(sample.find_children("*", "Node3D", true, false).map(func(node: Node3D) -> Transform3D: return node.transform),
		sample_poses, "giving help leaves the sample unchanged")
	input.press(&"left", &"trigger_click", false)
	await _move_tip(wrong.home, &"left")
	await wait(0.42)
	expect_eq(trial.tries, 1, "drop is judged at the release pose")
	expect_eq(picked.size(), 1, "one measured choice")
	expect_eq(feedback[0][0], &"bad", "an immediate distinct mark and sound")
	expect_eq(trial.layout().placed, 0, "the existing stack is kept")
	var returned: Dictionary = trial.layout().things.filter(func(thing: Dictionary) -> bool: return thing.key == wrong.key)[0]
	expect(returned.centre.is_equal_approx(wrong.home), "the wrong ingredient is ready to pick again")


func test_tracking_pause_and_off_plate_releases_are_unscored() -> void:
	var trial := await _start()
	var picked := record(Events.picked)
	var thing: Dictionary = trial.layout().things[0]
	for reason in ["outside", "pause", "tracking"]:
		await _move_tip(thing.centre, &"right")
		input.press(&"right", &"trigger_click", true)
		await _move_tip(thing.centre + Vector3.UP * 0.13, &"right")
		match reason:
			"outside":
				input.press(&"right", &"trigger_click", false)
			"pause":
				get_tree().paused = true
				await frames(2)
				input.press(&"right", &"trigger_click", false)
				get_tree().paused = false
			"tracking":
				input.track(&"right", false)
				await frames(2)
				input.press(&"right", &"trigger_click", false)
				input.track(&"right", true)
		await wait(0.5)
		var returned: Dictionary = trial.layout().things[0]
		expect(returned.carried == &"" and returned.centre.is_equal_approx(thing.home), reason + " returns to the tray")
	expect(picked.is_empty() and trial.tries == 0, "no spatial choice was made")
