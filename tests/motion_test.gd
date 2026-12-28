extends TestCase
## The 3D motion task (trials/motion): which side a throw means, then rounds played with
## the ball through SimInput. Particles do not simulate headless, so the shader is
## checked by the parameters the trial sets, not by pixels.

const MotionTrial := preload("res://trials/motion/motion_trial.gd")
const RANDOM := preload("res://trials/motion/motion.tres")
const COMPETING := preload("res://trials/motion/motion_competing.tres")
const WALL := preload("res://trials/motion/motion_demo.tres")
const HEADINGS := [&"right", &"left", &"toward", &"away"]
const RIGHT := {&"direction": 1.0}

# -- the side of a throw ------------------------------------------------------

func test_a_throw_means_the_nearest_side_the_dots_can_go() -> void:
	for i in 4:
		expect_eq(_side(MotionTrial.FLOWS[i] * 0.2, 4), i, "along %s" % MotionTrial.FLOWS[i])
	expect_eq(_side(Vector3(0.2, 0.1, -0.15), 2), 0, "a forward, rising throw to the right is still right")
	expect_eq(_side(Vector3(0.0, 0.0, -0.2), 2), -1, "straight ahead is no side when the dots go right or left")
	expect_eq(_side(Vector3(0.05, 0.2, 0.0), 2), -1, "a hand raised for help is no side")
	expect_eq(_side(Vector3(-0.05, -0.2, 0.05), 4), -1, "a hand dropped to the lap is no side")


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


func test_nothing_counts_before_the_ball_is_taken() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, RIGHT))
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	expect(not trial.get_node(^"Cloud").visible, "no dots yet")
	var start := _ball().global_position
	for i in 3: # waving from side to side, through the ball
		await glide(&"right", start + Vector3.LEFT * 0.3, start + Vector3.RIGHT * 0.3, 1.0)
		await glide(&"right", start + Vector3.RIGHT * 0.3, start + Vector3.LEFT * 0.3, 0.4)
	expect(trial.is_running() and trial.tries == 0 and ended.is_empty(), "waving answers nothing")
	expect_eq(_ball().state, ThrowBall.State.WAITING, "and does not take the ball")
	expect(not reports.any(func(args: Array) -> bool: return String(args[0]).begins_with("motion_")), "nothing logged")


func test_a_ball_nobody_takes_is_spoken_of() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, RIGHT))
	var said := record(Events.said)
	App.session.run()
	await until(_round_is.bind(0))
	await wait(MotionTrial.REMIND_GRAB_FIRST + 0.1)
	expect_eq(said.count([MotionTrial.GRAB_LINE]), 1, "what to do, as the first round starts")
	await wait(MotionTrial.REMIND_GRAB_EVERY + 0.1)
	expect_eq(said.count([MotionTrial.GRAB_LINE]), 2, "and again when nothing happens")
	await light_ball(&"right")
	expect_eq(said.count([MotionTrial.THROW_LINE]), 0, "pickup leaves time to watch")
	await wait(MotionTrial.REMIND_THROW_AFTER + 0.1)
	expect_eq(said.back(), [MotionTrial.THROW_LINE], "a reminder if still holding it")
	await wait(MotionTrial.REMIND_GRAB_EVERY + 0.1)
	expect_eq(said.count([MotionTrial.GRAB_LINE]), 2, "not once it is in the hand")
	expect_eq(said.count([MotionTrial.THROW_LINE]), 1, "only one throw reminder")


