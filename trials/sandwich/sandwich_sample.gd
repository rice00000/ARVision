extends Node3D
## The recipe is shown in one of three ways. The stand never reads the child's
## answers or turns toward the next correct ingredient.

const Visuals := preload("res://trials/sandwich/sandwich_visuals.gd")
const MODES := ["layered", "whole", "multi_angle"]
const SIDE := 0.93
const WIDTH := 1.18
const HEIGHT := 1.50

var button: UITarget
var turns := 0
var _mount: Node3D
var _rotor: Node3D
var _motion: Tween
var _next_side := 1
var _condition: TrialCondition
var _min_angle := INF
var _max_angle := -INF


func build(recipe: Array[String], settings: TrialCondition, eye: Vector3, demonstrate: bool) -> void:
	_condition = settings
	var mode: String = settings.value(&"sample_mode")
	if mode == "layered":
		Visuals.sample(self, recipe)
		return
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
	_mount = Node3D.new()
	add_child(_mount)
	_mount.position.y = middle
	_mount.rotation.x = -pitch
	_rotor = Node3D.new()
	_mount.add_child(_rotor)
	var bottom := -height * 0.5
	_stand(middle + bottom, bottom, wrapped)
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
	settings.set_value(&"sample_pitch_deg", snappedf(rad_to_deg(pitch), 0.1))
	settings.set_value(&"sample_turns", 0)
	if wrapped:
		_wrap(height)
	observe()
	if demonstrate:
		_demonstrate(wrapped, pitch)


func _stand(top: float, bottom: float, wrapped: bool) -> void:
	var dark := Visuals.material(Visuals.DEEP)
	var teal := Visuals.material(Visuals.TEAL)
	var gold := Visuals.material(Visuals.GOLD)
	Visuals.disc(self, 0.093, 0.014, Vector3.UP * 0.007, dark)
	Visuals.disc(self, 0.080, 0.008, Vector3.UP * 0.017, gold)
	Visuals.disc(self, 0.039, top - 0.020, Vector3.UP * (top + 0.020) * 0.5, teal)
	Visuals.disc(_mount, 0.118, 0.014, Vector3.UP * (bottom - 0.012), dark)
	Visuals.disc(_mount, 0.116, 0.005, Vector3.UP * (bottom - 0.006), gold)
	Visuals.disc(_mount, 0.109, 0.004, Vector3.UP * (bottom - 0.002), Visuals.material(Visuals.CREAM))
	if not wrapped:
		return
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
	button.position = Vector3(0, top * 0.53, 0.081)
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


func _demonstrate(wrapped: bool, pitch: float) -> void:
	_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if wrapped:
		for angle in [SIDE, -SIDE, 0.0]:
			_motion.tween_property(_rotor, ^"rotation:y", angle, 0.95)
			_motion.tween_interval(0.32)
	else:
		_mount.rotation.x = 0
		_motion.tween_property(_mount, ^"rotation:x", -pitch, 1.2)


func turn() -> void:
	if _motion:
		_motion.kill()
	var angle := _next_side * SIDE
	_next_side *= -1
	turns += 1
	_condition.set_value(&"sample_turns", turns)
	_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_property(_rotor, ^"rotation:y", angle, 0.60)
	Events.play(&"slide", global_position)
	Events.report(&"sandwich_turn", {round_id = _condition.round_id, turn = turns, yaw_deg = rad_to_deg(angle)})


func observe() -> void:
	if not _mount:
		return
	var local := _mount.to_local(App.head().global_position)
	var angle := snappedf(rad_to_deg(atan2(local.x, local.z)), 0.1)
	if angle < _min_angle:
		_min_angle = angle
		_condition.set_value(&"sample_view_min_deg", angle)
	if angle > _max_angle:
		_max_angle = angle
		_condition.set_value(&"sample_view_max_deg", angle)


func stop() -> void:
	if _motion:
		_motion.kill()
	if button:
		button.collision_layer = 0


func centre() -> Vector3:
	return _mount.global_position if _mount else to_global(Vector3.UP * 0.147)
