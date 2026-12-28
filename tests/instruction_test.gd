extends TestCase
## A missed instruction is recoverable without a gesture or an answer cue.

const FIND := preload("res://trials/find/find.tres")
const WALL := preload("res://trials/motion/motion_demo.tres")
const TIDY := preload("res://trials/tidy/tidy.tres")
const STIR := preload("res://trials/stir/stir.tres")
const BUTTERFLY := preload("res://trials/butterfly/butterfly.tres")


func _start(kind: TrialDef, pins := {}, probe := false) -> Trial:
	await boot(plan_of(kind, 1, probe, 0.0, null, pins))
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var trial := App.session.trial
	trial.wait_for_help(35.0)
	App.module(&"Voice").skip()
	return trial


func test_the_target_returns_once_after_quiet_and_leaves_the_score_untouched() -> void:
	var trial := await _start(FIND)
	var said := record(Events.said)
	var events := record(Events.reported)
	var voice := App.module(&"Voice")
	var due := trial._hint_at
	var target := "Find the %s!" % trial.condition.value(&"target")
	await wait(Trial.REPEAT_AFTER - 0.5)
	App.hold_pause(&"test", true)
	await wait(1.0)
	expect(said.is_empty(), "paused time does not count")
	App.hold_pause(&"test", false)
	Events.say("Look around the room.")
	await wait(0.7)
	expect_eq(said, [["Look around the room."]], "other speech gets the floor")
	expect(await until(func() -> bool: return voice.speaking() == target), "restore the target, not the last line")
	expect_eq(trial._hint_at, due, "same help clock")
	expect(trial.unaided() and not trial.help_asked and trial.answers == 0, "no hint, answer or attempt")
	await wait(12.0)
	expect_eq(said.count([target]), 1, "no loop")
	expect(events.any(func(e: Array) -> bool:
		return e[0] == &"instruction_repeated" and e[1].round_id == trial.condition.round_id and e[1].source == &"idle"),
		"separate record per round")
	var ended := record(Events.trial_ended)
	await select(trial._target.global_position)
	expect(not ended.is_empty() and ended[0][2].first_try, "still a first try")


func test_carrying_resets_the_reminder_without_changing_the_hint_deadline() -> void:
	var trial := await _start(TIDY)
	var due := trial._hint_at
	var voice := App.module(&"Voice")
	trial.carrying(&"left", Vector3.ZERO)
	expect(trial.repeat_instruction(), "a stationary hand can hear the instruction")
	trial.carrying(&"left", Vector3.RIGHT * 0.005)
	expect(not voice.speaking().is_empty(), "tracking jitter")
	trial.carrying(&"left", Vector3.RIGHT * 0.05)
	expect_eq(voice.speaking(), "", "moving the object ends the prompt")
	expect_eq(trial._hint_at, due, "hints keep the same deadline")


func test_a_probe_never_adds_guidance_and_abandoning_cancels_the_old_step() -> void:
	var trial := await _start(FIND, {}, true)
	var said := record(Events.said)
	await wait(Trial.SHOW_AFTER + 1.0)
	expect(said.is_empty() and not trial.repeat_instruction(), "same probe")
	await shutdown()
	trial = await _start(STIR)
	var voice := App.module(&"Voice")
	expect(trial.repeat_instruction(), "a staff request")
	expect_eq(voice.speaking(), "Find the %s!" % trial.layout().asked, "the current shape")
	trial.abandon(&"stopped")
	expect_eq(voice.speaking(), "", "the abandoned round goes quiet immediately")


func test_a_waiting_child_sees_the_pickup_without_being_shown_a_destination() -> void:
	var trial := await _start(TIDY)
	await wait(Trial.SHOW_AFTER + 5.0)
	expect_eq(trial._demo._mode, DemoHand.Mode.PINCH_LIFT, "only picking up")
	expect(trial.unaided(), "no sticker or answer")
	var thing: Target = trial._things[0]
	trial._take(&"right", thing)
	expect_eq(trial._demo._mode, DemoHand.Mode.NONE, "pickup withdraws the hand")
	await shutdown()
	trial = await _start(TIDY, {&"match": 3.0})
	await wait(Trial.SHOW_AFTER + 6.0)
	expect_eq(trial._demo._mode, DemoHand.Mode.NONE, "never identify the odd one")
	trial._take(&"right", trial._things[0])
	expect_eq(trial._step_line(), trial.ODD_HOME_LINE, "the search is over, now put it away")


func test_motion_cues_change_with_the_ball_and_never_reveal_the_flow() -> void:
	var trial := await _start(WALL)
	var voice := App.module(&"Voice")
	var heading: Variant = trial.condition.value(&"heading")
	await wait(Trial.SHOW_AFTER + 0.1)
	expect_eq(trial._reach._mode, DemoHand.Mode.HOLD, "a still hand")
	await take_ball(&"right")
	expect_eq(trial._reach._mode, DemoHand.Mode.NONE, "stop on pickup")
	expect(trial.repeat_instruction(), "repeat the movement")
	expect_eq(voice.speaking(), trial.WALL_PUSH_LINE, "no direction named")
	expect_eq(trial.condition.value(&"heading"), heading, "no redraw")
	expect(trial.unaided() and trial.seconds() >= Trial.SHOW_AFTER, "no help or clock reset")


func test_pickup_and_swing_have_different_prompts() -> void:
	var trial := await _start(BUTTERFLY)
	var voice := App.module(&"Voice")
	await wait(Trial.SHOW_AFTER + 4.0)
	expect_eq(trial._reach._mode, DemoHand.Mode.PINCH_LIFT, "show the handle, not a flight direction")
	expect(trial.repeat_instruction(), "net on the table")
	expect_eq(voice.speaking(), "Pick up the net in front of you.", "just pickup")
	trial._on_touched(&"right", trial._net.grip)
	expect_eq(trial._reach._mode, DemoHand.Mode.NONE, "no hand once the net is taken")
	expect_eq(voice.speaking(), "", "stop on contact")
	expect(trial.repeat_instruction(), "net in hand")
	expect_eq(voice.speaking(), "Catch the butterflies! Swing your net to meet them.", "just the swing")


func test_the_workshop_nudge_never_queues_behind_a_staff_request() -> void:
	var trial := await _start(WALL)
	trial._nudge_due = true
	var said := record(Events.said)
	await take_ball(&"right")
	await wait(trial.NUDGE_AFTER - trial.seconds() - 0.25)
	expect(trial.repeat_instruction(), "the adult asks for another explanation")
	await wait(4.0)
	expect(not said.has([trial.NUDGE_LINE]), "missed its moment")
	expect(not trial._nudge_due, "no stale reminder on the next throw")
