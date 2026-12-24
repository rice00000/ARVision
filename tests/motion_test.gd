extends TestCase
## The 3D motion task (trials/motion): the sweep classifier, then rounds played
## through SimInput. Particles do not simulate headless, so the shader is
## checked by the parameters the trial sets, not by pixels.

const MotionTrial := preload("res://trials/motion/motion_trial.gd")
const RANDOM := preload("res://trials/motion/motion.tres")
const COMPETING := preload("res://trials/motion/motion_competing.tres")
const WALL := preload("res://trials/motion/motion_demo.tres")
const HEADINGS := [&"right", &"left", &"toward", &"away"]
## A wrong sweep counts once its hand has stopped this long (Pointer.sweep_stop_seconds and a margin).
const SETTLE := 0.55

# -- the classifier -----------------------------------------------------------

func test_classifier_judges_the_level_direction() -> void:
	for flow: Vector3 in MotionTrial.FLOWS:
		var result := _classify(flow * 0.2, flow)
		expect(result.correct, "a sweep along %s is right" % flow)
		expect(is_zero_approx(result.angle_degrees), "no angle error along %s" % flow)
		expect(not _classify(-flow * 0.2, flow).correct, "the opposite sweep is wrong")
	expect(_classify(Vector3(0.2, 0.0, 0.15), Vector3.RIGHT).correct, "a 37 degree drift is within tolerance")
	expect(not _classify(Vector3(0.2, 0.0, 0.18), Vector3.RIGHT).correct, "a 42 degree drift is not")
	expect(not _classify(Vector3(0.0, 0.0, 0.2), Vector3.RIGHT).correct, "a sweep at right angles is wrong")
	expect(is_zero_approx(_classify(Vector3(0.2, 0.15, 0.0), Vector3.RIGHT).angle_degrees), "rising on the way does not count")


# -- the task definitions -----------------------------------------------------

func test_two_defs_share_one_scene_and_split_the_skills() -> void:
	expect_eq(RANDOM.scene, COMPETING.scene, "same scene")
	expect(RANDOM.skill != COMPETING.skill, "separate staircases")
	expect_eq(RANDOM.condition(0.0, 0, false).value(&"competing"), 0.0, "random noise")
	expect_eq(COMPETING.condition(0.0, 0, false).value(&"competing"), 1.0, "competing flow")
	expect_eq(RANDOM.condition(0.0, 0, false).value(&"coherence"), 0.9, "easy end")
	expect(is_equal_approx(RANDOM.condition(1.0, 0, false).value(&"coherence"), 0.15), "hard end")
	expect(RANDOM.hint_after < 0.0 and RANDOM.max_hint == 1, "help only when asked, one level")


func test_competing_flow_keeps_a_strict_majority_at_every_level() -> void:
	for step in 11:
		var condition := COMPETING.condition(step / 10.0, 0, false)
		var signal_dots := roundi(condition.value(&"coherence") * condition.value(&"dots"))
		expect(signal_dots * 2 > condition.value(&"dots"), "level %d/10: %d of %d dots" % [step, signal_dots, condition.value(&"dots")])


func test_plans_run_the_motion_blocks_two_seconds_apart() -> void:
	var motion: SessionPlan = load("res://content/sessions/motion.tres")
	expect_eq(motion.blocks.map(func(block: Block) -> TrialDef: return block.trial), [RANDOM, COMPETING] as Array, "random then competing")
	var demo: SessionPlan = load("res://content/sessions/demo.tres")
	expect(demo.blocks.any(func(block: Block) -> bool: return block.trial == RANDOM), "the demo has a motion block")
	for block in motion.blocks + demo.blocks.filter(func(block: Block) -> bool: return block.trial == RANDOM):
		expect_eq(block.pause_between, 2.0, "time for the success animation")


# -- rounds -------------------------------------------------------------------