func test_wall_prompts_follow_the_ball_and_never_start_the_throw() -> void:
	await boot(plan_of(WALL, 1, false, 0.0, null, RIGHT))
	var said := record(Events.said)
	var voice := App.module(&"Voice")
	App.session.run()
	await until(_round_is.bind(0))
	await wait(MotionTrial.REMIND_GRAB_AFTER - 0.2)
	expect(not said.has([MotionTrial.WALL_GRAB_LINE]), "time to find the humming ball unaided")
	await wait(0.3)
	expect_eq(voice.speaking(), MotionTrial.WALL_GRAB_LINE, "where the ball is and what to do")
	await take_ball(&"left")
	expect_eq(voice.speaking(), "", "pickup ends the reach prompt")
	await wait(MotionTrial.WALL_REMIND_AFTER - 0.2)
	expect(not said.has([MotionTrial.THROW_LINE]) and not said.has([MotionTrial.WALL_PUSH_LINE]), "no start command")
	await wait(0.3)
	expect_eq(voice.speaking(), MotionTrial.WALL_PUSH_LINE, "explain the hand movement without giving a side")
	input.track(&"left", false)
	await wait(ThrowBall.LOST_SECONDS + ThrowBall.BACK_SECONDS + 0.1)
	expect_eq(App.session.trial.before_help(), MotionTrial.WALL_GRAB_LINE, "find the returned ball even while the dots remain")
	await take_ball(&"right")
	await throw_now(&"right", Vector3.RIGHT)
	await wait(MotionTrial.WALL_REMIND_AFTER + 0.2)
	expect_eq(said.count([MotionTrial.WALL_GRAB_LINE]), 1, "no reminder after recovering promptly")
	expect_eq(said.count([MotionTrial.WALL_PUSH_LINE]), 1, "a quick throw needs no instruction")


func test_wall_ball_prompts_are_baked_in_both_languages() -> void:
	for line: String in [MotionTutorial.HAND_LINE, MotionTutorial.WAY_LINE, MotionTutorial.ANY_LINE,
			MotionTutorial.FOLLOW_LINE, MotionTrial.WALL_GRAB_LINE, MotionTrial.WALL_PUSH_LINE, MotionTrial.WALL_SIDE_LINE]:
		expect(BakedSpeech.shown(line, "hi") != line, "no English fallback for %s" % line)
		for language: String in ["en", "hi"]:
			var clip := BakedSpeech.stream(line, language)
			expect(clip != null and clip.get_length() > 0.0, "%s speech for %s" % [language, line])
			if line == MotionTrial.WALL_PUSH_LINE and clip:
				expect(MotionTrial.WALL_REMIND_AFTER + clip.get_length() < Trial.REMIND_AFTER, "the %s cue finishes before help" % language)


func test_a_resting_hand_takes_the_ball_and_a_closing_one_at_once() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, RIGHT))
	App.session.run()
	await until(_round_is.bind(0))
	var ball := _ball()
	input.set_hand(&"left", Transform3D(Basis.IDENTITY, ball.global_position))
	await wait(ThrowBall.REST_SECONDS * 0.5)
	expect_eq(ball.state, ThrowBall.State.WAITING, "not yet")
	await wait(ThrowBall.REST_SECONDS * 0.6)
	expect(ball.held() and ball.hand == &"left", "a hand resting on it takes it, no pinch")
	expect(App.session.trial.get_node(^"Cloud").visible, "and the dots start")
	App.session.restart_round()
	await until(func() -> bool: return ball.state == ThrowBall.State.WAITING)
	input.set_hand(&"left", Transform3D(Basis.IDENTITY, ball.global_position + Vector3.LEFT * 0.5))
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, ball.global_position))
	await get_tree().physics_frame
	await get_tree().physics_frame
	input.press(&"right", &"trigger_click", true)
	await wait(0.1)
	expect(ball.held() and ball.hand == &"right", "closing on it takes it at once")
	input.press(&"right", &"trigger_click", false)
	await wait(0.1)
	expect(ball.held(), "and it stays when the pinch drops")


