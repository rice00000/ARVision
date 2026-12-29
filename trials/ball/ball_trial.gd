class_name BallTrial
extends Trial
## Play Ball: a ball comes to the child, over the table or through the air. They catch it and throw it at seven flat
## stones (lagori, also called pithu or satoliya). One round is one ball to catch. Hints: 1 a ring where it will arrive.
##
## The ball's size, colour, pattern, speed, sound and way are axes, so staff can fix each one. What is measured is the
## catch. The throw is logged too, but a throw that goes wide is no failure: the ball just comes again.
## A child who misses [constant CHANCES] times is given the ball, so everyone gets to throw.

const CHANCES := 3
## From the eyes to the stones, metres.
const TOWER_AHEAD := 1.15
const LANE := Vector2(0.72, 1.6)
const LANE_FROM := 0.16
## The runner lies this far over the table, metres.
const UP := 0.005
## A ball in the air is met this far below the eyes.
const CHEST := 0.26
## A throw this far off the stones' edge still hits them, degrees.
const FORGIVING := 8.0
## A ball flies this many times as fast as the hand that threw it.
const THROW_GAIN := 2.2
const THROW_SECONDS := Vector2(0.38, 0.9)
const GONE_AHEAD := 0.45   # behind the stones, metres
const TAKE_LINE := "Take the ball. Throw it at the stones!"
const COMES_LINE := "Here it comes. Catch it!"
const CATCH_LINE := "Put your hand on the ball."
const THROW_LINE := "Throw it at the stones!"
const AGAIN_LINE := "It is coming back!"
const GIFT_LINE := "Here is the ball. Take it!"
const ALL_LINE := "Wow! All seven stones!"
const RING_LINE := "Put your hand in the ring."
const RING_COLOUR := Color("#ffe9a8")
## A hand that moved less than this since the ball hopped did not go to meet it, metres.
const STILL := 0.04

enum Phase { OVER, TAKE, CATCH, THROW, WATCH }

var phase := Phase.OVER

var _court := Node3D.new()
var _lane := MeshInstance3D.new()
var _tower := StoneTower.new()
var _ball := PlayBall.new()
var _ring := MeshInstance3D.new()
var _demo := DemoHand.new()
var _trail := SweepTrail.new()
## Eyes over the table, metres.
var _eye := 0.4
var _look := {}
var _from_side := 1
var _to_side := 0
var _to := Vector3.ZERO
var _seconds := 1.0
## Balls to take or catch so far this round, the warm-up too.
var _balls := 0
var _kind := "delivery"
var _missed := 0
var _caught_on := 0
var _came_by_itself := false
var _thrown_from := Vector3.INF
var _head_off := 0.0
var _head_ticks := 0
var _greeted := false
var _demo_from := 0.0
## What comes next, and in how many seconds. One thing at a time, dropped with the round.
var _next := Callable()
var _next_in := 0.0
## Sides and colours come in shuffled rounds, so each turns up equally often.
var _bags: Dictionary[StringName, Array] = {}


func _ready() -> void:
	super()
	_court.name = "Court"
	add_child(_court)
	var plane := PlaneMesh.new()
	plane.size = LANE
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://trials/ball/lane.gdshader")
	cloth.set_shader_parameter(&"size", LANE)
	plane.material = cloth
	_lane.name = "Lane"
	_lane.mesh = plane
	_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_court.add_child(_lane)
	_lane.position = Vector3(0.0, UP, -LANE_FROM - LANE.y * 0.5)
	_tower.name = "Tower"
	_court.add_child(_tower)
	_tower.position = Vector3(0.0, UP, -TOWER_AHEAD)
	_ball.name = "Ball"
	add_child(_ball)
	_ball.caught.connect(_on_caught)
	_ball.passed.connect(_on_passed)
	_ball.thrown.connect(_on_thrown)
	_ball.slipped.connect(func() -> void: fumbles += 1)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 10
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = RING_COLOUR
	_ring.name = "Ring"
	_ring.mesh = torus
	_ring.material_override = glow
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.hide()
	add_child(_ring)
	add_child(_demo)
	_trail.top_level = true
	add_child(_trail)


