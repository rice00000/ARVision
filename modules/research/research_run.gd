extends Node
## One staff-controlled experiment on the selected profile. Only this controller
## owns the assignment and run ID. The workshop never sees a research plan.

const Display := preload("res://modules/research/research_display.gd")
const Sandwich := preload("res://trials/sandwich/sandwich_sample.gd")
const MAX_ROUNDS := 100
## An adult can assign an authored task independently of workshop unlocks or menu order.
const TASKS: Array[Task] = [
	preload("res://content/tasks/hidden_shapes.tres"),
	preload("res://content/tasks/break_wall.tres"),
	preload("res://content/tasks/tidy_shelf.tres"),
	preload("res://content/tasks/catch_butterflies.tres"),
	preload("res://content/tasks/play_ball.tres"),
]

var games: Array[Dictionary] = []
var _templates: Dictionary[String, Block] = {}
var _display: Display
var _phase := "off"
var _run := ""
var _group := 0
var _completed := 0
var _game := ""
var _sample := ""
var _observation := ""
var _ball := {}
var _block: Block
var _error := ""


func _ready() -> void:
	for task in TASKS:
		for level in task.levels:
			_register(level)
	Events.session_finished.connect(_group_over)
	Events.trial_ended.connect(_scored)
	Events.headset_off.connect(pause.bind("headset"))
	Events.headset_worn.connect(_worn)
	Events.scene_changing.connect(_scene_changing)


func _register(level: TaskLevel) -> void:
	if not level.plan or level.plan.blocks.size() != 1:
		return
	var block := level.plan.blocks[0]
	if not block.ladder or block.probe or block.ladder.steps.is_empty() or block.rounds < 0:
		return
	var id := String(block.ladder.id)
	if _templates.has(id):
		return
	_templates[id] = block
	games.append({id = id, title = block.ladder.label, steps = block.ladder.steps.size()})


func active() -> bool:
	return _phase != "off"


func _live() -> bool:
	return _phase in ["running", "paused"]


func state() -> Dictionary:
	var next := _block.fixed_step if _block else 1
	var trial := App.session.trial if _live() else null
	return {phase = _phase, run = _run, group = _group, completed = _completed,
		game = _game, sample = _sample, observation = _observation, ball = _ball,
		step = trial.condition.step if trial and trial.condition else next,
		next = next, rounds = _block.rounds if _block else 0, error = _error}


## Even a second phone must still be looking at this child, experiment and group.
func act(request: Dictionary) -> void:
	if str(request.get("profile", "")) != String(Profile.id) or request.get("run") != _run \
			or _number(request, "group") != _group:
		return
	var action := str(request.get("action", ""))
	if not active():
		if action == "enter":
			_enter()
		return
	match action:
		"send":
			if _phase == "wait" and _available():
				_send(request)
		"step":
			var step := _number(request, "step")
			if _live() and _completed < _block.rounds and step >= 1 and step <= _block.ladder.steps.size():
				_block.fixed_step = step
				Events.report(&"research_step", {group = _group, step = step})
		"pause":
			pause("staff")
		"resume":
			if _phase == "paused" and _available():
				Events.report(&"research_resumed", {group = _group})
				if not Log.failed():
					_error = ""
					_set_phase("running")
		"stop":
			if _live():
				_stop_group()
				_display.present("wait")
		"finish", "restart":
			if _phase != "ended":
				_stop_group()
				Events.report(&"research_finished", {run = _run,
					status = "completed" if action == "finish" else "restarted"})
				if Log.failed():
					_error = "Could not save the end of the experiment. Check headset storage."
					_display.present("wait")
					return
			if action == "restart":
				_start()
			elif _phase != "ended":
				_set_phase("ended")
		"exit":
			if _phase == "ended":
				_leave()


func _number(request: Dictionary, key: String) -> int:
	var value: Variant = request.get(key)
	if (value is float or value is int) and is_finite(value) and value == floorf(value):
		return int(value)
	return -1


func _available() -> bool:
	var reasons := App.pause_reasons()
	return not (reasons.has(&"off_head") or reasons.has(&"headset"))


func _enter() -> void:
	if not Save.write() or Profile.index_failed() or Profile.open_failed:
		_error = "Check the selected save and headset storage before starting."
		return
	App.main.change_scene(&"research", false)
	_display = Display.new()
	add_child(_display)
	_display.rest_requested.connect(pause.bind("child"))
	_start()


