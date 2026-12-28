extends Trial
## Hidden Shapes. Look around the toys, turn the carousel with a sweep and pinch a match.
## Every slot comes to the front. A child never needs to reach over the turntable.

const Carousel := preload("res://trials/stir/carousel.gd")
const AHEAD := 0.412
const BELOW := 0.173
const SAMPLE_SIZE := 0.094
const TURN_TIME := 0.55
const PINCH_NEAR := 0.022
const PAINTS := [Color("ff455f"), Color("25daba"), Color("ffb520"), Color("528aff"), Color("cf66ff")]
const SAMPLE_PAINT := Color("fff1cd")
const HELP_PAINT := Color("ffca31")

var _rng := RandomNumberGenerator.new()
var _carousel := Carousel.new()
var _sample: StirShape
var _things: Array[StirShape] = []
var _pads: Array[MeshInstance3D] = []
var _colours: Array[Color] = []
var _asked: StirShape
var _waves := 0
var _picks: Array[String] = []
var _radius := 0.0
var _rise := 0.0
var _phase := 0.0
var _angle := 0.0
var _turn_from := 0.0
var _turn_to := 0.0
var _turn_time := TURN_TIME
var _swept_from: Dictionary[StringName, Vector3] = {}
var _wave_at := -1.0
var _demo := DemoHand.new()
var _taught := false
var _lesson: Tween
var _across := 0.0
var _wrong: StirShape
var _wrong_at := -1.0
var _winning: Tween
var _selected_hand: StringName
var _near: Array[float] = []
var _mouse := false

@onready var _trails: Dictionary[StringName, SweepTrail] = {&"left": $LeftTrail, &"right": $RightTrail}


func _ready() -> void:
	super()
	add_child(_demo)
	add_child(_carousel)


func _setup(round_condition: TrialCondition) -> void:
	if not _carousel.rotor:
		var surface := App.reality.work_surface()
		var seat := App.reality.facing_surface(surface)
		var table := surface.transform.origin.y - seat.origin.y
		var up := maxf(-BELOW, table + 0.176)
		_carousel.global_transform = seat.translated_local(Vector3(0, up, -AHEAD))
		_carousel.build(up - table)
	_clear()
	_rng.randomize()
	var count := clampi(int(round_condition.value(&"things")), 2, 5)
	var size: float = round_condition.value(&"size")
	var spread: float = round_condition.value(&"sway")
	# The old sway setting now controls the vertical separation of near and far rows.
	# At higher levels the front toy hides more of the toys behind it.
	_rise = 0.023 - spread
	_radius = maxf(0.105, size * 1.02)
	_phase = 0.88 if count == 2 else (0.33 if count == 4 else 0.12)
	if _rng.randi() % 2:
		_phase = -_phase
	var kinds := StirShape.NAMES.duplicate()
	var paints := PAINTS.duplicate()
	for i in count:
		var colour: Color = paints.pop_at(_rng.randi_range(0, paints.size() - 1))
		var thing := StirShape.new(kinds.pop_at(_rng.randi_range(0, kinds.size() - 1)), size, colour)
		_carousel.add_child(thing)
		_things.append(thing)
		_near.append(0.0)
		_colours.append(colour)
		_pads.append(_carousel.pad(size * 0.38))
		# DesktopDriver reaches to a Target on mouse-down. Quest pinches use the solid directly.
		if App.xr == null and not App.sim_input.replaying:
			thing.add_child(Target.sphere(thing.kind, size * 0.39))
	_asked = _things[_rng.randi_range(0, count - 1)]
	_sample = StirShape.new(_asked.kind, SAMPLE_SIZE, SAMPLE_PAINT)
	_carousel.add_child(_sample)
	_sample.position = Carousel.LOCKET + Vector3.BACK * 0.05
	_sample.rotation = Vector3(-0.12, -0.22, 0.0)
	_place()
	round_condition.set_value(&"format", "carousel_3d")
	round_condition.set_value(&"seed", _rng.seed)
	round_condition.set_value(&"target", String(_asked.kind))
	round_condition.set_value(&"shapes", ",".join(_things.map(func(t: StirShape) -> String: return String(t.kind))))
	round_condition.set_value(&"colours", ",".join(_colours.map(func(c: Color) -> String: return c.to_html(false))))
	round_condition.set_value(&"phase", _phase)
	round_condition.set_value(&"radius_m", _radius)
	round_condition.set_value(&"rise_m", _rise)
	Events.trajectory_static.emit(&"stir_sample", _sample.global_transform, {shape = _asked.kind, size_m = SAMPLE_SIZE})
	for toy in _things:
		Events.trajectory_dynamic.emit(StringName("stir_" + String(toy.kind)), toy.get_global_transform,
			{shape = toy.kind, size_m = size, compact = true})
	instruct("Look at the shape up here. Pinch the same one down there!", false)
	if not _taught and not round_condition.help_shown() and not round_condition.probe:
		_taught = true
		say("Find the %s! Wave your hand to move them." % _asked.kind)
		if round_condition.step <= 3:
			round_condition.set_value(&"taught", true)
			_show_wave()
	else:
		say("Find the %s!" % _asked.kind)