func test_direction_is_random_across_rounds_when_not_pinned() -> void:
	await boot(plan_of(RANDOM, 1))
	App.session.run()
	await until(_round_is.bind(0))
	var seen := {}
	for i in 40:
		var condition := RANDOM.condition(0.5, i, false)
		App.session.trial.begin(condition)
		seen[condition.value(&"heading")] = true
	expect_eq(seen.keys().size(), 4, "all four headings come up: %s" % [seen.keys()])
	seen.clear()
	for i in 40:
		var condition := RANDOM.condition(0.5, i, false)
		condition.set_value(&"direction", 5.0)
		App.session.trial.begin(condition)
		seen[condition.value(&"heading")] = true
	expect(seen.size() == 2 and seen.has(&"right") and seen.has(&"left"), "5 draws only lateral headings: %s" % [seen.keys()])
	expect_eq(load("res://trials/motion/motion_demo.tres").condition(0.0, 0, false).value(&"direction"), 5.0, "the tech demo is lateral")


func test_sweeps_as_the_round_starts_are_not_answers() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	var frame: Transform3D = trial.get("_frame")
	var start := App.head().global_position + Vector3(0.2, -0.4, -0.4)
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
	await frames(2)
	await _glide(&"right", start, start + frame.basis.x * 0.25, 0.3) # a hand settling, 0.3 s into the round
	await _glide(&"right", start + frame.basis.x * 0.25, start, 0.3) # and back
	await wait(SETTLE)
	expect(trial.is_running() and ended.is_empty(), "not judged, right as it was")
	expect_eq(trial.tries, 0, "no try, wrong as the way back was")
	expect(not reports.any(func(args: Array) -> bool: return String(args[0]).begins_with("motion_")), "nothing logged")
	await _sweep(&"right", Vector3.RIGHT)
	expect_eq(ended.size(), 1, "the same sweep once the round is under way")


func test_wrong_sweeps_count_tries_and_the_flow_stays() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	var feedback := record(Events.feedback)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	var seed_before: int = trial.condition.value(&"seed")
	await _sweep(&"right", Vector3.LEFT)
	expect(trial.is_running(), "a wrong sweep keeps the round going")
	expect_eq(trial.tries, 1, "counted as a try")
	expect_eq(feedback.back()[0], &"bad", "bad feedback")
	await _sweep(&"left", Vector3.BACK)
	expect_eq(trial.tries, 2, "a sweep at right angles is wrong too")
	expect_eq(trial.condition.value(&"seed"), seed_before, "same stimulus on retries")
	await _sweep(&"right", Vector3.RIGHT)
	expect_eq(ended.size(), 1, "the right sweep ends the round")
	var data: Dictionary = ended[0][2]
	expect(ended[0][1], "eventually right")
	expect_eq(feedback.back()[0], &"good", "good feedback")
	expect_eq(data.tries, 2, "two tries")
	expect_eq(data.first_attempt_correct, false, "the first attempt was wrong")
	expect_eq(data.attempts.map(func(attempt: Dictionary) -> bool: return attempt.correct), [false, false, true] as Array, "every attempt is kept")
	expect(data.first_onset_seconds < data.response_onset_seconds, "onset of the first attempt differs from the last")
	expect(data.gesture_seconds > 0.1 and data.gesture_seconds < 0.25, "judged a moment into the sweep: %s s" % data.gesture_seconds)


func test_the_right_way_wins_at_once() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	App.session.run()
	await until(_round_is.bind(0))
	await wait(MotionTrial.ARM_SECONDS)
	var frame: Transform3D = App.session.trial.get("_frame")
	var start := App.head().global_position + Vector3(0.2, -0.4, -0.4)
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
	await frames(2)
	await _glide(&"right", start, start + frame.basis.x * 0.15, 0.15)
	expect_eq(ended.size(), 1, "won while the hand is still moving")
	var streak: MeshInstance3D = App.session.trial.get_node(^"RightTrail").get_child(0)
	expect(streak.visible, "a streak shows the sweep")
	expect(ended[0][2].attempts[0].distance_metres < 0.15, "after %s m" % ended[0][2].attempts[0].distance_metres)


func test_a_wrong_sweep_counts_once_the_hand_stops() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var feedback := record(Events.feedback)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	await wait(MotionTrial.ARM_SECONDS)
	var frame: Transform3D = trial.get("_frame")
	var start := App.head().global_position + Vector3(0.2, -0.4, -0.4)
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
	await frames(2)
	await _glide(&"right", start, start - frame.basis.x * 0.3, 0.3)
	expect(trial.tries == 0 and feedback.is_empty(), "nothing while the hand moves")
	await wait(SETTLE)
	expect_eq(trial.tries, 1, "a try once it has stopped")
	expect_eq(feedback.back()[0], &"bad", "bad feedback")


