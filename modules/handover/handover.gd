class_name Handover
extends Module
## One headset, several children: asks whether this is the same child as last time, so nobody plays on another
## child's save (docs/pet.md). A child who cannot read answers by their pet: a pinch on it, or ✓, says it is mine; × it
## is not. Staff can answer on their page instead. It waits as long as it takes, with everything paused.

## Off the head for less than this, seconds, it is the same child.
const AWAY := 20.0
## Seconds for the headset to sit right before the question stands in front of it.
const SETTLE := 1.0
const MINE := "Is this your pet?"
const BEEN_HERE := "Have you been here before?"
const PET_SIZE := 0.17

signal _answered(how: StringName)   # &"same", &"other", or &"gone": the scene went

var asking := false
## Tests are never asked, unless they turn this on.
var enabled := not PlayMode.testing_now()

var _off_at := INF
var _card: Node3D
var _showing := 0   # goes up when the card goes: a card or a question still on its way is then dropped


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.headset_off.connect(func() -> void: _off_at = Time.get_unix_time_from_system())
	Events.headset_worn.connect(_worn)
	Events.scene_changing.connect(func() -> void: _close(&"gone"))   # staff picked a child or a place meanwhile
	Events.selected.connect(func(_hand: StringName, target: Target, _origin: Vector3, _direction: Vector3) -> void:
		if asking and target != null and target.id in [&"handover_pet", &"handover_yes", &"handover_no"]:
			answer.call_deferred(target.id != &"handover_no"))   # still paused while a round behind the card hears the same pinch


func _exit_tree() -> void:
	App.hold_pause(&"handover", false)


## Asks, if there is anything to ask. False: the scene is starting again (for another child, or because staff
## chose something on their page).
func same_child() -> bool:
	return asking or not _may_be_another() or await _ask()


func _may_be_another() -> bool:
	return enabled and Profile.shared() and HubMemory.get_or_make().been_here()


## The answer to the question: from the card, or staff on their page.
func answer(same: bool) -> void:
	if asking:
		Events.report(&"handover", {same = same})
		Events.play(&"menu_close")
		_close(&"same" if same else &"other")


func _close(how: StringName) -> void:
	if asking:
		asking = false
		_put_away_card()
		App.main.show_activity(true)
		App.hold_pause(&"handover", false)
		_answered.emit(how)


## The headset is back on in the middle of a visit. (After a goodbye and at the start, the opening asks.)
func _worn() -> void:
	var away := Time.get_unix_time_from_system() - _off_at
	_off_at = INF
	var intro := App.main.intro()
	if asking:
		_show_card(SETTLE)   # in front of whoever wears it now
	elif away >= AWAY and _may_be_another() and not (App.main.switching or (intro and intro.will_ask())
			or (App.hub and App.hub.state == &"closed")):
		_ask(SETTLE)


## Everything waits from now on; the card comes after [param settle] seconds. Another child starts on a save of their
## own. True: the same child goes on.
func _ask(settle := 0.0) -> bool:
	asking = true
	App.hold_pause(&"handover", true)
	App.main.show_activity(false)   # nothing in front of the card, nor anything of the last child's
	_show_card(settle)
	var how: StringName = await _answered
	if how == &"other":
		App.main.current_scene = &"intro"   # the save switch reloads this scene
		Profile.switch(Profile.new_save())
	return how == &"same"


func _put_away_card() -> void:
	_showing += 1
	if _card != null:
		_card.queue_free()
		_card = null


func _show_card(settle: float) -> void:
	_put_away_card()
	var showing := _showing
	if settle > 0.0:
		await get_tree().create_timer(settle).timeout
		if showing != _showing:
			return
	var eye := App.head().global_transform
	var ahead := Vector3(-eye.basis.z.x, 0.0, -eye.basis.z.z).normalized()
	_card = Node3D.new()
	add_child(_card)
	_card.global_transform = Transform3D(Basis.looking_at(ahead), eye.origin + ahead * 0.5 + Vector3.DOWN * 0.05)
	HomeUI.box(_card, Vector3(0.54, 0.54, 0.02), Vector3(0.0, -0.015, -0.09), HomeUI.INK)
	HomeUI.label(_card, Profile.label(), Vector3(0.0, 0.175, 0.0), 40)   # for staff; the child looks at the pet
	var slot := Marker3D.new()   # subtitles go above the card
	slot.position.y = 0.28
	slot.add_to_group(App.SUBTITLE_SLOT)
	_card.add_child(slot)
	var companion := App.module(&"Companion") as Companion
	var known := companion != null and companion.is_here()
	if known:
		var stand := Node3D.new()
		stand.position = Vector3(0.0, 0.05, 0.0)
		_card.add_child(stand)
		CompanionPet.clips(Companion.stand_model(ItemDef.find(companion.pet), PET_SIZE, stand, true)).play(&"ask")
		var itself := Target.sphere(&"handover_pet", PET_SIZE * 0.5)
		itself.collision_layer = Pointer.MENU_LAYER
		stand.add_child(itself)
	HomeUI.button(_card, &"handover_yes", "Yes", "Yes.", Vector3(-0.13, -0.115, 0.0), "check")
	HomeUI.button(_card, &"handover_no", "No", "No.", Vector3(0.13, -0.115, 0.0), "cross")
	Events.play(&"menu_open", _card.global_position)
	if known:   # the child hears their pet before the question
		companion.speak(&"ask", _card.global_position)
		await get_tree().create_timer(Companion.VOICE).timeout
	if showing == _showing:
		Events.say(MINE if known else BEEN_HERE)
