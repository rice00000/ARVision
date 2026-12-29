extends TestCase
## One child, multiple runs. Ordinary play and recordings must not leak into study tables or vice versa.

const FIND := preload("res://trials/find/find.tres")


func _zip(kind: StringName) -> ZIPReader:
	var data := DataExport.of_this_headset(Profile.id)
	data.kind = kind
	data.path = "user://test_research_%d.zip" % OS.get_process_id()
	expect_eq(data.pack(), OK, "research archive written")
	var zip := ZIPReader.new()
	expect_eq(zip.open(data.path), OK, "can open archive")
	return zip


func _close(zip: ZIPReader) -> void:
	zip.close()
	DirAccess.remove_absolute("user://test_research_%d.zip" % OS.get_process_id())


func _round(id: String) -> void:
	Log.write({type = "trial_start", trial = "find", condition = {round_id = id, trial = "find",
		probe = false, round = 0, view = {title = "Normal"}, values = {}}})
	Log.write({type = "pick", data = {picked = "ball", correct = true}})
	Log.write({type = "trial_end", success = true, data = {values = {}, seconds = 1.0}})


func test_each_run_keeps_its_own_rounds_groups_and_status() -> void:
	_round("ordinary-before")
	Log.begin_research("first")
	Events.report(&"research_started", {run = "first"})
	Events.report(&"research_group", {group = 1})
	_round("first-a")
	Events.report(&"research_group", {group = 2})
	_round("first-b")
	Events.report(&"research_finished", {status = "restarted"})
	Log.begin_research("second")
	Events.report(&"research_started", {run = "second"})
	Log.begin_research("third")
	Events.report(&"research_group", {group = 1})
	_round("third-a")
	var zip := _zip(&"results")
	var visits := zip.read_file("research/sessions.csv").get_string_from_utf8()
	expect(visits.contains("first,restarted,"), "an explicit restart")
	expect(visits.contains("second,interrupted,"), "an unfinished run is kept, even without rounds")
	expect(visits.contains("third,active,"), "the open run")
	expect(not zip.file_exists("sandwich_views.csv") and not zip.file_exists("research/sandwich_views.csv"),
		"no empty observation tables for older logs")
	_close(zip)
	Events.report(&"research_finished", {status = "completed"})
	var raw := "raw/%s/research/third/logs/%s" % [Profile.id, Log.file_path.get_file()]
	Log.end_research()
	_round("ordinary-after")
	expect(not Log.failed(), "recording succeeded")
	zip = _zip(&"everything")
	for table: String in ["rounds.csv", "picks.csv"]:
		var play := zip.read_file(table).get_string_from_utf8()
		expect(play.contains("ordinary-before") and play.contains("ordinary-after"), "ordinary play is intact")
		expect(not play.contains("first-a") and not play.contains("third-a"), "no research in " + table)
		var study := zip.read_file("research/" + table).get_string_from_utf8()
		expect(not study.contains("ordinary-"), "no play in research/" + table)
		expect(study.contains("first,restarted,1,") and study.contains("first,restarted,2,"), "groups retained")
		expect(study.contains("third,completed,1,"), "new run, first group")
	expect(zip.file_exists(raw), "original event log backed up under the run")
	_close(zip)


func test_sandwich_views_are_separate_in_every_download_without_mcap() -> void:
	Events.report(&"sandwich_view", {round_id = "ordinary", seconds = 0, event = "start"})
	Log.begin_research("copy")
	Events.report(&"research_group", {group = 1})
	Events.report(&"sandwich_view", {round_id = "first", seconds = 0, event = "start"})
	Events.report(&"research_group", {group = 2})
	Events.report(&"sandwich_view", {round_id = "second", seconds = 0, event = "start"})
	Events.report(&"research_finished", {status = "completed"})
	Log.end_research()
	for kind: StringName in [&"results", &"movement", &"everything"]:
		var zip := _zip(kind)
		var play := zip.read_file("sandwich_views.csv").get_string_from_utf8().split("\r\n", false)
		var study := zip.read_file("research/sandwich_views.csv").get_string_from_utf8().split("\r\n", false)
		expect(play.size() == 2 and play[1].contains(",ordinary,0,start,"), "only ordinary observations")
		expect(study.size() == 3 and study[0].contains("run,status,group,child,save,"), "separate study observations")
		expect(study[1].begins_with("copy,completed,1,") and study[1].contains(",first,0,start,"), "first group")
		expect(study[2].begins_with("copy,completed,2,") and study[2].contains(",second,0,start,"), "next group")
		_close(zip)


