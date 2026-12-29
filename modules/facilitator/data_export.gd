class_name DataExport
extends RefCounted
## What the research team downloads from the staff page, as a ZIP (docs/data.md). Always in it:
##
##   rounds.csv     one row per round, the same columns for every game
##   sessions.csv   one row per visit
##   picks.csv      one row per pick (Trial.pick)
##   README.md      what the columns mean (docs/data.md)
## A scope with sandwich observations also has sandwich_views.csv in every download, one with Play Ball balls.csv.
## Research mode has its own tables under research/, joined by run and round_id.
##
## and with [member kind] "movement" movement.csv (head and hands during rounds), with "everything" raw/<save>/, that
## save's own files as they are: logs, progress, recordings.
##
## [method pack] runs on a worker thread, so play goes on: it reads files only, nothing of the game.

const MovementTable := preload("res://modules/trajectory/movement_table.gd")
const README := "res://docs/data.md"
const FOLDER := "user://export"
const CHUNK := 1 << 20
## Starts every table, so Excel reads names in any script.
const BOM: PackedByteArray = [0xEF, 0xBB, 0xBF]
const ROUND: Array[String] = ["child", "save", "day", "time", "session", "version", "device", "mode", "check_in", "trial",
	"skill", "ladder", "level", "step", "steps", "round", "round_id", "outcome", "first_try", "first_answer_right",
	"first_answer_seconds", "first_answer_help", "first_answer_choices", "seconds", "answers", "wrong", "fumbles",
	"help_shown", "hints", "asked_help", "staff_hints", "pet_on", "view", "size_scale", "eye_distance_m", "size_m", "size_deg"]
const SESSION: Array[String] = ["child", "save", "day", "time", "session", "version", "device", "mode", "minutes",
	"minutes_in_rounds", "rounds", "solved", "check_in_rounds", "pet_arm", "pet", "presents"]
const PICK: Array[String] = ["child", "save", "time", "trial", "ladder", "step", "round_id", "try", "target", "picked", "correct",
	"choices", "help", "seconds", "layer", "layer_try", "layer_first_attempt", "layer_errors"]
const SANDWICH_VIEW: Array[String] = ["child", "save", "time", "unix_seconds", "round_id", "seconds", "event", "answer",
	"sample_mode", "observation_mode", "source", "yaw_deg", "pitch_deg", "goal_deg", "x_m", "y_m", "z_m", "qx", "qy", "qz", "qw"]
## One ball that came to the child, and what they threw it at (the throw_ columns).
const BALL: Array[String] = ["child", "save", "time", "unix_seconds", "ladder", "step", "round_id", "ball", "kind", "attempt", "way",
	"size_m", "colour", "pattern", "rattle", "set_by_staff", "flight_seconds", "distance_m", "from_x_m", "to_x_m", "to_height_m", "ring",
	"caught", "hands", "late_seconds", "gap_m", "hand_travel_m", "head_off_deg", "throw_hands", "throw_held_seconds",
	"throw_speed_mps", "throw_travel_m", "throw_aim_off_deg", "throw_allowed_deg", "throw_distance_m", "throw_hit", "throw_stones_left"]
## These measure the entire round, including time spent inspecting the sample after a first answer.
const SANDWICH_TOTALS: Array[String] = ["sample_turns", "sample_view_min_deg", "sample_view_max_deg"]
## Column -> what the log calls it (Trial._measures).
const MEASURES := {first_answer_right = "first_answer_right", first_answer_seconds = "first_answer_seconds",
	first_answer_help = "first_answer_help", first_answer_choices = "first_answer_choices",
	seconds = "seconds", answers = "answers", wrong = "tries", fumbles = "fumbles", hints = "hint", asked_help = "help_asked",
	eye_distance_m = "eye_distance"}
const FIT_OUTCOMES := {fit = "solved", match = "solved", miss = "wrong", timeout = "timed_out", interrupted = "abandoned"}

