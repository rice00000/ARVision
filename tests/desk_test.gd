extends TestCase

const DESK := preload("res://trials/desk/desk.tres")
const TASK := preload("res://content/tasks/tidy_shelf.tres")


func _start(rounds := 1) -> Trial:
	var plan := plan_of(DESK, rounds, false, 0.0)
	plan.blocks[0].ray = false
	await boot(plan)
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	return App.session.trial


func _tip(point: Vector3, hand := &"right") -> void:
	var along := (point - (App.head().global_position + Vector3.DOWN * 0.2)).normalized()
	input.point(hand, point - along * App.rig.pointer(hand).tip_reach, point)
	await frames(2)


func _take(thing: Target, hand := &"right") -> void:
	await _tip(thing.global_position, hand)
	input.press(hand, &"trigger_click", true)
	await frames(2)


func _drop(point: Vector3, hand := &"right") -> void:
	await _tip(point, hand)
	input.press(hand, &"trigger_click", false)
	await wait(0.45)
	await _tip(App.head().global_position + Vector3(0, -0.15, -0.12), hand)
	await wait(0.3)


func _cell(trial: Trial, key: String) -> Vector3:
	for cell: Dictionary in trial.layout().cells:
		if cell.key == key:
			return cell.position
	return Vector3.ZERO


func test_outline_level_uses_the_desk_and_keeps_saved_identity() -> void:
	var level := TASK.level_by_id(&"outline")
	expect_eq(level.title, "Ready to Study", "desk appears in the existing outline card")
	expect_eq(level.plan.blocks[0].trial, DESK, "the old shelf-outline path is replaced")
	expect_eq(level.plan.blocks[0].rounds, 2, "two desks: room for the level to adapt")
	var props := level.ladder().steps.map(func(step: LadderStep) -> float: return step.values[&"props"])
	expect_eq([props.front(), props.back()], [2.0, 5.0], "two to five props")
	expect(not level.plan.blocks[0].ray, "reach and pinch")


func test_pickup_hover_and_help_never_reveal_the_matching_outline() -> void:
	var trial := await _start()
	var picked := record(Events.picked)
	var feedback := record(Events.feedback)
	var lines: Dictionary = trial.get("_guides")
	var original := {}
	for key: String in lines:
		original[key] = [lines[key].transform, lines[key].material_override]
		expect(lines[key].visible, "all five outlines show from the beginning")
	var thing: Target = trial.get("_things")[0]
	await _take(thing)
	await _tip(_cell(trial, trial.get("_keys")[thing]))
	trial.escalate()
	await wait(0.7)
	expect_eq(picked.size(), 0, "no decision before release")
	expect_eq(feedback.size(), 0, "help does not mark the answer")
	for key: String in lines:
		expect(lines[key].visible and lines[key].transform == original[key][0]
			and lines[key].material_override == original[key][1], "outline stays unchanged: " + key)
	expect(trial.get("_placed").is_empty(), "hovering never snaps the object")


func test_the_first_step_shows_a_hand_carrying_until_one_thing_is_home() -> void:
	var plan := plan_of(DESK, 1, false, 0.0)
	plan.blocks[0].ladder = TASK.level_by_id(&"outline").plan.blocks[0].ladder
	plan.blocks[0].ray = false
	await boot(plan)
	Ladders.hold(plan.blocks[0].ladder, true)  # The regular two-object step, after the introductory single notebook.
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var trial := App.session.trial
	var demo: DemoHand = trial.get("_demo")
	expect(await until(func() -> bool: return demo.visible, 5.0), "the hand shows how, beside the answer the step shows anyway")
	var thing: Target = trial.get("_keys").find_key("notebook")   # the biggest of the two
	var model := thing.get_node(^"Model") as Node3D
	var at_home := model.transform
	expect(await until(func() -> bool: return model.global_position.distance_to(_cell(trial, trial.get("_keys")[thing])) < 0.03, 6.0), "it takes the thing itself to its outline")
	expect(await until(func() -> bool: return demo.shown_frame(thing).origin.distance_to(thing.global_position) < 0.001, 6.0), "and back")
	expect(await until(func() -> bool: return demo.shown_frame(thing).origin.distance_to(thing.global_position) > 0.1, 6.0), "and shows it again")
	var seen := demo.shown_frame(thing).origin
	await _tip(seen)
	input.press(&"right", &"trigger_click", true)
	await frames(2)
	expect(thing in trial.get("_carried").values() and thing.global_position.distance_to(seen) < 0.1, "a child who takes it on its way has it in the hand, there")
	expect(model.transform.is_equal_approx(at_home), "whole again")
	expect(await until(func() -> bool: return not demo.visible, 2.0), "and the teaching hand goes")
	await _drop(_cell(trial, trial.get("_keys")[thing]))
	await wait(0.5)
	expect(trial.get("_placed").has(thing) and not demo.visible, "and does not come back after the first one")