func _setup(round_condition: TrialCondition) -> void:
	_place_court()
	_missed = 0
	_balls = 0
	_caught_on = 0
	_dress(round_condition)
	_choose_way(round_condition)
	if _tower.standing == 0:
		_tower.rebuild()
	Events.trajectory_static.emit(&"stone_tower", _tower.global_transform, {stones = StoneTower.COUNT, height_m = StoneTower.tall()})
	Events.trajectory_dynamic.emit(&"play_ball", _ball.pose, {kind = "play_ball", radius_m = _ball.radius, compact = true})
	if round_condition.round_index == 0:   # the child starts the game: no ball comes before they threw one
		_give("warm_up")
		_ball.rest_at(_home())
		instruct(TAKE_LINE)
	else:
		_ball.idle_at(_launch())
		_deliver()


func _place_court() -> void:
	var table := App.reality.work_surface()
	var seat := App.reality.facing_surface(table)
	_eye = seat.origin.y - table.transform.origin.y
	seat.origin.y = table.transform.origin.y
	_court.global_transform = seat
	_ball.floor_y = seat.origin.y + UP
	_ball.ahead = -seat.basis.z


func _dress(round_condition: TrialCondition) -> void:
	var names := PlayBall.COLOURS.keys()
	var colour := roundi(round_condition.value(&"colour", -1.0))
	var pattern := roundi(round_condition.value(&"pattern", -1.0))
	_look = {size_m = snappedf(round_condition.value(&"size"), 0.001),
		colour = names[colour] if colour in range(names.size()) else _draw(&"colour", names),
		pattern = PlayBall.PATTERNS[pattern] if pattern in range(PlayBall.PATTERNS.size()) else _draw(&"pattern", PlayBall.PATTERNS),
		rattle = round_condition.value(&"rattle", 1.0) > 0.5}
	round_condition.set_value(&"colour_name", _look.colour)
	round_condition.set_value(&"pattern_name", _look.pattern)
	_ball.dress(_look.size_m, _look.colour, _look.pattern)
	_ball.rattles = _look.rattle


func _choose_way(round_condition: TrialCondition) -> void:
	var way := PlayBall.WAYS[clampi(roundi(round_condition.value(&"way")), 0, PlayBall.WAYS.size() - 1)]
	var aside: float = round_condition.value(&"aside")
	_look.way = way
	_seconds = round_condition.value(&"seconds")
	_from_side = _draw(&"from", [-1, 1])
	_to_side = _draw(&"to", [-1, 0, 1]) if aside > 0.0 else 0
	var height := _ball.radius if way == "roll" else maxf(_ball.radius + 0.04, _eye - CHEST)
	_to = _court.to_global(Vector3(aside * _to_side, height, _home_z()))
	round_condition.set_value(&"way_name", way)
	round_condition.set_value(&"from_side", _from_side)
	round_condition.set_value(&"to_side", _to_side)


## The next of [param from], each once before any comes again.
func _draw(what: StringName, from: Array) -> Variant:
	var bag: Array = _bags.get_or_add(what, [])
	if bag.is_empty():
		bag.assign(from)
		bag.shuffle()
	return bag.pop_back()


## A big ball is met farther out, so it never comes at the face, nor by itself into hands resting at the table's edge.
func _home_z() -> float:
	return -maxf(0.3, 0.23 + _ball.radius)


func _home() -> Vector3:
	return _court.to_global(Vector3(0.0, _ball.radius, _home_z()))


## Beside the stones, on the side it comes from.
func _launch() -> Vector3:
	return _court.to_global(Vector3(_from_side * (StoneTower.WIDEST + 0.05 + _ball.radius), _ball.radius, -TOWER_AHEAD))


func _give(kind: String) -> void:
	_kind = kind
	_balls += 1
	_enter(Phase.TAKE)


func _deliver() -> void:
	_kind = "delivery"
	_balls += 1
	_enter(Phase.CATCH)
	_head_off = 0.0
	_head_ticks = 0
	_ball.send(_launch(), _to, _look.way, _seconds)
	instruct(CATCH_LINE, false)
	if not _greeted:
		_greeted = true
		say(COMES_LINE)
	if help_level > 0:
		_show_ring()
	elif _missed == 0:
		wait_for_help(condition.help_after)


func _enter(new_phase: Phase) -> void:
	phase = new_phase
	step_changed()
	_demo.stop()
	_ring.hide()


