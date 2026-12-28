extends TestCase
## The tables the research team opens (modules/facilitator/data_export.gd), from written logs.

const FOLDER := "user://test_data_export"
## 2026-06-10 23:50 in UTC; the headset's clock says 19:50 (its file names do).
const START := 1781135400.0
const CONDITION := {trial = "find", skill = "objects_in_clutter", level = 0.3, ladder = "", step = 0, steps = 0,
	help_after = 0.0, round = 0, probe = false, view = {title = "Normal"}, values = {size = 0.07, seed = -2748316590559499529}}
const FIT := {mode = "turn", card = "left", chosen = "", seconds = 4.0}

var export: DataExport


func _write(name: String, start: float, lines: Array[Dictionary], end := "") -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER + "/logs")
	var file := FileAccess.open("%s/logs/%s.jsonl" % [FOLDER, name], FileAccess.WRITE)
	for i in lines.size():
		file.store_line(JSON.stringify(lines[i].merged({time = start + i})))
	file.store_string(end)


func _fit(help: String, result: String) -> Dictionary:
	return {type = "event", what = "turn_to_fit_round", data = FIT.merged({help = help, result = result})}


func _read() -> void:
	export = DataExport.new()
	export.saves = [{id = "s1", name = "P01, twin", folder = FOLDER}]
	export.path = FOLDER + "/out.zip"
	expect_eq(export.pack(), OK, "packed")
	for name in DirAccess.get_files_at(FOLDER + "/logs"):
		DirAccess.remove_absolute(FOLDER + "/logs/" + name)
	for path: String in ["/out.zip", "/logs", ""]:
		DirAccess.remove_absolute(FOLDER + path)


func _column(rows: Array[Dictionary], column: String) -> Array:
	return rows.map(func(row: Dictionary) -> Variant: return row.get(column))


func test_every_round_and_visit_is_a_row() -> void:
	var head := {type = "session", mode = "play", version = "1", device = "Quest 3"}
	_write("2026-06-10T19-50-00", START, [head, _fit("mirror", "fit"), _fit("blind", "miss"), _fit("blind", "timeout")])
	_write("2026-06-13T19-50-00", START + 3 * 86400, [head, {type = "event", what = "session_mode", data = {mode = "dev"}},
		{type = "event", what = "hub_opened", data = {pet_on = false, pet = ""}},
		{type = "trial_start", trial = "find", condition = CONDITION}], '{"type":"trial_e')   # the app closed while writing
	_read()
	expect_eq(_column(export.rounds, "trial"), ["turn_to_fit", "turn_to_fit", "turn_to_fit", "find"], "a row each")
	expect_eq(_column(export.rounds, "outcome"), ["solved", "wrong", "timed_out", "left"], "how they ended")
	expect_eq(_column(export.rounds, "round").map(func(n: float) -> int: return int(n)), [1, 2, 3, 1], "numbered")
	expect_eq(_column(export.rounds, "mode"), ["play", "play", "play", "dev"], "the mode at that moment")
	expect_eq(_column(export.rounds, "first_answer_right"), [true, false, null, null], "no answer is not a wrong one")
	expect_eq(_column(export.rounds, "help_shown"), [true, false, false, true], "help from the start")
	expect_eq(export.rounds[3].v_seed, "-2748316590559499529", "a seed keeps every digit")
	expect_eq(_column(export.sessions, "day"), [1, 4], "days since the first")
	expect_eq(_column(export.sessions, "time"), ["2026-06-10 19:50:00", "2026-06-13 19:50:00"], "in the headset's own time")
	expect_eq(_column(export.sessions, "rounds"), [3, 1], "rounds a visit")
	expect_eq(_column(export.sessions, "pet_arm"), [null, "off"], "the no-reward arm")


