extends Trial
## Read the flow: a seated 3D random-dot motion task. A cloud of dots floats
## ahead; some of them (coherence) move one way, the rest are noise. The child
## takes a ball ([ThrowBall]), looks, and throws it the way the flow goes.
## Original design and shader by Megan (Mgharv), ported from XRVision.
##
## Axes: coherence (driven), competing (1 = the noise is one opposite flow, 0 =
## random directions), direction (0 random, 1-4 right, left, toward, away, 5
## random lateral),
## dots, dot_radius (m), speed, dot_lifetime, half_width / half_height / half_depth (cloud, m),
## distance (m), tolerance (degrees).
## The cloud is fully lit inside its half size; a [constant MotionCloud.MARGIN] shell around
## it, where dots fade in and out, gets extra dots at the same density, so
## [code]dots[/code] stay in the lit part and the signal share is the same.
## The dots' own shimmer plays from the cloud, looping, while they are shown.
##
## The dots start once the ball is in a hand. The ball lights up after a first look, and the side it
## is then thrown to is the answer, given once. A right throw wins the round. After a wrong one every dot
## shows the way they went, then the ball comes back and the dots draw a new way at the same coherence, so
## trying one side after the other wins nothing. A throw before the ball lights up, or up, down or to a side
## the dots never go, is no answer: the ball springs back and the same dots go on.
## Hint 1: every dot follows the flow.
## With [member break_wall] each right throw cracks the wall ahead, and the third breaks it ([WallBreak]);
## the cracks last from round to round. The first time a player comes to it, [MotionTutorial] teaches the throw.
##
## Log (for the staff page's results): motion_attempt (a throw that answers), motion_grab, motion_early and
## motion_dropped (thrown no way the dots go, or let go), motion_round_interrupted and the round's
## trial_end carry [method log_stamp]: the log version, the play mode, whether the level was pinned, and a
## per-run round number, so a round's lines join up and dev or pinned runs never mix with play.
## A round that ends without being won (skipped, timed out, or the scene left) logs
## motion_round_interrupted; [code]grabs[/code] 0 there means the ball was never taken.

const HEADINGS: Array[StringName] = [&"right", &"left", &"toward", &"away"]
## Flow of each heading in the cloud's frame: its -Z points away from the child.
const FLOWS: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const LATERAL := 5
## How long every dot shows the way they went after a wrong throw, seconds.
const SHOW_SECONDS := 1.5
## Another look once help has come, seconds.
const HELP_LOOK_SECONDS := 3.5
## A ball nobody takes is spoken of after this long (sooner as a block starts), then again every so often, seconds.
const REMIND_GRAB_AFTER := 6.0
const REMIND_GRAB_FIRST := 1.0
const REMIND_GRAB_EVERY := 10.0
## A thrown ball that hits nothing flies this far, metres.
const THROW_DISTANCE := 1.5
const GRAB_LINE := "Put your hand on the ball."
const THROW_LINE := "Throw!"
const EARLY_LINE := "Wait until the ball lights up, then throw."
const DROPPED_LINE := "Throw it the way the dots go."
## Version of the motion log lines. 1 = before Nov 17 (no log_version field). 2 adds
## motion_round_interrupted and [method log_stamp]. 3 (hub, Nov 17) adds view_dim, the room's dimming
## during the round, so dimmed and undimmed rounds never pool. 4: the answer is a thrown ball, not a sweep; each
## try has its own heading. Raise it whenever a motion line changes meaning.
const LOG_VERSION := 4

enum Stage { GRAB, LOOK, SHOW, WON }

## Rounds started in this run; each round logs its own number ([code]round_serial[/code]).
static var _rounds_started := 0

## Right throws crack and break the real wall ahead ([WallBreak]).
@export var break_wall := false
## While Onion leads the motion route, it supplies the success and help narration.
static var onion_voice := false
@export var wall_style: WallBreak.Style = WallBreak.Style.CRACK

