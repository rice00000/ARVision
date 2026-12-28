extends TestCase
## Logging must not depend on starting an experiment or recording hand poses.

const PLAN := preload("res://content/sessions/stir.tres")


func _choose_shapes() -> void:
	await boot(null, &"intro")
	App.module(&"Trajectory").set_mode(&"off")
	App.module(&"Companion").on = false
	HubMemory.get_or_make().played.assign([&"real_life", &"dots", &"stir"])
	app.autostart = true
	var entry := App.main.intro()
	entry.plan_at_start = false
	entry.run()
	expect(await until(func() -> bool: return entry.tools_ready and entry.zones_available(), 20.0), "opening ready")
	entry.call(&"_to_workshop", true)
	expect(await until(func() -> bool:
		return App.hub != null and App.hub.state == &"hub" and App.hub.ring.opened and not App.hub.ring.turning, 30.0),
		"returning child has a choice")
	for piece in App.hub.ring.impressions:
		if piece.kind == &"stir":
			Events.selected.emit(&"right", piece.target, Vector3.ZERO, Vector3.FORWARD)
			return
	expect(false, "Hidden Shapes offered in the workshop")


func _pinch_shape(match_target: bool) -> void:
	# Give any initial cue time to move the toys into place.
	await wait(0.8)
	var layout: Dictionary = App.session.trial.layout()
	for thing: Dictionary in layout.things:
		if (thing.key == layout.asked) == match_target:
			var at: Vector3 = thing.clear
			var along := (at - (App.head().global_position + Vector3.DOWN * 0.2)).normalized()
			input.point(&"right", at - along * App.rig.pointer(&"right").tip_reach, at)
			await frames(2)
			input.press(&"right", &"trigger_click", true)
			await frames(2)
			input.press(&"right", &"trigger_click", false)
			await frames(2)
			return
	expect(false, "expected shape present")


func _running() -> bool:
	return App.session.trial != null and App.session.trial.is_running()


func _research(action: String, args := {}) -> void:
	var state: Dictionary = App.module(&"Facilitator").state().research
	await staff("research", {action = action, profile = String(Profile.id), run = state.run, group = state.group}.merged(args))


func test_workshop_rounds_and_picks_survive_with_hand_recording_off() -> void:
	await _choose_shapes()
	var ids: Array[String] = []
	var block := PLAN.blocks[0]
	for index in block.rounds:
		expect(await until(_running, 15.0), "workshop round %d" % index)
		ids.append(App.session.trial.condition.round_id)
		if index == 0:
			await _pinch_shape(false)
			expect_eq(App.session.trial.tries, 1, "one wrong choice")
		await _pinch_shape(true)
		expect(not _running(), "child solved round %d" % index)
	expect(await until(func() -> bool: return App.hub.state == &"hub", 15.0), "back at the workshop")
	expect_eq(Ladders.rounds(block.ladder), block.rounds, "ordinary progress advances")
	expect(not Log.failed() and Log.file_path.begins_with(Profile.path("logs/")), "ordinary log on disk")
	var ordinary := Log.file_path
	var events := DataExport._lines(ordinary)
	expect(events.any(func(line: Dictionary) -> bool:
		return line.get("what") == "hub_game_chosen" and line.data.activity == "stir"), "the child chose the game")
	expect(events.any(func(line: Dictionary) -> bool:
		return line.get("what") == "hub_activity_finished" and line.data.activity == "stir"), "workshop recorded completion")

	await _research("enter")
	await _research("send", {game = String(block.ladder.id), step = 4, rounds = 1})
	expect(await until(_running), "same child, one research round")
	var study_id := App.session.trial.condition.round_id
	await _pinch_shape(true)
	expect(await until(func() -> bool: return not App.session.running), "assignment completed")
	await _research("finish")
	var run := Log.research
	await _research("exit")
	expect_eq(Ladders.rounds(block.ladder), block.rounds, "study excluded from ordinary progress")
	expect_eq(App.module(&"Trajectory").mode, &"off", "recording stays off")
	expect(not DirAccess.dir_exists_absolute(Profile.path("trajectory")), "no ordinary MCAP folder")
	expect(not DirAccess.dir_exists_absolute(Profile.path("research/%s/trajectory" % run)), "no research MCAP folder")

	var data := DataExport.of_this_headset(Profile.id)
	data.kind = &"everything"
	data.path = "user://test_workshop_export_%d.zip" % OS.get_process_id()
	expect_eq(data.pack(), OK, "download is complete")
	expect_eq(data.rounds.map(func(row: Dictionary) -> String: return row.round_id), ids, "every ordinary round in order")
	expect_eq(data.picks.size(), block.rounds + 1, "every ordinary choice including the error")
	expect_eq([data.picks[0].correct, data.picks[1].correct, data.picks[1].round_id], [false, true, ids[0]], "retry preserved")
	expect_eq([data.rounds[0].first_answer_right, data.rounds[0].outcome], [false, "solved"], "original answer and result")
	var zip := ZIPReader.new()
	expect_eq(zip.open(data.path), OK, "archive readable")
	for table: String in ["rounds.csv", "picks.csv"]:
		var play := zip.read_file(table).get_string_from_utf8()
		var study := zip.read_file("research/" + table).get_string_from_utf8()
		expect(study.contains(study_id) and not play.contains(study_id), "research isolated in " + table)
		for id in ids:
			expect(play.contains(id) and not study.contains(id), "ordinary play isolated in " + table)
	expect(zip.file_exists("raw/%s/logs/%s" % [Profile.id, ordinary.get_file()]), "original behavior log backed up")
	zip.close()
	DirAccess.remove_absolute(data.path)
