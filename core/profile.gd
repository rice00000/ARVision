extends Node
## Profile (autoload "Profile"): who is playing, as in XRVision. Several
## children share one headset, so each has a save of their own:
## [codeblock]
## user://profiles/<id>/save.json   progress and training levels (Save)
## user://profiles/<id>/logs/       the research log (Log)
## [/codeblock]
## The team names saves and picks them on the staff page; a child never
## sees this. user://profiles.cfg lists them and remembers the one in use.
##
## [b]Opening a save is the one way state is replaced[/b]: switching and Start
## fresh go through it. Everything is written, the game in play goes (Main.restart),
## the files are swapped, everything loads from them and a fresh game starts.
## Nothing is patched in place, so nothing from the last child is left behind.
##
## [code]-- --profile=<id>[/code] picks one for this run only (tests, tools): it
## never changes the headset's list. Saves made in such a run are listed in
## profiles/<id>.cfg and named <id>_s2, <id>_s3..., so they go with that profile.

const ROOT := "user://profiles/"
const INDEX := "user://profiles.cfg"
const SAVE_FILE := "save.json"
## Level a skill starts at, 0 = easiest, 1 = hardest.
const START_LEVEL := 0.3

## The save in use.
var id: StringName = &""
var save_key := "levels"

## Chosen on the command line.
var _pin: StringName = &""
## The list of saves, as its file has it.
var _book: ConfigFile
var _index_file := preload("res://core/save_file.gd").new()
var switching := false
var open_failed := false
var _levels: Dictionary[StringName, float] = {}
var _streaks: Dictionary[StringName, int] = {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			_pin = StringName(arg.trim_prefix("--profile="))
	if not _pin.is_empty():
		id = _pin
		if saves().is_empty():
			_list([_pin])
		return
	id = StringName(_index().get_value("profiles", "current", ""))
	if not saves().has(id):
		id = saves()[0] if not saves().is_empty() else new_save()
		if id.is_empty():
			id = _unused_id()   # index unavailable: never use the profiles root or another child's files
		else:
			_write("profiles", "current", String(id))


func save_state() -> Dictionary:
	return {levels = _levels, streaks = _streaks}


func load_state(data: Dictionary) -> void:
	_levels.assign(data.get("levels", {}))
	_streaks.assign(data.get("streaks", {}))


## Absolute path of [param file] inside this save's folder.
func path(file := "") -> String:
	return "%s%s/%s" % [ROOT, id, file]


## The saves on this headset, oldest first.
func saves() -> Array[StringName]:
	return _listed("saves")


## The saves staff took off the list. Their files stay, and stay in the data export.
func removed() -> Array[StringName]:
	return _listed("removed")


## What the panel calls [param save]: its name, else "Save 2".
func label(save: StringName = id) -> String:
	var title: String = _index().get_value("names", String(save), "")
	if not title.is_empty():
		return title
	var number := String(save).trim_prefix(_prefix()).trim_prefix("s")
	return "Save %s" % number if number.is_valid_int() else String(save)


## When [param save] was last written (unix time), or 0 if it never was.
func played(save: StringName) -> int:
	var file := "%s%s/%s" % [ROOT, save, SAVE_FILE]
	return FileAccess.get_modified_time(file) if FileAccess.file_exists(file) else 0


## Adds an empty save called [param title]. An empty result means the list could not be saved.
func new_save(title := "") -> StringName:
	var index := _copy_index()
	var save := _add_save(index, title)
	return save if _keep(index) else &""


func _add_save(index: ConfigFile, title: String) -> StringName:
	var save := _unused_id()
	var known := saves()
	known.append(save)
	index.set_value("profiles", "saves", known.map(func(item: StringName) -> String: return String(item)))
	if not title.is_empty():
		index.set_value("names", String(save), title)
	return save


## Even a lost index must not assign an old folder to a new player.
func _unused_id() -> StringName:
	var taken := saves() + removed()
	var number := 1
	var save := StringName("%ss%d" % [_prefix(), number])
	while save in taken or save == id or DirAccess.dir_exists_absolute(ROOT + String(save)):
		number += 1
		save = StringName("%ss%d" % [_prefix(), number])
	return save


func rename(save: StringName, title: String) -> void:
	_write("names", String(save), title)


## Takes [param save] off the list. Not the one in use.
func remove(save: StringName) -> void:
	if save == id or save not in saves():
		return
	var gone := removed()
	var known := saves()
	known.erase(save)
	gone.append(save)
	_list(known, gone)


## Puts a removed [param save] back on the list.
func restore(save: StringName) -> void:
	if save not in removed():
		return
	var gone := removed()
	var known := saves()
	gone.erase(save)
	known.append(save)
	_list(known, gone)


## Plays [param save] from where it left off: the game in play ends and starts again.
func switch(save: StringName, to_intro := false) -> void:
	if switching or save == id or save not in saves():
		return
	switching = true
	_open.call_deferred(save, to_intro)


## Create and select in one index write, only after saving the outgoing child.
func start_new(title := "", from_setup := false) -> void:
	if switching:
		return
	switching = true
	_open.call_deferred(&"", true, title, from_setup)


func _open(save: StringName, to_intro: bool, title := "", from_setup := false) -> void:
	while switching and App.main and App.main.switching:
		await get_tree().process_frame
	if not switching or not App.main or (not save.is_empty() and save not in saves()):
		switching = false
		return
	# A damaged startup save cannot be written. Let staff leave it untouched
	# and choose a working profile. A transient write failure still blocks switching.
	if not Save.read_only() and not Save.write():
		switching = false
		return
	var index := _copy_index()
	if save.is_empty():
		save = _add_save(index, title)
	index.set_value("profiles", "current", String(save))
	var incoming := Save.read_profile(save)
	open_failed = incoming.file.failed
	if open_failed or not _keep(index):
		switching = false
		return
	Events.report(&"save_switched", {from = String(id), to = String(save)})
	App.main.restart(func() -> void:
		Events.profile_closing.emit()
		id = save
		Log.close()
		Save.reload(incoming), to_intro, from_setup)
	switching = false


## Whether several children share this headset, so it asks who is playing ([Handover]).
func shared() -> bool:
	return _index().get_value("profiles", "shared", true)


func set_shared(on: bool) -> void:
	_write("profiles", "shared", on)


## Every skill whose staircase has moved.
func skills() -> Array[StringName]:
	return _levels.keys()


func level(skill: StringName) -> float:
	return _levels.get(skill, START_LEVEL)


## Moves [param skill] after a scored round of a session plan: [param up_after] successes in a row
## make it harder by [param step], one failure makes it easier. 2-up / 1-down
## settles near 71% correct. Returns the new level. (Games climb [code]Ladders[/code] instead.)
func adapt(skill: StringName, success: bool, up_after: int, step: float) -> float:
	var next := level(skill)
	if success:
		_streaks[skill] = _streaks.get(skill, 0) + 1
		if _streaks[skill] >= up_after:
			next += step
			_streaks[skill] = 0
	else:
		next -= step
		_streaks[skill] = 0
	_levels[skill] = clampf(next, 0.0, 1.0)
	Save.request()
	return _levels[skill]


## Deletes this save's files; everything saved starts fresh. Tests start from here.
func wipe() -> void:
	switching = false
	open_failed = false
	Events.profile_closing.emit()
	Log.close()
	_remove(ProjectSettings.globalize_path(path()))
	if not _pin.is_empty() and id == _pin:
		_list([_pin], [])
	Save.reload()


func index_failed() -> bool:
	return _index_file.failed


func _listed(which: String) -> Array[StringName]:
	var found: Array[StringName] = []
	for save: String in _index().get_value("profiles", which, []):
		found.append(StringName(save))
	return found


func _list(known: Array[StringName], gone := removed()) -> void:
	var index := _copy_index()
	index.set_value("profiles", "saves", known.map(func(save: StringName) -> String: return String(save)))
	index.set_value("profiles", "removed", gone.map(func(save: StringName) -> String: return String(save)))
	_keep(index)


func _write(section: String, key: String, value: Variant) -> bool:
	var index := _copy_index()
	index.set_value(section, key, value)
	return _keep(index)


## Only publish edits to the in-memory list after committing them on disk.
func _copy_index() -> ConfigFile:
	var copy := ConfigFile.new()
	copy.parse(_index().encode_to_text())
	return copy


func _keep(index: ConfigFile) -> bool:
	if not _index_file.write(_index_path(), index.encode_to_text()):
		return false
	_book = index
	return true


func _index_path() -> String:
	return INDEX if _pin.is_empty() else "%s%s.cfg" % [ROOT, _pin]


func _prefix() -> String:
	return "" if _pin.is_empty() else String(_pin) + "_"


func _index() -> ConfigFile:
	if _book == null:
		_book = _index_file.read(_index_path(), _decode_index)
		if _book == null:
			_book = ConfigFile.new()
	return _book


func _decode_index(text: String) -> ConfigFile:
	var index := ConfigFile.new()
	if index.parse(text) != OK or not index.has_section_key("profiles", "saves"):
		return null
	var ids := {}
	for key: String in ["saves", "removed"]:
		var items: Variant = index.get_value("profiles", key, [])
		if not items is Array:
			return null
		for item: Variant in items:
			if not item is String or not item.is_valid_filename() or ids.has(item):
				return null
			ids[item] = true
	if index.get_value("profiles", "saves").is_empty() or not index.get_value("profiles", "current", "") is String:
		return null
	if not index.get_value("profiles", "shared", true) is bool:
		return null
	if index.has_section("names"):
		for key in index.get_section_keys("names"):
			if not index.get_value("names", key) is String:
				return null
	return index


func _remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for sub in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(sub))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
