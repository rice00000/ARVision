class_name CompanionPet
extends Node3D
## The child's pet on the workshop table. It stands at its place (the parent's origin), hops onto an open palm and
## back, and tries out presents when the child puts them down. Its clips (idle, ask, glad, stroked, sleep)
## are made in tools/models/pets.py.

enum Act { HOME, JUMP_UP, ON_HAND, JUMP_HOME, ASLEEP }

const SIZE := 0.115
const HAND_SIZE := 0.065
const STRETCH := 0.14
const SQUASH := 0.4
const JUMP_SECONDS := 0.5
const JUMP_LIFT := 0.12
## The body's middle over the feet, and how near a fingertip strokes it, for a model of size 1.
const BODY := 0.85
## A stroke counts again only after this long.
const STROKE_GAP := 1.2
const LOOK_ASIDE := deg_to_rad(50.0)
## How far its head turns after what it looks at.
const NECK := deg_to_rad(40.0)
## A short hop to a present and back, with time to try it in between.
const APPROACH := 0.4
const TRY_FOR := 1.0
const PILLOW := 0.02   # top of the cream cushion in a 10 cm bed (tools/models/props.py)

signal stroked

var act := Act.HOME
## What it looks at, or INF: the child.
var attention := Vector3.INF
## A quiet glance at the cauldron, only while free of a wish or a present.
var curious := Vector3.INF

var _model: Node3D
var _anim: AnimationPlayer
var _gaze: LookAtModifier3D
var _seen: Node3D   # where its eyes are on
var _clip := &"glad"
var _glad_for := 0.0
var _from := Vector3.ZERO
var _from_size := SIZE
var _size := SIZE
var _since_landing := INF
var _jump_for := 0.0
var _touching: Dictionary[StringName, bool] = {}
var _item: StringName = &""
var _stand: Node3D
var _place: Vector3
var _start_yaw: float
var _elapsed: float


static func make(item: ItemDef) -> CompanionPet:
	var pet := CompanionPet.new()
	pet.name = "CompanionPet"
	pet._model = item.scene.instantiate()
	pet._model.scale = Vector3.ONE * SIZE
	pet.add_child(pet._model)
	pet._anim = clips(pet._model)
	pet._make_gaze()
	return pet


func _make_gaze() -> void:
	_seen = Node3D.new()
	_seen.top_level = true
	add_child(_seen)
	_gaze = LookAtModifier3D.new()
	_model.find_child("Skeleton3D").add_child(_gaze)
	_gaze.bone_name = "head"
	_gaze.forward_axis = SkeletonModifier3D.BONE_AXIS_PLUS_Z
	_gaze.primary_rotation_axis = Vector3.AXIS_Y
	_gaze.use_angle_limitation = true
	_gaze.symmetry_limitation = true
	_gaze.primary_limit_angle = 2.0 * NECK
	_gaze.secondary_limit_angle = 2.0 * NECK
	_gaze.duration = 0.35
	_gaze.target_node = _gaze.get_path_to(_seen)


## The player of a pet [param model]'s clips, every one a loop.
static func clips(model: Node3D) -> AnimationPlayer:
	var player: AnimationPlayer = model.get_node(^"AnimationPlayer")
	for clip in player.get_animation_list():
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	return player


## Its feet's distance to its middle now, metres.
func body() -> float:
	return BODY * _size


func glad(seconds := 2.5, clip := &"glad") -> void:
	_clip = clip
	_glad_for = seconds


## Hops to its place from [param from] (a bubble, a palm).
func hop_home(from: Vector3) -> void:
	_jump(Act.JUMP_HOME, from)


## Back at its place at once, awake.
func settle() -> void:
	cancel_use()
	act = Act.HOME
	position = Vector3.ZERO
	attention = Vector3.INF
	_glad_for = 0.0
	_size = SIZE
	_since_landing = INF