func test_things_that_take_each_others_place_fit_in_it() -> void:
	const Props := preload("res://trials/study_props.gd")
	for kind: String in Props.KINDS:
		for key: String in Props.KINDS[kind]:
			var room := Props.size_of(kind) + Vector3(0.022, 0.01, 0.008)
			var size := Props.size_of(key)
			expect(size.x <= room.x and size.y <= room.y and size.z <= room.z, "%s fits where the %s goes" % [key, kind])
			expect_eq(Props.kind_of(key), kind, "%s has one place" % key)


func test_wrong_drop_returns_and_right_drop_snaps_and_hides_only_its_outline() -> void:
	var trial := await _start()
	var picked := record(Events.picked)
	var thing: Target = trial.get("_things")[0]
	var key: String = trial.get("_keys")[thing]
	var other := "pencil" if key != "pencil" else "notebook"
	var home := thing.global_transform
	await _take(thing)
	await _drop(_cell(trial, other))
	expect_eq(trial.tries, 1, "a wrong outline is a scored attempt")
	expect_eq(picked.size(), 1, "one pick per deliberate drop")
	expect(not picked[0][0].correct, "wrong pairing recorded")
	expect(thing.global_transform.is_equal_approx(home), "wrong thing returns to its tray spot")
	for line: Node3D in trial.get("_guides").values():
		expect(line.visible, "a wrong answer reveals no correct outline")
	await _take(thing)
	await _drop(_cell(trial, key) + Vector3(0.009, 0.025, 0.008))
	expect(trial.get("_placed").has(thing), "a forgiving correct drop snaps into place")
	expect(thing.global_position.distance_to(_cell(trial, key)) < 0.001, "snapped to the clean arrangement")
	expect(not trial.get("_guides")[key].visible, "only its finished outline disappears")
	expect_eq(picked.size(), 2, "second drop logged once")


func test_the_pictures_change_sides_apart_from_the_tray() -> void:
	var trial := await _start(12)
	var seen := {}
	for round_index in 12:
		await until(func() -> bool: return trial.is_running())
		var values: Dictionary = trial.condition.to_log().values
		seen[[values.tray_mirrored, values.pictures_mirrored]] = true
		expect_eq(_cell(trial, "notebook").x > _cell(trial, "pencil").x, values.pictures_mirrored, "the log says which side")
		trial.finish(true)
		await frames(2)
	expect(seen.size() > 2, "a thing's place cannot be learned by heart: %s" % [seen.keys()])


func test_tracking_loss_pause_and_release_off_the_desk_are_unscored() -> void:
	var trial := await _start()
	var thing: Target = trial.get("_things")[0]
	var picked := record(Events.picked)
	await _take(thing)
	input.track(&"right", false)
	await wait(0.4)
	expect(trial.get("_carried").is_empty(), "tracking loss returns the thing")
	input.press(&"right", &"trigger_click", false)
	input.track(&"right", true)
	await wait(0.3)
	await _take(thing)
	get_tree().paused = true
	await frames(2)
	expect(trial.get("_carried").is_empty(), "menu pause drops the unfinished gesture")
	input.press(&"right", &"trigger_click", false)
	get_tree().paused = false
	await wait(0.8)
	await _take(thing)
	await _drop(App.head().global_position + Vector3(0, -0.1, -0.1))
	expect_eq(trial.tries, 0, "off-desk drops and interrupted gestures are unscored")
	expect_eq(trial.fumbles, 2, "but the hand lost from sight and the drop outside are counted; the menu is not")
	expect_eq(picked.size(), 0, "no false picks")