func _reset() -> void:
	_group = 0
	_completed = 0
	_game = ""
	_sample = ""
	_observation = ""
	_ball = {}
	_block = null
	_error = ""


func _start() -> void:
	_reset()
	_run = Crypto.new().generate_random_bytes(8).hex_encode()
	Log.begin_research(_run)
	Events.report(&"research_started", {run = _run})
	if Log.failed():
		_error = "Could not start recording. Check headset storage."
	_set_phase("wait")


func _send(request: Dictionary) -> void:
	var game := str(request.get("game", ""))
	var step := _number(request, "step")
	var count := _number(request, "rounds")
	if not _templates.has(game) or count < 1 or count > MAX_ROUNDS \
			or step < 1 or step > _templates[game].ladder.steps.size():
		_error = "Choose a task, a valid step and 1 to 100 rounds."
		return
	var assignment := {run = _run, group = _group + 1, game = game, step = step, rounds = count}
	var block := _templates[game].duplicate() as Block
	block.rounds = count
	block.fixed_step = step
	if block.trial.id == &"sandwich":
		# Keep the sample fixed even when staff change steps during a group.
		var sample := str(request.get("sample", "layered"))
		if sample not in Sandwich.MODES:
			_error = "Choose a sandwich sample."
			return
		assignment.sample = sample
		var observation := str(request.get("observation", "fixed"))
		if observation not in Sandwich.OBSERVATIONS:
			_error = "Choose a sandwich viewing option."
			return
		assignment.observation = observation
		block.pins = block.pins.duplicate()
		block.pins[&"sample"] = float(Sandwich.MODES.find(sample))
		block.pins[&"observation"] = float(Sandwich.OBSERVATIONS.find(observation))
	elif block.trial.id == BallSettings.TRIAL:
		var ball := BallSettings.changed(BallSettings.defaults(), request.get("ball", {}))
		if ball.is_empty():
			_error = "Choose the ball from the lists."
			return
		assignment.ball = ball
		block.pins = block.pins.merged(BallSettings.pins(ball))
	Events.report(&"research_group", assignment)
	if Log.failed():
		_error = "Recording failed. Check headset storage before trying again."
		return
	_error = ""
	_game = game
	_sample = assignment.get("sample", "")
	_observation = assignment.get("observation", "")
	_ball = assignment.get("ball", {})
	_group += 1
	_completed = 0
	_block = block
	var plan := SessionPlan.new()
	plan.blocks.append(_block)
	_set_phase("running")
	App.session.play(plan, false, false)


func _set_phase(phase: String, done := false) -> void:
	_phase = phase
	App.hold_pause(&"research", phase == "paused")
	_display.present(phase, done)


func pause(reason: String) -> void:
	if _phase == "running":
		Events.report(&"research_paused", {group = _group, reason = reason})
		_set_phase("paused")


func _worn() -> void:
	if active() and _phase != "running":
		_display.present(_phase, _phase == "wait" and _block != null and _completed == _block.rounds)


func _scored(_skill: StringName, _success: bool, _data: Dictionary) -> void:
	if _live():
		_completed += 1
		if Log.failed():
			_error = "Round recording failed. Check headset storage."
			pause("storage")


func _group_over() -> void:
	if _live():
		Events.report(&"research_group_end", {group = _group, completed = _completed})
		_set_phase("wait", _completed == _block.rounds)


func _stop_group() -> void:
	if not _live():
		return
	_phase = "wait"
	App.hold_pause(&"research", false)
	App.stage.show()
	App.session.stop()
	if App.session.running:   # Cancels a pending table setup or between-round timer.
		App.main.restart()
	Events.report(&"research_group_end", {group = _group, completed = _completed, stopped = true})


func _scene_changing() -> void:
	# A reseated table rebuilds the scene. Never silently start another group.
	if _live():
		_error = "The table moved. Check the setup and send another group."
		_group_over()


func _leave() -> void:
	_phase = "off"
	_run = ""
	_reset()
	_display.free()
	Log.end_research()
	App.main.change_scene(&"intro", false)


func _exit_tree() -> void:
	if active():
		App.hold_pause(&"research", false)
		Log.end_research()