## Try a newly placed present. The stand and pet share the mat's frame. A wish or a hand takes precedence.
func use_item(id: StringName, stand: Node3D) -> void:
	if act != Act.HOME or attention.is_finite() or not is_instance_valid(stand):
		return
	cancel_use()
	_item = id
	_stand = stand
	_place = stand.position
	_start_yaw = rotation.y
	_elapsed = 0.0


## Even midway through the bounce, the child can pick up the ball at its own spot again.
func cancel_use() -> void:
	if _item == &"":
		return
	if _item == &"toy_ball" and is_instance_valid(_stand):
		_stand.position = _place
	_item = &""
	_stand = null
	position = Vector3.ZERO
	rotation.y = _start_yaw
	_size = SIZE
	_model.scale = Vector3.ONE * SIZE
	_gaze.active = act != Act.ASLEEP


func sleep(bed: Node3D = null) -> void:
	settle()
	use_item(&"bed", bed)
	act = Act.ASLEEP


## Every frame while the pet is out. [param offer]: the palm held out, if there is one.
func live(offer: PalmOffer, delta: float, allow_touch := true) -> void:
	_gaze.active = act != Act.ASLEEP
	var look := attention if attention.is_finite() else curious
	_seen.global_position = look if look.is_finite() else App.head().global_position
	_glad_for -= delta
	match act:
		Act.HOME:
			if allow_touch:
				_feel_hands(&"")
			if attention.is_finite():
				cancel_use()
			if offer.side != &"" and offer.steady:
				_jump(Act.JUMP_UP, global_position)
			elif not _try_present(delta):
				# Make the two places behind the pet visible when arranging.
				_size = move_toward(_size, SIZE if allow_touch else HAND_SIZE, delta * 0.18)
				_look_round(look)
		Act.JUMP_UP, Act.JUMP_HOME:
			_fly(offer, delta)
		Act.ON_HAND:
			global_position = offer.at
			_look_round(look)
			if allow_touch:
				_feel_hands(offer.side)
			if offer.side == &"":
				_jump(Act.JUMP_HOME, global_position)
		Act.ASLEEP:
			if not _try_present(delta):
				_play(&"sleep")
	_since_landing += delta
	var tall := 1.0 + _spring()
	_model.scale = Vector3(1.0 / sqrt(tall), tall, 1.0 / sqrt(tall)) * _size


## Driven by the same clock as the hands. No tween can keep moving an object after it has changed places.
func _try_present(delta: float) -> bool:
	if _item == &"":
		return false
	_elapsed += delta
	var time_left := 2.0 * APPROACH + TRY_FOR - _elapsed
	if not is_instance_valid(_stand) or (act != Act.ASLEEP and time_left <= 0.0):
		cancel_use()
		return false
	# The same arc, backwards on the way home. At goodbye the pet stays on the cushion.
	var t := minf(1.0, (_elapsed if act == Act.ASLEEP else minf(_elapsed, time_left)) / APPROACH)
	var reach := smoothstep(0.0, 1.0, t)
	var play := clampf((_elapsed - APPROACH) / TRY_FOR, 0.0, 1.0)
	var side := signf(_place.x)
	# Approach side-on. At the closer-spaced rear pair, come in at an angle to clear the other stand.
	var toward := Vector3(0.8 * side, 0.0, -0.6) if _place.z < -0.1 else Vector3.RIGHT * side
	var destination := Vector3.ZERO
	var size := SIZE
	var turn := 0.0
	var clip := &"idle"
	if _item != &"bed":
		_seen.global_position = _stand.global_position + Vector3.UP * 0.05
	match _item:
		&"bed":
			destination = _place + Vector3.UP * PILLOW
			size = HAND_SIZE
			if t == 1.0:
				clip = &"sleep"
				_gaze.active = false
		&"bowl":
			destination = _place - toward * 0.074
			turn = atan2(toward.x, toward.z)
			var sip := pow(sin(play * TAU), 2)
			size = 0.087 - 0.008 * sip
			_seen.global_position.y -= 0.055 * sip
		&"toy_ball":
			destination = _place - toward * 0.10
			turn = atan2(toward.x, toward.z)
			size = 0.091
			if t == 1.0:
				clip = &"ask"   # front paw up
			var roll := clampf((play - 0.18) / 0.82, 0.0, 1.0)
			_stand.position = _place + toward * 0.024 * sin(PI * roll) \
					+ Vector3.UP * 0.025 * absf(sin(TAU * roll)) * (1.0 - roll)
		_:
			turn = side * LOOK_ASIDE
			clip = &"glad"
	position = destination * reach
	if destination != Vector3.ZERO:
		position.y += 0.06 * 4.0 * t * (1.0 - t)
	_size = lerpf(SIZE, size, reach)
	rotation.y = lerp_angle(_start_yaw, turn, reach)
	_play(clip)
	return true


