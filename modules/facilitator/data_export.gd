class_name DataExport
extends RefCounted
## What the research team downloads from the staff page, as a ZIP (docs/data.md). Always in it:
##
##   rounds.csv     one row per round, the same columns for every game
##   sessions.csv   one row per visit
##   picks.csv      one row per pick (modules/picks/picks.gd)
##   README.md      what the columns mean (docs/data.md)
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
	"first_answer_seconds", "seconds", "answers", "wrong", "help_shown", "hints", "asked_help", "staff_hints", "view",
	"size_scale", "eye_distance_m", "size_m", "size_deg"]
const SESSION: Array[String] = ["child", "save", "day", "time", "session", "version", "device", "mode", "minutes",
	"minutes_in_rounds", "rounds", "solved", "check_in_rounds", "pet_arm", "pet"]
const PICK: Array[String] = ["child", "save", "time", "game", "round", "target", "picked", "correct", "seconds", "accuracy"]
## Column -> what the log calls it (Trial._measures).
const MEASURES := {first_answer_right = "first_answer_right", first_answer_seconds = "first_answer_seconds",
	seconds = "seconds", answers = "answers", wrong = "tries", hints = "hint", asked_help = "help_asked",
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
	for save in saves:
		_read(save)
	var settings: Dictionary[String, bool] = {}
	for row in rounds:
		for column: String in row:
			if column.begins_with("v_"):
				settings[column] = true
	var extra := settings.keys()
	extra.sort()
	_add("rounds.csv", _csv(ROUND + extra, rounds))
	_add("sessions.csv", _csv(SESSION, sessions))
	_add("picks.csv", _csv(PICK, picks))
	_add("README.md", FileAccess.get_file_as_bytes(README))
	if kind == &"movement":
		_add_movement()
	elif kind == &"everything":
		for i in saves.size():
			if DirAccess.dir_exists_absolute(saves[i].folder):
				_copy(saves[i].folder, "raw/" + saves[i].id)
			progress = (i + 1.0) / saves.size()
	_note(_zip.close())
	return _error


# -- the ZIP ---------------------------------------------------------------------------------------------------

func _note(error: Error) -> void:
	if _error == OK:
		_error = error


func _add(name: String, bytes: PackedByteArray) -> void:
	_note(_zip.start_file(name))
	_note(_zip.write_file(bytes))
	_note(_zip.close_file())


func _add_movement() -> void:
	var recordings: Array[Dictionary] = []
	for save in saves:
		for path in _files(save.folder + "/trajectory"):
			if path.ends_with(".mcap"):
				recordings.append({path = path, who = _cell(save.name) + "," + save.id, at = FileAccess.get_modified_time(path)})
	recordings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:   # their names are random
		return a.at < b.at if a.who == b.who else a.who < b.who)
	_note(_zip.start_file("movement.csv"))
	_note(_zip.write_file(BOM + (MovementTable.header() + "\r\n").to_utf8_buffer()))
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

## Day 1 is the first day the child played.
func _read(save: Dictionary) -> void:
	var first_day := 0
	for path in _files(save.folder + "/logs"):   # sorted: named after when they start
		var lines := _lines(path)
		if lines.is_empty():
			continue
		var head := lines[0]
		var started: float = head.time
		# The file is named in the headset's local time, so its lines' times are too, summer or winter.
		var stamp := path.get_file().get_basename()
		var local := Time.get_unix_time_from_datetime_string(stamp.left(11) + stamp.substr(11).replace("-", ":"))
		var zone := snappedf(local - started, 900.0)
		var day := floori((started + zone) / 86400.0)
		if first_day == 0:
			first_day = day
		var same := {child = save.name, save = save.id, day = day - first_day + 1, session = _clock(started + zone),
			version = head.get("version", ""), device = head.get("device", "")}
		var played := rounds_in(lines, path == live)
		var minutes := 0.0
		for row in played:
			minutes += float(row.get("seconds") if row.get("seconds") != null else 0.0) / 60.0
			row.time = _clock(row.time + zone)
			row.merge(same)
		rounds.append_array(played)
		var arm: Variant = null
		var changed := false
		var pet: Variant = null
		for line in lines:
			match line.get("what"):
				"hub_opened":
					arm = "on" if line.data.pet_on else "off"
					pet = line.data.pet
				"pet_chosen":
					pet = line.data.pet
				"pet_turned":
					changed = true
		var visit := {time = _clock(started + zone), mode = played.back().mode if played else head.get("mode", ""),
			minutes = snappedf((lines.back().time - started) / 60.0, 0.1), minutes_in_rounds = snappedf(minutes, 0.1),
			rounds = played.size(), pet_arm = "changed" if changed else arm, pet = pet,
			solved = played.filter(func(row: Dictionary) -> bool: return row.outcome == "solved").size(),
			check_in_rounds = played.filter(func(row: Dictionary) -> bool: return row.check_in).size()}
		visit.merge(same)
		sessions.append(visit)
	_read_picks(save)


func _read_picks(save: Dictionary) -> void:
	var file := FileAccess.open(save.folder + "/picks.csv", FileAccess.READ)
	if file == null:
		return   # no pick yet
	var columns := file.get_csv_line()
	while not file.eof_reached():
		var cells := file.get_csv_line()
		if cells.size() == columns.size():
			var row := {}
			for i in columns.size():
				row[columns[i]] = cells[i]
			row.merge({child = save.name, save = save.id}, true)   # the name it has now
			picks.append(row)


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
	var trying := false   # a grown-up on its setup page: not the child's rounds
	for line in lines:
		var data: Dictionary = line.get("data", {})
		match line.type:
			"block":   # older builds log it only here
				size_scale = line.info.get("vision", {}).get("size_scale")
			"trial_start":
				running = _opened(line.condition, line.time)
				running.merge({mode = mode, size_scale = line.condition.get("size_scale", size_scale)})
				rows.append(running)
				shown = {}
			"trial_end":
				if running:
					_close(running, "solved" if line.success else ("timed_out" if data.get("timed_out", false) else "wrong"), data)
					running.first_try = data.get("first_try")
					running.merge(_settings(data.values), true)   # some are known only at the end
					running.merge(shown, true)
					running = {}
			"event":
				match line.what:
					"round_abandoned":
						if running:
							_close(running, "abandoned", data)
							running = {}
					"first_answer":
						if running:
							running.merge({first_answer_right = data.right, first_answer_seconds = data.seconds})
							shown = _settings(data.values)
							running.merge(shown, true)
					"facilitator":
						if running and data.get("do") == "hint":
							running.staff_hints += 1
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
						fit.merge({mode = mode, round = fits, outcome = "left"})
						rows.append(fit)
					"turn_to_fit_round" when not trying:
						if fit.is_empty():   # older builds log no start
							fits += 1
							fit = {mode = mode, round = fits}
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