## The saves to export: {id, name, folder}, set on the main thread.
var saves: Array[Dictionary] = []
## &"results", &"movement" or &"everything".
var kind := &"results"
## How far it is, 0 to 1.
var progress := 0.0
var path := ""
## The log being written now: its last round may still be going on.
var live := ""
var rounds: Array[Dictionary] = []
var sessions: Array[Dictionary] = []
var picks: Array[Dictionary] = []
var sandwich_views: Array[Dictionary] = []
var balls: Array[Dictionary] = []

var _zip := ZIPPacker.new()
var _error := OK


## Every save this headset has, taken off the list or not; or only [param one].
static func of_this_headset(one := &"") -> DataExport:
	var export := DataExport.new()
	export.live = Log.file_path
	for save in Profile.saves() + Profile.removed():
		if one.is_empty() or save == one:
			export.saves.append({id = String(save), name = Profile.label(save), folder = Profile.ROOT + String(save)})
	return export


## Writes the ZIP to [member path]. Anything that could not be read or written is an error: never a file that only
## looks complete.
func pack() -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_error = _zip.open(path)
	if _error != OK:
		return _error
	var study := DataExport.new()
	study.live = live
	for save in saves:
		_read(save)
		study._read(save, true)
	_add_tables(self)
	if study.saves:
		_add_tables(study, "research/")
	_add("README.md", FileAccess.get_file_as_bytes(README))
	if kind == &"everything":
		for i in saves.size():
			if DirAccess.dir_exists_absolute(saves[i].folder):
				_copy(saves[i].folder, "raw/" + saves[i].id)
			progress = (i + 1.0) / saves.size()
	_note(_zip.close())
	return _error


func _add_tables(data: DataExport, prefix := "") -> void:
	var settings: Dictionary[String, bool] = {}
	for row in data.rounds:
		for column: String in row:
			if column.begins_with("v_"):
				settings[column] = true
	var extra := settings.keys()
	extra.sort()
	var run := ["run", "status"] if prefix else []
	var group := run + ["group"] if prefix else []
	_add(prefix + "rounds.csv", _csv(group + ROUND + extra, data.rounds))
	_add(prefix + "sessions.csv", _csv(run + SESSION, data.sessions))
	_add(prefix + "picks.csv", _csv(group + PICK, data.picks))
	if data.sandwich_views:
		_add(prefix + "sandwich_views.csv", _csv(group + SANDWICH_VIEW, data.sandwich_views))
	if data.balls:
		_add(prefix + "balls.csv", _csv(group + BALL, data.balls))
	if kind == &"movement":
		_add_movement(data.saves, prefix)


# -- the ZIP ---------------------------------------------------------------------------------------------------

func _note(error: Error) -> void:
	if _error == OK:
		_error = error


func _add(name: String, bytes: PackedByteArray) -> void:
	_note(_zip.start_file(name))
	_note(_zip.write_file(bytes))
	_note(_zip.close_file())


func _add_movement(sources: Array[Dictionary], prefix: String) -> void:
	var recordings: Array[Dictionary] = []
	for save in sources:
		var who := _cell(save.name) + "," + String(save.id)
		if prefix:
			who = _cell(save.run) + "," + who
		for path in _files(save.folder + "/trajectory"):
			if path.ends_with(".mcap"):
				recordings.append({path = path, who = who, at = FileAccess.get_modified_time(path)})
	recordings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:   # their names are random
		return a.at < b.at if a.who == b.who else a.who < b.who)
	var header := ("run," if prefix else "") + MovementTable.header()
	_note(_zip.start_file(prefix + "movement.csv"))
	_note(_zip.write_file(BOM + (header + "\r\n").to_utf8_buffer()))
	for i in recordings.size():
		var lines := MovementTable.new().read(recordings[i].path, recordings[i].who)
		if lines:
			_note(_zip.write_file(("\r\n".join(lines) + "\r\n").to_utf8_buffer()))
		progress = (i + 1.0) / recordings.size()
	_note(_zip.close_file())


## A child who has not played yet has no logs or recordings.
static func _files(folder: String) -> Array[String]:
	var found: Array[String] = []
	if DirAccess.dir_exists_absolute(folder):
		for name in DirAccess.get_files_at(folder):
			found.append(folder.path_join(name))
	return found