func test_a_round_that_never_ended_keeps_what_was_seen_of_it() -> void:
	var smaller := CONDITION.merged({size_scale = 0.75}, true)
	_write("2026-06-10T19-50-00", START, [{type = "session", mode = "play"},
		{type = "block", info = {vision = {size_scale = 1.0}}}, {type = "trial_start", trial = "find", condition = smaller},
		{type = "event", what = "first_answer", data = {right = false, seconds = 2.5, values = CONDITION.values}}])   # then the battery died
	_write("2026-06-11T19-50-00", START + 86400, [{type = "session", mode = "play"},
		{type = "event", what = "turn_to_fit_started", data = {mode = "turn", card = "left", help = "mirror"}}, _fit("mirror", "fit"),
		{type = "event", what = "turn_to_fit_started", data = {mode = "pick", card = "right", help = "none"}}])
	_read()
	expect_eq(_column(export.rounds, "outcome"), ["left", "solved", "left"], "a row each")
	expect_eq(_column(export.rounds, "round").map(func(n: float) -> int: return int(n)), [1, 1, 2], "counted once")
	expect_eq(export.rounds[1].time, "2026-06-11 19:50:01", "from its start, pauses and all")
	expect_eq([export.rounds[0].first_answer_right, export.rounds[0].first_answer_seconds], [false, 2.5], "the answer the child gave")
	expect_eq(export.rounds[0].size_scale, 0.75, "the size of this round, not of the game's start")
	expect_eq([export.rounds[2].check_in, export.rounds[2].v_card], [true, "right"], "the question left open")


func test_a_check_in_has_its_right_card_from_the_answer() -> void:
	var lines: Array[Dictionary] = [{type = "event", what = "turn_to_fit_started", data = {mode = "pick", card = "", help = "none"}, time = 1.0},
		_fit("none", "match").merged({time = 5.0})]
	lines[1].data.mode = "pick"
	expect_eq(_column(DataExport.rounds_in(lines, false), "v_card"), [lines[1].data.card], "nobody knows it before")


func test_a_round_going_on_while_staff_download_is_not_a_round_left() -> void:
	var lines: Array[Dictionary] = [{type = "session", mode = "play", time = 0.0},
		{type = "trial_start", trial = "find", condition = CONDITION, time = 1.0}]
	expect_eq(_column(DataExport.rounds_in(lines, true), "outcome"), ["playing"], "in the log being written")
	lines.append({type = "event", what = "scene_changed", data = {}, time = 2.0})
	expect_eq(_column(DataExport.rounds_in(lines, true), "outcome"), ["left"], "unless the scene changed")


func test_the_settings_are_those_of_the_first_answer() -> void:
	var dots := CONDITION.merged({trial = "motion", values = {heading = "left"}}, true)
	var lines: Array[Dictionary] = [{type = "session", mode = "play", time = 0.0},
		{type = "trial_start", trial = "motion", condition = dots, time = 1.0},
		{type = "event", what = "first_answer", data = {right = false, seconds = 2.5, values = {heading = "left"}}, time = 3.5},
		{type = "trial_end", success = true, time = 9.0, data = {first_try = false, first_answer = {right = false, seconds = 2.5},
			seconds = 8.0, values = {heading = "right", flow = [1, 0, 0]}}}]   # the retry goes the other way
	var row := DataExport.rounds_in(lines)[0]
	expect_eq([row.v_heading, row.v_flow, row.outcome], ["left", [1, 0, 0], "solved"], "the way the dots went at the wrong throw")


func _drop(layer: int, target: String, picked: String, help: int) -> Array[Dictionary]:
	return [{type = "pick", data = {target = target, picked = picked, correct = target == picked, help = help}},
		{type = "event", what = "sandwich_layer", data = {layer = layer, target = target, ingredient = picked, correct = target == picked}}]


