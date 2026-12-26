class_name CompanionPet
extends Node3D
## The child's pet on the workshop table. It stands at its place (the parent's origin), hops onto an open palm and
## back, and is glad when stroked or helped. It breathes, blinks and looks up at the child, but never walks about:
## nothing in the hub travels by itself. Its clips (idle, ask, glad, stroked, sleep) are made in tools/models/pets.py.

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

signal stroked

var act := Act.HOME
## What it looks at, or INF: the child.
var attention := Vector3.INF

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
	act = Act.HOME
	position = Vector3.ZERO
	attention = Vector3.INF
	_glad_for = 0.0
	_size = SIZE
	_since_landing = INF


func sleep() -> void:
	settle()
	act = Act.ASLEEP


## Every frame while the pet is out. [param offer]: the palm held out, if there is one.
func live(offer: PalmOffer, delta: float) -> void:
	_gaze.active = act != Act.ASLEEP
	_seen.global_position = attention if attention.is_finite() else App.head().global_position
	_glad_for -= delta
	match act:
		Act.HOME:
			_look_round()
			_feel_hands(&"")
			if offer.side != &"" and offer.steady:
				_jump(Act.JUMP_UP, global_position)
		Act.JUMP_UP, Act.JUMP_HOME:
			_fly(offer, delta)
		Act.ON_HAND:
			global_position = offer.at
			_look_round()
			_feel_hands(offer.side)
			if offer.side == &"":
				_jump(Act.JUMP_HOME, global_position)
		Act.ASLEEP:
			_play(&"sleep")
	_since_landing += delta
	var tall := 1.0 + _spring()
	_model.scale = Vector3(1.0 / sqrt(tall), tall, 1.0 / sqrt(tall)) * _size


## How much taller (or flatter) than usual: it stretches into a jump and gives when it lands, so it has some weight.
func _spring() -> float:
	if act in [Act.JUMP_UP, Act.JUMP_HOME]:
		return STRETCH * absf(sin(TAU * minf(1.0, _jump_for / JUMP_SECONDS)))   # going up and coming down, not at the top
	return -SQUASH * exp(-_since_landing * 7.0) * sin(_since_landing * 22.0) if _since_landing < 1.0 else 0.0


## At the child; or towards what it attends to, never turning its back on the child.
func _look_round() -> void:
	var way := (App.head().global_position - global_position).slide(Vector3.UP)
	if attention.is_finite():
		var aside := way.signed_angle_to((attention - global_position).slide(Vector3.UP), Vector3.UP)
		way = way.rotated(Vector3.UP, clampf(aside, -LOOK_ASIDE, LOOK_ASIDE))
	_face(way)
	_play(_clip if _glad_for > 0.0 else &"ask" if attention.is_finite() else &"idle")


func _jump(kind: Act, from: Vector3) -> void:
	act = kind
	_from = from
	_from_size = _size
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
