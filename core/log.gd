extends Node
## Research log (autoload "Log"): one JSON object per line, one file per run,
## in <profile>/logs/<start time>.jsonl, or <profile>/research/<run>/logs/ in research mode.
##
## Every line has "type" and "time". The first says which build, headset and mode (dev or play) it was. Round lines
## carry the full condition, including the view, so any result traces back to exactly what the child saw.
## docs/data.md says what the team gets out of it.

## Long-running recorders finish under the old folder before opening under the new one.
signal scope_closing
signal scope_opened

## Empty during ordinary play. Run IDs are assigned locally, never by the network client.
var research := ""
## The file being written; empty until the first line.
var file_path := ""

var _file: FileAccess
var _failed := false


func _ready() -> void:
	Events.block_started.connect(func(index: int, info: Dictionary) -> void:
		write({type = "block", index = index, info = info}))
	Events.trial_started.connect(func(trial: StringName, condition: Dictionary) -> void:
		write({type = "trial_start", trial = trial, condition = condition}))
	Events.picked.connect(func(data: Dictionary) -> void: write({type = "pick", data = data}))
	Events.trial_ended.connect(func(skill: StringName, success: bool, data: Dictionary) -> void:
		write({type = "trial_end", skill = skill, success = success, data = data}))
	Events.view_changed.connect(func(view: Dictionary) -> void:
		write({type = "view", view = view}))
	Events.reported.connect(func(what: StringName, data: Dictionary) -> void:
		write({type = "event", what = what, data = data}))
	Events.session_finished.connect(func() -> void: write({type = "session_end"}))


func begin_research(run: String) -> void:
	assert(run.is_valid_filename() and run not in [".", ".."])
	_change_scope(run)


func end_research() -> void:
	_change_scope("")


func _change_scope(run: String) -> void:
	if run == research:
		return
	scope_closing.emit()
	close()
	research = run
	scope_opened.emit()


func path(relative: String) -> String:
	return Profile.path(relative if research.is_empty() else "research/%s/%s" % [research, relative])


func failed() -> bool:
	return _failed


func write(entry: Dictionary) -> void:
	if _file == null:
		_open()
		if _file == null:
			return
	entry.time = Time.get_unix_time_from_system()
	if not _file.store_line(JSON.stringify(plain(entry))):
		_fail()
		return
	_file.flush()
	if _file.get_error() != OK:
		_fail()
	else:
		_failed = false


## Keep playing if storage is unavailable. Retry on the next event, warning once per outage.
func _fail() -> void:
	if not _failed:
		push_warning("[Log] Could not write %s" % file_path)
	_failed = true
	_file = null
	file_path = ""


## Ends this file; the next line starts a new one (a profile was wiped).
func close() -> void:
	_file = null
	file_path = ""
	research = ""
	_failed = false


## [param value] with vectors as arrays, so it reads back from JSON.
static func plain(value: Variant) -> Variant:
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Vector2:
		return [value.x, value.y]
	if value is Color:
		return [value.r, value.g, value.b, value.a]
	if value is Dictionary:
		var result := {}
		for key: Variant in value:
			result[str(key)] = plain(value[key])
		return result
	if value is Array:
		return value.map(plain)
	if value is StringName:
		return String(value)
	return value


func _open() -> void:
	var folder := path("logs/")
	DirAccess.make_dir_recursive_absolute(folder)
	file_path = "%s%s.jsonl" % [folder, Time.get_datetime_string_from_system().replace(":", "-")]
	_file = FileAccess.open(file_path, FileAccess.READ_WRITE if FileAccess.file_exists(file_path) else FileAccess.WRITE)
	if _file == null:
		_fail()
		return
	_file.seek_end()
	var session := {type = "session", profile = String(Profile.id),
		reality = App.reality.kind() if App.reality else "", mode = PlayMode.name(), device = OS.get_model_name(),
		version = ProjectSettings.get_setting("application/config/version"), time = Time.get_unix_time_from_system()}
	if research:
		session.run = research
	if not _file.store_line(JSON.stringify(session)):
		_fail()