func test_an_immediate_throw_counts_once_without_a_second_grab_or_spoken_cue() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, RIGHT))
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	var said := record(Events.said)
	App.session.run()
	await until(_round_is.bind(0))
	await take_ball(&"right")
	await throw_now(&"right", Vector3.RIGHT)
	expect_eq(ended.size(), 1, "answered at once")
	var data: Dictionary = ended[0][2]
	expect(data.first_try and data.grabs == 1 and data.fumbles == 0, "the first throw counts")
	expect_eq(data.attempts.size(), 1, "one answer")
	expect(data.attempts[0].look_seconds < 0.4, "no minimum viewing time")
	expect(not reports.any(func(args: Array) -> bool: return args[0] == &"motion_early"), "no rejected throw")
	expect(not said.has([MotionTrial.THROW_LINE]), "no cue after the throw")


func test_wall_accepts_a_short_push_from_an_off_centre_pickup() -> void:
	await boot(plan_of(WALL, 1, false, 0.0, null, RIGHT))
	var ended := record(Events.trial_ended)
	App.session.run()
	await until(_round_is.bind(0))
	var ball := _ball()
	var start := ball.global_position + Vector3.LEFT * 0.09
	expect(App.session.trial.at_hand(start), "pinching here cannot select a button behind the ball")
	input.set_hand(&"left", Transform3D(Basis.IDENTITY, start))
	await wait(0.2)
	expect(ball.held(), "brief steady contact is enough")
	await glide(&"left", start, start + Vector3.RIGHT * 0.09, 0.2)
	expect(ball.held(), "small adjustments and settling are free")
	await glide(&"left", start + Vector3.RIGHT * 0.09, start + Vector3.RIGHT * 0.12, 0.1)
	await frames(2)
	expect_eq(ended.size(), 1, "the opposite hand can answer with a 12 cm push")
	var attempt: Dictionary = ended[0][2].attempts[0]
	expect(attempt.correct and attempt.direction.is_equal_approx(Vector3.RIGHT), "measured from the palm's start")
	expect(attempt.distance_metres <= 0.121, "the settling ball did not set the distance")


func test_moves_round_the_lit_ball_are_free() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, RIGHT))
	var ended := record(Events.trial_ended)
	App.session.run()
	await until(_round_is.bind(0))
	await light_ball(&"right")
	var at := App.rig.hand(&"right").global_position
	var right: Vector3 = (App.session.trial.get("_frame") as Transform3D).basis.x
	await glide(&"right", at, at - right * 0.14, 0.15) # a wind-up the wrong way
	await glide(&"right", at - right * 0.14, at + right * 0.1, 0.2)
	expect(ended.is_empty() and App.session.trial.tries == 0, "nothing said yet")
	await glide(&"right", at + right * 0.1, at + right * 0.25, 0.15)
	expect(ended.size() == 1 and ended[0][2].first_try, "the way it leaves is the answer")
	var attempt: Dictionary = ended[0][2].attempts[0]
	expect(attempt.side == &"right" and attempt.hand == &"right", "logged with its side and hand")
	expect(attempt.look_seconds == attempt.answer_seconds and attempt.look_seconds > 0.3, "timed from pickup")


func test_a_wrong_throw_shows_the_way_and_draws_a_new_one() -> void:
	await boot(plan_of(RANDOM, 1, false, 1.0, null, RIGHT))
	var ended := record(Events.trial_ended)
	var feedback := record(Events.feedback)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	var seed_before: int = trial.condition.value(&"seed")
	await throw_ball(&"right", Vector3.LEFT)
	expect(trial.is_running() and trial.tries == 1, "a try, and the round goes on")
	expect_eq(feedback.back()[0], &"bad", "bad feedback")
	expect_eq(_material().get_shader_parameter(&"signal_count"), 328, "every dot shows the way they went")
	var at := App.rig.hand(&"right").global_position
	await glide(&"right", at, at + Vector3.RIGHT * 0.6, 0.4)
	expect(trial.is_running() and trial.tries == 1, "going back the other way answers nothing")
	expect(await until(func() -> bool: return _ball().state == ThrowBall.State.WAITING), "the ball comes back")
	expect(not trial.get_node(^"Cloud").visible, "the dots are gone until it is taken")
	expect(trial.condition.value(&"seed") != seed_before, "and are drawn again")
	expect_eq(_material().get_shader_parameter(&"signal_count"), 49, "at the same coherence")
	await throw_ball(&"left", Vector3.RIGHT)
	var data: Dictionary = ended[0][2]
	expect(ended[0][1] and data.tries == 1, "right on the second")
	expect_eq(feedback.back()[0], &"good", "good feedback")
	expect_eq(data.first_attempt_correct, false, "the first attempt was wrong")
	expect_eq(data.attempts.map(func(attempt: Dictionary) -> bool: return attempt.correct), [false, true] as Array, "every attempt is kept")
	expect_eq(data.attempts.map(func(attempt: Dictionary) -> StringName: return attempt.side), [&"left", &"right"] as Array, "with the side it went")


