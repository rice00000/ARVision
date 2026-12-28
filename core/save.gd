extends Node
## Save (autoload "Save"): the child's progress in user://profiles/<id>/save.json,
## as in XRVision.
##
## Any node with these two methods is saved, keyed by its `save_key` property
## if it has one, else by its node name:
##     func save_state() -> Dictionary
##     func load_state(data: Dictionary) -> void
##
## [b]Loading always replaces.[/b] A saveable gets [code]load_state()[/code] when
## it becomes ready and after [method reload] (a wiped profile), with {} when the
## file has nothing for it.
##
## [b]Writing needs no asking.[/b] Rounds and reports are written once at the end
## of the frame; [method write] writes now, and so do quitting and pausing. The
## file is replaced through a temporary one, so a failed write keeps the last
## save. If neither copy is readable, preserve both for recovery.

const GROUP := &"saveable"
const VERSION := 1
const FILE := "save.json"
const SaveFile := preload("res://core/save_file.gd")

var _data: Dictionary = {}
var _file: SaveFile
var _queued := false
## What the file holds now, so an event that changes nothing writes nothing.
var _written := ""


func _ready() -> void:
	_load(read_profile(Profile.id))
	get_tree().node_added.connect(_on_node_added)
	for node in get_tree().root.get_children(): # autoloads that loaded before us
		_on_node_added(node)
	Events.trial_ended.connect(func(_skill: StringName, _success: bool, _data_: Dictionary) -> void: request())
	Events.reported.connect(func(_what: StringName, _data_: Dictionary) -> void: request())


func _notification(what: int) -> void:
	if not is_inside_tree():
		return
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			write()


## Writes at the end of this frame, once, however many things asked.
func request() -> void:
	if not _queued:
		_queued = true
		_flush.call_deferred()


func _flush() -> void:
	if _queued:   # a synchronous write, wipe or switch may already have consumed it
		write()


func failed() -> bool:
	return _file.failed


## The selected file and its backup were already unreadable at startup.
func read_only() -> bool:
	return _file.unreadable


func write() -> bool:
	_queued = false
	if read_only():
		return false
	for node in get_tree().get_nodes_in_group(GROUP):
		_capture(node)
	var text := JSON.stringify(JSON.from_native({version = VERSION, nodes = _data}), "\t")
	if text == _written and not failed():
		return true
	if not _file.write(_path(), text):
		return false
	_written = text
	return true


## Re-reads the file and puts every saveable back to what it says, dropping
## anything not written yet. Profile.wipe does this, so nothing outlives a wipe.
func reload(snapshot := read_profile(Profile.id)) -> void:
	_load(snapshot)
	for node in get_tree().get_nodes_in_group(GROUP):
		_restore(node)


func _path() -> String:
	return Profile.path(FILE)


## Check a destination before closing the current game or changing the active profile.
func read_profile(player: StringName) -> Dictionary:
	var file := SaveFile.new()
	var loaded: Variant = file.read(Profile.ROOT.path_join(String(player)).path_join(FILE), _decode)
	return {file = file, nodes = loaded if loaded != null else {}}


func _load(snapshot: Dictionary) -> void:
	_queued = false
	_file = snapshot.file
	_data = snapshot.nodes
	_written = ""


func _decode(text: String) -> Variant:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary or json.data.get("type") != "Dictionary":
		return null
	var parsed: Variant = JSON.to_native(json.data)
	if not parsed is Dictionary or parsed.get("version") != VERSION or not parsed.get("nodes") is Dictionary:
		return null
	var nodes: Dictionary = parsed.nodes
	for key: Variant in nodes:
		if not key is String or not nodes[key] is Dictionary:
			return null
	# The autoloads are present on every write, even before any scene is built.
	if not nodes.has_all(["levels", "vision", "ladders"]):
		return null
	if not nodes.levels.get("levels") is Dictionary or not nodes.levels.get("streaks") is Dictionary:
		return null
	if not nodes.vision.get("view") is Dictionary or not nodes.ladders.get("places") is Dictionary:
		return null
	for place: Variant in nodes.ladders.places.values():
		if not place is Dictionary or not place.has_all(["step", "streak", "settled", "held", "rounds", "stalls"]):
			return null
	var world: Dictionary = nodes.get("world", {})
	var hub: Dictionary = nodes.get("hub", {})
	if not world.get("motion_taught", false) is bool or not world.get("done", {}) is Dictionary or not world.get("seen", []) is Array:
		return null
	for levels: Variant in world.get("done", {}).values():
		if not levels is Array:
			return null
	if not hub.get("played", []) is Array or not hub.get("said", []) is Array:
		return null
	var check_ins: Dictionary = nodes.get("check_ins", {})
	if not check_ins.get("history", []) is Array or not check_ins.get("asked", []) is Array:
		return null
	if not nodes.get("Companion", {}).get("presents", []) is Array:
		return null
	return nodes


func _on_node_added(node: Node) -> void:
	if not (node.has_method(&"save_state") and node.has_method(&"load_state")):
		return
	node.add_to_group(GROUP)
	node.tree_exiting.connect(_capture.bind(node), CONNECT_ONE_SHOT)
	if node.is_node_ready():
		_restore(node)
	else:
		node.ready.connect(_restore.bind(node), CONNECT_ONE_SHOT)


func _key(node: Node) -> String:
	var key := str(node.get(&"save_key")) if &"save_key" in node else ""
	return key if not key.is_empty() else str(node.name)


func _restore(node: Node) -> void:
	node.load_state(_data.get(_key(node), {}))


func _capture(node: Node) -> void:
	_data[_key(node)] = node.save_state()
