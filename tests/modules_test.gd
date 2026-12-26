extends TestCase
## The optional story and data modules: Magic's effects, and what a pick says.

const FIND := preload("res://trials/find/find.tres")


func test_the_staff_page_selects_the_trajectory_recording_mode() -> void:
	await boot()
	var trajectory := App.module(&"Trajectory")
	var page := App.module(&"Facilitator") as Facilitator
	expect_eq(page.more().trajectory.mode, &"compact", "Compact is the default")
	for mode in [&"full", &"off", &"compact"]:
		await staff("trajectory", {to = mode})
		expect_eq([trajectory.mode, page.more().trajectory.mode], [mode, mode], "the staff's choice")
		expect_eq(page.more().trajectory.status, trajectory.status_text(), "with the recorder's current status")


func test_trajectory_modes_and_recordings_follow_the_active_save() -> void:
	await boot(plan_of(FIND, 1))
	var trajectory := App.module(&"Trajectory")
	var original := Profile.id
	trajectory.set_mode(&"off")
	var other := Profile.new_save("Trajectory test")
	Profile.switch(other)
	expect(await until(func() -> bool: return Profile.id == other), "opens the new save")
	expect_eq(trajectory.mode, &"compact", "a fresh save chooses Compact")
	trajectory.set_mode(&"full")
	var first_recording: String = trajectory.file_path
	Profile.switch(original)
	expect(await until(func() -> bool: return Profile.id == original), "reopens the original save")
	expect_eq(trajectory.mode, &"off", "the original save remembers Off")
	expect(not trajectory.is_recording() and FileAccess.file_exists(first_recording), "leaving the Full save closes its capture")
	Profile.switch(other)
	expect(await until(func() -> bool: return trajectory.is_recording()), "reopening the Full save resumes capture")
	expect_eq(Profile.id, other, "the Full capture belongs to the open save")
	expect(String(trajectory.file_path).begins_with(Profile.path("trajectory/")), "records stay with their save")
	App.session.run()
	expect(await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running()), "a round starts")
	var before_wipe: String = trajectory.file_path
	Profile.wipe()
	await frames(2)
	expect_eq(trajectory.mode, &"compact", "wiping restores the default mode")
	expect(not trajectory.is_recording() and not FileAccess.file_exists(before_wipe), "wiping clears the old round and its capture")


func test_a_right_pick_sparkles_and_a_level_win_plays_a_clip() -> void:
	await boot()
	var magic := App.module(&"Magic")
	Events.feedback.emit(&"good", Vector3(0.0, 0.8, -0.4))
	Events.feedback.emit(&"bad", Vector3(0.0, 0.8, -0.4))
	expect_eq(magic.find_children("*", "CPUParticles3D", false, false).size(), 1, "sparkles for good only")
	expect(not magic.has_node(^"LevelCelebration"), "a right pick alone does not start the celebration")
	Events.level_won.emit(&"tidy_shelf", 1)
	var clip := magic.get_node(^"LevelCelebration") as Sprite3D
	await wait(0.5)
	expect(clip.frame > 0, "the celebration advances")
	expect(await until(func() -> bool: return magic.get_child_count() == 0, 3.0), "it all goes by itself")
	Events.level_won.emit(&"tidy_shelf", 1)
	Events.scene_changing.emit()
	expect(not magic.has_node(^"LevelCelebration"), "leaving clears the celebration")


func test_every_pick_says_what_a_guess_was_worth() -> void:
	await boot(plan_of(FIND, 1))
	var picked := record(Events.picked)
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var toys: Dictionary = App.session.trial.get("_toys")
	var count := toys.size()
	await select((toys.keys()[1] as Target).global_position)
	App.session.trial.escalate()
	await select((App.session.trial.get("_target") as Target).global_position)
	expect_eq(picked.map(func(args: Array) -> Array: return [args[0].correct, args[0].choices, args[0].help]),
		[[false, count, 0], [true, count, 1]], "right or wrong, among how many, with how much help")
	expect(picked[0][0].picked != picked[0][0].target and picked[1][0].picked == picked[1][0].target, "picked against target")