func test_sandwich_errors_and_attempts_belong_to_one_layer_of_one_round() -> void:
	var condition := CONDITION.merged({trial = "sandwich", round_id = "r1"}, true)
	var lines: Array[Dictionary] = [{type = "session"}, {type = "trial_start", condition = condition}]
	lines.append_array(_drop(2, "cheese", "bread", 0))
	lines.append_array(_drop(2, "cheese", "tomato", 1))
	lines.append_array(_drop(2, "cheese", "cheese", 2))
	lines.append_array(_drop(3, "tomato", "tomato", 0))
	lines.append({type = "trial_start", condition = condition.merged({round_id = "r2"}, true)})
	lines.append_array(_drop(2, "lettuce", "lettuce", 0))
	lines.append({type = "pick", data = {target = "bread", picked = "bread", correct = true}})   # no layer event
	_write("2026-06-10T19-50-00", START, lines)
	_read()
	var rows := export.picks
	expect_eq(_column(rows, "try"), [1, 2, 3, 4, 1, 2], "ordinary round counter")
	expect_eq(_column(rows, "layer"), [2, 2, 2, 3, 2, null], "no guesses after a truncated drop")
	expect_eq(_column(rows, "layer_try"), [1, 2, 3, 1, 1, null], "starts again on each layer")
	expect_eq(_column(rows, "layer_first_attempt"), [true, false, false, true, true, null], "first attempt can be wrong")
	expect_eq(_column(rows, "layer_errors"), [1, 2, 2, 0, 0, null], "errors so far including this pick")
	expect_eq(_column(rows, "correct"), [false, false, true, true, true, true], "judgement preserved")
	expect_eq(_column(rows, "help"), [0.0, 1.0, 2.0, 0.0, 0.0, null], "help at each attempt")
	var csv := DataExport._csv(DataExport.PICK, rows).get_string_from_utf8()
	expect(csv.contains(",layer,layer_try,layer_first_attempt,layer_errors\r\n"), "new columns at the end of picks")


func test_sandwich_uses_the_final_sample_motion_and_first_answer_settings() -> void:
	var shown := {sample_mode = "multi_angle", recipe = ["cheese", "bread"], sample_turns = 1,
		sample_view_min_deg = -20, sample_view_max_deg = 10}
	var condition := CONDITION.merged({trial = "sandwich", values = shown}, true)
	var lines: Array[Dictionary] = [{type = "trial_start", condition = condition, time = 1.0},
		{type = "event", what = "first_answer", time = 3.0, data = {right = false, seconds = 2.0, values = shown}},
		{type = "trial_end", time = 7.0, success = true, data = {values = {sample_mode = "whole",
			sample_turns = 4, sample_view_min_deg = -38, sample_view_max_deg = 45}}}]
	var row := DataExport.rounds_in(lines)[0]
	expect_eq([row.v_sample_mode, row.v_recipe], ["multi_angle", ["cheese", "bread"]], "stimulus at first answer")
	expect_eq([row.v_sample_turns, row.v_sample_view_min_deg, row.v_sample_view_max_deg], [4, -38, 45], "all motion")


func test_sandwich_views_keep_the_initial_pose_and_both_clocks() -> void:
	var pose := {round_id = "s2", seconds = 0.0, event = "start", sample_mode = "multi_angle", observation_mode = "free",
		source = "none", yaw_deg = 0, pitch_deg = -15, x_m = -0.1, y_m = 0.2, z_m = 0.45, qx = 0.5, qy = -0.5, qz = 0.5, qw = 0.5}
	var condition := CONDITION.merged({trial = "sandwich", round_id = "s2"}, true)
	_write("2026-06-10T19-50-00", START, [{type = "session", mode = "play"},
		{type = "event", what = "sandwich_view", data = pose, time = START + 1.125},
		{type = "trial_start", condition = condition},
		{type = "event", what = "sandwich_view", data = pose.merged({event = "turn", source = "child", seconds = 0.75, goal_deg = 53.3}, true)},
		{type = "event", what = "sandwich_view", data = pose.merged({event = "answer", source = "child", seconds = 1.725, yaw_deg = 53.3, answer = 2}, true)}])
	_read()
	var rows := export.sandwich_views
	expect_eq(_column(rows, "event"), ["start", "turn", "answer"], "includes the view before trial_start")
	expect_eq(_column(rows, "round_id"), ["s2", "s2", "s2"], "all linked to this round")
	var csv := DataExport._csv(DataExport.SANDWICH_VIEW, rows).get_string_from_utf8()
	expect(csv.contains("\"P01, twin\",s1,2026-06-10 19:50:01,1781135401.125,s2,0,start,,multi_angle,free,none,0,-15,,-0.1,0.2,0.45,0.5,-0.5,0.5,0.5"),
		"participant, local time, precise timestamp, stand angles and head pose")
	expect(csv.contains(",s2,0.75,turn,,multi_angle,free,child,0,-15,53.3,"), "turn goal")
	expect(csv.contains(",s2,1.725,answer,2,multi_angle,free,child,53.3,-15,,"), "answer with no turn goal")


