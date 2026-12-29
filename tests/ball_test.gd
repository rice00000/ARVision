extends TestCase
## Play Ball: a ball comes, is caught by a hand without a pinch, and is thrown at the seven stones.

const BALL := preload("res://trials/ball/ball.tres")
const ROLL := preload("res://content/ladders/ball_catch.roll.tres")
const AIR := preload("res://content/ladders/ball_catch.air.tres")


func _trial() -> BallTrial:
	return App.session.trial as BallTrial


func _at() -> Dictionary:
	return _trial().layout()


func _start(rounds: int, pins := {}, ladder: Ladder = null) -> void:
	var plan := plan_of(BALL, rounds, false, 0.0, null, pins)
	plan.blocks[0].ladder = ladder
	await boot(plan)
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())


func _hand_to(at: Vector3, side := &"right") -> void:
	input.set_hand(side, Transform3D(Basis.IDENTITY, at))


func _park(side := &"right") -> void:
	_hand_to(App.head().global_position + Vector3(0.35 if side == &"right" else -0.35, -0.3, 0.1), side)


## Takes the resting ball from above.
func _take(side := &"right") -> bool:
	var at := _at()
	_hand_to(at.ball + Vector3.UP * (at.radius + 0.02), side)
	return await until(func() -> bool: return _at().state == "HELD")


## Pushes the held ball away, [param aim] degrees to the right of the stones.
func _throw(aim := 0.0, side := &"right") -> void:
	await wait(0.4)
	var hand := App.rig.hand(side).global_position
	var way: Vector3 = _at().stones - _at().ball
	way = Vector3(way.x, 0.0, way.z).normalized().rotated(Vector3.UP, -deg_to_rad(aim))
	await glide(side, hand, hand + way * 0.24, 0.32)
	await frames(2)
	_park(side)


## Waits where the ball will arrive.
func _catch(side := &"right") -> bool:
	await until(func() -> bool: return _at().phase == "CATCH")
	_hand_to(_at().to, side)
	var caught := await until(func() -> bool: return _at().phase == "THROW", 8.0)
	return caught


func test_the_child_starts_then_catches_and_topples_stones() -> void:
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	await _start(2, {&"seconds": 1.0})
	expect_eq(_at().phase, "TAKE", "no ball comes before the child has thrown one")
	expect_eq(_at().standing, 7, "seven stones stand")
	expect(await _take(), "a hand resting on the ball takes it, no pinch")
	await _throw()
	expect(await until(func() -> bool: return _at().standing == 5), "a throw at the stones takes two off")
	expect(await _catch(), "a hand where the ball arrives catches it")
	await _throw()
	expect(await until(func() -> bool: return ended.size() == 1, 6.0), "the round ends after the throw")
	expect(ended[0][1] and ended[0][2].first_try and ended[0][2].answers == 1, "a catch at the first ball is a right answer")
	expect_eq(_at().standing, 3, "two more stones fell")
	expect(await _catch(), "the next ball comes by itself")
	await _throw()
	expect(await until(func() -> bool: return ended.size() == 2, 9.0), "the last stones fall and stand up again")
	expect_eq(_at().standing, 7, "the tower stands for the next round")
	var came := reports.filter(func(event: Array) -> bool: return event[0] == &"ball_came")
	var thrown := reports.filter(func(event: Array) -> bool: return event[0] == &"ball_thrown")
	expect_eq(came.map(func(event: Array) -> String: return event[1].kind), ["warm_up", "delivery", "delivery"], "every ball is logged")
	expect(thrown.size() == 3 and thrown.all(func(event: Array) -> bool: return event[1].hit), "and every throw")
	expect(absf(came[1][1].late_seconds) < 0.4 and came[1][1].hands == "right", "with when it was caught and by which hand")


