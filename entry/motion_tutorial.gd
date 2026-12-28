class_name MotionTutorial
extends Node3D
## Teaches the throw with the rounds' own ball, dots and wall, unscored and outside the research log. A hand shows
## it once. Then the child throws: first the ball alone, any way; then the way the dots go, until two in a row are
## right, one to each side. A wrong throw shows the way the dots went; every second one brings the hand back.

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
## Seconds from a hit until the next thing.
const SETTLE := 1.6
const WALL_STAYS := 2.6
## A child who does nothing is told again after this long, seconds.
const REMIND_AFTER := 7.0
const HAND_LINE := "A hand on the ball."
const WAY_LINE := "The dots go this way, so we throw it this way."
const TURN_LINE := "Your turn! Put your hand on the ball."
const ANY_LINE := "Now throw it. Any way you like!"
const FOLLOW_LINE := "Good throw! Now watch the dots, and throw it the way they go."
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
		_quiet_for = 0.0
		if heading >= 0:
			_show_dots())
	ball.armed.connect(func() -> void: _say_lit())
	ball.early.connect(func(_hand: StringName) -> void: _say(Motion.EARLY_LINE))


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
	hide()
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
	Events.play(&"grab", _home)
	_show_dots()
	await _say(WAY_LINE, ThrowBall.LOOK_SECONDS)
	ball.light()
	await _seconds(0.5)
	var carry := create_tween()
	carry.tween_method(func(at: Vector3) -> void:
		_hand_at = at
		ball.global_position = at,
		_home, _home + _way(way) * ThrowBall.SPACE, THROW_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await carry.finished
	_strike(false)
	await _seconds(0.6)
	_demo.stop()
	await _seconds(SETTLE)


## The ball alone: any throw is right.
func _practise_throwing() -> void:
	heading = -1
	ball.wait_at(_home)
	_say(TURN_LINE)
	_fly_off(await _next_throw())


func _practise_following() -> void:
	await _say(FOLLOW_LINE, SETTLE)
	var rights := 0
	var wrongs := 0
	heading = randi() % 2
	while rights < 2:
		ball.wait_at(_home)
		var side := await _next_side()
		if side == heading:
			rights += 1
			_strike(rights == 2)
			if rights < 2:
				await _say(RIGHT_LINE, SETTLE)
			heading = 1 - heading
			continue
		rights = 0
		wrongs += 1
		_fly_off(_way(side))
		await _say(WRONG_LINE, SETTLE)
		_cloud.hide()
		heading = randi() % 2
		if wrongs % 2 == 0:
			await _demonstrate(heading)
			heading = randi() % 2
	mark_taught()   # Leaving during the closing line still counts both correct throws.
	await _say(DONE_LINE, WALL_STAYS)


## The side of the child's next throw that goes to one.
func _next_side() -> int:
	while true:
		var way := _frame.basis.inverse() * await _next_throw()
		var side := ThrowBall.side(way, Motion.FLOWS.slice(0, 2), _condition.value(&"tolerance"))
		if side >= 0:
			return side
		ball.spring_home()
		_say(Motion.DROPPED_LINE)
	return -1


## The child's next throw (world), however long it takes.
func _next_throw() -> Vector3:
	_quiet_for = 0.0
	return (await ball.thrown)[1]


func _process(delta: float) -> void:
	_quiet_for += delta
	if _quiet_for < REMIND_AFTER:
		return
	if ball.state == ThrowBall.State.WAITING:
		_say(Motion.GRAB_LINE)
	elif ball.state == ThrowBall.State.ARMED:
		_say_lit()


func _way(side: int) -> Vector3:
	return _frame.basis * Motion.FLOWS[side]


func _fly_off(way: Vector3) -> void:
	ball.fly_to(ball.global_position + way.normalized() * Motion.THROW_DISTANCE, MotionCloud.FLIGHT_SECONDS)


## Every dot goes the way of [member heading].
func _show_dots() -> void:
	var dots := int(_condition.value(&"dots"))
	if _cloud.visible:
		_cloud.set_signal_dots(dots)
		return
	_cloud.show_flow(_condition, Motion.FLOWS[heading], dots, randi_range(1, 1000000))
	_cloud.show()
	_cloud.restart()


## The same strike as in a round.
func _strike(breaks: bool) -> void:
	if _wall == null:
		var eye := App.reality.placement_frame().origin
		_wall = WallBreak.stand(eye, eye.direction_to(_frame.origin))
	ball.fly_to(_wall.global_position, MotionCloud.FLIGHT_SECONDS)
	_wall.strike(_cloud, _way(heading), breaks, false).tween_callback(_cloud.hide)
	effect_started.emit()


func _say_lit() -> void:
	_say(ANY_LINE if heading < 0 else Motion.THROW_LINE)


## Says [param line]. Await it to wait for its end, and for [param at_least] seconds.
func _say(line: String, at_least := 0.0) -> void:
	_quiet_for = 0.0
	var enough := get_tree().create_timer(at_least, false)
	await Events.say(line, self)
	if enough.time_left > 0.0:
		await enough.timeout


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout
