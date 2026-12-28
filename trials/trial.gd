class_name Trial
extends Node3D
## One measured round of a training task. Every trial scene's root extends this.
##
## The Session instances the scene once per block and calls [method begin] for
## every round with that round's [TrialCondition]. A subclass builds the round
## in [method _setup], judges the child's input in the [code]_on_*[/code] hooks,
## and calls [method finish] once the round is decided (never from inside
## [method _setup]). The base owns what every round logs the same way (docs/data.md): time,
## answers, tries, the first answer, help used, how far the eyes were and the whole condition.
##
## Input hooks run only while a round is running and the world is not paused,
## so a trial never sees a press meant for a menu. A press and
## its release can therefore straddle a pause: drop half-done gestures in
## [code]_notification(NOTIFICATION_PAUSED)[/code].
##
## Help: [member TrialCondition.help_after] seconds without progress raise the hint
## level by one (times [member Vision.help_scale]); a raised hand asks for the next level
## at once; probe rounds get none. What each level shows is up to [method _hint].
## On a [Ladder], help fades as the child climbs: its first step shows all of it from the start. A child who keeps
## guessing there gets help soon, after every [constant WRONG_TRIES_FOR_HELP] wrong tries.

## The round is over. [param scored] is false for an abandoned round, which
## sends no [signal Events.trial_ended].
signal ended(success: bool, scored: bool)

const GROUP := &"trial"
const SpokenCue := preload("res://core/spoken_cue.gd")
const REPEAT_AFTER := 6.0
const SHOW_AFTER := 12.0
## Earliest time to mention optional help. Give the action reminder priority.
const REMIND_AFTER := 8.0
## Help that shows from the start waits for the things to land.
const SHOW_HELP_AFTER := 1.0
const WRONG_TRIES_FOR_HELP := 2
## Seconds from a wrong try to the help it brings, so the guide's "look again" is heard first.
const HELP_AFTER_WRONG := 3.0
const REMINDER := "Need help? Put your hand up high, and I'll help."

## Set by the Session before the scene enters the tree.
var def: TrialDef
## The block has no ray ([member Block.ray]): the child must reach what it picks.
var grab := false
var tutorial_intro := ""
## Settings of the round in progress.
var condition: TrialCondition
## Wrong attempts this round.
var tries := 0
## Answers judged this round, right or wrong.
var answers := 0
## Times this round the hands did not do what the child meant, so no answer came of it: let go outside every place,
## the hand lost from sight, the ball let go too early.
var fumbles := 0
## Highest hint level reached this round. 0 = solved unaided.
var hint_level := 0
## The help showing now: it goes once it did its work ([method help_worked]).
var help_level := 0
## The child asked for help this round (raised a hand), rather than help coming
## by itself after a wait: only asked help counts against the staircase.
var help_asked := false
## The child has done it and the ending plays: help no longer counts.
var _celebrating := false

var _running := false
## Seconds of play this round; paused time does not count.
var _elapsed := 0.0
## The round's first answer: when it was judged and whether it was right. Empty until there is one.
var _first := {}
## Metres from the eyes to [method focus_point], added up over [member _elapsed].
var _eye_metre_seconds := 0.0
## [member _elapsed] at which the next hint is due; 0 = none.
var _hint_at := 0.0
## [member _elapsed] from which the child could have answered.
var _could_answer_at := 0.0
var _instruction := ""
var _cue := SpokenCue.new()
var _waiting := 0.0
var _repeated := false
var _demonstrated := false
var _tutorial_button: EntryButton
## The teaching hand plays and the round's clock stands still.
var _tutorial_active := false:
	set(on):
		if on != _tutorial_active:
			_tutorial_active = on
			Events.report(&"tutorial", {on = on})
var _reminded := false