func _clear() -> void:
	if _winning:
		_winning.kill()
		_winning = null
	for toy in _things:
		toy.free()
	for pad in _pads:
		pad.free()
	if _sample:
		_sample.free()
	_things.clear()
	_pads.clear()
	_near.clear()
	_colours.clear()
	_picks.clear()
	_swept_from.clear()
	_carousel.locket.scale = Vector3.ONE
	_turn_time = TURN_TIME
	_angle = 0.0
	_wave_at = -1.0
	_wrong_at = -1.0
	_waves = 0
	_wrong = null
	_selected_hand = &""


func focus_point() -> Vector3:
	return _carousel.global_position


func choices() -> int:
	return _things.size()


func _process(delta: float) -> void:
	super(delta)
	if not is_running():
		return
	if _turn_time < TURN_TIME:
		_turn_time = minf(TURN_TIME, _turn_time + delta)
		_angle = lerpf(_turn_from, _turn_to, smoothstep(0.0, TURN_TIME, _turn_time))
	if _wrong and seconds() - _wrong_at >= 0.55:
		_wrong.set_colour(_colours[_things.find(_wrong)])
		_wrong = null
	_reach(delta)
	_place()


## A toy tilts towards the fingers and its pool expands as it comes within pinch range.
## This is the same for every toy. Leave the stimuli untouched in fixed probes.
func _reach(delta: float) -> void:
	if condition.probe:
		return
	var touched: Array[StirShape] = []
	if _turn_time >= TURN_TIME:
		for side: StringName in [&"left", &"right"]:
			var pointer := App.rig.pointer(side)
			if pointer.tracked() and pointer.can_take():
				var toy := _pinched(pointer.grip().origin)
				if toy:
					touched.append(toy)
	for i in _things.size():
		var amount := 1.0 if _things[i] in touched and _things[i] != _wrong else 0.0
		_near[i] = move_toward(_near[i], amount, 7.0 * delta)


func _place() -> void:
	var offset := _angle + _phase + _demo_offset()
	_carousel.rotor.rotation.y = offset
	var spin := sin(PI * _turn_time / TURN_TIME)
	for i in _things.size():
		var toy := _things[i]
		var a := offset + TAU * i / _things.size()
		var x := sin(a)
		var z := cos(a)
		var lift := 0.006 * _near[i]
		var roll := -x * 0.09
		if toy == _asked and help_level > 0:
			lift = 0.014 + 0.013 * sin(6.0 * seconds())
		if toy == _wrong:
			var t := (seconds() - _wrong_at) / 0.55
			roll += 0.34 * sin(4.0 * PI * t) * (1.0 - t)
			lift += sin(PI * t) * 0.022
		toy.position = Vector3(_radius * x, _rise * z + lift + spin * 0.012, _radius * z)
		# Keep the silhouettes readable while revealing the sides as each piece passes.
		toy.rotation = Vector3(-0.22 - 0.13 * _near[i], -0.24 - x * 0.28 + spin * 0.38 * signf(_turn_to - _turn_from), roll)
		toy.scale = Vector3.ONE * (1.0 + 0.055 * _near[i])
		var pad := _pads[i]
		pad.position = Vector3(toy.position.x, Carousel.DECK + 0.004, toy.position.z)
		pad.scale = Vector3.ONE * (1.0 - lift * 5.0 + 0.25 * _near[i])