func test_full_recording_splits_on_both_scope_changes() -> void:
	await boot(plan_of(FIND, 1, false, 0.4))
	var recorder := App.module(&"Trajectory")
	recorder.clock_usec = func() -> int: return Engine.get_process_frames() * 16667
	recorder.set_mode(&"full")
	var ordinary: String = recorder.file_path
	Log.begin_research("capture")
	Events.report(&"research_group", {group = 1})
	expect(recorder.file_path.begins_with(Profile.path("research/capture/trajectory/")), "a separate recording")
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var id := App.session.trial.condition.round_id
	await wait(1.0)
	await select((App.session.trial.get("_target") as Target).global_position)
	expect(await until(func() -> bool: return App.session.block == null), "study round completes")
	Log.end_research()
	expect(recorder.file_path != ordinary and recorder.file_path.begins_with(Profile.path("trajectory/")), "new play file")
	recorder.stop()
	var zip := _zip(&"movement")
	expect(not zip.read_file("movement.csv").get_string_from_utf8().contains(id), "no research samples in ordinary play")
	expect(zip.read_file("research/movement.csv").get_string_from_utf8().contains(id), "recording linked to round")
	_close(zip)


func _ball(id: String) -> void:
	Log.write({type = "trial_start", trial = "ball", condition = {round_id = id, trial = "ball", probe = false, round = 0, step = 2,
		ladder = "ball_catch.roll", view = {title = "Normal"}, values = {set_by_staff = "size"}}})
	Events.report(&"ball_came", {round_id = id, ball = 1, kind = "delivery", caught = false, size_m = 0.16, colour = "red", distance_m = 1.1})
	Events.report(&"ball_came", {round_id = id, ball = 2, kind = "delivery", caught = true, size_m = 0.16, colour = "red", hands = "both"})
	Events.report(&"ball_thrown", {round_id = id, ball = 2, hit = true, hands = "right", stones_left = 5})


func test_every_ball_is_a_row_with_its_throw() -> void:
	_ball("ordinary")
	Log.begin_research("study")
	Events.report(&"research_group", {group = 1})
	_ball("assigned")
	Events.report(&"research_finished", {status = "completed"})
	Log.end_research()
	for kind: StringName in [&"results", &"movement", &"everything"]:
		var zip := _zip(kind)
		for table: String in ["balls.csv", "research/balls.csv"]:
			var lines := zip.read_file(table).get_string_from_utf8().trim_prefix("\uFEFF").split("\r\n", false)
			var names := lines[0].split(",")
			var rows := Array(lines.slice(1)).map(func(line: String) -> Dictionary:
				var cells := line.split(",")
				var row := {}
				for i in names.size():
					row[names[i]] = cells[i]
				return row)
			expect_eq(rows.map(func(row: Dictionary) -> String: return row.round_id), ["assigned", "assigned"] if table.begins_with("research")
				else ["ordinary", "ordinary"], "%s has its own balls" % table)
			expect_eq([rows[0].caught, rows[0].throw_hit, rows[0].distance_m], ["0", "", "1.1"], "a missed ball was not thrown")
			expect_eq([rows[1].caught, rows[1].hands, rows[1].throw_hit, rows[1].throw_hands, rows[1].throw_stones_left],
				["1", "both", "1", "right", "5"], "a caught one has its throw beside it")
			expect_eq([rows[1].step, rows[1].ladder, rows[1].set_by_staff], ["2", "ball_catch.roll", "size"], "and the step it was played on")
			if table.begins_with("research"):
				expect_eq([rows[0].run, rows[0].status, rows[0].group], ["study", "completed", "1"], "and its group")
		_close(zip)
