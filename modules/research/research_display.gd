extends Node3D
## No game picker, participant details, results or replay target in the headset.
## The one in-game control lets the child stop and wait for an adult.

signal rest_requested

var _pause: UITarget
var _plate := Node3D.new()
var _check := Node3D.new()
var _bars := Node3D.new()
var _label: Label3D
var _home_hidden := false
var _handover_enabled := false
var _cue := ""


func _ready() -> void:
	var home := App.module(&"Home")
	if home:
		_home_hidden = home.hide_entry
		home.hide_entry = true
	var handover := App.module(&"Handover") as Handover
	if handover:
		_handover_enabled = handover.enabled
		handover.enabled = false
	add_child(_plate)
	HomeUI.box(_plate, Vector3(0.52, 0.25, 0.022), Vector3.ZERO, HomeUI.INK)
	_plate.add_child(_check)
	HomeUI.check(_check, Vector3(0, 0.03, 0.02), 1.6, HomeUI.GOLD)
	_plate.add_child(_bars)
	for side in [-1, 1]:
		HomeUI.box(_bars, Vector3(0.033, 0.093, 0.012), Vector3(0.033 * side, 0.03, 0.02), HomeUI.GOLD)
	_label = HomeUI.label(_plate, "", Vector3(0, -0.063, 0.021), 46)
	_pause = HomeUI.button(self, &"research_pause", "Pause", "", Vector3.ZERO, "II")
	_pause.show_ray = false
	Events.selected.connect(_selected)


func _exit_tree() -> void:
	var home := App.module(&"Home")
	if home:
		home.hide_entry = _home_hidden
	var handover := App.module(&"Handover") as Handover
	if handover:
		handover.enabled = _handover_enabled


func _selected(_hand: StringName, target: Target, _from: Vector3, _direction: Vector3) -> void:
	if target == _pause and _pause.visible:
		rest_requested.emit()


func present(phase: String, done := false) -> void:
	var playing := phase == "running"
	_pause.visible = playing
	_pause.collision_layer = Pointer.UI_LAYER if playing else 0
	_plate.visible = not playing
	App.stage.visible = phase != "paused"
	if playing:
		var voice := App.module(&"Voice")
		if voice and _cue and voice.speaking() == _cue:
			voice.skip()
		_cue = ""
		return
	var ended := phase == "ended"
	_bars.visible = not done and not ended
	_check.visible = not _bars.visible
	_label.text = "All done!" if ended else "Wait for your teacher"
	_place()
	if ended:
		_cue = "All done. Great work today!"
	elif done:
		_cue = "Well done! Rest your hands and wait for your teacher."
	else:
		_cue = "Please wait for your teacher."
	Events.say(_cue)


func _place() -> void:
	var eye := App.head().global_transform
	var ahead := -eye.basis.z.slide(Vector3.UP)
	if ahead.length_squared() < 0.0001:
		ahead = Vector3.FORWARD
	var frame := Transform3D(Basis.looking_at(ahead.normalized()), eye.origin)
	_plate.global_transform = frame.translated_local(Vector3(0, -0.06, -0.74))
	_pause.global_transform = frame.translated_local(Vector3(-0.31, 0.12, -0.55)).scaled_local(Vector3.ONE * 0.8)


func _process(_delta: float) -> void:
	if _pause.visible:
		_place()
