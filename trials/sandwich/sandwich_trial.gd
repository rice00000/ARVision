extends Trial
## Copy a sandwich, layer by layer, from a sample.
## Hints: 1 a spoken tip on where to look, 2 the piece that comes next hops, until the round is done.

const Visuals := preload("res://trials/sandwich/sandwich_visuals.gd")
const Serving := preload("res://trials/sandwich/sandwich_serving.gd")
const Sample := preload("res://trials/sandwich/sandwich_sample.gd")
const INTRO := [
	"Make the same sandwich. Start at the bottom.",
	"Look at the side of the sandwich. Copy it from the bottom up.",
	"Look from both sides. You can tap the stand to turn it.",
]
const PLATE := Vector3(0.167, 0.004, -0.160)
const SAMPLE := Vector3(0.167, 0.0, -0.369)
const WELL_POSITIONS: Array[Vector3] = [Vector3(-0.25, 0.005, -0.283), Vector3(-0.087, 0.005, -0.283),
	Vector3(-0.25, 0.005, -0.119), Vector3(-0.087, 0.005, -0.119)]
## How high the tray is over the table.
const ON_TRAY := 0.026
const RELEASE_DELAY := 0.12
const DROP_RADIUS := 0.102
const TAKE_PAUSE := 0.32

var _counter: Node3D
var _sample: Sample
var _introduced: Array[int] = []
var _turn_at := 0.0
var _stack: Node3D
var _serving: Node3D
var _recipe: Array[String] = []
var _layers: Array[Node3D] = []
var _things: Dictionary[String, Target] = {}
var _homes: Dictionary[String, Transform3D] = {}
var _moves: Dictionary[String, Tween] = {}
var _stack_height := 0.0
var _placed := 0
var _assembly_seconds := 0.0
var _held := ""
var _hand: StringName
var _offset := Vector3.ZERO
var _release_at := -1.0
var _take_at := 0.0
var _hop := Hop.new()


func _setup(round_condition: TrialCondition) -> void:
	_clear()
	var table := App.reality.work_surface()
	var seat := App.reality.facing_surface(table)
	var eye_height := seat.origin.y - App.rig.global_position.y
	var reach_scale := clampf(eye_height / 1.22, 0.83, 1.0)
	var below := seat.origin.y - table.transform.origin.y - 0.02
	var setback := clampf(0.4 * (eye_height - 1.0), 0.02, 0.07)
	_counter = Node3D.new()
	_counter.name = "Counter"
	add_child(_counter)
	_counter.global_transform = seat.translated_local(Vector3(0, -below, -setback)).scaled_local(Vector3.ONE * reach_scale)
	_recipe = ["lettuce", "tomato", "cheese", "cucumber", "pepper"]
	_recipe.shuffle() # fewer fillings are easier
	_recipe = _recipe.slice(0, roundi(round_condition.value(&"fillings")))
	_recipe.append("bread")
	var tray := _recipe.duplicate()
	tray.shuffle()
	round_condition.set_value(&"recipe", _recipe.duplicate())
	round_condition.set_value(&"tray_order", tray.duplicate())
	Visuals.counter(_counter, WELL_POSITIONS.slice(0, tray.size()), PLATE)   # no empty places: they look like something is missing
	var variant := clampi(roundi(round_condition.value(&"sample")), 0, Sample.MODES.size() - 1)
	var view := clampi(roundi(round_condition.value(&"observation", 2.0)), 0, Sample.OBSERVATIONS.size() - 1)
	var first := variant not in _introduced
	var show_turn := first and variant > 0 and view == 2 and use_progress and not round_condition.probe
	round_condition.set_value(&"sample_mode", Sample.MODES[variant])
	round_condition.set_value(&"observation_mode", Sample.OBSERVATIONS[view])
	round_condition.set_value(&"sample_demo", show_turn)
	_sample = Sample.new()
	_sample.name = "Sample"
	_counter.add_child(_sample)
	_sample.position = SAMPLE
	_sample.build(_recipe, round_condition, seat.origin, show_turn, seconds)
	_stack = Node3D.new()
	_stack.name = "Stack"
	_counter.add_child(_stack)
	_stack.position = PLATE + Vector3.UP * 0.014
	var toast := Visuals.model("bread")
	_stack.add_child(toast)
	_layers.append(toast)
	_stack_height = Visuals.SIZES["bread"].y
	for index in tray.size():
		_add_ingredient(tray[index], WELL_POSITIONS[index])
	_serving = Serving.new()
	_counter.add_child(_serving)
	_serving.position = PLATE
	_serving.completed.connect(_served)
	var line: String = INTRO[1 if variant == 2 and view != 2 else variant]
	instruct(line, false)
	if first:
		_introduced.append(variant)
		say(line)


