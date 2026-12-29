extends RefCounted
## The paired tab that requested consent is the only viewer of that projection.
## No images go to the log, saves or exports. Android also expires abandoned sessions
## while the game loop is suspended, e.g. when the headset goes to sleep.

var plugin: Object
var _viewer := ""


func _init() -> void:
	if Engine.has_singleton("QuestCast"):
		plugin = Engine.get_singleton("QuestCast")


func stop() -> void:
	if plugin and not _viewer.is_empty():
		plugin.stopCast()
	_viewer = ""


func handle(asked: Dictionary) -> Variant:
	if not plugin:
		return {status = "unavailable"}
	var viewer: Variant = asked.get("viewer")
	if not viewer is String or viewer.length() != 32 or not viewer.is_valid_hex_number():
		return {status = "error"}
	var action: Variant = asked.get("action")
	var status: String = plugin.castStatus()
	var active := status in ["pending", "live"]
	if viewer != _viewer and active:
		return {status = "busy"}
	if action == "start":
		if not active:
			_viewer = viewer
			status = plugin.startCast()
		return {status = status}
	if viewer != _viewer:
		return {status = "stopped"}
	if action == "stop":
		stop()
		return {status = "stopped"}
	if action != "frame":
		return {status = "error"}
	if active:
		var jpeg: PackedByteArray = plugin.castFrame()
		if not jpeg.is_empty():
			return jpeg
		if status == "live":
			return {status = "pending"}
	return {status = status}