func test_find_deduplicates_repeated_touches_within_cooldown() -> void:
	var plan := plan_of(FIND, 1)
	plan.blocks[0].ray = false
	plan.blocks[0].difficulty = 0.5
	plan.title = "Find touch cooldown"
	await boot(plan)
	var picked := record(Events.picked)
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var trial := App.session.trial
	var target: Target = trial.get("_target")
	var others: Array = trial.get("_toys").keys().filter(func(toy: Target) -> bool: return toy != target)
	var wrong_a: Target = others[0]
	var wrong_b: Target = others[1]
	# Same-frame duplicate (e.g., fingertip contact + grip grab) counts once.
	Events.touched.emit(&"right", wrong_a)
	Events.touched.emit(&"right", wrong_a)
	expect_eq(trial.tries, 1, "same-frame duplicate touch counted once")
	# Repeated touch within cooldown is suppressed and extends the sliding window.
	await wait(0.1)
	Events.touched.emit(&"right", wrong_a)
	expect_eq(trial.tries, 1, "repeated touch within cooldown suppressed")
	# Different toy registers immediately without waiting for cooldown.
	Events.touched.emit(&"right", wrong_b)
	expect_eq(trial.tries, 2, "different toy registers immediately")
	# Deliberate retry on the first wrong toy after cooldown counts again.
	await wait(0.25)
	Events.touched.emit(&"right", wrong_a)
	expect_eq(trial.tries, 3, "retry after cooldown registers")
	# Touching the target immediately solves the round.
	Events.touched.emit(&"right", target)
	await frames(2)
	expect_eq(picked.size(), 4, "logged once each")


func test_the_mix_puts_the_voice_over_the_sounds_over_the_piano() -> void:
	await boot()
	var bus := func(name: StringName) -> int: return AudioServer.get_bus_index(name)
	expect(bus.call(&"Music") < bus.call(&"SFX") and bus.call(&"SFX") < bus.call(&"Voice"),
		"the voice bus mixes first, so the others can dip under it")
	for ducked: StringName in [&"Music", &"SFX"]:
		var duck := AudioServer.get_bus_effect(bus.call(ducked), 0) as AudioEffectCompressor
		expect(duck != null and duck.sidechain == &"Voice", "%s dips while the guide speaks" % ducked)
	expect(AudioServer.get_bus_volume_db(bus.call(&"Music")) < AudioServer.get_bus_volume_db(bus.call(&"SFX")),
		"the piano sits under the sounds")
	expect_eq((App.module(&"Voice").get("_player") as AudioStreamPlayer).bus, &"Voice", "speech on the Voice bus")
	var piano := App.module(&"Music").get("_player") as AudioStreamPlayer
	expect(piano.playing and piano.bus == &"Music" and (piano.stream as AudioStreamOggVorbis).loop, "the piano loops")
	Events.feedback.emit(&"good", Vector3(0.0, 0.8, -0.4))
	var feedback := App.module(&"Feedback")
	expect_eq(feedback.get_child_count(), 1, "success plays a chime without a mark")
	expect_eq((feedback.get_child(0) as AudioStreamPlayer3D).bus, &"SFX", "chimes on the SFX bus")


func test_a_sound_plays_from_where_it_happens_and_leaves_with_its_scene() -> void:
	await boot()
	var sound := App.module(&"Sound")
	for cue: StringName in sound.CUES:
		for stream: AudioStream in sound.CUES[cue]:
			expect(stream.get_length() > 0.05, "%s has a sound" % cue)
	var at := Vector3(0.1, 0.8, -0.4)
	Events.play(&"place", at)
	var placed := sound.get_child(0) as AudioStreamPlayer3D
	expect(placed != null and placed.global_position.is_equal_approx(at) and placed.bus == &"SFX", "placed, on SFX")
	Events.play(&"transition")
	expect(sound.get_child(1) is AudioStreamPlayer, "a scene change plays flat")
	Events.play(&"ui_hover", at)
	Events.play(&"ui_hover", at)
	expect_eq(sound.get_child_count(), 3, "a ray sliding over buttons does not pile up hovers")
	Events.scene_changing.emit()
	expect(sound.get_child_count() == 1 and sound.get_child(0) is AudioStreamPlayer, "the old scene's sounds stop")
