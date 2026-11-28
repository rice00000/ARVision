class_name SetupPanel
extends Node3D
## The pre-game setup panel, for the grown-up: a sage strip "SETUP · for the grown-up" with
## the step dots, a title, a line of words, a few check lines (a coloured dot and words)
## and up to two buttons. One panel; each step replaces what is on it. The Entry does the
## checking and listening; this is only the look. It stands upright, facing the head.
##
## Dot colours: [constant GOOD] done, [constant WARN] worth a look, [constant WAIT] not yet. Never by
## colour alone: a done line has a tick and dims, a warning has a "!", and the first line still
## waiting stays bright with its dot breathing, so the eye goes to what to do now. "Step 2 of 4" in
## the bar, and one line at the foot on how to press, for a grown-up new to the headset.

const SIZE := EntryLayout.SETUP_PLATE_SIZE
const SKIP_SIZE := Vector2(0.19, 0.064)
const SAGE := UIStyle.STAFF_HEADER
const SLATE := UIStyle.STAFF_PANEL   # opaque: a see-through plate gets drawn over the words
const GOOD := Color(0.4, 0.85, 0.5)
const WARN := Color(1.0, 0.65, 0.25)
const WAIT := Color(0.55, 0.58, 0.62)
const GREEN := UIStyle.STAFF_PRIMARY
const GREY := UIStyle.STAFF_BUTTON   # polish V5: same as staff tools

## The buttons on the panel now.
var buttons: Array[EntryButton] = []
## The step shown (1-based) and how many there are.
var step := 0
var steps := 4

var _title: Label3D
var _body: Label3D
var _dots: Array[MeshInstance3D] = []
var _checks: Array[Dictionary] = []   # {dot: MeshInstance3D, words: Label3D, sign: Label3D, state: StringName}
var _step_words: Label3D
var _shown := false
var _clock := 0.0
var _mode_button: EntryButton
var _skip_button: EntryButton
var _new_save_button: EntryButton   # Megan, Nov 18: "New player save" on every setup screen
var _without_table_button: EntryButton

## The line at the foot of the plate.
const HOW_TO_PRESS := "To press: aim the hand ray at a button, then pinch."


func _ready() -> void:
	_plate(SIZE, Vector3(0, 0, 0), SLATE, 0.008)
	_plate(Vector2(SIZE.x, 0.036), Vector3(0, SIZE.y * 0.5 - 0.018, 0.001), SAGE, 0.008)
	var head := _label("SETUP  ·  for the grown-up", 22, Color(0.1, 0.17, 0.1))
	head.position = Vector3(-SIZE.x * 0.5 + 0.012, SIZE.y * 0.5 - 0.018, 0.006)
	_step_words = _label("", 22, Color(0.1, 0.17, 0.1))
	_step_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_step_words.position = Vector3(SIZE.x * 0.5 - 0.016 - 6 * 0.02 + 0.005, SIZE.y * 0.5 - 0.018, 0.006)
	var foot := _label(HOW_TO_PRESS, 20, Color(0.62, 0.66, 0.72))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.position = Vector3(0.0, -SIZE.y * 0.5 + 0.012, 0.006)
	_title = _label("", 44, Color.WHITE)
	_title.position = Vector3(-SIZE.x * 0.5 + 0.015, 0.1, 0.006)
	_body = _label("", 28, Color(0.86, 0.89, 0.92))
	_body.width = 690.0
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.position = Vector3(-SIZE.x * 0.5 + 0.015, 0.072, 0.006)
	for i in 6:
		var dot := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.006
		ball.height = 0.012
		ball.radial_segments = 8
		ball.rings = 4
		dot.mesh = ball
		dot.material_override = _flat(Color(0.1, 0.17, 0.1))
		dot.position = Vector3(SIZE.x * 0.5 - 0.016 - i * 0.02, SIZE.y * 0.5 - 0.018, 0.008)
		add_child(dot)
		_dots.append(dot)
	var shortcut_y := SIZE.y * 0.5 + EntryLayout.SETUP_SHORTCUT_HEIGHT - SKIP_SIZE.y * 0.5
	_mode_button = EntryButton.new()
	_mode_button.position = Vector3(-SIZE.x * 0.5 + 0.075, shortcut_y, 0.012)
	add_child(_mode_button)
	_mode_button.setup("", &"entry_mode", GREY, Vector2(0.15, 0.04), 0.01)
	_new_save_button = EntryButton.new()
	# Below the plate, left: the top row (Mode · Skip) has no room for a third button on a 46 cm plate.
	_new_save_button.position = Vector3(-SIZE.x * 0.5 + 0.11, -SIZE.y * 0.5 - 0.03, 0.012)
	add_child(_new_save_button)
	_new_save_button.setup("", &"entry_new_save", GREY, Vector2(0.22, 0.04), 0.01)
	show_new_save(false)
	_without_table_button = EntryButton.new()
	_without_table_button.position = Vector3(SIZE.x * 0.5 - 0.11, _new_save_button.position.y, 0.012)
	add_child(_without_table_button)
	_without_table_button.setup("Play without table", &"entry_without_table", GREEN, Vector2(0.22, 0.04), 0.007)
	_quiet(_without_table_button)
	_skip_button = EntryButton.new()
	_skip_button.position = Vector3(SIZE.x * 0.5 - SKIP_SIZE.x * 0.5, shortcut_y, 0.012)
	add_child(_skip_button)
	_skip_button.setup("Skip", &"entry_skip_setup", Color("#3c668c"), SKIP_SIZE, 0.014, 44)
	_quiet(_mode_button)
	_quiet(_skip_button)
	visibility_changed.connect(_update_shortcuts)
	visible = false