func _on_caught(how: Dictionary) -> void:
	if phase == Phase.THROW:
		return   # taken up again after it was lost
	var delivered := _kind == "delivery"
	_report_ball(true, how)
	_enter(Phase.THROW)
	instruct(THROW_LINE, false)
	if delivered:
		_caught_on = _missed + 1
		_came_by_itself = how.hand_travel_m < STILL
		Events.trajectory_marker.emit(&"ball_caught", {object_id = &"play_ball", hands = how.hands})
		judge(&"good", how.at)
		_hint_at = 0.0


func _on_passed(how: Dictionary) -> void:
	_missed += 1
	_report_ball(false, how)
	count_try()
	judge(&"bad", _to)
	_ball.put_away()
	_enter(Phase.WATCH)
	_then(0.7, _come_again)


func _come_again() -> void:
	_ball.idle_at(_launch())
	if _missed < CHANCES:
		if _missed == 1:
			say(AGAIN_LINE)
		_deliver()
		return
	_give("gift")
	_ball.roll_home(_launch(), _home(), 2.2)
	instruct(GIFT_LINE, false)
	say(GIFT_LINE)


func _report_ball(caught: bool, how: Dictionary) -> void:
	var delivered := _kind == "delivery"
	var from := _court.to_local(_launch())
	var to := _court.to_local(_to if delivered else _home())
	var data := _look.merged({round_id = condition.round_id, ball = _balls, kind = _kind, attempt = _missed + int(caught) if delivered else 0,
		caught = caught, hands = how.hands})
	if delivered:
		data.merge({flight_seconds = _seconds, distance_m = snappedf(from.distance_to(to), 0.001), from_x_m = snappedf(from.x, 0.001),
			to_x_m = snappedf(to.x, 0.001), to_height_m = snappedf(to.y, 0.001), late_seconds = snappedf(how.late_seconds, 0.001),
			gap_m = 0.0 if caught else snappedf(how.gap_m, 0.001) if is_finite(how.gap_m) else null,
			hand_travel_m = snappedf(how.hand_travel_m, 0.001) if caught else null,
			head_off_deg = snappedf(_head_off / _head_ticks, 0.1) if _head_ticks else null, ring = _ring.visible})
	Events.report(&"ball_came", data)


func _on_thrown(how: Dictionary) -> void:
	_enter(Phase.WATCH)
	var from := _court.to_local(_ball.global_position)
	var stones := _tower.position - from
	var way: Vector3 = _court.global_basis.inverse() * how.way
	var off := rad_to_deg(Vector2(stones.x, -stones.z).angle_to(Vector2(way.x, -way.z)))   # to the left is positive
	var distance := Vector2(stones.x, stones.z).length()
	var allowed := rad_to_deg(atan2(StoneTower.WIDEST + _ball.radius, distance)) + FORGIVING
	var hit := absf(off) <= allowed
	Events.report(&"ball_thrown", {round_id = condition.round_id, ball = _balls, hands = how.hands,
		held_seconds = snappedf(how.held_seconds, 0.01), speed_mps = snappedf(how.speed_mps, 0.01),
		travel_m = snappedf(how.travel_m, 0.001), aim_off_deg = snappedf(-off, 0.1), allowed_deg = snappedf(allowed, 0.1),
		distance_m = snappedf(distance, 0.01), hit = hit, stones_left = _tower.after_hit() if hit else _tower.standing})
	_thrown_from = _ball.global_position
	var to := _tower.aim() - _ball.ahead * (_ball.radius + 0.05)
	if not hit:
		var line := Vector3(way.x, 0.0, way.z).normalized() * (distance + GONE_AHEAD)
		to = _court.to_global(Vector3(from.x + line.x, _ball.radius, from.z + line.z))
	var seconds_there := clampf(_ball.global_position.distance_to(to) / (how.speed_mps * THROW_GAIN), THROW_SECONDS.x, THROW_SECONDS.y)
	Events.play(&"swish", _ball.global_position)
	_ball.fly(to, seconds_there, 0.05 + 0.12 * seconds_there, _landed.bind(hit))


