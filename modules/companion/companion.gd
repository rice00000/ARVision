class_name Companion
extends Module
## The child's pet and the presents around it, on the workshop table (docs/pet.md). The hub says when it comes and
## goes: it is out between games only, so nothing of it is in sight during a measured round.

## The pets to choose from.
const PETS: Array[StringName] = [&"pet_cat", &"pet_dog", &"pet_panda"]
## The presents, in the order they are offered, two at a time: the easiest to recognise first.
const PRESENTS: Array[StringName] = [&"toy_ball", &"bowl", &"bed", &"plant", &"lamp", &"toy_block", &"toy_drum",
	&"toy_ring", &"toy_chest"]
## Under the pet and its presents: a quiet mid tone with a pale edge, so they stand out on any table.
const MAT := preload("res://content/pets/mat.glb")
const MAT_AT := Vector3(0.0, 0.0, -0.07)
## Just above the mat, where shadows fall.
const ON_MAT := 0.0055
## Where the last presents stand round the pet (its front is +Z), metres: two at its sides, two behind.
const SPOTS: Array[Vector3] = [Vector3(-0.125, 0.0, -0.05), Vector3(0.125, 0.0, -0.05), Vector3(-0.085, 0.0, -0.16),
	Vector3(0.085, 0.0, -0.16)]
const PRESENT_SIZE := 0.1
const FLIGHT := 0.7
const LOOK := 0.5
## How long its own little sound takes; Onion speaks after it.
const VOICE := 0.8

## Staff turned the pet on or off for this child.
signal turned
## Drop any preview before a different child's collection replaces this one.
signal leaving

## Off for a child who plays without a pet (a study arm). Saved with the child.
var on := true
## The child's pet, or &"" before they have chosen.
var pet: StringName = &""
## Every present given, oldest first.
var presents: Array[StringName] = []
## The collection never shrinks. The four places are saved relative to the mat, not the room.
var layout := preload("res://modules/companion/present_layout.gd").new()
var stands: Array[Node3D] = []
## A present was earned and none was chosen yet.
var owed := false

var _nook := Node3D.new()
var _body: CompanionPet
var _offer := PalmOffer.new()
var _out := false
var _arranging := false
var _mouth := Vector3.INF


func _ready() -> void:
	_nook.name = "Nook"
	_nook.visible = false
	var scenery := Node3D.new()   # out of sight with the rest of the activity (Main.show_activity)
	scenery.add_to_group(&"activity_scenery")
	add_child(scenery)
	scenery.add_child(_nook)
	Events.scene_changing.connect(leave)


func save_state() -> Dictionary:
	return {on = on, pet = pet, presents = presents, slots = layout.slots, owed = owed}


func load_state(data: Dictionary) -> void:
	leave()
	on = data.get("on", true)
	pet = data.get("pet", &"")
	presents.assign(data.get("presents", []))
	layout.restore(presents, data.get("slots"))
	owed = data.get("owed", false)
	_build()


## The child plays with a pet and has not chosen one yet.
func to_choose() -> bool:
	return on and pet == &""


## The child has a pet to play for.
func is_here() -> bool:
	return on and pet != &""


func turn(to: bool) -> void:
	on = to
	Events.report(&"pet_turned", {on = on})
	Save.request()
	turned.emit()


## Where the pet lives: [param frame]'s origin on the table, its +Z to the child.
func settle_at(frame: Transform3D, mouth := Vector3.INF) -> void:
	_nook.global_transform = frame
	_mouth = mouth


## The child finished a game, so the pet gets a present: at once, or on the next visit if they had to go.
func earn() -> void:
	owed = true
	Save.request()


## The two presents to choose from next: the ones the pet has fewest of.
func offered() -> Array[StringName]:
	var order := PRESENTS.duplicate()
	order.sort_custom(func(a: StringName, b: StringName) -> bool:
		var more := presents.count(a) - presents.count(b)
		return more < 0 or (more == 0 and PRESENTS.find(a) < PRESENTS.find(b)))
	return order.slice(0, 2)


## The child chose [param id]: it hops from [param from] (its bubble) to its place, and says hello.
func adopt(id: StringName, from: Vector3) -> void:
	pet = id
	Events.report(&"pet_chosen", {pet = id})
	Save.request()
	_build()
	come()
	_body.global_position = from
	_body.hop_home(from)
	await _pass(CompanionPet.JUMP_SECONDS)
	await glad()


## The child gave the pet [param id]: it flies from [param from] to the pet, which is glad.
func give(id: StringName, from: Vector3) -> void:
	presents.append(id)
	var spot := layout.receive(id)
	owed = false
	Events.report(&"pet_present", {present = id, count = presents.size()})
	Save.request()
	come()
	_display()
	var newest := stands[spot] if spot >= 0 else _present(id)
	var to := newest.global_position if spot >= 0 else _mouth if _mouth.is_finite() else from
	newest.global_position = from
	var flight := newest.create_tween()   # goes with it, if another child's things take their place
	flight.tween_method(func(t: float) -> void:
		newest.global_position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * 0.08
		if spot < 0:
			newest.scale = Vector3.ONE * lerpf(1.0, 0.05, t)
		_body.attention = newest.global_position, 0.0, 1.0, FLIGHT).set_trans(Tween.TRANS_SINE)
	await flight.finished
	if spot < 0:
		newest.free()
	PlaceSignal.play(_nook, to, Vector3.UP, 0.06, false)
	Events.play(StringName("present_%s" % id), to)
	await _pass(LOOK)   # it looks at what it got, then up at the child
	done_asking()
	glad()