func test_missed_balls_come_again_and_then_are_given() -> void:
	var ended := record(Events.trial_ended)
	var reports := record(Events.reported)
	await _start(2, {&"seconds": 0.8})
	await _take()
	await _throw()
	await until(func() -> bool: return _at().phase == "CATCH")
	_park()
	expect(await until(func() -> bool: return _at().state == "RESTING", 15.0), "after three misses the ball is given to the child")
	expect_eq(_trial().tries, 3, "three balls were missed")
	await _take()
	await _throw(50.0)
	expect(await until(func() -> bool: return ended.size() == 1, 6.0), "the round ends with a throw even so")
	expect(not ended[0][1], "a ball that was given is not a catch")
	expect_eq(_at().standing, 5, "a throw that goes wide hits nothing")
	var missed := reports.filter(func(event: Array) -> bool: return event[0] == &"ball_came" and not event[1].caught)
	expect_eq(missed.map(func(event: Array) -> int: return event[1].attempt), [1, 2, 3], "each miss is logged")
	expect(missed.all(func(event: Array) -> bool: return event[1].gap_m > 0.055), "with how far the nearest hand was")


func test_the_way_size_and_colour_are_settings() -> void:
	for way in PlayBall.WAYS.size():
		var started := record(Events.trial_started)
		await _start(1, {&"seconds": 1.0, &"way": float(way), &"size": 0.1 + way * 0.05, &"colour": float(way), &"pattern": 1.0, &"aside": 0.2})
		var values: Dictionary = started[0][1].values
		expect_eq(values.way_name, PlayBall.WAYS[way], "the way is pinned")
		expect_eq(values.colour_name, PlayBall.COLOURS.keys()[way], "the colour is pinned")
		expect_eq(values.pattern_name, "stripes", "the pattern is pinned")
		expect(is_equal_approx(_at().radius * 2.0, 0.1 + way * 0.05), "the size is pinned")
		await _take()
		await _throw()
		expect(await _catch(), "a ball that goes by %s can be caught" % PlayBall.WAYS[way])
		await shutdown()


func test_both_hands_can_hold_and_a_lost_hand_gives_the_ball_back() -> void:
	await _start(1, {&"seconds": 1.0})
	var at := _at()
	_hand_to(at.ball + Vector3(-at.radius - 0.02, 0.0, 0.0), &"left")
	_hand_to(at.ball + Vector3(at.radius + 0.02, 0.0, 0.0), &"right")
	expect(await until(func() -> bool: return _at().held == "both"), "two hands hold it together")
	input.track(&"left", false)
	expect(await until(func() -> bool: return _at().held == "right"), "one hand lost, the other still has it")
	input.track(&"right", false)
	expect(await until(func() -> bool: return _at().state == "RESTING"), "both lost: it lies in front of the child again")
	expect_eq(_trial().fumbles, 1, "which is no mistake")


func test_a_slow_hand_does_not_throw_and_a_pause_brings_the_ball_back() -> void:
	await _start(1, {&"seconds": 1.0})
	await _take()
	var from := App.rig.hand(&"right").global_position
	await glide(&"right", from, from + Vector3(0.1, 0.08, -0.05), 1.0)
	expect_eq(_at().state, "HELD", "carrying it about is no throw")
	await glide(&"right", from, from + _at().ahead * -0.2, 0.3)
	expect_eq(_at().state, "HELD", "nor is pulling it close")
	get_tree().paused = true
	await get_tree().process_frame
	get_tree().paused = false
	expect(await until(func() -> bool: return _at().state in ["RESTING", "HELD"]), "after a pause it lies there to be taken")
	expect_eq(_trial().fumbles, 1, "the pause let go of it")


func test_the_ladders_change_only_size_side_and_speed() -> void:
	for ladder: Ladder in [ROLL, load("res://content/ladders/ball_catch.bounce.tres"), AIR]:
		var sizes := ladder.steps.map(func(step: LadderStep) -> float: return step.values[&"size"])
		var seconds := ladder.steps.map(func(step: LadderStep) -> float: return step.values[&"seconds"])
		for i in range(1, sizes.size()):
			expect(sizes[i] <= sizes[i - 1] and seconds[i] <= seconds[i - 1], "%s gets smaller and faster" % ladder.id)
		for step in ladder.steps:
			expect_eq(step.values.keys(), [&"size", &"seconds", &"aside"], "%s names what changes" % ladder.id)
	await _start(2, {}, ROLL)
	await _take()
	await _throw()
	await until(func() -> bool: return _at().phase == "CATCH")
	expect(await until(func() -> bool: return _at().ring, 2.0), "the first step shows where the ball will arrive")