func test_a_wind_up_the_other_way_counts_nothing() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	App.session.run()
	await until(_round_is.bind(0))
	await wait(MotionTrial.ARM_SECONDS)
	var frame: Transform3D = App.session.trial.get("_frame")
	var start := App.head().global_position + Vector3(0.2, -0.4, -0.4)
	var back := start - frame.basis.x * 0.4
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
	await frames(2)
	await _glide(&"right", start, back, 0.4) # far back the wrong way, then straight on the right way
	await _glide(&"right", back, start, 0.4)
	expect_eq(ended.size(), 1, "the sweep the right way wins")
	var data: Dictionary = ended[0][2]
	expect(data.first_try and data.tries == 0, "the wind-up is no try")
	expect_eq(data.windups, 1, "but it is counted")
	expect_eq(reports.filter(func(args: Array) -> bool: return args[0] == &"motion_windup").size(), 1, "and logged")


func test_a_sweep_bending_into_the_right_way_is_no_wind_up() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	App.session.run()
	await until(_round_is.bind(0))
	await wait(MotionTrial.ARM_SECONDS)
	var frame: Transform3D = App.session.trial.get("_frame")
	var start := App.head().global_position + Vector3(0.2, -0.4, -0.4)
	var bend := start + frame.basis * Vector3(cos(deg_to_rad(50.0)), 0.0, -sin(deg_to_rad(50.0))) * 0.13
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
	await frames(2)
	await _glide(&"right", start, bend, 0.16) # an arm's arc: 50 degrees off at first
	await _glide(&"right", bend, bend + frame.basis.x * 0.2, 0.25)
	expect_eq(ended.size(), 1, "won once the sweep so far goes the right way")
	expect_eq(ended[0][2].windups, 0, "one sweep, no wind-up")


func test_small_or_vertical_moves_are_no_sweeps() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	var feedback := record(Events.feedback)
	var reports := record(Events.reported)
	var said := record(Events.said)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	var spoken := said.size()
	await _sweep(&"right", Vector3.RIGHT, 0.08)
	await _sweep(&"right", Vector3.UP, 0.3)
	await _sweep(&"left", Vector3.LEFT, 0.08)
	expect(trial.is_running() and trial.tries == 0, "the round goes on, no tries")
	expect(feedback.is_empty() and said.size() == spoken, "nothing judged, nothing said")
	expect(not reports.any(func(args: Array) -> bool: return String(args[0]).begins_with("motion_")), "nothing logged")
	await _sweep(&"right", Vector3.RIGHT)
	expect_eq(ended[0][2].first_attempt_correct, true, "the first sweep wins")