func test_a_throw_to_no_side_is_no_answer() -> void:
	await boot(plan_of(WALL, 1, false, 0.0))
	var reports := record(Events.reported)
	var said := record(Events.said)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	for way: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.FORWARD]:
		await throw_ball(&"right", way)
		expect(trial.is_running() and trial.tries == 0, "%s answers nothing" % way)
		expect_eq(said.back(), [MotionTrial.WALL_SIDE_LINE], "explain sideways motion without choosing a side")
	var dropped := reports.filter(func(args: Array) -> bool: return args[0] == &"motion_dropped")
	expect_eq(dropped.map(func(args: Array) -> StringName: return args[1].reason), [&"no_side", &"no_side", &"no_side"] as Array, "logged")


func test_a_lost_round_is_too_hard_only_for_a_child_who_can_throw() -> void:
	await boot(plan_of(RANDOM, 4, false, 0.0, null, RIGHT))
	App.session.run()
	await until(_round_is.bind(0))
	expect(not _lose(), "never took the ball")
	await until(_round_is.bind(1))
	await take_ball(&"right")
	await throw_now(&"right", Vector3.UP)
	expect(not _lose(), "only dropped the ball")
	await until(_round_is.bind(2))
	await light_ball(&"right")
	expect(_lose(), "had the ball lit and did not throw")
	await until(_round_is.bind(3))
	await throw_ball(&"right", Vector3.LEFT)
	expect(_lose(), "threw the wrong way")


func test_help_makes_every_dot_coherent_and_is_logged() -> void:
	await boot(plan_of(RANDOM, 1, false, 1.0, null, RIGHT))
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	var feedback := record(Events.feedback)
	var said := record(Events.said)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	var material := _material()
	expect_eq(trial.condition.value(&"signal_dots"), 30, "0.15 of 200 dots")
	await raise_hand(&"left")
	expect(trial.hint_level == 0 and not trial.help_asked, "help is no use before the ball is taken")
	expect_eq(said.back()[0], MotionTrial.GRAB_LINE, "so it is told what to do first")
	await light_ball(&"right")
	expect_eq(material.get_shader_parameter(&"signal_count"), 49, "shown without help: 0.15 of 328 dots, shell included")
	await raise_hand(&"left")
	expect_eq(trial.hint_level, 1, "a raised hand asks for help")
	expect_eq(material.get_shader_parameter(&"signal_count"), 328, "every dot follows the flow")
	expect_eq(trial.condition.value(&"signal_dots"), 30, "the round's condition keeps what it started at")
	expect_eq(feedback.back()[0], &"hint", "hint feedback")
	await raise_hand(&"left")
	expect_eq(reports.filter(func(args: Array) -> bool: return args[0] == &"hint").size(), 1, "one hint level only")
	trial.help_asked = false
	await raise_hand(&"left")
	expect(not trial.help_asked, "a hand up with no help left to give asks for nothing")
	await throw_ball(&"right", Vector3.LEFT)
	await throw_ball(&"right", Vector3.RIGHT)
	var data: Dictionary = ended[0][2]
	expect_eq(data.hint, 1, "help is logged")
	expect_eq(data.attempts.map(func(attempt: Dictionary) -> int: return attempt.help), [1, 1] as Array, "help level of each attempt")
	expect_eq(data.attempts.map(func(attempt: Dictionary) -> float: return attempt.coherence_shown), [1.0, 1.0] as Array, "help stays for the next dots")
	expect(is_equal_approx(data.coherence_start, 0.15), "and the round's own coherence is kept")


