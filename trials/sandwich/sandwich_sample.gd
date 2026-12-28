extends Node3D
## The recipe is shown in one of three ways. The stand never reads the child's
## answers or turns toward the next correct ingredient.

const Visuals := preload("res://trials/sandwich/sandwich_visuals.gd")
const MODES := ["layered", "whole", "multi_angle"]
const OBSERVATIONS := ["fixed", "preset", "free"]
const SIDE := 0.93
const WIDTH := 1.18
const HEIGHT := 1.50

var button: UITarget
var turns := 0
var _mount: Node3D
var _rotor: Node3D
var _motion: Tween
var _tilt: Tween
var _next_side := 1
var _condition: TrialCondition
var _min_angle := INF
var _max_angle := -INF
var _side_angle := SIDE
var _source := "none"
var _last_head := Transform3D.IDENTITY
var _last_yaw := 0.0
var _last_time := -1.0
var _clock: Callable


func build(recipe: Array[String], settings: TrialCondition, eye: Vector3, demonstrate: bool, clock: Callable) -> void:
	_condition = settings
	_clock = clock
	var mode: String = settings.value(&"sample_mode")
	var observation: String = settings.value(&"observation_mode")
	_mount = Node3D.new()
	add_child(_mount)
	_rotor = Node3D.new()
	_mount.add_child(_rotor)
	if mode == "layered":
		_side_angle = 0.58
		_mount.position.y = 0.147
		var board := Node3D.new()
		_rotor.add_child(board)
		board.position.y = -0.147
		Visuals.sample(board, recipe)
		if observation == "free":
			_add_button(Vector3(-0.144, 0.09, 0.064))
	else:
		_stack(recipe, settings, eye, mode, observation == "free")
	settings.set_value(&"sample_turns", 0)
	settings.set_value(&"sample_initial_yaw_deg", 0.0)
	settings.set_value(&"sample_base_yaw_deg", snappedf(rad_to_deg(rotation.y), 0.1))
	if observation == "preset":
		var angle := snappedf(rad_to_deg(_side_angle), 0.1)
		settings.set_value(&"sample_preset_deg", [angle, -angle, 0.0])
	var pitch := _mount.rotation.x
	if demonstrate and mode == "whole":
		_mount.rotation.x = 0
		_source = "demo"
	observe("start")
	if observation == "preset":
		_tour(true)
	elif demonstrate:
		if mode == "multi_angle":
			_tour(false)
		else:
			# An early manual turn should never strand the stand halfway through its tilt.
			_tilt = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_tilt.tween_property(_mount, ^"rotation:x", pitch, 1.2)
			_tilt.tween_callback(observe.bind("tilted"))


func _stack(recipe: Array[String], settings: TrialCondition, eye: Vector3, mode: String, interactive: bool) -> void:
	var wrapped := mode == "multi_angle"
	var layers: Array[String] = ["bread"]
	layers.append_array(recipe)
	var height := 0.0
	for key in layers:
		height += Visuals.SIZES[key].y * HEIGHT
	# Aim the edge at the seated starting pose. Keep it fixed in the room so
	# that moving one's head changes the view, even without using the stand.
	var local_eye := to_local(eye)
	var middle := clampf(local_eye.y - 0.16, 0.20, 0.30)
	var pitch := clampf(atan2(local_eye.y - middle, Vector2(local_eye.x, local_eye.z).length()) - 0.06, 0.0, 0.46)
	rotation.y = atan2(local_eye.x, local_eye.z)
	_mount.position.y = middle
	_mount.rotation.x = -pitch
	var bottom := -height * 0.5
	_stand(middle + bottom, bottom)
	if interactive:
		_add_button(Vector3(0, (middle + bottom) * 0.53, 0.081))
	var side := 1 if settings.round_index % 2 == 0 else -1
	var offsets := []
	for key in layers:
		var layer := Visuals.model(key)
		_rotor.add_child(layer)
		layer.scale = Vector3(WIDTH, HEIGHT, WIDTH)
		layer.position.y = bottom
		if key != "bread":
			layer.rotation.y = 0.18 if key == "cheese" else 0.0
			if wrapped:
				layer.position.x = side * 0.022
				side = -side
			offsets.append(roundi(layer.position.x * 1000))
		bottom += Visuals.SIZES[key].y * HEIGHT
	settings.set_value(&"sample_offsets_mm", offsets)
	settings.set_value(&"sample_pitch_deg", snappedf(rad_to_deg(_mount.rotation.x), 0.1))
	if wrapped:
		_wrap(height)


func _stand(top: float, bottom: float) -> void:
	var dark := Visuals.material(Visuals.DEEP)
	var teal := Visuals.material(Visuals.TEAL)
	var gold := Visuals.material(Visuals.GOLD)
	Visuals.disc(self, 0.093, 0.014, Vector3.UP * 0.007, dark)
	Visuals.disc(self, 0.080, 0.008, Vector3.UP * 0.017, gold)
	Visuals.disc(self, 0.039, top - 0.020, Vector3.UP * (top + 0.020) * 0.5, teal)
	Visuals.disc(_mount, 0.118, 0.014, Vector3.UP * (bottom - 0.012), dark)
	Visuals.disc(_mount, 0.116, 0.005, Vector3.UP * (bottom - 0.006), gold)
	Visuals.disc(_mount, 0.109, 0.004, Vector3.UP * (bottom - 0.002), Visuals.material(Visuals.CREAM))


