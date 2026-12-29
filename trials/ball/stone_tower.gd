class_name StoneTower
extends Node3D
## The seven flat stones of lagori (pithu, satoliya), stood on each other. Knocked off, they tumble onto the runner
## behind; put back, they hop up one by one. Every stone has its own note: Sa Re Ga Ma Pa Dha Ni from the bottom up.
##
## Like the ball, the stones move by formula: a hit always looks alike, whatever the frame rate.

const STONE := preload("res://trials/ball/stone.gdshader")
const NOTES: Array[AudioStream] = [preload("res://trials/ball/sounds/stone_1.ogg"),
	preload("res://trials/ball/sounds/stone_2.ogg"), preload("res://trials/ball/sounds/stone_3.ogg"),
	preload("res://trials/ball/sounds/stone_4.ogg"), preload("res://trials/ball/sounds/stone_5.ogg"),
	preload("res://trials/ball/sounds/stone_6.ogg"), preload("res://trials/ball/sounds/stone_7.ogg")]
const UP_AGAIN := preload("res://trials/ball/sounds/tower_up.ogg")
const COUNT := 7
const TALL := 0.043
const WIDEST := 0.11
const NARROWEST := 0.062
const CREAM := Color("#f3e3c3")
const INDIGO := Color("#41559c")
## How many stand after each hit.
const STANDING: Array[int] = [7, 5, 3, 0]
## Where they come to lie, from the tower's foot, metres: x to the child's right, y away from the child.
const LANDINGS: Array[Vector2] = [Vector2(0.0, 0.24), Vector2(0.27, 0.2), Vector2(-0.27, 0.2),
	Vector2(-0.12, 0.42), Vector2(0.13, 0.43), Vector2(-0.33, 0.4), Vector2(0.34, 0.41)]
const FALL_SECONDS := 0.62
const RISE_SECONDS := 0.34
const RISE_GAP := 0.12

## Stones still stood on each other.
var standing := COUNT

var _stones: Array[MeshInstance3D] = []
## Per stone in motion: from, to (local), height, spin (axis), turns, seconds, wait, time, landed.
var _moves: Dictionary[int, Dictionary] = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0


func _ready() -> void:
	var looks: Array[ShaderMaterial] = []
	for colours: Array in [[CREAM, INDIGO], [INDIGO, CREAM]]:
		var look := ShaderMaterial.new()
		look.shader = STONE
		look.set_shader_parameter(&"colour", colours[0])
		look.set_shader_parameter(&"ink", colours[1])
		look.set_shader_parameter(&"tall", TALL)
		looks.append(look)
	for i in COUNT:
		var stone := MeshInstance3D.new()
		stone.name = "Stone%d" % (i + 1)
		stone.mesh = _slab(lerpf(WIDEST, NARROWEST, float(i) / (COUNT - 1)))
		stone.material_override = looks[i % 2]
		stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(stone)
		stone.position = _place(i)
		_stones.append(stone)
	for i in 4:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"SFX"
		voice.unit_size = 1.6   # it stands more than a metre away
		voice.max_db = 0.0
		add_child(voice)
		_voices.append(voice)


static func tall() -> float:
	return COUNT * TALL


## The middle of the stones the next hit takes off (world).
func aim() -> Vector3:
	return to_global(Vector3.UP * (standing + after_hit()) * 0.5 * TALL)


func after_hit() -> int:
	for count in STANDING:
		if count < standing:
			return count
	return 0


## The top stones fly off. Returns how many are left.
func knock() -> int:
	var left := after_hit()
	for i in range(standing - 1, left - 1, -1):
		var land := LANDINGS[i]
		_moves[i] = {from = _stones[i].position, to = Vector3(land.x, TALL * 0.5, -land.y), height = 0.1 + 0.02 * i,
			spin = Vector3(-1.0, 0.0, -signf(land.x) * 0.5).normalized(), turns = 1 + i % 2, seconds = FALL_SECONDS + 0.03 * i,
			wait = 0.03 * (standing - 1 - i), time = 0.0, landed = false, note = -5.0}
	standing = left
	_ring(NOTES[left], to_global(_place(left)), 0.0)
	return left


## The fallen stones hop back, the lowest first, each with its note.
func rebuild() -> void:
	var order := 0
	for i in range(standing, COUNT):
		_moves[i] = {from = _stones[i].position, to = _place(i), height = 0.16, spin = Vector3.RIGHT, turns = 0,
			seconds = RISE_SECONDS, wait = RISE_GAP * order, time = 0.0, landed = false, note = 0.0}
		order += 1
	standing = COUNT


func moving() -> bool:
	return not _moves.is_empty()


func _place(i: int) -> Vector3:
	return Vector3((0.006 if i % 2 else -0.006), (i + 0.5) * TALL, 0.0)


func _process(delta: float) -> void:
	for i: int in _moves.keys():
		var move := _moves[i]
		move.time += delta
		var share := clampf((move.time - move.wait) / move.seconds, 0.0, 1.0)
		# Up and over in the first part of its way, one small hop on the ground at the end.
		var hop_from := 0.74 if move.turns else 1.0
		var flight := minf(share / hop_from, 1.0)
		var stone := _stones[i]
		stone.position = (move.from as Vector3).lerp(move.to, 1.0 - pow(1.0 - share, 1.4))
		stone.position.y = lerpf(move.from.y, move.to.y, flight * flight if move.turns else share) \
			+ PlayBall.hop(flight, move.height)
		if share > hop_from:
			stone.position.y += PlayBall.hop((share - hop_from) / (1.0 - hop_from), 0.025)
		stone.basis = Basis(move.spin, TAU * move.turns * flight)
		if flight >= 1.0 and not move.landed:
			move.landed = true
			_ring(NOTES[i], stone.global_position, move.note)
		if share >= 1.0:
			_moves.erase(i)
			if move.turns == 0 and i == COUNT - 1:
				_ring(UP_AGAIN, stone.global_position, 0.0)


func _ring(sound: AudioStream, at: Vector3, db: float) -> void:
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = sound
	voice.volume_db = db
	voice.global_position = at
	voice.play()


## A flat round stone, a little uneven, its edge well rounded.
static func _slab(radius: float) -> ArrayMesh:
	const AROUND := 36
	const PROFILE := 8
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bend := TALL * 0.46
	var rings := PROFILE + 3
	for ring in rings:
		# From the middle of the top, over the rounded edge, to the middle of the bottom.
		var out := 0.0
		var up := TALL * 0.5
		if ring == rings - 1:
			up = -up
		elif ring > 0:
			var turn := PI * (ring - 1) / PROFILE
			out = radius - bend + bend * sin(turn)
			up = bend * cos(turn) * TALL * 0.5 / bend
		for step in AROUND + 1:
			var angle := TAU * step / AROUND
			var uneven := 1.0 + 0.022 * sin(angle * 3.0 + radius * 90.0) + 0.012 * sin(angle * 5.0)
			surface.add_vertex(Vector3(sin(angle) * out * uneven, up, cos(angle) * out * uneven))
	for ring in rings - 1:
		for step in AROUND:
			var a := ring * (AROUND + 1) + step
			var b := a + AROUND + 1
			for index: int in [a, a + 1, b, a + 1, b + 1, b]:
				surface.add_index(index)
	surface.generate_normals()
	return surface.commit()