func test_probe_rounds_get_no_help() -> void:
	await boot(plan_of(RANDOM, 1, true, 0.5))
	var reports := record(Events.reported)
	App.session.run()
	await until(_round_is.bind(0))
	await light_ball(&"right")
	var before: int = _material().get_shader_parameter(&"signal_count")
	await raise_hand(&"left")
	expect_eq(App.session.trial.hint_level, 0, "no hint level")
	expect_eq(_material().get_shader_parameter(&"signal_count"), before, "dots unchanged")
	expect(not reports.any(func(args: Array) -> bool: return args[0] == &"hint"), "no hint logged")


func test_a_pause_or_a_lost_hand_brings_the_ball_back() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, RIGHT))
	var ended := record(Events.trial_ended)
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	await light_ball(&"right")
	var at := App.rig.hand(&"right").global_position
	await staff("pause")
	expect(get_tree().paused, "staff pause play")
	await glide(&"right", at, at + Vector3.LEFT * 0.4, 0.3)
	await staff("resume")
	expect(await until(func() -> bool: return _ball().state == ThrowBall.State.WAITING), "the ball went back")
	expect(trial.is_running() and trial.tries == 0, "a throw through the pause answers nothing")
	await light_ball(&"right")
	input.track(&"right", false)
	await wait(ThrowBall.LOST_SECONDS * 0.5)
	expect(_ball().held(), "it waits a moment for a hand that is lost")
	await wait(ThrowBall.LOST_SECONDS)
	expect(not _ball().held() and trial.tries == 0, "then goes back")
	input.track(&"right", true)
	await light_ball(&"right")
	input.track(&"right", false)
	await wait(0.2)
	at = App.rig.hand(&"right").global_position
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, at + (trial.get("_frame") as Transform3D).basis.x * 0.3))
	input.track(&"right", true)
	await wait(0.1)
	expect(ended.size() == 1 and ended[0][1], "a throw too fast to track counts where the hand is seen again")


# -- stimulus -----------------------------------------------------------------

func test_cloud_is_placed_ahead_and_judged_in_its_frozen_frame() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, RIGHT))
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
	await light_ball(&"right")
	var from := App.rig.hand(&"right").global_position
	await glide(&"right", from, from + cloud.global_basis.x * 0.3, 0.3)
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
	var plan := plan_of(RANDOM, 2, false, 0.0, null, RIGHT)
	plan.blocks[0].pause_between = 2.0
	await boot(plan)
	App.session.run()
	await until(_round_is.bind(0))
	var material := _material()
	await throw_ball(&"right", Vector3.LEFT)
	expect_eq(material.get_shader_parameter(&"alignment"), 0.0, "a wrong answer never aligns the dots")
	await throw_ball(&"right", Vector3.RIGHT)
	expect(not App.session.trial.is_running(), "round over")
	await wait(1.0)
	expect_eq(material.get_shader_parameter(&"alignment"), 1.0, "aligned and still aligned after the round ended")
	expect(await until(_round_is.bind(1), 3.0), "the next round starts after the pause")
	expect_eq(_material().get_shader_parameter(&"alignment"), 0.0, "reset by the next round's setup")


func test_a_new_player_learns_the_throw_before_the_first_ladder_round() -> void:
	var plan: SessionPlan = load("res://content/tasks/break_wall.tres").level_by_id(&"steady_flow").plan
	await boot(plan)
	MotionTutorial.forget()
	App.session.run()
	await until(_round_is.bind(0))
	var trial := App.session.trial
	var lesson := trial.get_node(^"MotionTutorial") as MotionTutorial
	expect(lesson != null and _ball().state == ThrowBall.State.AWAY, "the lesson comes first")
	await wait(1.0)
	expect_eq(trial.seconds(), 0.0, "and spends no round time")
	MotionTutorial.mark_taught()
	lesson.stop()
	expect(await until(func() -> bool: return _ball().state == ThrowBall.State.WAITING), "then the round's ball is there")
	App.session.restart_round()
	await until(_round_is.bind(0))
	expect(trial.get_node_or_null(^"MotionTutorial") == null or lesson.is_queued_for_deletion(), "once only")
	App.session.stop()


func test_three_right_throws_break_the_wall() -> void:
	var plan := plan_of(WALL, 4, false, 0.0, null, RIGHT)
	plan.blocks[0].pause_between = 1.0
	await boot(plan)
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	var breaks := func() -> int: return reports.filter(func(args: Array) -> bool: return args[0] == &"wall_break").size()
	App.session.run()
	var wall: WallBreak
	for index in 4:
		await until(_round_is.bind(index))
		var trial := App.session.trial
		var cloud := trial.get_node(^"Cloud") as MotionCloud
		var material := _material()
		expect_eq(material.get_shader_parameter(&"flight_progress"), -1.0, "each round starts with a fresh dot field")
		if index == 1:
			await throw_ball(&"right", Vector3.LEFT)
			expect_eq(wall.cracks, 1, "a wrong throw takes no crack away")
		await light_ball(&"right")
		if index in [1, 2]:
			var shards := wall.get_node(^"Shards") as MeshInstance3D
			expect_eq((shards.material_override as ShaderMaterial).get_shader_parameter(&"strength"), 0.0, "no old crack even on immediate pickup")
		await throw_now(&"right", Vector3.RIGHT)
		expect(ended.size() == index + 1 and ended[index][1], "the throw scores while the dots fly")
		if index in [0, 3]:
			wall = trial.get("_wall")
			expect(wall != null and wall.cracks == 0, "a whole wall")
		await wait(MotionCloud.FLIGHT_SECONDS)
		expect_eq(wall.cracks, [1, 2, 2, 1][index], "hits that have cracked it, round %d" % (index + 1))
		expect_eq(breaks.call(), 1 if index >= 2 else 0, "it breaks on the third")
		expect_eq(wall.broken, index == 2, "and only then")
		var target := cloud.to_global(material.get_shader_parameter(&"flight_target"))
		expect(_ball().global_position.distance_to(target) < 0.01, "the ball and the dots arrive together")
		expect(target.distance_to(wall.impact_point(Vector3.RIGHT)) < 0.03, "the dots hit where it cracks")
		expect(target.x > wall.global_position.x + 0.5, "the cloud finishes off centre on the thrown side")


func test_round_data_is_valid_json() -> void:
	await boot(plan_of(RANDOM, 1, false, 0.0, null, {&"direction": 3.0}))
	var ended := record(Events.trial_ended)
	App.session.run()
	await until(_round_is.bind(0))
	await throw_ball(&"right", Vector3.BACK)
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

func _side(way: Vector3, sides: int) -> int:
	return ThrowBall.side(way, MotionTrial.FLOWS.slice(0, sides), RANDOM.condition(0.0, 0, false).value(&"tolerance"))


func _round_is(index: int) -> bool:
	return App.session.trial != null and App.session.trial.is_running() and App.session.trial.condition.round_index == index


func _material() -> ShaderMaterial:
	return (App.session.trial.get_node(^"Cloud") as GPUParticles3D).process_material


## Runs the round out of time; whether it was lost to the dots.
func _lose() -> bool:
	App.session.trial.finish(false, {timed_out = true})
	return App.session.trial.too_hard()


func _ball() -> ThrowBall:
	return App.session.trial.get_node(^"Ball")
