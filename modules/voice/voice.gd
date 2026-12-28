extends Module
## Plays the guide's recorded lines. A newer line cuts off the one playing.
## Stories wait for [signal line_finished] so they follow the audio in any language.

## [param completed] is false when another line or a scene change cut this one short.
signal line_finished(text: String, completed: bool)

## Only the step that offered a reminder can withdraw it. Any pause expires it.
var reminder: RefCounted

var _player := AudioStreamPlayer.new()
var _speaking := ""
var _hover_target: UITarget
var _finish_at := INF
var _suspended_line := ""
var _simulate_audio := false
var _simulated_time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_simulate_audio = AudioServer.get_driver_name() == "Dummy"
	_player.bus = &"Voice"
	add_child(_player)
	Events.said.connect(_say)
	Events.player_menu_toggled.connect(_player_menu)
	Events.pause_changed.connect(func(_reason: StringName, _held: bool, paused: bool) -> void:
		if paused and reminder != null:
			skip())
	if not _simulate_audio:
		_player.finished.connect(_end_line.bind(true))
	Events.scene_changing.connect(func() -> void:
		_suspended_line = ""
		_player.stop()
		_end_line(false))


## Keep an awaited story line pending while the player menu speaks.
func _player_menu(open: bool) -> void:
	if open:
		if _hover_target != null or reminder != null:
			skip()
		_suspended_line = _speaking
		_player.stop()
		_speaking = ""
	else:
		var resume := _suspended_line
		_suspended_line = ""
		_player.stop()
		_end_line(false)
		if not resume.is_empty(): _say(resume)


func _process(delta: float) -> void:
	if _simulate_audio:
		_simulated_time += delta # Silent audio follows game time in the lockstep simulator.
	var now := _now()
	if _speaking != "" and now >= _finish_at:
		_player.stop()
		_end_line(true)


func _say(text: String) -> void:
	_end_line(false)   # a newer line cuts off the one playing
	var stream := BakedSpeech.stream(text, Vision.language)
	_player.stream = stream
	_speaking = text
	_finish_at = INF
	if stream == null:
		push_warning("Voice: no baked clip for \"%s\" (open the project in the editor to bake it)" % text)
		# Keep story pacing even when an audio file is missing.
		_finish_at = _now() + maxf(1.0, text.length() * 0.065)
	else:
		_player.play()
		if _simulate_audio:
			_finish_at = _now() + stream.get_length()


## The line being spoken now, or "" when none is.
func speaking() -> String:
	return _speaking


## A focused button can replace another button's label. Guide lines take priority.
func say_hover(button: UITarget) -> void:
	if _speaking != "" and _hover_target == null:
		return
	Events.say(button.speech)
	_hover_target = button


func stop_hover(button: UITarget) -> void:
	if _hover_target == button:
		skip()


## Interrupts playback and reports [signal line_finished] with completed = false.
## Returns false when nothing was being spoken.
func skip() -> bool:
	if _speaking == "":
		return false
	_player.stop()
	_end_line(false)
	return true


func _end_line(completed: bool) -> void:
	reminder = null
	_hover_target = null
	if _speaking == "":
		return
	var text := _speaking
	_speaking = ""
	line_finished.emit(text, completed)


func _now() -> float:
	return _simulated_time if _simulate_audio else Time.get_ticks_msec() / 1000.0
