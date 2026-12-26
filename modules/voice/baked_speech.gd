class_name BakedSpeech
extends RefCounted
## Resolve the guide's words to baked files. The game never synthesizes speech.
## An English line is cut into the longest baked phrases, so "Find the %s!" plays
## "find the" + "cup". A translation (content/voice/hi.json) has whole lines, or one
## clip for each sentence; a line it does not have is said in English.

const INDEX := "res://content/voice/generated/index.json"
static var _clips: Dictionary = {}
## {"hi": {name = "हिन्दी", lines = {English key: [translation, clip]}}}
static var _translations: Dictionary = {}
static var _keys: Array = []
static var _revision := ""
## Every line asked for that had a part with no baked clip (the test runner fails on these; Megan, Nov 18).
static var unbaked := PackedStringArray()


static func normalize(text: String) -> String:
	var punctuation := RegEx.create_from_string("[^\\p{L}\\p{N}']+")
	return punctuation.sub(text.to_lower(), " ", true).strip_edges()


static func _read() -> void:
	var revision := FileAccess.get_md5(INDEX) if OS.has_feature("editor") else "exported"
	if revision == _revision:
		return
	_revision = revision
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	_clips = index.clips
	_translations = index.translations
	_keys = _clips.keys()
	_keys.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())


## Every language the guide speaks: its code and its own name.
static func languages() -> Dictionary:
	_read()
	var names := {"en": "English"}
	for code: String in _translations:
		names[code] = _translations[code].name
	return names


## What the child reads for [param text] in [param language].
static func shown(text: String, language: String) -> String:
	var said := _translated(text, language)
	return text if said.is_empty() else " ".join(said.map(func(part: Array) -> String: return part[0]))


## [param text] in [param language] as [translation, clip] parts; empty when it is said in English.
static func _translated(text: String, language: String) -> Array:
	_read()
	if not _translations.has(language):
		return []
	var lines: Dictionary = _translations[language].lines
	if lines.has(normalize(text)):
		return [lines[normalize(text)]]
	var parts := []
	for sentence in RegEx.create_from_string("[^.!?]+[.!?]*").search_all(text):
		var key := normalize(sentence.get_string())
		if not lines.has(key):
			return []
		parts.append(lines[key])
	return parts


## The files that say [param text] in order; empty (and an error) if any part is not baked.
static func paths_for(text: String, language := "en") -> PackedStringArray:
	var said := _translated(text, language)
	if not said.is_empty():
		return PackedStringArray(said.map(func(part: Array) -> String: return part[1]))
	var remaining := normalize(text)
	var paths := PackedStringArray()
	while not remaining.is_empty():
		var found := ""
		for key: String in _keys:
			if remaining == key or remaining.begins_with(key + " "):
				found = key
				break
		if found.is_empty():
			push_error("[Speech] Unbaked text: %s. Add it to content/voice/speech.tts." % text)
			if not unbaked.has(text):
				unbaked.append(text)
			return []
		paths.append(_clips[found])
		remaining = remaining.substr(found.length()).strip_edges()
	return paths


static func stream(text: String, language: String) -> AudioStream:
	var paths := paths_for(text, language)
	if paths.is_empty():
		return null
	if paths.size() == 1:
		return load(paths[0]) as AudioStream
	var playlist := AudioStreamPlaylist.new()
	playlist.loop = false
	playlist.fade_time = 0.0
	playlist.stream_count = paths.size()
	for i in paths.size():
		playlist.set_list_stream(i, load(paths[i]) as AudioStream)
	return playlist
