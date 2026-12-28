class_name RoundDots
extends Node3D
## A row of dots, one per round of a level, up and to the right of the view
## (mirroring Replay tutorial on the left): gold for a round solved, grey for
## one not, a ring round the one being played, dim for those to come. Children
## who cannot count rounds yet still see how much is left. The Session makes
## one per block of more than one round. In Break the wall, a separate row of
## steps above the dots shows the difficulty of this round.

const SIZE := 0.026
const GAP := 0.012
const DONE := Color("#f3d28a")
const MISSED := Color("#8a96a3")
const TO_COME := Color(0.55, 0.6, 0.66)
const RING := Color("#ffffff")
## The dark plate behind the row, as behind subtitles: clear on any wall.
const PLATE := Color(0.05, 0.06, 0.08, 0.72)
const STEP_SIZE := Vector2(0.36, 0.074)
const STEP_GOLD := Color("#ffdb71")
const STEP_EMPTY := Color("#8190a0")

var _dots: Array[MeshInstance3D] = []
var _ring := MeshInstance3D.new()
var _steps: MeshInstance3D
var _number: Label3D
var _bars: Array[MeshInstance3D] = []


func _init(rounds: int, steps := 0) -> void:
	name = "RoundDots"
	var width := rounds * SIZE + (rounds - 1) * GAP
	var plate := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(width + 0.03, SIZE + 0.024)
	plate.mesh = quad
	plate.material_override = _flat(PLATE, 30)
	add_child(plate)
	for i in rounds:
		var dot := MeshInstance3D.new()
		var disc := SphereMesh.new()
		disc.radius = SIZE * 0.5
		disc.height = SIZE
		dot.mesh = disc
		dot.material_override = _flat(TO_COME, 31)
		dot.position.z = 0.002
		dot.scale = Vector3(1.0, 1.0, 0.3)
		dot.position.x = -width * 0.5 + SIZE * 0.5 + i * (SIZE + GAP)
		add_child(dot)
		_dots.append(dot)
	var torus := TorusMesh.new()
	torus.inner_radius = SIZE * 0.62
	torus.outer_radius = SIZE * 0.78
	_ring.mesh = torus
	_ring.material_override = _flat(RING, 32)
	_ring.rotation.x = PI / 2.0
	_ring.position.z = 0.003
	_ring.visible = false
	add_child(_ring)
	if steps > 0:
		_build_steps(steps)
		Events.reported.connect(func(what: StringName, data: Dictionary) -> void:
			if what == &"tutorial":
				visible = not data.on)


## Stands the row in [param frame] (Trial.in_front), right of centre.
func place(frame: Transform3D) -> void:
	global_transform = frame.translated_local(Vector3(0.42, 0.0, 0.0))
	if _steps:
		# Keep both rows level and above even the nearest dots in the cloud's fading shell.
		global_position += Vector3.UP * 0.13
	else:
		look_at(App.head().global_position, Vector3.UP, true)


func show_round(index: int, step := 0, size_scale := 1.0) -> void:
	if index < _dots.size():
		_ring.position = _dots[index].position + Vector3(0.0, 0.0, 0.001)
		_ring.visible = true
	if _steps:
		# A pinned coherence bypasses the ladder. Hints and retries keep the original step.
		_steps.visible = step > 0
		if step > 0:
			_show_step(step, size_scale)


func _build_steps(count: int) -> void:
	_steps = MeshInstance3D.new()
	_steps.name = "Difficulty"
	var plate := QuadMesh.new()
	plate.size = STEP_SIZE
	_steps.mesh = plate
	_steps.material_override = _flat(Color("#111a27"), 30)
	_steps.hide()
	add_child(_steps)
	_number = Label3D.new()
	_number.name = "Step"
	var bold := FontVariation.new()
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.7
	bold.spacing_glyph = 11 # Keep the slash clear of the next digit.
	_number.font = bold
	_number.font_size = 120
	_number.pixel_size = 0.0005
	_number.outline_size = 0
	_number.no_depth_test = true
	_number.render_priority = 31
	_number.position = Vector3(-0.11, 0.0, 0.002)
	_steps.add_child(_number)
	var pitch := 0.21 / count
	for i in count:
		var bar := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(pitch * 0.74, 1.0)
		bar.mesh = quad
		bar.material_override = _flat(STEP_EMPTY, 31)
		bar.position = Vector3(-0.04 + (i + 0.5) * pitch, 0.0, 0.002)
		_steps.add_child(bar)
		_bars.append(bar)


## Full steps rise above the short marks that remain, even in greyscale.
## Update only between rounds so nothing moves beside the dots while they are read.
func _show_step(step: int, size_scale: float) -> void:
	var factor := clampf(size_scale, 1.0, 1.3)
	_steps.scale = Vector3.ONE * factor
	_steps.position.y = 0.031 + STEP_SIZE.y * factor * 0.5
	_number.text = "%d/%d" % [step, _bars.size()]
	for i in _bars.size():
		var bar := _bars[i]
		var height := 0.019 + 0.031 * (i + 1) / _bars.size() if i < step else 0.008
		bar.scale.y = height
		bar.position.y = -0.025 + height * 0.5
		(bar.material_override as StandardMaterial3D).albedo_color = STEP_GOLD if i < step else STEP_EMPTY


func finish_round(index: int, solved: bool) -> void:
	if index < _dots.size():
		(_dots[index].material_override as StandardMaterial3D).albedo_color = DONE if solved else MISSED
	_ring.visible = false


## Gold dots so far: tests and the layout read this.
func solved() -> int:
	return _dots.filter(func(dot: MeshInstance3D) -> bool:
		return (dot.material_override as StandardMaterial3D).albedo_color == DONE).size()


static func _flat(colour: Color, priority: int) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = priority
	material.albedo_color = colour
	return material