func test_brief_pinch_dropout_is_ignored_and_release_position_is_frozen() -> void:
	var trial := await _start()
	var thing: Target = trial.get("_things")[0]
	var key: String = trial.get("_keys")[thing]
	await _take(thing)
	await _tip(_cell(trial, key))
	input.press(&"right", &"trigger_click", false)
	await wait(0.035)
	input.press(&"right", &"trigger_click", true)
	await wait(0.2)
	expect(trial.get("_carried").get(&"right") == thing, "dropout does not steal the object")
	input.press(&"right", &"trigger_click", false)
	await _tip(App.head().global_position + Vector3(0, -0.1, -0.1))
	await wait(0.5)
	expect(trial.get("_placed").has(thing), "judges the pose at release, even if the hand withdraws")


func test_the_childs_pet_studies_and_a_panda_visits_if_there_is_no_active_pet() -> void:
	var saves := [{pet = &"pet_cat"}, {pet = &"pet_dog"}, {pet = &"pet_panda"}, {pet = &"pet_cat", on = false}, {}]
	var trial := await _start(saves.size())
	var companion := App.module(&"Companion") as Companion
	var cues := record(Events.sound)
	for save: Dictionary in saves:
		await until(func() -> bool: return trial.is_running())
		companion.load_state(save)
		var ending: Node3D = trial.get("_ending")
		expect(ending.get("_actor") == null, "no pet while matching")
		for thing: Target in trial.get("_things"):
			await _take(thing)
			await _drop(_cell(trial, trial.get("_keys")[thing]))
		var expected: StringName = save.get("pet", &"pet_panda") if save.get("on", true) else &"pet_panda"
		expect_eq(ending.get("_actor").scene_file_path, ItemDef.find(expected).scene.resource_path, "study companion for %s" % save)
		cues.clear()
		await wait(5.8)
		expect(cues.any(func(args: Array) -> bool: return args[0] == StringName("%s_glad" % expected)), "happy sound for %s" % expected)


func test_all_five_finish_with_a_pausable_study_animation_once() -> void:
	var trial := await _start()
	var ended := record(Events.trial_ended)
	for thing: Target in trial.get("_things"):
		await _take(thing)
		await _drop(_cell(trial, trial.get("_keys")[thing]))
	expect_eq(ended.size(), 0, "the result waits for the ending")
	expect(trial.layout().celebrating, "all five starts the ending")
	trial.escalate()
	Events.help_requested.emit()   # a hand up for joy
	expect(not trial.help_asked, "nor counts as asking for it")
	expect_eq(trial.hint_level, 0, "help during the ending cannot change the completed matching score")
	var ending: Node3D = trial.get("_ending")
	get_tree().paused = true
	var before: Vector3 = ending.get("_actor").position
	await frames(30)
	expect(ending.get("_actor").position.is_equal_approx(before), "ending freezes with the menu")
	get_tree().paused = false
	await wait(5.8)
	expect_eq(ended.size(), 1, "completed exactly once")
	expect(ended[0][1] and ended[0][2].first_try, "all correct unaided")
	expect_eq(ended[0][2].ending, "studying", "the friend reached the studying phase")
	expect_eq(ended[0][2].puts.size(), 5, "five meaningful decisions recorded")


func test_abandon_during_the_ending_never_awards_a_completion() -> void:
	var trial := await _start()
	var ended := record(Events.trial_ended)
	for thing: Target in trial.get("_things"):
		await _take(thing)
		await _drop(_cell(trial, trial.get("_keys")[thing]))
	App.session.skip_block()
	await wait(6.0)
	expect_eq(ended.size(), 0, "an interrupted celebration cannot finish later")
