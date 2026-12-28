class_name MotionTutorial
extends Node3D
## Teaches the throw with the rounds' own ball, dots and wall, unscored and outside the research log. A hand shows
## it once. Then the child throws: first the ball alone, any way, then once to each side with all the dots.
## A wrong throw shows the way the dots went. Every second one brings the hand back.

## The dots have started flying toward the wall.
signal effect_started
## It is over, or was stopped. It frees itself.
signal settled

const CLOUD := preload("res://trials/motion/motion_cloud.tscn")
const Motion := preload("res://trials/motion/motion_trial.gd")
## The hand comes from this far off the ball, toward the child, metres, in this many seconds.
const HAND_FROM := 0.16
const HAND_SECONDS := 0.9
const THROW_SECONDS := 0.4
## Leave the pickup sound clear before speaking. The hand can move immediately.
const CHIME_SECONDS := 0.3
## Seconds from a hit until the next thing.
const SETTLE := 1.6
const WALL_STAYS := 2.6
## A child who does nothing is told again after this long, seconds.
const REMIND_AFTER := 7.0
const SpokenCue := preload("res://core/spoken_cue.gd")
const HAND_LINE := "I rest my hand on the ball."
const WAY_LINE := "I've got it! I move my hand with the dots."
const ANY_LINE := "Got it! Move your hand to either side."
const FOLLOW_LINE := "Good! Now move your hand the way the dots go."
const RIGHT_LINE := "Yes! That's the way."
const WRONG_LINE := "Look, they went this way. Let's try again."
const DONE_LINE := "You broke the wall! Now some dots will wander off. Go the way most of them go."

var ball := ThrowBall.new()
## Which way the dots go, an index into the trial's headings, or -1 while the ball is alone.
var heading := -1

var _condition: TrialCondition
var _frame := Transform3D.IDENTITY
var _home := Vector3.ZERO
var _cloud: MotionCloud
var _demo := DemoHand.new()
var _hand_at := Vector3.ZERO
var _wall: WallBreak
var _quiet_for := 0.0
var _reminded := false
var _cue := SpokenCue.new()


## The workshop and the standalone game share one lesson per save.
static func needed() -> bool:
	return not App.main.progress.motion_taught


static func mark_taught() -> void:
	App.main.progress.motion_taught = true
	Save.write()


static func forget() -> void:
	App.main.progress.motion_taught = false


func _ready() -> void:
	name = "MotionTutorial"
	add_child(ball)
	add_child(_demo)
	ball.taken.connect(func(_hand: StringName) -> void:
		_progress()
		Motion.stop_prompt(Motion.WALL_GRAB_LINE)
		if heading >= 0:
			_show_dots()
		else:
			await _seconds(CHIME_SECONDS)
			if ball.held():
				_say(ANY_LINE))
	ball.slipped.connect(func(_hand: StringName) -> void:
		_progress()
		Motion.stop_prompt(ANY_LINE if heading < 0 else Motion.WALL_PUSH_LINE))


## Starts in [param frame] (the cloud's place), with [param opening] said first. Returns at once.
## [param arrived]: the cloud that already came in with Onion's intro, flowing right (Megan, Nov 18): taken over as
## it is, all its dots turning to move together, with no second appearance.
func play(condition: TrialCondition, frame: Transform3D, arrived: MotionCloud = null, opening := "") -> void:
	_condition = condition
	_frame = frame
	_home = ThrowBall.home(App.reality.placement_frame())
	if arrived:
		_cloud = arrived
		_cloud.reparent(self)
	else:
		_cloud = CLOUD.instantiate()
		add_child(_cloud)
		_cloud.hide()
	_cloud.global_transform = frame
	_run(opening)


## Cuts it short: everything goes at once. (Not a wall that is breaking: it ends by itself.)
func stop() -> void:
	ball.put_away()
	if _wall and not _wall.broken:
		_wall.heal()
	_end()


func _run(opening: String) -> void:
	await Events.say(opening, self)
	await _demonstrate(0)
	await _practise_throwing()
	await _practise_following()
	_end()


func _end() -> void:
	_cue.cancel()
	hide()
	settled.emit()
	queue_free()