func _landed(hit: bool) -> void:
	_thrown_from = Vector3.INF
	Events.play(&"ball_bounce", _ball.global_position)
	if not hit:
		_ball.put_away()
		_then(0.4, _after_throw)
		return
	var left := _tower.knock()
	_ball.fly(_launch(), 0.55, 0.12, func() -> void: Events.play(&"ball_bounce", _ball.global_position))
	if left > 0:
		_then(StoneTower.FALL_SECONDS + 0.35, _after_throw)
		return
	say(ALL_LINE)
	_then(StoneTower.FALL_SECONDS + 1.1, func() -> void:
		_tower.rebuild()
		_then(StoneTower.RISE_GAP * StoneTower.COUNT + StoneTower.RISE_SECONDS + 0.6, _after_throw))


## The warm-up is over: the first ball comes. Else the round is.
func _after_throw() -> void:
	if _kind == "warm_up":
		_deliver()
		return
	phase = Phase.OVER
	condition.set_value(&"caught_on", _caught_on)
	finish(_caught_on > 0)


func _then(seconds_from_now: float, what: Callable) -> void:
	_next = what
	_next_in = seconds_from_now


func _physics_process(delta: float) -> void:
	if not is_running():
		return
	if _next.is_valid():
		_next_in -= delta
		if _next_in <= 0.0:
			var what := _next
			_next = Callable()
			what.call()
			return
	if _ball.state == PlayBall.State.COMING:
		var head := App.head().global_transform
		_head_off += rad_to_deg((-head.basis.z).angle_to(_ball.global_position - head.origin))
		_head_ticks += 1
	if _thrown_from.is_finite():
		_trail.show_sweep(_thrown_from, _ball.global_position)
	if _ring.visible:
		var beat := 1.0 + 0.07 * sin(seconds() * 5.0)
		_ring.scale = Vector3.ONE * (_ball.radius + 0.045) * beat
	if _ball.held():
		for side in _ball.hands:
			carrying(side, _ball.global_position)


## A ball that ran into a hand lying there is caught, but says nothing about the child's step.
func maybe_luck() -> bool:
	return _came_by_itself


## The ring is for a ball that comes.
func before_help() -> String:
	return "" if phase == Phase.CATCH else _step_line()


func _hint(_level: int) -> void:
	if phase != Phase.CATCH:   # staff asked for it
		_show_action()
		return
	_show_ring()
	if not condition.help_shown():
		say(RING_LINE)


## Flat on the table for a rolling ball, upright for one in the air, which comes through it.
func _show_ring() -> void:
	_ring.global_basis = _court.global_basis
	if _look.way != "roll":
		_ring.rotate_object_local(Vector3.RIGHT, PI * 0.36)
	_ring.global_position = Vector3(_to.x, _ball.floor_y + 0.008, _to.z) if _look.way == "roll" else _to
	_ring.show()


func _step_line() -> String:
	return GIFT_LINE if _ball.state == PlayBall.State.RESTING and _kind != "warm_up" else _instruction


func _show_action() -> void:
	if phase in [Phase.TAKE, Phase.CATCH, Phase.THROW]:
		_demo_from = seconds()
		_demo.hold(_shown_at)


## Where the teaching hand is: on the ball, where the ball will arrive, or pushing the ball away.
func _shown_at() -> Vector3:
	var near := -_ball.ahead * _ball.radius * 0.8
	match phase:
		Phase.TAKE:
			return _ball.global_position + Vector3.UP * _ball.radius + near * 0.5
		Phase.CATCH:
			return _to + near
	var push := smoothstep(0.2, 1.0, fmod(seconds() - _demo_from, 1.8))
	return _ball.global_position + near + _ball.ahead * 0.24 * push


func at_hand(pinch: Vector3) -> bool:
	return _ball.within_reach(pinch)


func focus_point() -> Vector3:
	return _court.to_global(Vector3(0.0, 0.12, -TOWER_AHEAD * 0.6))


func _teardown() -> void:
	_next = Callable()
	_thrown_from = Vector3.INF
	_demo.stop()
	_ring.hide()
	if phase != Phase.OVER:   # dropped half-way
		phase = Phase.OVER
		_ball.put_away()


## For the simulated child and the tests.
func layout() -> Dictionary:
	return {phase = Phase.keys()[phase], state = PlayBall.State.keys()[_ball.state], ball = _ball.global_position,
		radius = _ball.radius, home = _home(), to = _to, arrives_in = _ball.arrives_in(), reach = _ball.reach,
		stones = _tower.aim(), standing = _tower.standing, ahead = _ball.ahead, held = _ball.holding(), ring = _ring.visible}