func _add_ingredient(key: String, at: Vector3) -> void:
	var size: Vector3 = Visuals.SIZES[key]
	var thing := Target.new()
	thing.id = StringName("sandwich_" + key)
	thing.name = String(thing.id)
	var shape := BoxShape3D.new()
	shape.size = size + Vector3(0.010, 0.020, 0.010)
	var hitbox := CollisionShape3D.new()
	hitbox.shape = shape
	thing.add_child(hitbox)
	var model := Visuals.model(key)
	thing.add_child(model)
	model.position.y = -size.y * 0.5
	_counter.add_child(thing)
	ContactShadow.under(thing, size.x, ON_TRAY)
	thing.position = at + Vector3.UP * size.y * 0.5
	thing.rotation.y = randf_range(-0.16, 0.16)
	_things[key] = thing
	_homes[key] = thing.transform


func _on_selected(_hand_id: StringName, target: Target, _from: Vector3, _direction: Vector3) -> void:
	_try_turn(target)


func _on_touched(_hand_id: StringName, target: Target) -> void:
	_try_turn(target)


func _try_turn(target: Target) -> void:
	if target and target == _sample.button and not _celebrating and _held.is_empty() and seconds() >= _turn_at:
		_turn_at = seconds() + 0.65
		_sample.turn()


func _on_button(hand: StringName, action: StringName, pressed: bool) -> void:
	if action != &"trigger_click" or _celebrating:
		return
	var pointer := App.rig.pointer(hand)
	if not pressed:
		if hand == _hand:
			_things[_held].global_position = pointer.grip().origin + _offset
			_release_at = seconds() + RELEASE_DELAY
		return
	if hand == _hand:
		_release_at = -1.0
		return
	if not _held.is_empty() or seconds() < _take_at or not pointer.tracked():
		return
	var grip := pointer.grip().origin
	var best := INF
	for key: String in _things:
		var thing := _things[key]
		if thing.get_parent() == _stack or _moves.has(key):
			continue
		var local := thing.to_local(_hop.reach(thing, grip))
		var half: Vector3 = Visuals.SIZES[key] * 0.5 + Vector3(0.020, 0.029, 0.020)
		var gap := local.length_squared()
		if absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z and gap < best:
			best = gap
			_held = key
	if not _held.is_empty():
		step_changed()
		_hand = hand
		var thing := _things[_held]
		_hop.caught(thing, grip)
		_hop.stop()
		_offset = thing.global_position - grip
		Events.play(&"grab", thing.global_position)
		Events.report(&"sandwich_taken", {ingredient = _held, hand = hand})


func _step_line() -> String:
	if _placed > 0:
		return "Look at the other sandwich. Start at the bottom. What comes next?"
	return _instruction


func _physics_process(_delta: float) -> void:
	if not is_running() or _celebrating:
		return
	_sample.observe()
	if _held.is_empty():
		return
	var pointer := App.rig.pointer(_hand)
	if not pointer.tracked():
		fumbles += 1
		_return_held()
	elif _release_at < 0.0:
		_things[_held].global_position = pointer.grip().origin + _offset
		carrying(_hand, _things[_held].global_position)
	elif seconds() >= _release_at:
		_drop()


