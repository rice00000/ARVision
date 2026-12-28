extends RefCounted
## Commit a complete text file before updating its recovery copy. Used by both
## the profile list and each player's progress. A .tmp is never a committed save.

var failed := false
var unreadable := false


## The decoder returns null for invalid data. A missing file starts empty.
## Never overwrite an unreadable save with defaults if neither copy works.
func read(path: String, decode: Callable) -> Variant:
	failed = false
	unreadable = false
	for candidate: String in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var text := FileAccess.get_file_as_string(candidate)
		var data: Variant = decode.call(text)
		if data == null:
			unreadable = true
			continue
		unreadable = false
		if candidate != path:
			push_warning("[Save] Recovering %s from its backup" % path)
			failed = not _replace(path, text)
		return data
	if unreadable:
		push_error("[Save] No readable copy of %s. Automatic writes disabled for this file." % path)
		failed = true
	return null


func write(path: String, text: String) -> bool:
	if unreadable:
		return false
	failed = not _replace(path, text)
	if failed:
		push_error("[Save] Could not write %s" % path)
		return false
	if not _replace(path + ".bak", text):
		push_warning("[Save] Saved %s but could not update its backup" % path)
	return true


static func _replace(path: String, text: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_string(text)
	file.flush()
	var ok := stored and file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(tmp, path) == OK