func _add_button(at: Vector3) -> void:
	button = UITarget.new()
	button.name = "TurnSample"
	button.id = &"sandwich_turn"
	button.show_ray = false
	button.collision_layer = Pointer.TARGET_LAYER | Pointer.UI_LAYER
	var hit := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.129, 0.065, 0.023)
	hit.shape = shape
	button.add_child(hit)
	add_child(button)
	button.position = at
	button.rotation.x = -0.40
	HomeUI.box(button, Vector3(0.125, 0.06, 0.019), Vector3.ZERO, HomeUI.GOLD)
	for sign_x in [-1, 1]:
		for sign_y in [-1, 1]:
			var stroke := HomeUI.box(button, Vector3(0.025, 0.008, 0.006),
				Vector3(sign_x * 0.03, sign_y * 0.008, 0.012), HomeUI.INK)
			stroke.rotation.z = -sign_x * sign_y * 0.8


## A paper band crosses the front and top. With alternating overhangs, the
## exposed rim of one filling widens as the other disappears behind the band.
func _wrap(height: float) -> void:
	var paper := Visuals.material(Visuals.CREAM)
	var trim := Visuals.material(Visuals.TEAL)
	Visuals.box(_rotor, Vector3(0.089, height, 0.002), Vector3(0, 0, 0.085), paper)
	Visuals.box(_rotor, Vector3(0.089, 0.002, 0.17), Vector3.UP * height * 0.5, paper)
	Visuals.box(_rotor, Vector3(0.089, height, 0.002), Vector3(0, 0, -0.085), paper)
	for side in [-1, 1]:
		Visuals.box(_rotor, Vector3(0.004, height, 0.001), Vector3(side * 0.037, 0, 0.0865), trim)
		Visuals.box(_rotor, Vector3(0.004, 0.001, 0.17), Vector3(side * 0.037, height * 0.5 + 0.0015, 0), trim)
	var seal := Visuals.disc(_rotor, 0.024, 0.003, Vector3(0, 0, 0.088), trim)
	seal.rotation.x = PI * 0.5
	var mark := Visuals.spark(_rotor, Visuals.GOLD)
	mark.position.z = 0.09
	mark.scale = Vector3.ONE * 1.95


func _tour(loop: bool) -> void:
	_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if loop:
		_motion.set_loops()
		_motion.tween_interval(1.0)
	for angle: float in [_side_angle, -_side_angle, 0.0]:
		_motion.tween_callback(_begin_turn.bind("preset" if loop else "demo", angle))
		_motion.tween_property(_rotor, ^"rotation:y", angle, 0.95)
		_motion.tween_callback(observe.bind("settled"))
		_motion.tween_interval(1.0 if loop else 0.32)


func _begin_turn(source: String, goal: float) -> void:
	_source = source
	observe("turn", 0, rad_to_deg(goal))


func turn() -> void:
	if not button or button.collision_layer == 0:
		return
	if _motion:
		_motion.kill()
	if turns == 0 and _rotor.rotation.y > _side_angle * 0.5:
		_next_side = -1
	var angle := _next_side * _side_angle
	_next_side *= -1
	turns += 1
	_condition.set_value(&"sample_turns", turns)
	_begin_turn("child", angle)
	_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_property(_rotor, ^"rotation:y", angle, 0.60)
	_motion.tween_callback(observe.bind("settled"))
	Events.play(&"slide", global_position)


## Head pose in metres relative to a stationary frame at the sample centre.
## Rotation of the example never counts as a head movement. No MCAP dependency.
func observe(event := "", answer := 0, goal := NAN) -> void:
	var head := global_basis.orthonormalized().inverse() * (App.head().global_position - centre())
	var angle := snappedf(rad_to_deg(atan2(head.x, head.z)), 0.1)
	if angle < _min_angle:
		_min_angle = angle
		_condition.set_value(&"sample_view_min_deg", angle)
	if angle > _max_angle:
		_max_angle = angle
		_condition.set_value(&"sample_view_max_deg", angle)
	var now: float = _clock.call()
	if event.is_empty() and now - _last_time < 0.18:
		return
	var facing := global_basis.orthonormalized().inverse() * App.head().global_basis.orthonormalized()
	var yaw := _rotor.rotation.y
	if event.is_empty():
		if head.distance_to(_last_head.origin) >= 0.025 or facing.z.angle_to(_last_head.basis.z) >= deg_to_rad(6):
			event = "head"
		elif absf(yaw - _last_yaw) >= deg_to_rad(8):
			event = "rotation"
		else:
			return
	_last_head = Transform3D(facing, head)
	_last_yaw = yaw
	_last_time = now
	var q := facing.get_rotation_quaternion()
	var row := {round_id = _condition.round_id, seconds = snappedf(now, 0.001), event = event,
		sample_mode = _condition.value(&"sample_mode"), observation_mode = _condition.value(&"observation_mode"),
		source = _source, yaw_deg = snappedf(rad_to_deg(yaw), 0.1), pitch_deg = snappedf(rad_to_deg(_mount.rotation.x), 0.1),
		x_m = head.x, y_m = head.y, z_m = head.z, qx = q.x, qy = q.y, qz = q.z, qw = q.w}
	if answer > 0:
		row.answer = answer
	if is_finite(goal):
		row.goal_deg = snappedf(goal, 0.1)
	Events.report(&"sandwich_view", row)


func stop() -> void:
	if _tilt:
		_tilt.kill()
	if _motion:
		_motion.kill()
	if button:
		button.collision_layer = 0


func centre() -> Vector3:
	return _mount.global_position