## Stands the panel ahead of [param head], facing it, a little above the eyes (EntryLayout.setup_spot):
## its buttons stay above the shelf and the table things in view.
func place(head: Transform3D) -> void:
	add_to_group(&"entry_panel")
	global_position = EntryLayout.setup_spot(head)
	look_at(Vector3(head.origin.x, global_position.y, head.origin.z), Vector3.UP)
	rotate_object_local(Vector3.UP, PI)   # its face (+z) to the child


## Shows step [param number] of [param total]: title, words, check lines
## ([[text, state], ...]) and up to two buttons ([[text, id, colour], ...]), replacing what was there.
func show_step(number: int, total: int, title: String, words: String, checks: Array, button_defs: Array) -> void:
	step = number
	steps = total
	clear_buttons()
	for check in _checks:
		(check.dot as Node).queue_free()
		(check.words as Node).queue_free()
		(check.sign as Node).queue_free()
	_checks.clear()
	_title.text = title
	_body.text = words
	_step_words.text = "Step %d of %d" % [number, total]
	for i in _dots.size():
		_dots[i].visible = i < total
		var nth := total - i   # the dots read left to right: step 1 is the leftmost
		(_dots[i].material_override as StandardMaterial3D).albedo_color = Color(0.1, 0.17, 0.1) if nth <= number else Color(0.62, 0.74, 0.6).darkened(0.25)
		_dots[i].scale = Vector3.ONE * (1.5 if nth == number else 1.0)
	for i in checks.size():
		var y := -0.005 - i * 0.03
		var dot := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.008
		ball.height = 0.016
		ball.radial_segments = 10
		ball.rings = 5
		dot.mesh = ball
		dot.material_override = _flat(WAIT)
		dot.position = Vector3(-SIZE.x * 0.5 + 0.026, y, 0.008)
		add_child(dot)
		var line := _label(str(checks[i][0]), 28, Color.WHITE)
		line.position = Vector3(-SIZE.x * 0.5 + 0.045, y, 0.006)
		var sign := _label("", 40, Color(0.08, 0.12, 0.08))
		sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sign.position = Vector3(-SIZE.x * 0.5 + 0.026, y, 0.0175)
		_checks.append({dot = dot, words = line, sign = sign, state = &"wait"})
		set_check(i, checks[i][1])
	var count := button_defs.size()
	for i in count:
		var def: Array = button_defs[i]
		var wide := 0.215 if count > 1 else 0.24
		var x := (i - (count - 1) * 0.5) * 0.23
		var button := EntryButton.new()
		button.position = Vector3(x, -0.118, 0.012)
		add_child(button)
		button.setup(str(def[0]), def[1], def[2], Vector2(wide, 0.06), 0.012)
		_quiet(button)
		buttons.append(button)
	_shown = true
	visible = not get_tree().paused


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		hide()
	elif what == NOTIFICATION_UNPAUSED:
		visible = _shown