func test_help_makes_every_dot_coherent_and_is_logged() -> void:
	await boot(plan_of(RANDOM, 1, false, 1.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	var feedback := record(Events.feedback)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	var material := _material()
	expect_eq(trial.condition.value(&"signal_dots"), 30, "0.15 of 200 dots")
	expect_eq(material.get_shader_parameter(&"signal_count"), 49, "shown without help: 0.15 of 328 dots, shell included")
	await _sweep(&"right", Vector3.LEFT)
	await raise_hand(&"left")
	expect_eq(trial.hint_level, 1, "a raised hand asks for help")
	expect_eq(material.get_shader_parameter(&"signal_count"), 328, "every dot follows the flow")
	expect_eq(trial.condition.value(&"signal_dots"), 30, "the round's condition keeps what it started at")
	expect_eq(feedback.back()[0], &"hint", "hint feedback")
	await raise_hand(&"left")
	expect_eq(reports.filter(func(args: Array) -> bool: return args[0] == &"hint").size(), 1, "one hint level only")
	await _sweep(&"right", Vector3.RIGHT)
	var data: Dictionary = ended[0][2]
	expect_eq(data.hint, 1, "help is logged")
	expect_eq(data.attempts.map(func(attempt: Dictionary) -> int: return attempt.help), [0, 1] as Array, "help level of each attempt")
	expect_eq(data.attempts.map(func(attempt: Dictionary) -> float: return attempt.coherence_shown), [0.15, 1.0] as Array, "coherence shown with each attempt")


func test_probe_rounds_get_no_help() -> void:
	await boot(plan_of(RANDOM, 1, true, 0.5))
	var reports := record(Events.reported)
	App.session.run()
	await until(_round_is.bind(0))
	var before: int = _material().get_shader_parameter(&"signal_count")
	await raise_hand(&"left")
	expect_eq(App.session.trial.hint_level, 0, "no hint level")
	expect_eq(_material().get_shader_parameter(&"signal_count"), before, "dots unchanged")
	expect(not reports.any(func(args: Array) -> bool: return args[0] == &"hint"), "no hint logged")


func test_a_pause_drops_unfinished_sweeps() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	await wait(MotionTrial.ARM_SECONDS)
	var start := App.head().global_position + Vector3(0.2, -0.4, -0.4)
	var right: Vector3 = (trial.get("_frame") as Transform3D).basis.x
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
	await frames(2)
	await _glide(&"right", start, start + right * 0.08, 0.1) # not long enough yet
	await staff("pause")
	expect(get_tree().paused, "staff pause play")
	await _glide(&"right", start + right * 0.08, start + right * 0.25, 0.2) # finished while paused
	await wait(SETTLE)
	await staff("resume")
	expect(not get_tree().paused, "and on again")
	await wait(SETTLE)
	expect(trial.is_running() and ended.is_empty(), "the sweep through the pause scored nothing")
	# A wrong sweep the hand has not stopped after yet.
	await _glide(&"right", start + right * 0.25, start - right * 0.1, 0.35)
	await staff("pause")
	await wait(SETTLE)
	await staff("resume")
	await wait(SETTLE)
	expect_eq(trial.tries, 0, "the wrong sweep through the pause counts no try")
	expect(not reports.any(func(args: Array) -> bool: return String(args[0]).begins_with("motion_")), "neither was judged")
	await _sweep(&"left", Vector3.RIGHT)
	expect_eq(ended.size(), 1, "the next sweep still works")


func test_tracking_loss_cancels_an_unfinished_sweep() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	await wait(MotionTrial.ARM_SECONDS)
	var start := App.head().global_position + Vector3(0.2, -0.4, -0.4)
	var right: Vector3 = (trial.get("_frame") as Transform3D).basis.x
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
	await frames(2)
	await _glide(&"right", start, start + right * 0.08, 0.1)
	input.track(&"right", false)
	await frames(2)
	input.track(&"right", true)
	await _glide(&"right", start + right * 0.08, start + right * 0.16, 0.1) # on to where it was going
	await wait(SETTLE)
	expect(trial.is_running() and ended.is_empty(), "a sweep through a tracking loss scores nothing")
	expect(not reports.any(func(args: Array) -> bool: return String(args[0]).begins_with("motion_")), "and is not judged")
	# The other hand losing tracking does not matter.
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
	await frames(2)
	await _glide(&"right", start, start + right * 0.08, 0.1)
	input.track(&"left", false)
	await _glide(&"right", start + right * 0.08, start + right * 0.25, 0.2)
	expect_eq(ended.size(), 1, "the other hand's tracking loss changes nothing")


# -- stimulus -----------------------------------------------------------------

func test_cloud_is_placed_ahead_and_judged_in_its_frozen_frame() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 1.0}))
	var ended := record(Events.trial_ended)
	input.look_at(App.head().global_position + Vector3(1, 0, -1))
	await frames(1)
	var eye := App.head().global_position
	var forward := Vector3(-App.head().global_basis.z.x, 0.0, -App.head().global_basis.z.z).normalized()
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	var cloud: GPUParticles3D = trial.get_node(^"Cloud")
	expect((cloud.global_position - (eye + forward * 2.2)).length() < 0.01, "2.2 m ahead at eye height")
	expect((-cloud.global_basis.z).dot(forward) > 0.999, "its -Z points away from the child")
	expect_eq(cloud.amount, 328, "200 lit dots and the fading shell at the same density")
	expect_eq(trial.focus_point(), cloud.global_position, "spotlight views centre on the cloud")
	# Turn the head away: the cloud and its right stay where they were.
	var frozen := cloud.global_transform
	input.look_at(eye + Vector3(-1, 0, -1))
	await frames(1)
	expect(cloud.global_transform.is_equal_approx(frozen), "the cloud stays put")
	var start := eye + Vector3(0.2, -0.4, -0.4)
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
	await wait(MotionTrial.ARM_SECONDS)
	await _glide(&"right", start, start + cloud.global_basis.x * 0.25, 0.3)
	await wait(SETTLE)
	expect(ended.size() == 1 and ended[0][1], "right is the cloud's right, not the turned head's")


