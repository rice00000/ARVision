class_name PlayBall
extends Node3D
## The ball of Play Ball. It hops where it waits, comes to the child over the table or through the air, stays in the
## hand (or both hands) that meets it, and leaves when that hand moves away from the body.
##
## It moves by formula, not by the physics engine: the same settings give the same flight every time, and it always
## arrives where and when the log says. No pinch is needed for anything: tracking loses a pinch as a hand moves.

## A hand has it. [param how]: hands, late_seconds, hand_travel_m, at (world).
signal caught(how: Dictionary)
## It went past the child. [param how]: hands (the nearest), gap_m, late_seconds of its nearest moment.
signal passed(how: Dictionary)
## It left the hand. [param how]: way (world, how far the hand went), hands, speed_mps, travel_m, held_seconds.
signal thrown(how: Dictionary)
## The hand was lost from sight: it lies in front of the child again.
signal slipped

enum State { AWAY, IDLE, READY, COMING, RESTING, HELD, FLYING }

const LOOK := preload("res://trials/ball/ball_look.gdshader")
const RATTLE := preload("res://trials/ball/sounds/rattle.ogg")
const WAYS: Array[String] = ["roll", "bounce", "air"]
const PATTERNS: Array[String] = ["plain", "stripes"]
## Name -> its colour and the stripes' other colour. Neither is dark: a dark stripe is lost on the dark runner.
const COLOURS: Dictionary[String, Array] = {
	"yellow": [Color("#ffd21f"), Color("#2f7bff")],
	"white": [Color("#f7f5ee"), Color("#0b8f8f")],
	"orange": [Color("#ff8a1f"), Color("#fff3dc")],
	"red": [Color("#e8302a"), Color("#fff3dc")],
	"pink": [Color("#ff5fa8"), Color("#fff3dc")],
	"green": [Color("#2fbf4a"), Color("#fff3dc")],
	"blue": [Color("#2f7bff"), Color("#fff3dc")],
	"purple": [Color("#8e4fe0"), Color("#fff3dc")],
}
const RIM := Color(0.03, 0.03, 0.05)
const RIM_WIDTH := 0.005

## Two hops in place, then it sets off: the child hears and sees where it is first.
const HOPS := 2
const HOP_SECONDS := 0.42
const HOP_HEIGHT := 0.09
## A bouncing ball's first two bounces. It is met at the top of the third.
const BOUNCE_HEIGHTS: Array[float] = [0.2, 0.13]
const AIR_HEIGHT := 0.26
## Missed after this much of its time (1 = when it should have been met). It slows to a stop meanwhile, short of hands
## that rest at the table's edge.
const PAST := 1.15
## How dark its shadow is on the runner, and the height at which it is gone, metres. It shows where the ball is.
const SHADOW := preload("res://core/contact_shadow.gdshader")
const SHADOW_DARK := 0.75
const SHADOW_GONE := 0.6
## A second hand this near its surface holds it too; one this far from it has let go, metres.
const SECOND_HAND := 0.07
const LET_GO := 0.17
## Two hands this much farther apart than when they took it: the one that moved has it. The other only lay there.
const APART := 0.06
## It slides into the palm this fast, m/s.
const SETTLE_SPEED := 0.9
## How long it waits for a hand that tracking has lost, seconds. A hand found again within MISSED_SECONDS moved on
## meanwhile: a fast throw at the edge of the cameras' view still counts.
const LOST_SECONDS := 1.2
const MISSED_SECONDS := 0.3
## A throw: the hand going away from the body faster than STROKE for at least TRAVEL, then slowing down or at
## TRAVEL_FULL. A seated child's slow, careful push peaks near 0.35 m/s.
const STROKE := 0.2
const TRAVEL := 0.08
const TRAVEL_FULL := 0.26
const SLOWING := 0.75
## Meeting the ball often carries the hand on: that is no throw yet.
const HOLD_FIRST := 0.3
const SMOOTHING := 0.05