## The hand takes the ball, the dots go, and it throws the ball their way.
func _demonstrate(way: int) -> void:
	heading = way
	ball.show_at(_home)
	_hand_at = _home + _frame.basis.z * HAND_FROM
	_demo.hold(func() -> Vector3: return _hand_at)
	var reach := create_tween()
	reach.tween_interval(DemoHand.FADE_SECONDS)
	reach.tween_property(self, ^"_hand_at", _home, HAND_SECONDS).set_trans(Tween.TRANS_SINE)
	await _say(HAND_LINE, DemoHand.FADE_SECONDS + HAND_SECONDS + 0.2)
	ball.light()
	_show_dots()
	await _seconds(CHIME_SECONDS)
	await _say(WAY_LINE, 1.0)
	var carry := create_tween()
	carry.tween_method(func(at: Vector3) -> void:
		_hand_at = at
		ball.global_position = at,
		_home, _home + _way(way) * ThrowBall.WALL_SPACE, THROW_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await carry.finished
	_strike(_way(way), false)
	await _seconds(0.6)
	_demo.stop()
	await _seconds(SETTLE)


## The ball alone: any throw is right.
func _practise_throwing() -> void:
	heading = -1
	ball.wait_at(_home, _frame.basis.x)
	_say(Motion.WALL_GRAB_LINE)
	_fly_off(await _next_throw())


func _practise_following() -> void:
	await _say(FOLLOW_LINE, SETTLE)
	var rights := 0
	var wrongs := 0
	heading = randi() % 2
	while rights < 2:
		ball.wait_at(_home, _frame.basis.x)
		var way := await _next_throw()
		if way.dot(_way(heading)) > 0.0:
			rights += 1
			_strike(way.normalized(), rights == 2)
			if rights < 2:
				await _say(RIGHT_LINE, SETTLE)
			heading = 1 - heading
			continue
		wrongs += 1
		_fly_off(way)
		await _say(WRONG_LINE, SETTLE)
		_cloud.hide()
		if wrongs % 2 == 0:
			await _demonstrate(heading)
	mark_taught()   # Leaving during the closing line still counts both correct throws.
	await _say(DONE_LINE, WALL_STAYS)


## Accept any throw with the ball alone. With dots, use the same tolerance as a round.
func _next_throw() -> Vector3:
	_quiet_for = 0.0
	while true:
		var way: Vector3 = (await ball.thrown)[1]
		_progress()
		Motion.stop_prompt(ANY_LINE)
		if heading < 0 or ThrowBall.side(_frame.basis.inverse() * way, Motion.FLOWS.slice(0, 2), _condition.value(&"tolerance")) >= 0:
			return way
		ball.spring_home()
		_say(Motion.WALL_SIDE_LINE)
	return Vector3.ZERO


func _progress() -> void:
	_quiet_for = 0.0
	_reminded = false
	_cue.cancel()
	_demo.stop()


func _process(delta: float) -> void:
	if _reminded or ball.state not in [ThrowBall.State.WAITING, ThrowBall.State.ARMED]:
		return
	if not SpokenCue.available():
		_quiet_for = 0.0
		return
	_quiet_for += delta
	if _quiet_for < REMIND_AFTER:
		return
	if ball.state == ThrowBall.State.WAITING:
		_reminded = _cue.offer(Motion.WALL_GRAB_LINE)
		_demo.hold(func() -> Vector3: return _home)
	else:
		_reminded = _cue.offer(Motion.WALL_SIDE_LINE if heading < 0 else Motion.WALL_PUSH_LINE)


func _way(side: int) -> Vector3:
	return _frame.basis * Motion.FLOWS[side]


func _fly_off(way: Vector3) -> void:
	ball.fly_to(ball.global_position + way.normalized() * Motion.THROW_DISTANCE, MotionCloud.FLIGHT_SECONDS)


## Every dot goes the way of [member heading].
func _show_dots() -> void:
	if _wall:
		_wall.fade(0.0)
	var dots := int(_condition.value(&"dots"))
	if _cloud.visible:
		_cloud.set_signal_dots(dots)
		return
	_cloud.show_flow(_condition, Motion.FLOWS[heading], dots, randi_range(1, 1000000))
	_cloud.show()
	_cloud.restart()


## The same strike as in a round.
func _strike(way: Vector3, breaks: bool) -> void:
	if _wall == null:
		var eye := App.reality.placement_frame().origin
		_wall = WallBreak.stand(eye, eye.direction_to(_frame.origin))
	ball.fly_to(_wall.impact_point(way), MotionCloud.FLIGHT_SECONDS)
	_wall.strike(_cloud, way, breaks, false).tween_callback(_cloud.hide)
	effect_started.emit()


## Says [param line]. Await it to wait for its end, and for [param at_least] seconds.
func _say(line: String, at_least := 0.0) -> void:
	_quiet_for = 0.0
	var enough := get_tree().create_timer(at_least, false)
	await Events.say(line, self)
	if enough.time_left > 0.0:
		await enough.timeout


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout
