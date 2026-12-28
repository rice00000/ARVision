class_name TestCase
extends Node
## Base for the headless GDScript tests (see tests/run.gd). Every test_* method
## runs on a wiped profile; [method boot] starts a fresh app on the simulated
## room, and [member input] drives its hands like a child would.

var failures: Array[String] = []
## The running main.tscn, after [method boot].
var app: Node3D
var input: SimInput

var _recordings: Array[Array] = []


func expect(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)
		print("    FAIL: ", what)


func expect_eq(actual: Variant, expected: Variant, what: String) -> void:
	expect(actual == expected, "%s: expected %s, got %s" % [what, expected, actual])


## Starts a scene without autoplay: call App.session.run(), App.world.run()
## or the Intro's Entry.run(). A plan overrides the scene's adventure.
## The player already knows how to throw the motion game's ball: MotionTutorial.forget() for a test of the lesson.
## [param check_ins] plugs in the parked CheckIns module (docs/check-ins.md).
func boot(plan: SessionPlan = null, scene := &"find_object", check_ins := false) -> void:
	app = load("res://main.tscn").instantiate()
	app.autostart = false
	app.initial_scene = String(scene)
	app.plan = plan
	if check_ins:
		var module := CheckIns.new()
		module.name = "CheckIns"
		app.get_node(^"Modules").add_child(module)
	add_child(app)
	input = App.sim_input
	App.main.progress.motion_taught = true   # test fixture only, no write on boot
	await frames(2)


## Every emission of [param event] from now on, as an array of its arguments.
func record(event: Signal) -> Array:
	var emissions := []
	var listener := func(...args: Array) -> void: emissions.append(args)
	event.connect(listener)
	_recordings.append([event, listener])
	return emissions


## Frees the app. The runner calls it after every test.
func shutdown() -> void:
	Reality.reads_tables = false
	for recording in _recordings:
		(recording[0] as Signal).disconnect(recording[1])
	_recordings.clear()
	if app:
		app.queue_free()
		app = null
		await frames(2)


func frames(count := 1) -> void:
	for i in count:
		await get_tree().process_frame


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Waits until [param condition] returns true, at most [param timeout] seconds.
## Returns whether it did.
func until(condition: Callable, timeout := 5.0) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > end:
			return false
		await frames(1)
	return true


## Raises [param side]'s hand above the eyes until it asks for help, then puts it back.
func raise_hand(side := &"right") -> void:
	var down := App.rig.hand(side).global_transform
	var eye := App.head().global_position
	input.set_hand(side, Transform3D(Basis.IDENTITY, eye + Vector3(0.2 if side == &"right" else -0.2, 0.2, -0.3)))
	await wait(App.rig.pointer(side).raise_seconds + 0.1)
	input.set_hand(side, down)
	await frames(2)


## Points [param side]'s hand at [param at] from just below the eyes and pinches.
func select(at: Vector3, side := &"right") -> void:
	var eye := App.head().global_position
	input.point(side, eye + (at - eye).normalized() * 0.25 + Vector3.DOWN * 0.05, at)
	await frames(1)
	input.click(side, &"trigger_click")
	await frames(1)


## Moves a hand from [param from] to [param to] over [param seconds], a step per physics tick.
func glide(side: StringName, from: Vector3, to: Vector3, seconds: float) -> void:
	var steps := maxi(1, roundi(seconds * Engine.physics_ticks_per_second))
	for i in steps:
		input.set_hand(side, Transform3D(Basis.IDENTITY, from.lerp(to, float(i + 1) / steps)))
		await get_tree().physics_frame


## Rests [param side]'s hand on the motion game's ball until it has it.
func take_ball(side: StringName, ball := _round_ball()) -> void:
	await until(func() -> bool: return ball.state == ThrowBall.State.WAITING)
	input.set_hand(side, Transform3D(Basis.IDENTITY, ball.global_position))
	await until(ball.held)


## Takes the ball and waits until it lights up.
func light_ball(side: StringName, ball := _round_ball()) -> void:
	await take_ball(side, ball)
	await until(func() -> bool: return ball.state == ThrowBall.State.ARMED)


## Takes the ball, waits until it lights up and throws it along [param flow] (in the frame of the dots, straight ahead).
func throw_ball(side: StringName, flow: Vector3, ball := _round_ball()) -> void:
	if ball.state != ThrowBall.State.ARMED:
		await light_ball(side, ball)
	await throw_now(side, flow)


func throw_now(side: StringName, flow: Vector3) -> void:
	var from := App.rig.hand(side).global_position
	await glide(side, from, from + App.reality.placement_frame().basis * flow * 0.3, 0.3)
	await frames(2)


func _round_ball() -> ThrowBall:
	return App.session.trial.get_node(^"Ball")


## One action on the staff page, and what the page shows after it.
func staff(what: String, details := {}) -> Dictionary:
	var state: Dictionary = App.module(&"Facilitator").act({do = what}.merged(details))
	await frames(2)
	return state


func jump_to_intro_part(part: StringName) -> void:
	await until(func() -> bool: return App.main.intro().tools_ready)
	await staff("jump", {to = part})
	await wait(0.7)


## A ladder made for a test: [param steps] are [values, help_after].
static func ladder_of(id: String, steps: Array) -> Ladder:
	var ladder := Ladder.new()
	ladder.take_over_path("res://tests/%s.tres" % id)
	ladder.label = id
	for step: Array in steps:
		var rung := LadderStep.new()
		rung.label = str(step[0])
		rung.values.assign(step[0])
		rung.help_after = step[1]
		ladder.steps.append(rung)
	return ladder


## A one-block plan with no greeting or farewell to sit through.
static func plan_of(def: TrialDef, rounds: int, probe := false, difficulty := -1.0, view: View = null,
		pins: Dictionary = {}) -> SessionPlan:
	var block := Block.new()
	block.trial = def
	block.rounds = rounds
	block.probe = probe
	block.difficulty = difficulty
	block.view = view
	block.pins.assign(pins)
	block.pause_between = 0.2
	var plan := SessionPlan.new()
	plan.greeting = ""
	plan.farewell = ""
	plan.blocks.append(block)
	return plan