func _drop() -> void:
	var key := _held
	var thing := _things[key]
	var at := thing.global_position
	var offset := _stack.to_local(at) - Vector3.UP * _stack_height
	_release()
	if Vector2(offset.x, offset.z).length() > DROP_RADIUS or offset.y < -0.062 or offset.y > 0.155:
		fumbles += 1
		Events.play(&"slide", at)
		_move(key, _homes[key])
		_refresh_hint()
		return
	var expected := _recipe[_placed]
	var correct := key == expected
	_sample.observe("answer", answers + 1)
	pick(expected, key)
	Events.report(&"sandwich_layer", {layer = _placed + 2, target = expected, ingredient = key, correct = correct})
	if not correct:
		count_try()
		judge(&"bad", _stack.to_global(Vector3.UP * _stack_height))
		say("Not that one. Look at the other sandwich. What comes next?")
		_move(key, _homes[key])
		_refresh_hint()
		return
	thing.reparent(_stack)
	thing.collision_layer = 0
	_layers.append(thing)
	var size: Vector3 = Visuals.SIZES[key]
	var turn := 0.18 if key == "cheese" else 0.0
	var to := Transform3D(Basis(Vector3.UP, turn), Vector3.UP * (_stack_height + size.y * 0.5))
	_move(key, to)
	_stack_height += size.y
	_placed += 1
	Events.play(&"place", _stack.to_global(to.origin))
	judge(&"good", _stack.to_global(to.origin))
	if _placed == _recipe.size():
		_celebrating = true
		_sample.stop()
		_assembly_seconds = snappedf(seconds(), 0.01)
		_hint_at = 0.0
		say("Look at what you made!")
		_serving.start(_stack, _layers, _sample)
	else:
		help_worked()
		_refresh_hint()


func _move(key: String, to: Transform3D) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_moves[key] = tween
	tween.tween_property(_things[key], ^"transform", to, 0.23)
	tween.finished.connect(func() -> void: _moves.erase(key))


func _served() -> void:
	finish(true, {assembly_seconds = _assembly_seconds, ending = "served"})


func _hint(level: int) -> void:
	if level == 1:
		say("Look at the other sandwich. Start at the bottom. What comes next?")
	_refresh_hint()


## The next piece hops in the tray, unless a hand holds something.
func _refresh_hint() -> void:
	_hop.stop()
	if help_level >= 2 and _held.is_empty():
		var next := _recipe[_placed]
		_hop.start(_things[next], _counter.to_global(_homes[next].origin))


func _release() -> void:
	step_changed()
	_held = ""
	_hand = &""
	_release_at = -1.0
	_take_at = seconds() + TAKE_PAUSE


func _return_held() -> void:
	_things[_held].transform = _homes[_held]
	_release()
	_refresh_hint()


func _on_tracking(hand: StringName, tracked: bool) -> void:
	if not tracked and hand == _hand:
		fumbles += 1
		_return_held()


func _notification(what: int) -> void:
	super._notification(what)
	if what == NOTIFICATION_PAUSED and not _held.is_empty():
		_return_held()


func _teardown() -> void:
	if not _held.is_empty():
		_return_held()
	_hop.stop()
	_sample.stop()
	_serving.stop()


func _clear() -> void:
	for tween: Tween in _moves.values():
		tween.kill()
	_moves.clear()
	if _counter:
		_counter.free()
	_things.clear()
	_homes.clear()
	_layers.clear()
	_placed = 0
	_take_at = 0.0
	_turn_at = 0.0


func choices() -> int:
	return _recipe.size() - _placed


func focus_point() -> Vector3:
	var height := 0.086 if condition.value(&"sample_mode") == "layered" else 0.135
	return _counter.to_global(Vector3(0.014, height, -0.24))


func layout() -> Dictionary:
	var things := []
	for key: String in _things:
		var thing := _things[key]
		things.append({key = key, centre = thing.global_position, home = _counter.to_global(_homes[key].origin),
			thickness = Visuals.SIZES[key].y * _counter.scale.x, placed = thing.get_parent() == _stack,
			carried = _hand if key == _held else &""})
	return {things = things, recipe = _recipe.duplicate(), placed = _placed, celebrating = _celebrating,
		stage = _serving.phase, plate = _stack.to_global(Vector3.UP * (_stack_height + 0.017)),
		sample = _sample.centre(), sample_mode = condition.value(&"sample_mode"), sample_turns = _sample.turns,
		turn_button = _sample.button.global_position if _sample.button else null,
		focus = focus_point(), release_delay = RELEASE_DELAY}
