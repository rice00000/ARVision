class_name ButterflyNet
extends Node3D
## A butterfly net: a handle, a hoop and a bag. It lies on the table until a
## hand takes it ([method hold]); then the handle runs on from the hand along
## its pointing ray (on a Quest, from the shoulder through the hand; on the PC,
## the cursor's ray), so the hoop is where the child aims. The hoop
## turns its opening to where it is going and the bag trails behind, so a
## swing meets what flies into it. This node's own frame is the hoop: origin
## at its centre, -Z out through the opening.

const MODEL := preload("res://trials/butterfly/net.glb")
const HANDLE := 0.36
const HOOP_RADIUS := 0.12
## The bag on the table, a low white heap over its hoop.
const LYING := -0.16
## How full the bag hangs at rest; a swing fills it.
const SLACK := 0.72
## Seconds the hoop's speed is smoothed over.
const SMOOTHING := 0.06
## Below this speed (m/s) the opening stops turning with the swing.
const TURN_SPEED := 0.2
## A hoop step longer than this in one tick is tracking finding the hand again, not a swing.
const JUMP := 0.15
## A swing this fast (m/s) swishes; the hoop slows below half of it before it can swish again.
const SWISH_SPEED := 0.8

## The hand holding it, or &"" while it lies on the table.
var hand: StringName = &""
## The hoop's smoothed velocity, m/s.
var velocity := Vector3.ZERO
## Where the child can take it from (a Target at the handle's end).
var grip: Target

var _handle: MeshInstance3D
var _hoop: MeshInstance3D
var _bag: MeshInstance3D
var _last := Vector3.INF
var _opening := Vector3.FORWARD
var _swishing := false


func _ready() -> void:
	_build()


## Lies on the table at [param at], handle towards [param towards] (where the child sits).
func lay(at: Vector3, towards: Vector3) -> void:
	hand = &""
	var along := Vector3(towards.x - at.x, 0.0, towards.z - at.z).normalized()
	var hoop := at - along * HANDLE * 0.5
	global_transform = Transform3D(Basis.looking_at(Vector3.UP, along), hoop + Vector3.UP * 0.012)
	_place_handle(at + along * HANDLE * 0.5)
	grip.global_position = at + along * HANDLE * 0.5
	_fill(LYING)
	reset_motion()


func reset_motion() -> void:
	velocity = Vector3.ZERO
	_last = Vector3.INF
	_swishing = false


func hold(side: StringName) -> void:
	hand = side
	grip.collision_layer = 0


func held() -> bool:
	return hand != &""


## Follows the hand at [param at], the hoop [constant HANDLE] beyond it along [param out] (unit length).
func follow(at: Vector3, out: Vector3, delta: float) -> void:
	var hoop := at + out * HANDLE
	if not _last.is_finite() or hoop.distance_to(_last) > JUMP:
		velocity = Vector3.ZERO
	elif delta > 0.0:
		velocity = velocity.lerp((hoop - _last) / delta, minf(1.0, delta / SMOOTHING))
	_last = hoop
	var speed := velocity.length()
	if not _swishing and speed >= SWISH_SPEED:
		_swishing = true
		Events.play(&"swish", hoop)
	elif speed < SWISH_SPEED * 0.5:
		_swishing = false
	if speed > TURN_SPEED:
		_opening = _opening.slerp(velocity.normalized(), minf(1.0, delta * 12.0))
	var up := out if absf(out.dot(_opening)) < 0.95 else Vector3.UP
	global_transform = Transform3D(Basis.looking_at(_opening, up), hoop)
	_place_handle(at)
	_fill(lerpf(_bag.scale.z, lerpf(SLACK, 1.0, minf(speed / SWISH_SPEED, 1.0)), minf(1.0, delta * 9.0)))


## The handle, from the hoop's near rim to the hand at [param end].
func _place_handle(end: Vector3) -> void:
	var across := global_basis.y * HOOP_RADIUS
	var from := global_position + (across if across.dot(end - global_position) > 0.0 else -across)
	var along := end - from
	var y := along.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT).normalized()
	_handle.global_transform = Transform3D(Basis(x, y * along.length(), x.cross(y)), from)


## tools/models/props.py: Handle (1 m long, scaled to reach), Hoop (with the bag's cords) and Bag (its cloth).
func _build() -> void:
	var model := MODEL.instantiate()
	add_child(model)
	_handle = model.get_node(^"Handle")
	_handle.top_level = true
	_hoop = model.get_node(^"Hoop")
	_bag = model.get_node(^"Bag")
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(1.0, 1.0, 1.0, 0.4)
	cloth.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bag.material_override = cloth
	grip = Target.sphere(&"net", 0.07)
	grip.top_level = true
	add_child(grip)


## How far the bag hangs out behind the hoop: 1 = its full depth, below 0 = through the hoop (lying on the table).
func _fill(depth: float) -> void:
	_hoop.scale.z = depth
	_bag.scale.z = depth