func test_a_first_visit_is_in_the_arm_it_was_in_before_the_pet_was_chosen() -> void:
	var opened := {type = "event", what = "hub_opened", data = {pet_on = true, pet = ""}}
	_write("2026-06-10T19-50-00", START, [opened, {type = "event", what = "pet_chosen", data = {pet = "pet_dog"}}, _fit("mirror", "fit")])
	_write("2026-06-11T19-50-00", START + 86400, [opened, _fit("mirror", "fit")])
	_write("2026-06-12T19-50-00", START + 2 * 86400, [opened, {type = "event", what = "pet_turned", data = {on = false}},
		{type = "event", what = "hub_opened", data = {pet_on = false, pet = ""}}, _fit("mirror", "fit")])
	_read()
	expect_eq(_column(export.sessions, "pet_arm"), ["on", "on", "changed"], "with a pet from the start; and a visit staff changed")
	expect_eq(_column(export.sessions, "pet"), ["pet_dog", "", ""], "the one chosen")


func test_two_visits_while_the_app_stays_open_are_two_rows() -> void:
	var round_of := func(id: String) -> Array[Dictionary]:
		return [{type = "trial_start", trial = "find", condition = CONDITION.merged({round_id = id})},
			{type = "pick", data = {target = "ball", picked = "cone", correct = false, choices = 3, help = 0, seconds = 1.0}},
			{type = "event", what = "round_abandoned", data = {seconds = 6.0, why = "stopped", fumbles = 2}}]
	var lines: Array[Dictionary] = [{type = "session", mode = "play"}, {type = "event", what = "hub_opened", data = {pet_on = true, pet = "pet_dog"}}]
	lines.append_array(round_of.call("r1"))
	lines.append_array([{type = "event", what = "pet_present", data = {}}, {type = "event", what = "headset", data = {worn = false}},
		{type = "event", what = "headset", data = {worn = true}}, {type = "event", what = "visit_closed", data = {}},
		{type = "event", what = "data_export", data = {}}, {type = "event", what = "visit_restarted", data = {}}] as Array[Dictionary])
	lines.append_array(round_of.call("r2"))
	for i in lines.size():
		lines[i].time = 60.0 * i
	var visits := DataExport.visits_in(lines)
	expect_eq(_column(visits, "minutes"), [7.0, 3.0], "to its goodbye, without the minute off the head; and the next")
	expect_eq(_column(visits, "presents"), [1, 0], "presents of that visit")
	expect_eq(_column(visits, "pet_arm"), ["on", "on"], "the arm goes on")
	expect_eq([visits[0].until, visits[1].from], [600.0, 600.0], "one after the other")
	var played := DataExport.rounds_in(lines)
	expect_eq(_column(played, "outcome"), ["stopped", "stopped"], "how each ended")
	expect_eq(_column(played, "fumbles"), [2, 2], "the hands' trouble apart from the answers")
	expect_eq(_column(played, "pet_on"), [true, true], "with the pet")
	var picks := DataExport.picks_in(lines, played)
	expect_eq(_column(picks, "round_id"), ["r1", "r2"], "each pick in its round")
	expect_eq(_column(picks, "try"), [1, 1], "counted from one")
	expect_eq(_column(picks, "choices"), [3, 3], "what a guess was worth")