func _ready() -> void:
	add_to_group(GROUP)
	Events.selected.connect(func(hand: StringName, target: Target, origin: Vector3, direction: Vector3) -> void:
		if _live():
			if _tutorial_button and target == _tutorial_button.target:
				_tutorial_button.flash()
				_replay_tutorial(tutorial_intro if not tutorial_intro.is_empty() else _instruction)
			else:
				_on_selected(hand, target, origin, direction))
	Events.touched.connect(func(hand: StringName, target: Target) -> void:
		if _live():
			_on_touched(hand, target))
	Events.sweeping.connect(func(hand: StringName, from: Vector3, to: Vector3, seconds: float) -> void:
		if _live():
			_on_sweeping(hand, from, to, seconds))
	Events.button.connect(func(hand: StringName, action: StringName, pressed: bool) -> void:
		if _live():
			_on_button(hand, action, pressed))
	Events.hand_tracking.connect(func(hand: StringName, tracked: bool) -> void:
		if _live():
			_on_tracking(hand, tracked))
	Events.help_requested.connect(func() -> void:
		if _live():
			Events.report(&"help_asked", {trial = condition.trial})
			if not before_help().is_empty():
				say(before_help())
				return
			help_asked = help_asked or _has_help()
			escalate())


## Starts a round. Called by the Session.
func begin(round_condition: TrialCondition) -> void:
	condition = round_condition
	condition.round_id = Resource.generate_scene_unique_id() + "-" + str(Time.get_ticks_usec())
	Events.round_preparing.emit(condition)
	tries = 0
	answers = 0
	fumbles = 0
	hint_level = 0
	help_level = 0
	help_asked = false
	_celebrating = false
	_first = {}
	_elapsed = 0.0
	_eye_metre_seconds = 0.0
	_could_answer_at = 0.0
	_running = true
	_instruction = ""
	step_changed()
	_setup(condition)
	if not condition.probe and (not tutorial_intro.is_empty() or not _instruction.is_empty()):
		if _tutorial_button == null:
			_tutorial_button = EntryButton.new()
			_tutorial_button.name = "ReplayTutorial"
			add_child(_tutorial_button)
			_tutorial_button.setup("Replay tutorial", &"replay_tutorial", Color(0.24, 0.31, 0.40), Vector2(0.20, 0.052), 0.01, 34)
			_tutorial_button.target.show_ray = false
		_tutorial_button.global_transform = App.reality.in_front(0.85, -0.36).translated_local(Vector3(-0.42, 0.0, 0.0))
		_tutorial_button.show()
		_tutorial_button.target.collision_layer = Pointer.UI_LAYER
	App.reality.focus_on(focus_point())
	_arm_hint()
	Events.trial_started.emit(condition.trial, condition.to_log())


## Ends the round. [param extra] adds trial-specific fields to its log line.
func finish(success: bool, extra: Dictionary = {}) -> void:
	if not _running:
		return
	_running = false
	_cue.cancel()
	_hide_tutorial()
	var data := condition.to_log()
	data.merge(_measures(), true)
	data.first_try = success and unaided()
	data.merge(extra, true)
	_teardown()
	Events.trial_ended.emit(condition.skill, success, data)
	ended.emit(success, true)


## Drops the round unscored. [param why]: &"skipped", &"stopped" (the whole game), &"restarted" or &"left" (the scene
## changed).
func abandon(why: StringName) -> void:
	if not _running:
		return
	_running = false
	_cue.cancel()
	_hide_tutorial()
	_teardown()
	Events.report(&"round_abandoned", _measures().merged({trial = condition.trial, round = condition.round_index,
		round_id = condition.round_id, why = why}))
	ended.emit(false, false)


## Call on every wrong attempt. Restarts the hint clock: a child who tries is not stuck. On a ladder, one who keeps
## missing gets help soon.
func count_try() -> void:
	step_changed()
	tries += 1
	if condition.step > 0 and tries % WRONG_TRIES_FOR_HELP == 0 and _has_help():
		_hint_at = _elapsed + HELP_AFTER_WRONG
	else:
		_arm_hint()


## From now help waits this long ([member TrialCondition.help_after]), counted from here.
func wait_for_help(help_after: float) -> void:
	condition.help_after = help_after
	_could_answer_at = _elapsed
	_arm_hint()