func _copy(folder: String, into: String) -> void:
	for sub in DirAccess.get_directories_at(folder):
		_copy(folder.path_join(sub), into.path_join(sub))
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".tmp"):   # a save being written right now; the whole one is beside it
			continue
		var file := FileAccess.open(folder.path_join(name), FileAccess.READ)
		if file == null:
			_note(FileAccess.get_open_error())
			continue
		_zip.compression_level = ZIPPacker.COMPRESSION_NONE if name.ends_with(".mcap") else ZIPPacker.COMPRESSION_DEFAULT
		_note(_zip.start_file(into.path_join(name)))
		var left := file.get_length()   # what is there now: a file still being written may grow meanwhile
		while left > 0:
			var bytes := file.get_buffer(mini(left, CHUNK))
			if bytes.is_empty():
				_note(ERR_FILE_CANT_READ)
				break
			_note(_zip.write_file(bytes))
			left -= bytes.size()
		_note(_zip.close_file())
	_zip.compression_level = ZIPPacker.COMPRESSION_DEFAULT


static func _csv(columns: Array, rows: Array[Dictionary]) -> PackedByteArray:
	var lines := PackedStringArray([",".join(PackedStringArray(columns))])
	for row in rows:
		lines.append(",".join(PackedStringArray(columns.map(func(column: String) -> String: return _cell(row.get(column))))))
	return BOM + ("\r\n".join(lines) + "\r\n").to_utf8_buffer()


static func _cell(value: Variant) -> String:
	var text := ""
	match typeof(value):
		TYPE_NIL:
			return ""
		TYPE_BOOL:
			return str(int(value))
		TYPE_FLOAT:   # JSON has only these: 3.0 is 3
			return "%d" % value if value == floorf(value) else String.num(value, 6)
		TYPE_ARRAY, TYPE_DICTIONARY:
			text = JSON.stringify(value)
		_:
			text = str(value)
	return "\"%s\"" % text.replace("\"", "\"\"") if text.contains(",") or text.contains("\"") or text.contains("\n") else text


# -- one save --------------------------------------------------------------------------------------------------

## One ordinary log per visit source. All parts of a research run stay together, even if a write was retried.
func _sources(save: Dictionary, study: bool) -> Array[Dictionary]:
	var sources: Array[Dictionary] = []
	if not study:
		for path in _files(save.folder + "/logs"):
			sources.append({path = path, files = [path]})
		return sources
	var base: String = save.folder + "/research"
	if DirAccess.dir_exists_absolute(base):
		for run in DirAccess.get_directories_at(base):
			var folder := base.path_join(run)
			saves.append({id = save.id, name = save.name, folder = folder, run = run})
			var files := _files(folder + "/logs")
			if files:
				sources.append({path = files[0], files = files, run = run})
		sources.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.path.get_file() < b.path.get_file())
	return sources


## Day 1 is the first day the child played in this mode.
func _read(save: Dictionary, study := false) -> void:
	var first_day := 0
	for source in _sources(save, study):
		var lines: Array[Dictionary] = []
		for path: String in source.files:
			lines.append_array(_lines(path))
		if lines.is_empty():
			continue
		var head := lines[0]
		var started: float = head.time
		# The file is named in the headset's local time, so its lines' times are too, summer or winter.
		var stamp: String = source.path.get_file().get_basename()
		var local := Time.get_unix_time_from_datetime_string(stamp.left(11) + stamp.substr(11).replace("-", ":"))
		var zone := snappedf(local - started, 900.0)
		var day := floori((started + zone) / 86400.0)
		if first_day == 0:
			first_day = day
		var who := {child = save.name, save = save.id}
		var ongoing: bool = live in source.files
		if study:
			who.run = source.run
			who.status = "active" if ongoing else "interrupted"
			for line in lines:
				if line.get("what") == "research_finished":
					who.status = line.data.status
					ongoing = false
		var same := {day = day - first_day + 1, version = head.get("version", ""), device = head.get("device", "")}
		same.merge(who)
		var played := rounds_in(lines, ongoing)
		_read_sandwich_views(lines, who, zone)
		_read_balls(lines, who, zone)
		for pick in picks_in(lines, played):
			pick.time = _clock(pick.time + zone)
			pick.merge(who)
			picks.append(pick)
		for visit in visits_in(lines):
			visit.session = _clock(visit.from + zone)
			visit.time = visit.session
			visit.minutes_in_rounds = 0.0
			visit.rounds = 0
			visit.solved = 0
			visit.check_in_rounds = 0
			visit.merge(same)
			for row in played:
				if not row.has("session") and row.time < visit.until:
					row.session = visit.session
					visit.mode = row.mode
					visit.minutes_in_rounds += float(row.seconds if row.get("seconds") != null else 0.0) / 60.0
					visit.rounds += 1
					visit.solved += int(row.outcome == "solved")
					visit.check_in_rounds += int(row.check_in)
			visit.minutes_in_rounds = snappedf(visit.minutes_in_rounds, 0.1)
			sessions.append(visit)
		for row in played:
			row.time = _clock(row.time + zone)
			row.merge(same)
		rounds.append_array(played)