func _step_line() -> String:
	return "Find the %s!" % _asked.kind


func _show_action() -> void:
	if _waves == 0 and _turn_time >= TURN_TIME and not (_lesson and _lesson.is_running()):
		_show_wave(false)


func _show_wave(restart_hint := true) -> void:
	_end_lesson()
	_across = 0.0
	_lesson = create_tween()
	_lesson.tween_interval(1.2)
	_lesson.tween_callback(func() -> void:
		_across = 0.0
		_demo.hold(_shown_hand))
	_lesson.tween_interval(DemoHand.FADE_SECONDS)
	_lesson.tween_property(self, ^"_across", 1.0, 1.3).set_trans(Tween.TRANS_SINE)
	_lesson.tween_callback(_demo.stop)
	if restart_hint:
		_lesson.tween_callback(_arm_hint)


func _replay_tutorial(text: String) -> void:
	say(text)
	if _turn_time >= TURN_TIME and help_level == 0:
		_show_wave()


func _shown_hand() -> Vector3:
	return _carousel.to_global(Vector3(lerpf(-0.12, 0.12, _across), -0.058, 0.155))


func _demo_offset() -> float:
	return 0.46 * sin(PI * _across) if _lesson and _lesson.is_running() else 0.0


func _end_lesson() -> void:
	if _lesson:
		_lesson.kill()
		_lesson = null
		_demo.stop()


func _input(event: InputEvent) -> void:
	if App.xr == null and event is InputEventMouseMotion and not App.sim_input.replaying:
		_mouse = true


func _on_sweeping(hand: StringName, from: Vector3, to: Vector3, duration: float) -> void:
	if _mouse and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	var across := _carousel.global_basis.x.dot((to - from).normalized())
	if seconds() - duration < 0.35 or absf(across) < 0.82 or not App.rig.pointer(hand).can_take():
		return
	_trails[hand].show_sweep(from, to)
	var started := seconds() - duration
	if _swept_from.get(hand, Vector3.INF) == from and absf(started - _wave_at) < 0.1:
		return
	if _turn_time < TURN_TIME or started < _wrong_at + 0.32:
		return
	_swept_from[hand] = from
	_wave_at = started
	_waves += 1
	step_changed()
	if _waves <= _things.size():
		_arm_hint()
	var direction := signf(across)
	_turn(direction)
	Events.report(&"stir_wave", {trial = condition.trial, round = condition.round_index,
		round_id = condition.round_id, direction = direction, hand = hand, waves = _waves})


func _turn(slots: float) -> void:
	_turn_from = _angle + _demo_offset()
	_end_lesson()
	_turn_to = _angle + slots * TAU / _things.size()
	_turn_time = 0.0
	Events.play(&"slide", focus_point())


## Score the body at the actual pinch, even mid-turn. No preference for the target or for movement.
func _pinched(point: Vector3) -> StirShape:
	var best: StirShape
	var least := INF
	for toy in _things:
		var centre := point.distance_to(toy.global_position)
		if centre > toy.size * 0.8 + PINCH_NEAR:
			continue
		var gap := toy.gap_at(point)
		var score := gap + centre * 0.025
		if gap <= PINCH_NEAR and score < least:
			least = score
			best = toy
	return best


func at_hand(pinch: Vector3) -> bool:
	return _pinched(pinch) != null or _sample.gap_at(pinch) <= PINCH_NEAR


func _on_button(hand: StringName, action: StringName, pressed: bool) -> void:
	var pointer := App.rig.pointer(hand)
	if action != &"trigger_click" or not pressed or not pointer.tracked():
		return
	var point := pointer.grip().origin
	var toy := _pinched(point)
	if toy:
		_selected_hand = hand
		_pick(toy)
	elif _sample.gap_at(point) <= PINCH_NEAR:
		fumbles += 1
		say("This one only shows you. Pinch the same one down here!")
		var bounce := _sample.create_tween()
		bounce.tween_property(_sample, ^"scale", Vector3.ONE * 1.13, 0.12)
		bounce.tween_property(_sample, ^"scale", Vector3.ONE, 0.2)