func test_shader_gets_the_round_exactly() -> void:
	for def: TrialDef in [RANDOM, COMPETING]:
		await boot(plan_of(def, 1, false, 0.5))
		App.session.run()
		await until(_round_is.bind(0))
		var trial := App.session.trial
		var condition: TrialCondition = trial.condition
		var material := _material()
		var heading := HEADINGS.find(condition.value(&"heading"))
		expect_eq(material.get_shader_parameter(&"flow_direction"), MotionTrial.FLOWS[heading], "%s flow" % def.id)
		expect_eq(material.get_shader_parameter(&"competing_flow"), def == COMPETING, "%s noise model" % def.id)
		expect_eq(material.get_shader_parameter(&"signal_count"), roundi(roundi(condition.value(&"coherence") * 200.0) / 200.0 * 328.0), "%s exact signal share" % def.id)
		expect_eq(material.get_shader_parameter(&"dot_count"), 328, "%s dots, shell included" % def.id)
		expect(is_equal_approx(material.get_shader_parameter(&"margin"), MotionCloud.MARGIN), "%s fading shell" % def.id)
		expect_eq(material.get_shader_parameter(&"trial_seed"), condition.value(&"seed"), "%s seed" % def.id)
		expect(is_equal_approx(material.get_shader_parameter(&"speed"), 0.3), "%s speed" % def.id)
		expect(is_equal_approx(material.get_shader_parameter(&"dot_lifetime"), 0.8), "%s lifetime" % def.id)
		expect_eq(material.get_shader_parameter(&"half_size"), Vector3(0.8, 0.5, 0.8), "%s cloud size" % def.id)
		expect_eq(material.get_shader_parameter(&"alignment"), 0.0, "%s no alignment before an answer" % def.id)
		expect_eq(condition.value(&"flow"), MotionTrial.FLOWS[heading], "%s flow is logged" % def.id)
		await shutdown()


func test_success_aligns_the_dots_until_the_next_round() -> void:
	var plan := plan_of(RANDOM, 2, false, 0.0, null, {&"direction": 1.0})
	plan.blocks[0].pause_between = 2.0
	await boot(plan)
	App.session.run()
	await until(_round_is.bind(0))
	var material := _material()
	await _sweep(&"right", Vector3.LEFT)
	expect_eq(material.get_shader_parameter(&"alignment"), 0.0, "a wrong answer never aligns the dots")
	await _sweep(&"right", Vector3.RIGHT)
	expect(not App.session.trial.is_running(), "round over")
	await wait(1.0)
	expect_eq(material.get_shader_parameter(&"alignment"), 1.0, "aligned and still aligned after the round ended")
	expect(await until(_round_is.bind(1), 3.0), "the next round starts after the pause")
	expect_eq(_material().get_shader_parameter(&"alignment"), 0.0, "reset by the next round's setup")