## In the paw menu both hands are for presents. The pet stays on the mat.
func arrange(active: bool) -> void:
	_arranging = active
	if active:
		_offer.stop()
		_body.settle()


## A valid drop alone changes the mat. -1 is the cauldron at either end.
func put(id: StringName, source: int, dest: int) -> bool:
	var changed := layout.place(presents, id, dest) if source == -1 else layout.move(source, dest)
	if changed:
		_display()
		Save.request()
		Events.report(&"pet_arranged", {present = id, source = source, dest = dest})
	return changed


func use_present(spot: int) -> void:
	if _out and stands[spot] != null:
		done_asking()
		_body.use_item(layout.slots[spot], stands[spot])
		Events.play(StringName("present_%s" % layout.slots[spot]), stands[spot].global_position)


## The pet and its presents are on the table.
func come() -> void:
	if not is_here():
		return
	_out = true
	_nook.visible = true
	_body.settle()


## Nothing of the pet is in sight.
func leave() -> void:
	if _arranging:
		leaving.emit()
	_offer.stop()
	_arranging = false
	if _body != null:
		_body.cancel_use()
	_out = false
	_nook.visible = false


## The pet is happy, in its own voice.
func glad() -> void:
	_body.glad()
	speak(&"glad", _body.global_position)
	await _pass(VOICE)


## The pet turns to [param what] it would like and calls; [method done_asking] turns it back to the child.
func ask(what: Vector3) -> void:
	watch(what)
	speak(&"ask", _body.global_position)
	await _pass(VOICE)


func watch(what: Vector3, excited := false) -> void:
	_body.cancel_use()
	_body.attention = what
	if excited:
		_body.glad(1.0)


func done_asking() -> void:
	_body.attention = Vector3.INF


## Waits [param seconds] of this pet's life: once another child's pet has taken its place, nothing goes on.
func _pass(seconds: float) -> void:
	var tween := _body.create_tween()
	tween.tween_interval(seconds)
	await tween.finished


## The pet's own sound for [param how] (&"ask", &"glad"), from [param at]. It has no words: Onion says what it means.
func speak(how: StringName, at: Vector3) -> void:
	Events.play(StringName("%s_%s" % [pet, how]), at)


## It lies down: the visit is over.
func sleep() -> void:
	_offer.stop()
	var bed := layout.slots.find(&"bed")
	_body.sleep(stands[bed] if bed >= 0 else null)


func _process(delta: float) -> void:
	if not _out:
		return
	if not _arranging and _body.act != CompanionPet.Act.ASLEEP:
		var called := _offer.side
		_offer.update(delta)
		if _offer.side != &"" and called == &"":
			Events.report(&"pet_called", {hand = _offer.side})
	# Even with the menu already open the pet notices a hand going to the brew.
	_body.curious = Vector3.INF
	if _mouth.is_finite() and not _arranging and _body.act == CompanionPet.Act.HOME:
		for side in PalmOffer.SIDES:
			var pointer := App.rig.pointer(side)
			if pointer.tracked() and pointer.tip().distance_to(_mouth) < 0.16:
				_body.curious = _mouth
				break
	_body.live(_offer, delta, not _arranging)


## The pet and its mat, from what is saved.
func _build() -> void:
	stands.clear()
	for node in _nook.get_children():
		node.free()
	_body = null
	if pet == &"":
		return
	var under: Node3D = MAT.instantiate()
	under.position = MAT_AT
	_nook.add_child(under)
	_body = CompanionPet.make(ItemDef.find(pet))
	_nook.add_child(_body)
	ContactShadow.under(_body, 0.1, ON_MAT)
	_body.stroked.connect(func() -> void:
		speak(&"glad", _body.global_position)
		Events.report(&"pet_stroked"))
	_display()


func _present(id: StringName) -> Node3D:
	var stand := Node3D.new()
	_nook.add_child(stand)
	stand_model(ItemDef.find(id), PRESENT_SIZE, stand)
	return stand


func _display() -> void:
	_body.cancel_use()
	for stand in stands:
		if stand != null:
			stand.free()
	stands.clear()
	for i in SPOTS.size():
		var id := layout.slots[i]
		var stand := _present(id) if id != &"" else null
		if stand != null:
			stand.position = SPOTS[i]
			ContactShadow.under(stand, PRESENT_SIZE, ON_MAT)
		stands.append(stand)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:   # both hands are free for what stands in front of the paused game
		_offer.stop()


func _exit_tree() -> void:
	_offer.stop()


## [param item]'s model standing at [param on]'s origin ([param centred]: its middle there), its longest side
## [param size] metres.
static func stand_model(item: ItemDef, size: float, on: Node3D, centred := false) -> Node3D:
	var model: Node3D = item.scene.instantiate()
	on.add_child(model)
	var bounds := HomeUI.bounds_of(model)
	var ratio := size / bounds.get_longest_axis_size()
	model.scale = Vector3.ONE * ratio
	model.position = -Vector3(bounds.get_center().x, bounds.get_center().y if centred else bounds.position.y, bounds.get_center().z) * ratio
	return model