## Hint levels the child needed, over what the step shows everyone.
func needed_hints() -> int:
	return 0 if condition.help_shown() else hint_level


## The next hint level, now.
func escalate() -> void:
	if not _has_help():
		return
	help_level = def.max_hint if condition.help_shown() else help_level + 1
	hint_level = maxi(hint_level, help_level)
	_hint(help_level)
	Events.report(&"hint", {trial = condition.trial, level = help_level})
	_arm_hint()


## One thing of several is right: the next is the child's own to find, and help waits again. Help the step shows
## everyone stays.
func help_worked() -> void:
	if not condition.help_shown():
		help_level = 0
	_arm_hint()


## There is a next hint level to give now.
func can_hint() -> bool:
	return _running and _has_help()


func is_running() -> bool:
	return _running


## No wrong try and no help of any kind, so far.
func unaided() -> bool:
	return tries == 0 and hint_level == 0 and not condition.help_shown()


func seconds() -> float:
	return _elapsed


# -- helpers for subclasses ---------------------------------------------------

func say(text: String) -> void:
	Events.say(text)


## Keep the task separate from feedback and story lines.
func instruct(text: String, announce := true) -> void:
	_instruction = text
	if announce and (condition.probe or condition.round_index == 0):
		say(text)


## Only a change in the task resets these clocks. Never reset the hint or round clock here.
func step_changed() -> void:
	_cue.cancel()
	_could_answer_at = _elapsed
	_waiting = 0.0
	_repeated = false
	_demonstrated = false


func _step_line() -> String:
	return _instruction


func can_repeat() -> bool:
	return _live() and not condition.probe and not _celebrating and not _step_line().is_empty() and SpokenCue.available()


## Staff use the same instruction as the automatic reminder. Neither reveals an answer.
func repeat_instruction(source := &"staff") -> bool:
	if not can_repeat() or not _cue.offer(_step_line()):
		return false
	_repeated = true
	_waiting = REPEAT_AFTER
	Events.report(&"instruction_repeated", {trial = condition.trial, round_id = condition.round_id,
		round = condition.round_index, seconds = snappedf(_elapsed, 0.01), source = source})
	return true


## Optional gesture only. Answer-specific demonstrations belong in _hint.
func _show_action() -> void:
	pass


func _guide_step(delta: float) -> void:
	if _demonstrated or condition.probe or _celebrating:
		return
	if not SpokenCue.available():
		# Let the opening, feedback and any spoken hint finish before counting silence.
		_waiting = REPEAT_AFTER if _repeated else 0.0
		return
	_waiting += delta
	if not _repeated and _waiting >= REPEAT_AFTER:
		repeat_instruction(&"idle")
	elif _repeated and _waiting >= SHOW_AFTER:
		_demonstrated = true
		if help_level == 0:
			_show_action()


func _help_delay() -> float:
	return SHOW_AFTER + REPEAT_AFTER


## The child picked [param what] when [param target] was asked for. Call before
## [method finish], so the pick's time is the round's.
func pick(target: String, what: String) -> void:
	_note_first(what == target)
	Events.picked.emit({trial = condition.trial, round = condition.round_index, target = target,
		picked = what, correct = what == target, choices = choices(), help = help_level, seconds = snappedf(_elapsed, 0.01)})


## Feedback at [param at]: &"good", &"bad" or &"hint".
func judge(kind: StringName, at: Vector3) -> void:
	if kind != &"hint":
		step_changed()
		answers += 1
		_note_first(kind == &"good")
	Events.feedback.emit(kind, at)


## How many answers there are to choose from now, so what a guess is worth; 0 = not a choice among a few. Override.
func choices() -> int:
	return 0


## Whether losing this round says the level is too hard, so the child moves down. Override when a round can be lost
## for another reason.
func too_hard() -> bool:
	return true


## Won, but perhaps not by seeing: the child stays on their step. Override.
func maybe_luck() -> bool:
	return false