## Changes the line of words under the title.
func set_body(words: String) -> void:
	_body.text = words


## Sets check line [param index] to [param state] (and its words, when given).
func set_check(index: int, state: StringName, words := "") -> void:
	if index >= _checks.size():
		return
	var colour := GOOD if state == &"good" else WARN if state == &"warn" else WAIT
	((_checks[index].dot as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = colour
	_checks[index].state = state
	(_checks[index].sign as Label3D).text = "✓" if state == &"good" else "!" if state == &"warn" else ""
	if words != "":
		(_checks[index].words as Label3D).text = words
	_brighten()


## Done lines dim; the others stay bright. The first still waiting breathes (see _process).
func _brighten() -> void:
	for check in _checks:
		(check.words as Label3D).modulate = Color(0.62, 0.66, 0.7) if check.state == &"good" else Color.WHITE


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	var now := true
	for check in _checks:
		var dot := check.dot as MeshInstance3D
		if check.state == &"wait" and now:
			dot.scale = Vector3.ONE * (1.0 + 0.3 * (0.5 + 0.5 * sin(_clock * 4.0)))   # what to do now
			now = false
		else:
			dot.scale = Vector3.ONE


func check_state(index: int) -> StringName:
	var colour := ((_checks[index].dot as MeshInstance3D).material_override as StandardMaterial3D).albedo_color
	return &"good" if colour.is_equal_approx(GOOD) else &"warn" if colour.is_equal_approx(WARN) else &"wait"


## Updates the adult's mode toggle. The Skip button stays in place across steps and modes.
func show_mode(mode_name: String, dev: bool) -> void:
	_mode_button.set_text("Mode: " + mode_name)
	_quiet(_mode_button)
	_mode_button.set_colour(Color(0.55, 0.42, 0.2) if dev else GREY)


## The "New player save" toggle: on, Start (or Skip) begins the opening on a new save.
func show_new_save(on: bool) -> void:
	_new_save_button.set_text("New player save: " + ("on" if on else "off"))
	_new_save_button.set_colour(GREEN if on else GREY)


func _update_shortcuts() -> void:
	var layer := Pointer.UI_LAYER if is_visible_in_tree() else 0
	_mode_button.target.collision_layer = layer
	_new_save_button.target.collision_layer = layer
	_without_table_button.target.collision_layer = layer
	_skip_button.target.collision_layer = layer


## Replaces the "Step n of m" words (the "same table as last time" screen is not one of the steps).
func set_step_words(words: String) -> void:
	_step_words.text = words


func set_button_colour(id: StringName, colour: Color) -> void:
	for button in buttons:
		if button.id == id:
			button.set_colour(colour)


func clear_buttons() -> void:
	for button in buttons:
		if is_instance_valid(button):
			button.queue_free()
	buttons.clear()


## Takes the panel (and its buttons) away.
func hide_all() -> void:
	clear_buttons()
	_shown = false
	visible = false


func _plate(size: Vector2, at: Vector3, colour: Color, depth: float) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, depth)
	mesh.mesh = box
	mesh.material_override = _flat(colour)
	mesh.position = at
	add_child(mesh)


func _label(text: String, font_size: int, colour: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.0006
	label.modulate = colour
	label.outline_size = 0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(label)
	return label


func _flat(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


## Setup is for the grown-up and stays quiet until Start: its buttons do not say their names.
static func _quiet(button: EntryButton) -> void:
	button.target.speech = ""