var _rng := RandomNumberGenerator.new()
var _stage := Stage.GRAB
## The cloud's frame, frozen at the start of the round; throws are judged in it.
var _frame := Transform3D.IDENTITY
var _home := Vector3.ZERO
var _flow := Vector3.RIGHT
var _dots := 0
## Dots following the flow now (all of them once help is on).
var _signal_dots := 0
var _tolerance := 0.0
var _attempts: Array[Dictionary] = []
var _grabs := 0
var _early_throws := 0
var _drops := 0
## The round ended with the ball lit in the hand.
var _never_dared := false
## When these dots were first seen, and when the ball lit up (round seconds).
var _seen_at := 0.0
var _lit_at := 0.0
var _show_until := 0.0
var _remind_grab_at := 0.0
## This round's number in the run, and the share of dots following the flow as it began (before any help).
var _serial := 0
var _coherence_start := 0.0
var _tutorial: MotionTutorial
## The wall being broken, from its first crack.
var _wall: WallBreak

@onready var _cloud: MotionCloud = $Cloud
@onready var _shimmer: AudioStreamPlayer3D = $Cloud/Shimmer
@onready var _ball: ThrowBall = $Ball


func _ready() -> void:
	super()
	_ball.taken.connect(_on_taken)
	_ball.armed.connect(_on_armed)
	_ball.early.connect(_on_early)
	_ball.thrown.connect(_on_thrown)
	_ball.slipped.connect(func(hand: StringName) -> void: _on_dropped(hand, &"let_go"))


func _setup(round_condition: TrialCondition) -> void:
	_attempts.clear()
	_grabs = 0
	_early_throws = 0
	_drops = 0
	_tutorial_active = false
	_rng.randomize()
	_dots = int(round_condition.value(&"dots"))
	_signal_dots = roundi(float(round_condition.value(&"coherence")) * _dots)
	_tolerance = round_condition.value(&"tolerance")
	_frame = App.reality.in_front(MotionCloud.distance(round_condition))
	_home = ThrowBall.home(App.reality.placement_frame())
	_cloud.global_transform = _frame
	_rounds_started += 1
	_serial = _rounds_started
	_coherence_start = float(_signal_dots) / _dots
	round_condition.set_value(&"signal_dots", _signal_dots)
	round_condition.set_value(&"coherence_shown", _coherence_start)
	_draw()
	instruct("Put your hand on the ball, watch the dots, and throw it the way most of them go.", false)
	Events.trajectory_dynamic.emit(&"throw_ball", _ball.pose, {kind = "throw_ball", radius_m = _ball.radius(), compact = true})
	if break_wall and condition.step > 0 and not condition.probe and MotionTutorial.needed():
		_replay_tutorial(tutorial_intro)
	else:
		_offer_ball(REMIND_GRAB_FIRST if condition.round_index == 0 and not condition.probe else REMIND_GRAB_AFTER)


func focus_point() -> Vector3:
	return _cloud.global_position


func choices() -> int:
	return _ways().size()


## Draws a new way for the dots, not shown yet.
func _draw() -> void:
	var pinned := int(condition.value(&"direction"))
	var heading := pinned - 1
	if pinned == 0 or pinned == LATERAL:
		heading = _rng.randi_range(0, _ways().size() - 1)
	_flow = FLOWS[heading]
	var trial_seed := _rng.randi_range(1, 1000000)
	_cloud.hide()
	_cloud.show_flow(condition, _flow, _signal_dots, trial_seed)
	_shimmer.stop()
	condition.set_value(&"heading", HEADINGS[heading])
	condition.set_value(&"plane", &"lateral" if heading < 2 else &"depth")
	condition.set_value(&"flow", _flow)
	condition.set_value(&"seed", trial_seed)


## The ways the dots may go this round, so the sides a throw can mean.
func _ways() -> Array[Vector3]:
	return FLOWS.slice(0, 2) if int(condition.value(&"direction")) == LATERAL else FLOWS


func _offer_ball(remind_after: float) -> void:
	_stage = Stage.GRAB
	_ball.wait_at(_home)
	_remind_grab_at = seconds() + remind_after


func _process(delta: float) -> void:
	super(delta)
	if not is_running() or _tutorial_active:
		return
	if _stage == Stage.SHOW and seconds() >= _show_until:
		_draw()
		_offer_ball(REMIND_GRAB_AFTER)
	elif _stage == Stage.GRAB and seconds() >= _remind_grab_at:
		_remind_grab_at = seconds() + REMIND_GRAB_EVERY
		say(GRAB_LINE)