func test_every_wall_round_uses_the_same_flight_and_matches_the_opening() -> void:
	var plan := plan_of(WALL, 3, false, 0.0, null, {&"direction": 1.0})
	plan.blocks[0].pause_between = 3.0
	await boot(plan)
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	var impacts := func() -> Array: return reports.filter(func(args: Array) -> bool: return args[0] == &"wall_break")
	App.session.run()
	for index in 3:
		var side := 1.0 if index % 2 == 0 else -1.0
		plan.blocks[0].pins[&"direction"] = 1.0 if side > 0.0 else 2.0
		await until(_round_is.bind(index))
		var cloud := App.session.trial.get_node(^"Cloud") as MotionCloud
		var eye := App.head().global_position
		var centre := WallBreak.aim(eye, (cloud.global_position - eye).normalized())
		var material := _material()
		expect_eq(material.get_shader_parameter(&"flight_progress"), -1.0, "the next round starts with a fresh dot field")
		var start := eye + Vector3(0.2, -0.4, -0.4)
		input.set_hand(&"right", Transform3D(Basis.IDENTITY, start))
		await wait(MotionTrial.ARM_SECONDS + 0.05)
		await _glide(&"right", start, start + cloud.global_basis.x * side * 0.20, 0.25)
		expect(ended.size() == index + 1 and ended[index][1], "the sweep scores while the dots fly")
		expect_eq(impacts.call().size(), index, "the wall waits for the dots on every round")
		var target := cloud.to_global(material.get_shader_parameter(&"flight_target"))
		var across: Vector3 = material.get_shader_parameter(&"flight_across")
		var up: Vector3 = material.get_shader_parameter(&"flight_up")
		if index == 2:
			input.look_at(eye + Vector3(0.6, 0.0, -1.0))
		await wait(MotionCloud.FLIGHT_SECONDS)
		var hits: Array = impacts.call()
		expect_eq(hits.size(), index + 1, "the wall breaks after the same short flight")
		if hits.size() == index + 1:
			var hit: Dictionary = hits[index][1]
			expect((hit.at.x - centre.at.x) * side > 0.15 and is_equal_approx(hit.at.z, centre.at.z), "the impact shifts toward the sweep on the same wall")
			expect(target.distance_to(hit.at) < 0.03, "the locked impact matches the dots even after a head turn")
			var footprint := Vector2(across.length(), up.length())
			expect(footprint.is_equal_approx(hit.hole * MotionCloud.IMPACT_FOOTPRINT), "the volley covers the hole's width and height")


func test_round_data_is_valid_json() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 3.0}))
	var ended := record(Events.trial_ended)
	App.session.run()
	await until(_round_is.bind(0))
	await _sweep(&"right", Vector3.BACK)
	var data: Dictionary = ended[0][2]
	var read = JSON.parse_string(JSON.stringify(Log.plain(data)))
	expect(read is Dictionary, "the log line parses")
	expect_eq(read.values.heading, "toward", "heading")
	expect_eq(read.values.plane, "depth", "plane")
	expect_eq(read.values.signal_dots, 180, "signal dots")
	expect_eq(read.values.competing, 0.0, "noise model")
	expect_eq(read.skill, "global_motion", "skill")
	expect(read.attempts[0].direction is Array, "directions are arrays")


# -- helpers ------------------------------------------------------------------

func _classify(displacement: Vector3, expected: Vector3) -> Dictionary:
	return MotionTrial.classify(displacement, expected, 40.0)


func _round_is(index: int) -> bool:
	return App.session.trial != null and App.session.trial.is_running() and App.session.trial.condition.round_index == index


func _material() -> ShaderMaterial:
	return (App.session.trial.get_node(^"Cloud") as GPUParticles3D).process_material


## Sweeps [param side]'s hand [param length] metres along [param flow] (in the
## cloud's frame) at 0.8 m/s, then holds it still long enough for a wrong sweep to count.
func _sweep(side: StringName, flow: Vector3, length := 0.25) -> void:
	var seconds := length / 0.8
	var trial := App.session.trial
	await until(func() -> bool: return not trial.is_running() or trial.seconds() >= MotionTrial.ARM_SECONDS)
	var frame: Transform3D = trial.get("_frame")
	var start := App.head().global_position + Vector3(-0.2 if side == &"left" else 0.2, -0.4, -0.4)
	input.set_hand(side, Transform3D(Basis.IDENTITY, start)) # a jump: the rig never takes it for a sweep
	await frames(2)
	await _glide(side, start, start + frame.basis * flow * length, seconds)
	await wait(SETTLE)


## Moves a hand from [param from] to [param to] over [param seconds], a step per physics tick.
func _glide(side: StringName, from: Vector3, to: Vector3, seconds: float) -> void:
	var steps := maxi(1, roundi(seconds * Engine.physics_ticks_per_second))
	for i in steps:
		input.set_hand(side, Transform3D(Basis.IDENTITY, from.lerp(to, float(i + 1) / steps)))
		await get_tree().physics_frame