## What one hand that has it is doing.
class Move:
	var taken_at := Vector3.INF
	var last := Vector3.INF
	var velocity := Vector3.ZERO
	## Going away from the body: since here, this far so far, at most this fast.
	var going := false
	var from := Vector3.ZERO
	var farthest := Vector3.ZERO
	var travel := 0.0
	var peak := 0.0


var state := State.AWAY
var radius := 0.12
## The hands that have it.
var hands: Array[StringName] = []
## How near its surface a hand must be to have it, metres.
var reach := 0.055
var rattles := true
## The table's height (world y), and the way from the child to the stones (level, unit).
var floor_y := 0.0
var ahead := Vector3.FORWARD

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _way := "roll"
var _seconds := 1.0
var _time := 0.0
var _touched := 0
## When a bouncing ball touches the table, as shares of its way.
var _touches: Array[float] = []
var _home := Vector3.ZERO
var _start_at: Dictionary[StringName, Vector3] = {}
var _nearest := {}
var _offset := Vector3.ZERO
var _held_for := 0.0
var _lost_for := 0.0
var _moves: Dictionary[StringName, Move] = {}
var _arc := 0.0
var _landed := Callable()
var _was := Vector3.ZERO
var _speed := 0.0
var _body := MeshInstance3D.new()
var _paint := ShaderMaterial.new()
var _sound := AudioStreamPlayer3D.new()
var _pop: Tween
var _shadow := MeshInstance3D.new()


func _ready() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 40
	sphere.rings = 20
	_paint.shader = LOOK
	# A dark rim keeps a pale ball clear in front of a pale wall.
	var rim := StandardMaterial3D.new()
	rim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim.albedo_color = RIM
	rim.cull_mode = BaseMaterial3D.CULL_FRONT
	rim.grow = true
	_paint.next_pass = rim
	_body.mesh = sphere
	_body.material_override = _paint
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body)
	var patch := PlaneMesh.new()
	patch.size = Vector2.ONE
	patch.material = ShaderMaterial.new()
	(patch.material as ShaderMaterial).shader = SHADOW
	_shadow.mesh = patch
	_shadow.top_level = true
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	_sound.stream = RATTLE
	_sound.bus = &"SFX"
	_sound.unit_size = 1.0
	_sound.max_db = 0.0
	_sound.volume_db = -60.0
	add_child(_sound)
	put_away()


## How it looks from now on. A ball in sight pops into its new self.
func dress(diameter: float, colour: String, pattern: String) -> void:
	var before := [radius, _paint.get_shader_parameter(&"colour"), _paint.get_shader_parameter(&"striped")]
	radius = diameter * 0.5
	_paint.set_shader_parameter(&"colour", COLOURS[colour][0])
	_paint.set_shader_parameter(&"other", COLOURS[colour][1])
	_paint.set_shader_parameter(&"striped", pattern == "stripes")
	(_paint.next_pass as StandardMaterial3D).grow_amount = RIM_WIDTH / radius
	if state != State.AWAY and before != [radius, _paint.get_shader_parameter(&"colour"), _paint.get_shader_parameter(&"striped")]:
		_appear()


func put_away() -> void:
	state = State.AWAY
	hands.clear()
	_quiet()
	_shadow.hide()
	if _pop:
		_pop.kill()
	_pop = create_tween()
	_pop.tween_property(_body, ^"scale", Vector3.ONE * radius * 0.05, 0.14)
	_pop.tween_callback(_body.hide)


## Lies in front of the child until a hand takes it.
func rest_at(at: Vector3) -> void:
	hands.clear()
	_home = _on_floor(at)
	_lie(_home, State.RESTING)


## Waits at [param at], where it will set off from.
func idle_at(at: Vector3) -> void:
	hands.clear()
	_lie(_on_floor(at), State.IDLE)


func _lie(at: Vector3, as_state: State) -> void:
	var from := state
	global_position = at
	_was = at
	state = as_state
	if from == State.AWAY:
		_appear()


## Hops in place, then comes from [param from] to be met at [param to] after [param seconds] on its way.
func send(from: Vector3, to: Vector3, way: String, seconds: float) -> void:
	hands.clear()
	_from = _on_floor(from)
	_to = _on_floor(to) if way == "roll" else to
	_way = way
	_seconds = seconds
	_touches.clear()
	if way == "bounce":   # each bounce lasts as long as its height asks for, so they all fall alike
		var spans := BOUNCE_HEIGHTS.map(sqrt)
		var whole: float = spans[0] + spans[1] + sqrt(maxf(_to.y - _from.y, 0.01)) * 0.5
		_touches.assign([spans[0] / whole, (spans[0] + spans[1]) / whole])
	_get_ready()


func _get_ready() -> void:
	_time = 0.0
	_touched = 0
	global_position = _from
	_was = _from
	_body.show()
	for side: StringName in [&"left", &"right"]:   # a hand can go where it will arrive before it sets off
		_start_at[side] = _palm(side)
	state = State.READY


## Flies to [param to] in [param seconds], [param height] metres over the straight line, then calls [param landed].
func fly(to: Vector3, seconds: float, height: float, landed: Callable) -> void:
	hands.clear()
	_from = global_position
	_to = to
	_seconds = seconds
	_arc = height
	_landed = landed
	_time = 0.0
	state = State.FLYING


## Rolls to the child and stops in front of them.
func roll_home(from: Vector3, home: Vector3, seconds: float) -> void:
	hands.clear()
	global_position = _on_floor(from)
	_was = global_position
	_body.show()
	fly(_on_floor(home), seconds, 0.0, func() -> void: rest_at(home))


func held() -> bool:
	return state == State.HELD


func within_reach(at: Vector3) -> bool:
	return state in [State.COMING, State.RESTING, State.HELD] and gap(at) <= reach


## From its surface to [param at], metres.
func gap(at: Vector3) -> float:
	return at.distance_to(global_position) - radius


## Seconds until it can be met where it is going, negative once it is past.
func arrives_in() -> float:
	match state:
		State.READY:
			return HOPS * HOP_SECONDS - _time + _seconds
		State.COMING:
			return _seconds - _time
	return INF


## Where it is, for the trajectory recording.
func pose() -> Transform3D:
	return Transform3D(_body.global_basis.orthonormalized(), Vector3.INF if state == State.AWAY else global_position)


## Where it is after [param share] of its way.
func path(share: float) -> Vector3:
	var late := maxf(share - 1.0, 0.0)
	var at := _from.lerp(_to, share - late * late * 0.5 / (PAST - 1.0) if late < PAST - 1.0 else (1.0 + PAST) * 0.5)
	var ground := floor_y + radius
	match _way:
		"bounce":
			if share < _touches[0]:
				at.y = ground + hop(share / _touches[0], BOUNCE_HEIGHTS[0])
			elif share < _touches[1]:
				at.y = ground + hop((share - _touches[0]) / (_touches[1] - _touches[0]), BOUNCE_HEIGHTS[1])
			else:
				at.y = ground + hop((share - _touches[1]) / (1.0 - _touches[1]) * 0.5, _to.y - ground)
		"air":
			at.y += hop(share, AIR_HEIGHT)
	at.y = maxf(at.y, ground)
	return at


## The height of a hop [param height] metres high after [param share] of it.
static func hop(share: float, height: float) -> float:
	return 4.0 * height * share * (1.0 - share)


func _on_floor(at: Vector3) -> Vector3:
	return Vector3(at.x, floor_y + radius, at.z)