func _on_taken(hand: StringName) -> void:
	_grabs += 1
	_stage = Stage.LOOK
	_report(&"motion_grab", {hand = hand, seconds = snappedf(seconds(), 0.001)})
	if not _cloud.visible:
		_cloud.show()
		_cloud.restart()
		_shimmer.play()
		_seen_at = seconds()
		if _attempts.is_empty():
			wait_for_help(condition.help_after)
		if _wall:
			_wall.fade()


func _on_armed() -> void:
	_lit_at = seconds()
	say(THROW_LINE)


func _on_early(hand: StringName) -> void:
	_early_throws += 1
	fumbles += 1
	_report(&"motion_early", {hand = hand, look_seconds = snappedf(seconds() - _seen_at, 0.001)})
	say(EARLY_LINE)
	_wait_again()


func _on_dropped(hand: StringName, reason: StringName) -> void:
	_drops += 1
	fumbles += 1
	_report(&"motion_dropped", {hand = hand, reason = reason})
	_wait_again()


## The ball is on its way back; the same dots go on.
func _wait_again() -> void:
	_stage = Stage.GRAB
	_remind_grab_at = seconds() + REMIND_GRAB_AFTER


func _on_thrown(hand: StringName, way: Vector3) -> void:
	var local := _frame.basis.inverse() * way
	var ways := _ways()
	var side := ThrowBall.side(local, ways, _tolerance)
	if side < 0:
		_ball.spring_home()
		say(DROPPED_LINE)
		_on_dropped(hand, &"no_side")
		return
	var result := {correct = ways[side] == _flow, side = HEADINGS[side],
		angle_degrees = snappedf(rad_to_deg(local.angle_to(_flow)), 0.1), direction = local.normalized(),
		distance_metres = local.length(), hand = hand, seed = condition.value(&"seed"), help = hint_level,
		coherence_shown = float(_signal_dots) / _dots, look_seconds = snappedf(seconds() - _seen_at, 0.001),
		answer_seconds = snappedf(seconds() - _lit_at, 0.001)}
	result.merge(log_stamp())
	condition.set_value(&"look_seconds", result.look_seconds)
	condition.set_value(&"throw_degrees", result.angle_degrees)
	_attempts.append(result)
	_report(&"motion_attempt", result)
	if result.correct:
		_right(way)
	else:
		_wrong(way)


func _right(way: Vector3) -> void:
	_stage = Stage.WON
	judge(&"good", _cloud.global_position)
	if break_wall and not condition.probe:
		_strike()
	else:
		_ball.fly_to(_ball.global_position + way.normalized() * THROW_DISTANCE, MotionCloud.FLIGHT_SECONDS)
		_cloud.align()
		if not onion_voice:
			say("Yes! Now they all go together.")
	finish(true, {first_attempt_correct = _attempts[0].correct})


## The ball and the dots hit the wall together.
func _strike() -> void:
	if _wall == null:
		var eye := App.head().global_position
		_wall = WallBreak.stand(eye, eye.direction_to(_frame.origin), wall_style)
	var breaks := _wall.cracks == WallBreak.CRACKS.size()
	_ball.fly_to(_wall.global_position, MotionCloud.FLIGHT_SECONDS)
	_wall.strike(_cloud, _frame.basis * _flow, breaks).tween_callback(_shimmer.stop)
	if not onion_voice:
		say("Yes! You broke the wall!" if breaks else "Yes! The wall is cracking.")
	if breaks:
		_wall = null


## Every dot shows the way they went; then the ball comes back, and the dots draw again.
func _wrong(way: Vector3) -> void:
	_stage = Stage.SHOW
	_show_until = seconds() + SHOW_SECONDS
	judge(&"bad", _cloud.global_position)
	count_try()
	_ball.fly_to(_ball.global_position + way.normalized() * THROW_DISTANCE, MotionCloud.FLIGHT_SECONDS)
	_cloud.set_signal_dots(_dots)
	if onion_voice:   # in the workshop Onion says its own calm line (Scene 9, Megan Nov 17): MotionVisit hears this
		Events.report(&"motion_wrong", {trial = condition.trial, round = condition.round_index})
	else:
		say("Not that way. They went this way. Try again.")