static func _lines(path: String) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	var parser := JSON.new()
	var seeds := RegEx.create_from_string(r":(-?\d{16,})(?=[,}])")   # JSON numbers lose the last digits of these
	for text in FileAccess.get_file_as_string(path).split("\n", false):
		if parser.parse(seeds.sub(text, ":\"$1\"", true)) == OK:   # else cut off when the app closed
			lines.append(parser.data)
	return lines


static func _clock(at: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(at), true)


# -- visits, observations and picks ----------------------------------------------------------------------------

## The stand logs its first pose before trial_start. Each observation carries its own round_id.
func _read_sandwich_views(lines: Array[Dictionary], who: Dictionary, zone: float) -> void:
	var group := 0
	for line in lines:
		match line.get("what"):
			"research_group":
				group = int(line.data.group)
			"sandwich_view":
				var row := {time = _clock(line.time + zone), unix_seconds = line.time}
				if group > 0:
					row.group = group
				row.merge(who)
				row.merge(line.data)
				sandwich_views.append(row)


## The log has a ball when it was caught or missed, and its throw later.
func _read_balls(lines: Array[Dictionary], who: Dictionary, zone: float) -> void:
	var group := 0
	var playing := {}
	var last := {}
	for line in lines:
		if line.type == "trial_start":
			playing = line.condition
			last = {}
		match line.get("what"):
			"research_group":
				group = int(line.data.group)
			"ball_came":
				last = {time = _clock(line.time + zone), unix_seconds = line.time}
				if group > 0:
					last.group = group
				if playing.get("round_id") == line.data.get("round_id"):
					last.merge({ladder = playing.get("ladder"), step = playing.get("step"),
						set_by_staff = playing.get("values", {}).get("set_by_staff")})
				last.merge(who)
				last.merge(line.data)
				balls.append(last)
			"ball_thrown":
				if last and last.get("round_id") == line.data.get("round_id") and last.get("ball") == line.data.get("ball"):
					for key: String in line.data:
						last.get_or_add("throw_" + key, line.data[key])


## One row per visit of one log file: the app can stay open from one visit to the next. A visit's minutes end with its
## goodbye, and leave out the time nobody wore the headset.
static func visits_in(lines: Array[Dictionary]) -> Array[Dictionary]:
	var visits: Array[Dictionary] = []
	var visit := {}
	var over := false
	var off_since := 0.0   # 0 = worn
	for line in lines:
		var what: String = line.get("what", "")
		if visits.is_empty() or what == "visit_restarted":
			if visit:
				visit.until = line.time
			visit = {from = line.time, until = INF, mode = lines[0].get("mode", ""), minutes = 0.0, presents = 0,
				pet = visit.get("pet"), pet_arm = visit.get("pet_now"), pet_now = visit.get("pet_now")}
			visits.append(visit)
			over = false
		if not over:
			visit.minutes = snappedf(((off_since if off_since else line.time) - visit.from - visit.get("off", 0.0)) / 60.0, 0.1)
		match what:
			"headset":
				if line.data.worn and off_since:
					visit.off = visit.get("off", 0.0) + line.time - maxf(off_since, visit.from)
					off_since = 0.0
				elif not line.data.worn:
					off_since = line.time
			"visit_closed", "research_finished":
				over = true
			"hub_opened":
				visit.pet_now = "on" if line.data.pet_on else "off"
				visit.pet = line.data.pet
				if visit.pet_arm == null:
					visit.pet_arm = visit.pet_now
			"pet_chosen":
				visit.pet = line.data.pet
			"pet_present":
				visit.presents += 1
			"pet_turned":
				visit.pet_now = "on" if line.data.on else "off"
				visit.pet_arm = "changed"
	return visits