func _appear() -> void:
	_body.show()
	if _pop:
		_pop.kill()
	_body.scale = Vector3.ONE * radius * 0.4
	_pop = create_tween()
	_pop.tween_property(_body, ^"scale", Vector3.ONE * radius, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Events.play(&"hop", global_position)


func _physics_process(delta: float) -> void:
	match state:
		State.READY:
			_hop_in_place(delta)
		State.COMING:
			_come(delta)
		State.RESTING:
			for side: StringName in [&"left", &"right"]:
				if _hand_gap(side) <= reach:
					_take(side)
					break
		State.HELD:
			_follow(delta)
		State.FLYING:
			_time += delta
			var share := minf(_time / _seconds, 1.0)
			global_position = _from.lerp(_to, share) + Vector3.UP * hop(share, _arc)
			if share >= 1.0:
				state = State.IDLE
				_landed.call()
	_turn(delta)


func _hop_in_place(delta: float) -> void:
	_time += delta
	var hops := floori(_time / HOP_SECONDS)
	if hops > _touched:
		_touched = hops
		Events.play(&"ball_bounce", _from)
	if hops < HOPS:
		global_position = _from + Vector3.UP * hop(fmod(_time, HOP_SECONDS) / HOP_SECONDS, HOP_HEIGHT)
		return
	state = State.COMING
	_time = 0.0
	_touched = 0
	_nearest = {gap_m = INF, hands = "none", late_seconds = 0.0}


func _come(delta: float) -> void:
	_time += delta
	var share := _time / _seconds
	global_position = path(share)
	if _touched < _touches.size() and share >= _touches[_touched]:
		_touched += 1
		Events.play(&"ball_bounce", global_position)
	var near: StringName = &""
	var least := reach
	for side: StringName in [&"left", &"right"]:
		var space := _hand_gap(side)
		if space < _nearest.gap_m:
			_nearest = {gap_m = space, hands = String(side), late_seconds = _time - _seconds}
		if space <= least:
			least = space
			near = side
	if near:
		_take(near)
	elif share >= PAST:
		state = State.IDLE
		passed.emit(_nearest)


## How far [param side]'s hand is from its surface: the palm, the pinch or the fingertip, whichever is nearest.
func _hand_gap(side: StringName) -> float:
	var pointer := App.rig.pointer(side)
	if not pointer.can_take():
		return INF
	return minf(gap(pointer.palm().origin), minf(gap(pointer.grip().origin), gap(pointer.tip())))


func _take(side: StringName) -> void:
	var coming := state == State.COMING
	state = State.HELD
	hands = [side]
	_moves[side] = Move.new()
	_held_for = 0.0
	_lost_for = 0.0
	_grip()
	_join()
	Events.play(&"ball_catch", global_position)
	var palm := App.rig.pointer(side).palm().origin
	caught.emit({hands = holding(), late_seconds = _time - _seconds if coming else 0.0,
		hand_travel_m = palm.distance_to(_start_at[side]) if coming and _start_at[side].is_finite() else 0.0,
		at = global_position})


## "left", "right" or "both".
func holding() -> String:
	return "both" if hands.size() == 2 else String(hands[0]) if hands else "none"


## The hands that have it are others now.
func _grip() -> void:
	var point := _carry_point()
	_offset = global_position - point if point.is_finite() else Vector3.ZERO
	for side in hands:
		_moves[side].taken_at = _palm(side)


func _palm(side: StringName) -> Vector3:
	return App.rig.pointer(side).palm().origin


## The middle of the palms that hold it; infinite while one of them is not seen.
func _carry_point() -> Vector3:
	var sum := Vector3.ZERO
	for side in hands:
		sum += App.rig.pointer(side).palm().origin if App.rig.pointer(side).can_take() else Vector3.INF
	return sum / hands.size()


## A second hand comes to hold it, or one of two lets go.
func _join() -> void:
	for side: StringName in [&"left", &"right"]:
		var space := _hand_gap(side)
		if side not in hands and space <= SECOND_HAND:
			hands.append(side)
			_moves[side] = Move.new()
			_grip()
		elif hands.size() == 2 and space > LET_GO:
			hands.erase(side)
			_grip()
	if hands.size() < 2:
		return
	var one := _moves[hands[0]].taken_at
	var other := _moves[hands[1]].taken_at
	if _palm(hands[0]).distance_to(_palm(hands[1])) > one.distance_to(other) + APART:
		hands.remove_at(0 if _palm(hands[0]).distance_to(one) < _palm(hands[1]).distance_to(other) else 1)
		_grip()


func _follow(delta: float) -> void:
	_held_for += delta
	_join()
	var point := _carry_point()
	if not point.is_finite():
		_lost_for += delta
		if _lost_for >= LOST_SECONDS:
			_slip()
		return
	var since := delta + _lost_for   # since the hand was last seen
	_lost_for = 0.0
	var rest := Vector3.ZERO
	if hands.size() == 1:   # in the palm
		rest = App.rig.pointer(hands[0]).palm().basis.z.normalized() * radius
	_offset = _offset.move_toward(rest, SETTLE_SPEED * delta)
	global_position = point + _offset
	global_position.y = maxf(global_position.y, floor_y + radius)
	for side in hands:
		_watch(side, since)
	for side in hands:
		if _throws(_moves[side]):
			return


func _watch(side: StringName, since: float) -> void:
	var move := _moves[side]
	var palm := _palm(side)
	if since > MISSED_SECONDS:
		move.going = false
	elif move.last.is_finite():
		move.velocity = move.velocity.lerp((palm - move.last) / since, minf(1.0, since / SMOOTHING))
		var away := move.velocity.dot(ahead)
		if not move.going and away >= STROKE and _held_for >= HOLD_FIRST:
			move.going = true
			move.from = palm
			move.farthest = palm
			move.travel = 0.0
			move.peak = 0.0
		if move.going and (palm - move.from).dot(ahead) > move.travel:   # a hand can be far back again by the next look
			move.travel = (palm - move.from).dot(ahead)
			move.farthest = palm
		if away < STROKE * 0.5 and move.travel < TRAVEL:
			move.going = false
		move.peak = maxf(move.peak, away)
	move.last = palm


func _throws(move: Move) -> bool:
	if not move.going:
		return false
	if move.travel < TRAVEL_FULL and (move.travel < TRAVEL or move.velocity.dot(ahead) >= move.peak * SLOWING):
		return false
	var together := hands.all(func(side: StringName) -> bool: return _moves[side].going)
	state = State.IDLE
	thrown.emit({way = move.farthest - move.from, hands = holding() if together else String(_moves.find_key(move)),
		speed_mps = move.peak, travel_m = move.travel, held_seconds = _held_for})
	return true


func _slip() -> void:
	rest_at(_home)
	slipped.emit()


## Rolls as it goes, and rattles as loud as it is fast.
func _turn(delta: float) -> void:
	var step := global_position - _was
	_was = global_position
	if state != State.AWAY and step.length() > 0.0001 and step.length() < 0.2:
		var axis := Vector3.UP.cross(step)
		if axis.length() > 0.0001:
			_body.global_basis = Basis(axis.normalized(), step.length() / radius) * _body.global_basis
	if state != State.AWAY:
		var up := clampf((global_position.y - radius - floor_y) / SHADOW_GONE, 0.0, 1.0)
		var wide := radius * 2.3 * (1.0 + 0.5 * up)
		_shadow.global_transform = Transform3D(Basis.from_scale(Vector3(wide, 1.0, wide)),
			Vector3(global_position.x, floor_y + 0.003, global_position.z))
		_shadow.set_instance_shader_parameter(&"dark", SHADOW_DARK * (1.0 - up))
		_shadow.show()
	_speed = lerpf(_speed, step.length() / delta if state != State.AWAY else 0.0, minf(1.0, delta * 12.0))
	var loud := rattles and _speed > 0.04 and state != State.AWAY
	if loud and not _sound.playing:
		_sound.play(randf() * RATTLE.get_length())
	elif not loud and _sound.playing:
		_sound.stop()
	if loud:
		_sound.volume_db = linear_to_db(clampf(_speed / 0.7, 0.12, 1.0))


func _quiet() -> void:
	_speed = 0.0
	_sound.stop()


## A pause (it may be another child's head next): a held ball goes back in front of the child, one on its way
## starts again from where it hopped.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		if held():
			_slip()
		elif state in [State.READY, State.COMING]:
			_get_ready()