func _pick(toy: StirShape) -> void:
	_end_lesson()
	_picks.append(String(toy.kind))
	condition.set_value(&"waves", _waves)
	condition.set_value(&"turning", _turn_time < TURN_TIME)
	Events.trajectory_marker.emit(&"stir_pick", {shape = toy.kind, hand = _selected_hand, pose = toy.global_transform})
	pick(_asked.kind, toy.kind)
	if toy == _asked:
		judge(&"good", toy.global_position)
		say("Yes! That's the %s." % toy.kind)
		_win()
		finish(true, {picks = _picks.duplicate(), waves = _waves})
		return
	judge(&"bad", toy.global_position)
	count_try()
	say("That's the %s. Find the %s!" % [toy.kind, _asked.kind])
	if _wrong:
		_wrong.set_colour(_colours[_things.find(_wrong)])
	_wrong = toy
	_wrong_at = seconds()
	toy.set_colour(Color("b6b5cd"))


## Let the toy follow a short pull, then catch it in the locket even if the hand disappears.
func _win() -> void:
	_winning = create_tween()
	var start := _asked.position
	var turn := _asked.rotation
	_winning.tween_method(func(t: float) -> void:
		if _selected_hand != &"":
			var pointer := App.rig.pointer(_selected_hand)
			if pointer.tracked() and pointer.hand_closed():
				var pull := _carousel.to_local(pointer.grip().origin) - start
				_asked.position = start + pull.limit_length(0.065) * t
		_asked.scale = Vector3.ONE * (1.0 + 0.1 * t)
	, 0.0, 1.0, 0.18)
	_winning.tween_callback(_fly_to_locket.bind(turn))


func _fly_to_locket(turn: Vector3) -> void:
	var launch := _asked.position
	_winning = create_tween()
	_winning.tween_method(func(t: float) -> void:
		_asked.position = launch.lerp(_sample.position, t) + Vector3(0, 0.066, 0.032) * sin(PI * t)
		_asked.rotation = turn.lerp(_sample.rotation, t) + Vector3.UP * TAU * t
		_asked.scale = Vector3.ONE * lerpf(1.1, SAMPLE_SIZE / _asked.size, t)
		if t > 0.65:
			_sample.hide()
	, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	_winning.tween_property(_carousel.locket, ^"scale", Vector3.ONE * 1.17, 0.12)
	_winning.tween_property(_carousel.locket, ^"scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK)


func _hint(level: int) -> void:
	# Rotate the target into comfortable reach by the shorter route, then let it bob.
	var home := -TAU * _things.find(_asked) / _things.size()
	var slots := angle_difference(_angle, home) * _things.size() / TAU
	if absf(slots) > 0.001 or _turn_time < TURN_TIME or _demo_offset() > 0.001:
		_turn(slots)
	else:
		_end_lesson()
	if level >= 2:
		_asked.set_colour(HELP_PAINT)
	say("Look, the %s is moving. Pinch it!" % _asked.kind)
	# Feedback draws its dot 10 cm overhead. Land it on the destination pool, not over
	# the old slot, which will contain a different toy by the time the hint is heard.
	var pool := Vector3(sin(_phase) * _radius, Carousel.DECK + 0.012, cos(_phase) * _radius)
	judge(&"hint", _carousel.to_global(pool) - Vector3.UP * 0.1)


func _teardown() -> void:
	_end_lesson()


func layout() -> Dictionary:
	var front := _things[0]
	for toy in _things:
		if toy.position.z > front.position.z:
			front = toy
	var things: Array[Dictionary] = []
	for toy in _things:
		things.append({key = String(toy.kind), centre = toy.global_position, clear = toy.global_position, front = toy == front})
	return {asked = String(_asked.kind), waves = _waves, turning = _turn_time < TURN_TIME,
		sample = _sample.global_position, things = things}