## What the child has to do before help is any use; said instead of it. Override while something comes first.
func before_help() -> String:
	return ""


## [param pinch] is where this game's own things are pinched, so no button behind them answers it. Override when
## those things are not [Target]s, which count by themselves.
func at_hand(_pinch: Vector3) -> bool:
	return false


## Centre of a spotlight View. Override when the action is elsewhere.
func focus_point() -> Vector3:
	return App.reality.work_surface().transform.origin


# -- for subclasses -----------------------------------------------------------

## Build the round: place things, pick a target, say what to do.
func _setup(_round_condition: TrialCondition) -> void:
	pass


## Clean the round up. Called before the result goes out.
func _teardown() -> void:
	pass


func _replay_tutorial(text: String) -> void:
	say(text)


## Show help at [param level], 1 = gentlest, up to [member TrialDef.max_hint].
func _hint(_level: int) -> void:
	pass


func _on_selected(_hand: StringName, _target: Target, _origin: Vector3, _direction: Vector3) -> void:
	pass


func _on_touched(_hand: StringName, _target: Target) -> void:
	pass


func _on_sweeping(_hand: StringName, _from: Vector3, _to: Vector3, _seconds: float) -> void:
	pass


func _on_button(_hand: StringName, _action: StringName, _pressed: bool) -> void:
	pass


func _on_tracking(_hand: StringName, _tracked: bool) -> void:
	pass


# -- internals ----------------------------------------------------------------

## What every round logs the same way, however it ended.
func _measures() -> Dictionary:
	var eye_distance := _eye_metre_seconds / _elapsed if _elapsed > 0.0 else _eye_distance()
	return {seconds = snappedf(_elapsed, 0.001), answers = answers, tries = tries, fumbles = fumbles,
		first_answer_seconds = _first.get("seconds"), first_answer_right = _first.get("right"),
		first_answer_help = _first.get("help"), first_answer_choices = _first.get("choices"),
		hint = hint_level, help_asked = help_asked, eye_distance = snappedf(eye_distance, 0.001)}


func _note_first(right: bool) -> void:
	if _first.is_empty():
		_first = {seconds = snappedf(_elapsed, 0.001), right = right, help = help_level, choices = choices()}
		# At once: the round may never end (the battery dies).
		Events.report(&"first_answer", _first.merged({trial = condition.trial, round_id = condition.round_id,
			values = condition.to_log().values}))


func _eye_distance() -> float:
	return App.head().global_position.distance_to(focus_point())


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		_running = false # the app closed mid-round: nothing left to judge


func _process(delta: float) -> void:
	if not _running or _tutorial_active:
		return
	_elapsed += delta
	_eye_metre_seconds += _eye_distance() * delta
	if _hint_at > 0.0 and _elapsed >= _hint_at and before_help().is_empty():
		_hint_at = 0.0
		escalate()
	if def.time_limit > 0.0 and _elapsed >= def.time_limit * Vision.time_scale:
		finish(false, {timed_out = true})
		return
	_guide_step(delta)
	if not _reminded and not _celebrating and not condition.probe and condition.help_after < 0.0 and def.max_hint > 0 \
			and _elapsed - _could_answer_at >= _help_delay() and tries == 0 and hint_level == 0 and before_help().is_empty() \
			and _cue.offer(REMINDER):
		_reminded = true
		Events.report(&"help_reminded", {trial = condition.trial})


func _live() -> bool:
	return _running and not _tutorial_active and not get_tree().paused


func _hide_tutorial() -> void:
	if _tutorial_button:
		_tutorial_button.hide()
		_tutorial_button.target.collision_layer = 0


func _has_help() -> bool:
	return not condition.probe and not _celebrating and help_level < def.max_hint


func _arm_hint() -> void:
	if not _has_help() or condition.help_after < 0.0:
		_hint_at = 0.0
	elif condition.help_shown():
		_hint_at = _elapsed + SHOW_HELP_AFTER
	else:
		_hint_at = _elapsed + condition.help_after * Vision.help_scale
