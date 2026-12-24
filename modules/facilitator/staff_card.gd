class_name StaffCard
extends Node3D
## The staff's only thing in the headset: a small plate with the staff page's address and code. It asks nothing
## of the child, pauses nothing and goes away by itself. While staff hold play paused it says so instead, with
## Continue on it.

signal continue_pressed

const SECONDS := 20.0
const SIZE := Vector2(0.34, 0.15)

var _title := Label3D.new()
var _address := Label3D.new()
var _code := Label3D.new()
var _continue: UITarget
var _left := 0.0
var _paused := false


func _ready() -> void:
	hide()
	var plate := HomeUI.box(self, Vector3(SIZE.x, SIZE.y, 0.006), Vector3(0.0, 0.0, -0.01), UIStyle.STAFF_PANEL)
	(plate.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for line: Array in [[_title, 0.045, 26], [_address, 0.005, 44], [_code, -0.042, 44]]:
		var label: Label3D = line[0]
		label.position.y = line[1]
		label.font_size = line[2]
		label.pixel_size = 0.0005
		label.outline_size = 0
		add_child(label)
	var slot := Marker3D.new()   # subtitles go above the card, not over it
	slot.position.y = SIZE.y * 0.5 + 0.07
	slot.add_to_group(App.SUBTITLE_SLOT)
	add_child(slot)
	_continue = HomeUI.button(self, &"staff_continue", "Continue", "Continue", Vector3(0.0, -0.025, 0.02))
	remove_child(_continue)
	Events.selected.connect(func(_hand: StringName, target: Target, _origin: Vector3, _direction: Vector3) -> void:
		if target == _continue and _paused:
			continue_pressed.emit())


func _exit_tree() -> void:
	if _continue.get_parent() == null:
		_continue.queue_free()


func _process(delta: float) -> void:
	if not visible:
		return
	if not _paused:
		_left -= delta
		if _left <= 0.0:
			hide()
	elif global_position.distance_to(_ahead().origin) > 0.35:   # they turned away: it comes along
		global_transform = _ahead()


## Shows where the page is ([param at] is empty with no network).
func open(at: String, code: String) -> void:
	if _paused:
		return
	_title.text = "STAFF PAGE   open on a phone, same Wi-Fi"
	_address.text = at if at else "No Wi-Fi"
	_code.text = "Code  %s" % code
	_left = SECONDS
	_place()


func toggle(at: String, code: String) -> void:
	if visible and not _paused:
		hide()
	else:
		open(at, code)


## A page has connected: the address has done its job.
func shut_address() -> void:
	if not _paused:
		hide()


func pause() -> void:
	if _paused:
		return
	_paused = true
	_title.text = ""
	_address.text = "Paused"
	_address.position.y = 0.04
	_code.text = ""
	add_child(_continue)
	_place()
	Events.play(&"menu_open", global_position)


func carry_on() -> void:
	if not _paused:
		return
	_paused = false
	_address.position.y = 0.005
	remove_child(_continue)
	hide()
	Events.play(&"menu_close", global_position)


func _place() -> void:
	global_transform = _ahead()
	show()


func _ahead() -> Transform3D:
	var eye := App.head().global_transform
	var forward := Vector3(-eye.basis.z.x, 0.0, -eye.basis.z.z).normalized()
	return Transform3D(Basis.looking_at(forward), eye.origin + forward * 0.55 + Vector3.DOWN * 0.04)