## One row per pick of one log file, with the round ([param played]) it was in.
static func picks_in(lines: Array[Dictionary], played: Array[Dictionary]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var at := -1
	var starts := played.filter(func(row: Dictionary) -> bool: return row.has("round_id"))   # Turn to fit has no picks
	var tries := 0
	var layers := {}
	for index in lines.size():
		var line := lines[index]
		match line.type:
			"trial_start":
				at += 1
				tries = 0
				layers.clear()
			"pick":
				if at < 0:   # a write failure left a pick without a round
					continue
				tries += 1
				var row := {time = line.time}
				row["try"] = tries
				for column: String in ["trial", "ladder", "step", "round_id"]:
					row[column] = starts[at][column]
				if starts[at].has("group"):
					row.group = starts[at].group
				row.merge(line.data)
				if row.trial == "sandwich" and index + 1 < lines.size():
					_sandwich_pick(row, lines[index + 1], layers)
				rows.append(row)
	return rows


## A judged drop writes its pick and then its layer. Leave missing or unmatched evidence blank.
## The base toast is already in place, so the first filling is layer 2.
static func _sandwich_pick(row: Dictionary, following: Dictionary, layers: Dictionary) -> void:
	if following.get("what") != "sandwich_layer":
		return
	var data: Dictionary = following.get("data", {})
	if not data.has_all(["layer", "target", "ingredient", "correct"]) or not row.has_all(["target", "picked", "correct"]):
		return
	if data.target != row.target or data.ingredient != row.picked or data.correct != row.correct:
		return
	var layer := int(data.layer)
	if not layers.has(layer):
		layers[layer] = {attempts = 0, errors = 0}
	var count: Dictionary = layers[layer]
	count.attempts += 1
	count.errors += int(not row.correct)
	row.merge({layer = layer, layer_try = count.attempts, layer_first_attempt = count.attempts == 1,
		layer_errors = count.errors})


# -- rounds ----------------------------------------------------------------------------------------------------

## One row per round of one log file, in order. A round the log never ends was left (app closed, scene changed), or
## is being played if the log is [param still_open].
## Columns a log from an older build does not have stay empty.
static func rounds_in(lines: Array[Dictionary], still_open := false) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var mode: String = lines[0].get("mode", "")
	var size_scale: Variant = null
	var fits := 0
	var running := {}   # the round being played; empty between rounds
	var shown := {}     # its settings at the first answer (the dots go another way after a wrong throw)
	var fit := {}       # the same for Turn to fit
	var pet_on: Variant = null
	var group := 0
	var trying := false   # a grown-up on its setup page: not the child's rounds
	for line in lines:
		var data: Dictionary = line.get("data", {})
		match line.type:
			"block":   # older builds log it only here
				size_scale = line.info.get("vision", {}).get("size_scale")
			"trial_start":
				running = _opened(line.condition, line.time)
				if group > 0:
					running.group = group
				running.merge({mode = mode, pet_on = pet_on, size_scale = line.condition.get("size_scale", size_scale)})
				rows.append(running)
				shown = {}
			"trial_end":
				if running:
					_close(running, "solved" if line.success else ("timed_out" if data.get("timed_out", false) else "wrong"), data)
					running.first_try = data.get("first_try")
					running.merge(_settings(data.values), true)   # some are known only at the end
					if running.trial == "sandwich":
						for key in SANDWICH_TOTALS:
							if data.values.has(key):
								shown.erase("v_" + key)
					running.merge(shown, true)
					running = {}
			"event":
				match line.what:
					"research_group":
						group = int(data.group)
					"round_abandoned":
						if running:
							_close(running, data.get("why", "abandoned"), data)
							running = {}
					"first_answer":
						if running:
							running.merge({first_answer_right = data.right, first_answer_seconds = data.seconds,
								first_answer_help = data.get("help"), first_answer_choices = data.get("choices")})
							shown = _settings(data.values)
							running.merge(shown, true)
					"facilitator":
						if running and data.get("do") == "hint":
							running.staff_hints += 1
					"hub_opened":
						pet_on = data.pet_on
					"pet_turned":
						pet_on = data.on
					"session_mode":
						mode = data.mode
					"scene_changed":
						running = {}
						fit = {}
					"vision_changed":
						size_scale = data.after.get("size_scale")
					"turn_to_fit":
						if data.event in ["start", "go_start"]:
							trying = data.event == "start"
					"turn_to_fit_started":
						fits += 1
						fit = _turn_to_fit(data, line.time)
						fit.merge({mode = mode, pet_on = pet_on, round = fits, outcome = "left"})
						rows.append(fit)
					"turn_to_fit_round" when not trying:
						if fit.is_empty():   # older builds log no start
							fits += 1
							fit = {mode = mode, pet_on = pet_on, round = fits}
							rows.append(fit)
						fit.merge(_turn_to_fit(data, line.time - data.seconds))
						fit.merge(_fit_result(data), true)
						fit.v_card = data.card   # a check-in has its right card only at the answer
						fit = {}
	if still_open:
		for row: Dictionary in [running, fit]:
			if row:
				row.outcome = "playing"
	return rows


## The columns known when a round starts.
static func _opened(condition: Dictionary, time: float) -> Dictionary:
	var row := {time = time, check_in = condition.probe, view = condition.view.title, outcome = "left", staff_hints = 0,
		help_shown = condition.get("help_after") == 0.0 and not condition.probe, round = condition.round + 1}
	for column: String in ["trial", "skill", "ladder", "level", "step", "steps", "round_id"]:
		row[column] = condition.get(column)
	row.merge(_settings(condition.values))
	return row


static func _settings(values: Dictionary) -> Dictionary:
	var columns := {}
	for key: String in values:
		columns["v_" + key] = values[key]
	return columns


static func _close(row: Dictionary, outcome: String, data: Dictionary) -> void:
	row.outcome = outcome
	for column: String in MEASURES:
		row[column] = data.get(MEASURES[column])
	var size: float = row.get("v_size", 2.0 * row.get("v_dot_radius", 0.0))
	if size > 0.0:
		row.size_m = snappedf(size, 0.0001)
		if row.eye_distance_m:
			row.size_deg = degrees(size, row.eye_distance_m)


## How big [param size] looks from [param distance], in degrees of visual angle.
static func degrees(size: float, distance: float) -> float:
	return snappedf(rad_to_deg(2.0 * atan(size / 2.0 / distance)), 0.01)


## Turn to fit has its own rules (modules/cv/fit_game.gd): one answer a round, and help the round shows from the start.
static func _turn_to_fit(data: Dictionary, began: float) -> Dictionary:
	return {time = began, check_in = data.mode == "pick", trial = "turn_to_fit", skill = "real_object_pose",
		help_shown = data.help in ["mirror", "glimmer"], v_help = data.help, v_card = data.card}


static func _fit_result(data: Dictionary) -> Dictionary:
	var outcome: String = FIT_OUTCOMES[data.result]
	var answered := outcome in ["solved", "wrong"]
	return {outcome = outcome, first_try = outcome == "solved" and data.help in ["blind", "none"],
		first_answer_right = outcome == "solved" if answered else null,
		first_answer_seconds = data.seconds if answered else null, seconds = data.seconds, answers = int(answered),
		wrong = int(outcome == "wrong"), v_chosen = data.chosen}