## How much taller (or flatter) than usual: it stretches into a jump and gives when it lands, so it has some weight.
func _spring() -> float:
	if act in [Act.JUMP_UP, Act.JUMP_HOME]:
		return STRETCH * absf(sin(TAU * minf(1.0, _jump_for / JUMP_SECONDS)))   # going up and coming down, not at the top
	return -SQUASH * exp(-_since_landing * 7.0) * sin(_since_landing * 22.0) if _since_landing < 1.0 else 0.0


## At the child; or towards what it attends to, never turning its back on the child.
func _look_round(look: Vector3) -> void:
	var way := (App.head().global_position - global_position).slide(Vector3.UP)
	if look.is_finite():
		var aside := way.signed_angle_to((look - global_position).slide(Vector3.UP), Vector3.UP)
		way = way.rotated(Vector3.UP, clampf(aside, -LOOK_ASIDE, LOOK_ASIDE))
	_face(way)
	_play(_clip if _glad_for > 0.0 else &"ask" if attention.is_finite() else &"idle")


func _jump(kind: Act, from: Vector3) -> void:
	act = kind
	_from = from
	_from_size = _size
	cancel_use()
	global_position = from
	_size = _from_size
	_jump_for = 0.0
	_play(&"idle")
	Events.play(&"hop", from)


func _fly(offer: PalmOffer, delta: float) -> void:
	var up := act == Act.JUMP_UP
	if up and offer.side == &"":   # the hand went while it was in the air
		_jump(Act.JUMP_HOME, global_position)
		return
	_jump_for += delta
	var t := minf(1.0, _jump_for / JUMP_SECONDS)
	var to := offer.at if up else (get_parent() as Node3D).global_position
	global_position = _from.lerp(to, smoothstep(0.0, 1.0, t)) + Vector3.UP * sin(t * PI) * JUMP_LIFT
	_size = lerpf(_from_size, HAND_SIZE if up else SIZE, t)
	_face(App.head().global_position - global_position)
	if t == 1.0:
		act = Act.ON_HAND if up else Act.HOME
		_since_landing = 0.0


## A fingertip strokes it; not the hand it stands on.
func _feel_hands(carrying: StringName) -> void:
	for hand in PalmOffer.SIDES:
		var pointer := App.rig.pointer(hand)
		var inside := hand != carrying and pointer.tracked() \
				and pointer.tip().distance_to(global_position + Vector3.UP * body()) < body()
		if inside and not _touching.get(hand, false) and _glad_for <= 0.0:
			cancel_use()
			glad(STROKE_GAP, &"stroked")
			stroked.emit()
		_touching[hand] = inside


func _face(way: Vector3) -> void:
	way.y = 0.0
	if way.length() > 0.001:
		global_basis = Basis.looking_at(way, Vector3.UP, true)


func _play(clip: StringName) -> void:
	if _anim.current_animation != clip:
		_anim.play(clip, 0.15)