func test_a_grown_up_trying_the_cup_is_not_the_child() -> void:
	var lines: Array[Dictionary] = [{type = "event", what = "turn_to_fit", data = {event = "start"}, time = 1.0}, _fit("none", "wrong").merged({time = 9.0}),
		{type = "event", what = "turn_to_fit", data = {event = "go_start"}, time = 10.0}, _fit("mirror", "fit").merged({time = 20.0})]
	expect_eq(_column(DataExport.rounds_in(lines), "outcome"), ["solved"], "only the round in the workshop")


func test_cells_are_safe_in_a_spreadsheet() -> void:
	expect_eq([null, true, 3.0, 0.25, "P01, \"twin\"", [1.0, 2.0]].map(DataExport._cell),
		["", "1", "3", "0.25", "\"P01, \"\"twin\"\"\"", "\"[1.0,2.0]\""], "empty, 1, whole, decimal, quoted, list")
	expect_eq(DataExport.degrees(0.07, 0.5), 8.01, "visual angle")


func test_hand_points_come_out_of_a_recording_in_metres() -> void:
	const Writer := preload("res://modules/trajectory/trajectory_writer.gd")
	const Proto := preload("res://modules/trajectory/frame_proto.gd")
	var block := PackedByteArray()
	Writer.append_message(block, Writer.EVENT_CHANNEL, 0, 0, JSON.stringify({event = "round_start", round_id = "r1",
		condition = {trial = "find"}}).to_utf8_buffer())
	var body := PackedByteArray()
	var head := PackedByteArray()
	Proto.append_mm(head, Vector3i(1, 1200, -350))
	Proto.packed(body, 1, head)
	Proto.packed(body, 2, PackedByteArray([0, 0, 0, 5, 5, 0]))   # the right palm and index are seen
	var points := PackedByteArray()
	for i in 6:
		Proto.append_mm(points, Vector3i(-100 * i, 64, 0) if i in [3, 4] else Vector3i(-32768, -32768, -32768))
	Proto.packed(body, 3, points)
	Writer.append_message(block, Writer.COMPACT_CHANNEL, 0, 250000000, body)
	Writer.append_message(block, Writer.EVENT_CHANNEL, 0, 300000000, JSON.stringify({event = "round_start", round_id = "r1",
		condition = {trial = "find"}, elapsed = 15.0}).to_utf8_buffer())   # recording again, 15 s into the round
	Writer.append_message(block, Writer.COMPACT_CHANNEL, 0, 400000000, body)
	Writer.append_message(block, Writer.EVENT_CHANNEL, 0, 500000000, JSON.stringify({event = "pause", paused = true}).to_utf8_buffer())
	Writer.append_message(block, Writer.COMPACT_CHANNEL, 0, 600000000, body)   # whoever has the headset now
	Writer.append_message(block, Writer.EVENT_CHANNEL, 0, 700000000, JSON.stringify({event = "pause", paused = false}).to_utf8_buffer())
	Writer.append_message(block, Writer.COMPACT_CHANNEL, 0, 800000000, body)
	Writer.append_message(block, Writer.EVENT_CHANNEL, 0, 900000000, JSON.stringify({event = "tutorial", on = true}).to_utf8_buffer())
	Writer.append_message(block, Writer.COMPACT_CHANNEL, 0, 1000000000, body)   # the teaching hand
	var writer := Writer.new()
	var path := "user://test_movement_%d.mcap" % OS.get_process_id()
	writer.open(path)
	writer.close(block)
	expect_eq(Array(DataExport.MovementTable.new().read(path, "P01,s1")),
		["0.25", "15.1", "15.3"].map(func(at: String) -> String: return "P01,s1,r1,find,0,%s,0.001,1.2,-0.35,,,,,,,,,,-0.3,0.064,0.0,-0.4,0.064,0.0,,," % at),
		"timed as the round is, pauses left out; what was not seen is empty")
	DirAccess.remove_absolute(path)