## A lost round is too hard only for a child who threw the wrong way, or had the ball lit and never dared to: one
## who never took it, or only threw early, has not learned the throw yet.
func too_hard() -> bool:
	return not _attempts.is_empty() or _never_dared


func before_help() -> String:
	return "" if _cloud.visible else GRAB_LINE


func _report(what: StringName, data: Dictionary) -> void:
	Events.report(what, data.merged({trial = condition.trial, round = condition.round_index}).merged(log_stamp()))


## What every motion log line of this round carries (log version 2).
func log_stamp() -> Dictionary:
	var session := App.session
	var mine := session != null and session.trial == self
	var source := "outside_session"
	if mine:
		if not is_nan(session.pinned):
			source = "pinned"
		elif session.on_ladder():
			source = "ladder"
		elif session.block.difficulty >= 0.0:
			source = "fixed"
		else:
			source = "staircase"
	return {log_version = LOG_VERSION, session_mode = PlayMode.name(), level_pinned = source == "pinned",
		level_source = source, round_serial = _serial, coherence_start = _coherence_start,
		heading = condition.value(&"heading") if condition else &"",
		view_dim = snappedf(App.reality.view.dim, 0.01) if App.reality != null else 0.0}


## Ends the round (see [Trial]). Stamps its line and logs a round that ends unwon.
func finish(success: bool, extra: Dictionary = {}) -> void:
	if not is_running():
		return
	if not success:
		_never_dared = _ball.state == ThrowBall.State.ARMED
		_log_interrupted(&"timed_out" if extra.get("timed_out", false) else &"ended_unwon")
	super(success, extra.merged({attempts = _attempts.duplicate(), grabs = _grabs, early_throws = _early_throws,
		drops = _drops}).merged(log_stamp()))


## Drops the round (see [Trial]).
func abandon(why: StringName) -> void:
	if is_running():
		_log_interrupted(why)
	super(why)


## A round that ended without being won. Its first attempt, if there was one, still counts.
func _log_interrupted(reason: StringName) -> void:
	_report(&"motion_round_interrupted", {coherence_shown = float(_signal_dots) / _dots, help = hint_level,
		seconds_shown = snappedf(seconds(), 0.001), reason = reason, attempts = _attempts.size(),
		first_attempt = {} if _attempts.is_empty() else _attempts[0], grabs = _grabs, early_throws = _early_throws,
		drops = _drops})


## What the simulated child sees of the ball.
func layout() -> Dictionary:
	var ball := _tutorial.ball if _tutorial else _ball
	return {ball = ball.global_position, home = _home, radius = ball.radius(), hand = ball.hand,
		state = (ThrowBall.State.find_key(ball.state) as String).to_lower(), teaching = _tutorial != null,
		heading = HEADINGS[maxi(_tutorial.heading, 0)] if _tutorial else condition.value(&"heading")}


func _replay_tutorial(text: String) -> void:
	if not break_wall:
		say(text)
		return
	_tutorial_active = true
	_clear()
	_tutorial = MotionTutorial.new()
	add_child(_tutorial)
	_tutorial.play(condition, _frame, null, text)
	await _tutorial.settled
	_tutorial = null
	if not is_running():
		return
	_tutorial_active = false
	_draw()
	_offer_ball(REMIND_GRAB_FIRST)


func _clear() -> void:
	_cloud.hide()
	_shimmer.stop()
	_ball.put_away()


func _teardown() -> void:
	if _tutorial:
		_tutorial.stop()
	if _stage != Stage.WON:
		_clear()


func _notification(what: int) -> void:
	if what != NOTIFICATION_EXIT_TREE:
		return
	if is_running():
		_log_interrupted(&"left") # the scene changed or the app closed mid-round
	if _wall and _wall.is_inside_tree():
		_wall.heal()


## Help: every dot follows the flow.
func _hint(_level: int) -> void:
	_signal_dots = _dots
	condition.set_value(&"coherence_shown", 1.0)
	_cloud.set_signal_dots(_signal_dots)
	if not _cloud.visible or _stage == Stage.SHOW:
		return
	_ball.look_longer(HELP_LOOK_SECONDS)
	judge(&"hint", _cloud.global_position)
	if not onion_voice:
		say("Now every dot goes the same way. Watch, then throw.")
