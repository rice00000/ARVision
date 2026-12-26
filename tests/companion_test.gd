extends TestCase
## The child's pet in the workshop (docs/pet.md): choosing it, its wishes, presents, the open palm, and playing
## without it.

const SHELF := preload("res://content/tasks/tidy_shelf.tres")
const OUTLINE := &"outline"

var hub: WorkshopController
var companion: Companion
var said: Array
var cues: Array


## Into the workshop. [param again]: the child has been here before.
func _to_hub(prep := Callable(), again := false) -> void:
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	said = record(Events.said)
	cues = record(Events.sound)
	companion = App.module(&"Companion")
	app.autostart = true
	var entry: Entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false
	if prep.is_valid():
		prep.call()
	entry.run()
	await until(func() -> bool: return entry.tools_ready and entry.zones_available(), 20.0)
	entry.call(&"_to_workshop", again)
	await until(func() -> bool: return App.hub != null and App.main.current_scene == &"first_visit" and not App.main.switching, 30.0)
	hub = App.hub


func _with_cat() -> void:
	companion.load_state({pet = &"pet_cat"})


func _heard(text: String) -> bool:
	return said.any(func(args: Array) -> bool: return args[0] == text)


## The pet's own voice, [param cue].
func _called(cue: StringName) -> bool:
	return cues.any(func(args: Array) -> bool: return args[0] == cue)


func _shown() -> Array:
	return hub.ring.impressions.map(func(i: Impression) -> StringName: return i.kind)


func _ready_to_choose() -> bool:
	return await until(func() -> bool: return hub.state == &"hub" and hub.ring.opened and not hub.ring.turning, 60.0)


func _choose(kind: StringName) -> bool:
	if not await _ready_to_choose() or not kind in _shown():
		return false
	Events.selected.emit(&"right", hub.ring.impressions[_shown().find(kind)].target, Vector3.ZERO, Vector3.FORWARD)
	return await until(func() -> bool: return hub.state != &"hub", 10.0)


func _play_through(right := true) -> void:
	await until(func() -> bool: return App.session.running, 40.0)
	while App.session.running:
		if App.session.trial != null and App.session.trial.is_running():
			App.session.trial.finish(right)
		await frames(2)


func _pet() -> CompanionPet:
	return companion.find_child("CompanionPet", true, false)


func _turn_pet(on: bool) -> void:
	await staff("pet", {id = Profile.id, on = on})


func _out() -> bool:
	return _pet() != null and _pet().is_visible_in_tree()


func test_the_first_visit_from_choosing_a_pet_to_its_goodbye() -> void:
	await _to_hub()
	var reports := record(Events.reported)
	expect_eq(_shown(), Companion.PETS as Array, "three pets to choose from, no game yet")
	expect(await _ready_to_choose(), "they rise with the welcome")
	expect(await until(func() -> bool: return _heard(WorkshopController.MEET), 20.0), "Onion needs help with a pet")
	expect(await until(func() -> bool: return _heard(WorkshopController.WHO), 20.0), "and asks who the child will look after")
	expect(await _choose(&"pet_panda"), "one pinch")
	expect(await until(func() -> bool: return companion.pet == &"pet_panda", 10.0), "it is theirs")
	expect(_out(), "it hops onto the table")
	var level := SHELF.level_by_id(OUTLINE)
	expect(await until(func() -> bool: return _heard(level.wish), 20.0), "Onion says what the pet needs")
	expect(_called(&"pet_panda_ask"), "after the pet called")
	expect(await until(func() -> bool: return App.session.running, 40.0), "and there it is: nothing to choose yet")
	expect(not hub.ring.visible, "no bubble")
	expect(not _out(), "no pet in sight during the rounds")
	await _play_through(false)
	expect(await until(func() -> bool: return _heard(level.thanks), 60.0), "it is happy, though every round was wrong")
	expect(_called(&"pet_panda_glad") and _heard(WorkshopController.MEANS_THANKS), "Onion says what the pet's happy sound means")
	expect(await _ready_to_choose(), "then presents rise")
	expect_eq(_shown(), [&"toy_ball", &"bowl"], "two of them")
	expect(_out(), "the pet is back")
	expect(await _choose(&"bowl"), "the child gives one")
	expect(await until(func() -> bool: return _heard(SHELF.level_by_id(&"shadow").wish), 20.0), "the pet has its next wish")
	expect_eq(companion.presents, [&"bowl"] as Array[StringName], "and the present")
	expect(not hub.ring.visible, "still nothing to choose")
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running, 20.0), "the next game comes by itself")
	hub.stop_game()
	expect(await _ready_to_choose(), "left early: now there is a menu")
	expect(&"shelf" in _shown(), "with the game just left")
	hub.say_goodbye()
	Engine.time_scale = 4.0
	expect(await until(func() -> bool: return _heard(WorkshopController.SLEEPY), 20.0), "the goodbye: the pet is sleepy")
	expect_eq(_pet().act, CompanionPet.Act.ASLEEP, "it lies down")
	expect(await until(func() -> bool: return hub.state == &"closed", 60.0), "and the visit is over")
	Engine.time_scale = 1.0
	expect(reports.any(func(r: Array) -> bool: return r[0] == &"pet_chosen") and reports.any(func(r: Array) -> bool: return r[0] == &"pet_present"), "logged")
	companion.load_state({})
	Save.reload()
	expect_eq([companion.pet, companion.presents], [&"pet_panda", [&"bowl"] as Array[StringName]], "saved with the child")


func test_leaving_early_brings_no_present_and_nobody_mentions_it() -> void:
	await _to_hub(_with_cat)
	expect(await until(func() -> bool: return App.session.running and App.session.trial != null, 60.0), "the desk plays")
	hub.stop_game()
	expect(await _ready_to_choose(), "back at the menu")
	expect(_heard(WorkshopController.LEFT_EARLY), "\"We can come back to these.\"")
	expect(not _heard(SHELF.level_by_id(OUTLINE).thanks), "no thanks for what was not done")
	expect(companion.presents.is_empty() and not &"toy_ball" in _shown(), "and no present")
	expect(_out(), "the pet is there, as before")


func test_a_new_child_sent_straight_to_the_workshop_is_welcomed() -> void:
	await _to_hub(Callable(), true)
	expect(await until(func() -> bool: return _heard(WorkshopController.WELCOME), 20.0), "\"Welcome to the workshop.\"")
	expect(not _heard(WorkshopController.HELLO_AGAIN), "not \"Hello again!\"")
	expect(HubMemory.get_or_make().been_here(), "and next time they have been here")


func test_a_child_who_was_here_is_greeted_and_hears_a_wish() -> void:
	await _to_hub(func() -> void:
		_with_cat()
		HubMemory.get_or_make().played.assign([&"real_life", &"shelf", &"dots"]), true)
	expect(await until(func() -> bool: return _heard(WorkshopController.HELLO_AGAIN), 20.0), "\"Hello again!\"")
	expect(await _ready_to_choose(), "the menu opens by itself")
	expect(not _heard(WorkshopController.WELCOME), "no second welcome")
	var wish := hub._activity(hub.ring.leader().kind).next_level().wish
	expect(await until(func() -> bool: return _heard(wish), 20.0), "the pet's wish is the game straight ahead")


func test_a_present_not_chosen_before_they_had_to_go_waits_for_the_next_visit() -> void:
	await _to_hub(func() -> void:
		companion.load_state({pet = &"pet_cat", owed = true})
		HubMemory.get_or_make().played.assign([&"real_life"]), true)
	expect(await _ready_to_choose(), "the menu opens by itself")
	expect_eq(_shown(), [&"toy_ball", &"bowl"] as Array, "with the presents")
	expect(await until(func() -> bool: return _heard(WorkshopController.CHOOSE), 10.0), "and Onion says so")
	await _choose(&"toy_ball")
	expect(await until(func() -> bool: return companion.presents == [&"toy_ball"], 10.0) and not companion.owed, "given, once")
	expect(await until(func() -> bool: return App.session.running, 60.0), "then the next game")


func test_a_present_not_chosen_is_there_when_staff_start_the_opening_again() -> void:
	await _to_hub(func() -> void:
		companion.load_state({pet = &"pet_cat", owed = true})
		HubMemory.get_or_make().played.assign([&"real_life"]))
	expect(await _ready_to_choose(), "the menu opens by itself")
	expect_eq(_shown(), [&"toy_ball", &"bowl"] as Array, "with the presents")
	expect(await until(func() -> bool: return _heard(WorkshopController.CHOOSE), 20.0), "and Onion says so")


func test_without_the_pet_the_same_games_come_with_no_wish_or_present() -> void:
	await _to_hub(func() -> void: companion.on = false)
	expect(await until(func() -> bool: return App.session.running, 60.0), "the first game at once")
	await _play_through()
	expect(await until(func() -> bool: return hub.state == &"game" and hub.current.id() == &"shelf" and App.session.running, 40.0), "then the next one")
	for level in SHELF.levels:
		expect(not _heard(level.wish) and not _heard(level.thanks), "no wish or thanks: %s" % level.id)
	expect(not _out() and companion.presents.is_empty(), "no pet, no present")


func test_staff_turn_the_pet_off_and_on_in_the_workshop() -> void:
	await _to_hub(func() -> void:
		_with_cat()
		HubMemory.get_or_make().played.assign([&"real_life", &"shelf", &"dots"]), true)
	expect(await _ready_to_choose() and _out(), "a child with a cat")
	await _turn_pet(false)
	expect(not _out(), "off: it is gone")
	await staff("pet", {id = "another", on = true})
	expect(not _out(), "a phone still showing the last child changes nothing for this one")
	expect_eq(App.module(&"Facilitator").more().pet, {on = false}, "the page says so")
	await _turn_pet(true)
	expect(_out() and companion.pet == &"pet_cat", "on: the same cat")


func test_every_level_the_workshop_plays_has_a_wish_and_thanks() -> void:
	await _to_hub()
	for activity in hub.activities:
		for level: TaskLevel in activity.levels():
			expect(not level.wish.is_empty() and not level.thanks.is_empty(), "%s / %s" % [activity.id(), level.id])


func test_presents_are_offered_by_turns_and_the_last_four_stand_round_the_pet() -> void:
	await boot()
	companion = App.module(&"Companion")
	expect(Companion.PRESENTS.all(func(id: StringName) -> bool: return ItemDef.find(id) != null), "every present exists")
	companion.load_state({pet = &"pet_dog"})
	companion.settle_at(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.8, -0.6)))
	for i in Companion.PRESENTS.size():
		var pair := companion.offered()
		expect(pair.size() == 2 and pair[0] != pair[1], "two different ones")
		expect(pair.any(func(id: StringName) -> bool: return not id in companion.presents), "with something new, present %d" % i)
		await companion.give(pair[0], Vector3(0.0, 1.0, -0.5))
	var nook := companion.find_child("Nook", true, false)
	expect_eq(nook.get_child_count(), 2 + Companion.SPOTS.size(), "the mat, the pet and four presents, never a heap")
	expect((nook.get_node(^"Newest") as Node3D).global_position.y < 0.81, "the newest landed on the table")


# -- an open palm -------------------------------------------------------------

const PALM_UP := Basis(Vector3.RIGHT, -PI / 2.0)
const VALID := XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID | XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID
const HELD_OUT := Vector3(-0.15, -0.4, -0.42)   # from the eyes

var _hand: XRHandTracker


func shutdown() -> void:
	if _hand != null:
		App.xr = null
		XRServer.remove_tracker(_hand)
		_hand = null
	await super.shutdown()


func _start_hand() -> void:
	await boot()
	App.xr = OpenXRInterface.new()
	_hand = XRHandTracker.new()
	_hand.name = &"/user/hand_tracker/left"
	_hand.hand = XRPositionalTracker.TRACKER_HAND_LEFT
	_hand.set_hand_joint_radius(TrackedHand.PALM, 0.018)
	XRServer.add_tracker(_hand)
	companion = App.module(&"Companion")
	companion.load_state({pet = &"pet_cat"})
	companion.settle_at(Transform3D(Basis.IDENTITY, App.head().global_position + Vector3(0.1, -0.4, -0.6)))
	companion.come()


func _show_palm(from_eye: Vector3, palm := PALM_UP, tracked := true) -> void:
	_hand.has_tracking_data = tracked
	var to_rig := App.rig.global_transform.affine_inverse()
	for joint in XRHandTracker.HAND_JOINT_MAX:
		var offset := Vector3(0.0, 0.004 * joint, 0.0) if joint > TrackedHand.PALM else Vector3.ZERO
		_hand.set_hand_joint_transform(joint, to_rig * Transform3D(palm, App.head().global_position + from_eye + palm * offset))
		_hand.set_hand_joint_flags(joint, VALID)


func test_the_pet_hops_onto_an_open_palm_and_home_again() -> void:
	await _start_hand()
	var home := _pet().global_position
	_show_palm(HELD_OUT)
	expect(await until(func() -> bool: return _pet().act == CompanionPet.Act.ON_HAND), "an open palm calls it")
	var moved := HELD_OUT + Vector3(-0.05, 0.03, -0.03)
	for step in 20:
		_show_palm(HELD_OUT.lerp(moved, step / 19.0))
		await frames()
	await wait(0.3)
	expect(_pet().global_position.distance_to(App.rig.pointer(&"left").palm().origin) < 0.02, "it rides along")
	expect(not App.rig.pointer(&"left").ui_available, "that hand's ray stays out of it")
	_show_palm(moved, PALM_UP, false)
	await wait(0.08)
	_show_palm(moved)
	await wait(0.2)
	expect_eq(_pet().act, CompanionPet.Act.ON_HAND, "a short gap in tracking keeps it")
	_show_palm(moved, PALM_UP.rotated(Vector3.FORWARD, PI))
	expect(await until(func() -> bool: return _pet().act == CompanionPet.Act.HOME), "the hand turned over: it hops home")
	expect(_pet().global_position.distance_to(home) < 0.001, "to its own place")
	expect(App.rig.pointer(&"left").ui_available, "the hand can choose again")


func test_a_pause_frees_the_hand_it_stands_on() -> void:
	await _start_hand()
	_show_palm(HELD_OUT)
	expect(await until(func() -> bool: return _pet().act == CompanionPet.Act.ON_HAND), "on the hand")
	App.hold_pause(&"facilitator", true)
	expect(App.rig.pointer(&"left").ui_available, "the hand can answer what stands in front of the paused game")
	App.hold_pause(&"facilitator", false)


func test_other_hand_poses_do_not_call_it() -> void:
	await _start_hand()
	for pose: Array in [[HELD_OUT, PALM_UP.rotated(Vector3.FORWARD, PI), "palm down"], [HELD_OUT, PALM_UP.rotated(Vector3.FORWARD, PI / 2.0), "a hand on its side"],
			[Vector3(-0.15, -0.4, -0.08), PALM_UP, "a hand near the chest"], [Vector3(-0.15, 0.15, -0.4), PALM_UP, "a raised hand"]]:
		_show_palm(pose[0], pose[1])
		await wait(0.6)
		expect_eq(_pet().act, CompanionPet.Act.HOME, pose[2])


func test_a_fingertip_strokes_it() -> void:
	await _start_hand()
	App.xr = null
	var strokes := record(_pet().stroked)
	var middle := _pet().global_position + Vector3.UP * _pet().body()
	var reach := App.rig.pointer(&"right").tip_reach
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, middle + Vector3(0.0, 0.3, reach)))
	await frames(5)
	expect(strokes.is_empty(), "a hand above it does nothing")
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, middle + Vector3(0.0, 0.0, reach)))
	await frames(5)
	expect_eq(strokes.size(), 1, "one stroke, however long the finger stays")


func test_a_game_staff_start_before_there_is_a_pet_ends_at_the_pets() -> void:
	await _to_hub()
	expect(await _ready_to_choose() and _shown() == Companion.PETS, "a new child chooses a pet first")
	await staff("play", {game = "shelf"})
	expect(await until(func() -> bool: return App.session.running, 40.0), "but staff start a game")
	await _play_through()
	expect(await _ready_to_choose() and _shown() == Companion.PETS, "then the pets rise by themselves")


func test_a_game_staff_stop_as_the_menu_closes_never_starts() -> void:
	await _to_hub(func() -> void:
		_with_cat()
		HubMemory.get_or_make().played.assign([&"real_life", &"shelf", &"dots"]), true)
	expect(await _choose(await _ahead()), "chosen")
	hub.current.level = hub.current.levels()[-1]   # staff's level for it
	var stopped := hub.current
	hub.stop_game()
	expect(await _ready_to_choose() and not App.session.running, "back at the menu")
	expect(stopped.level == null, "the level staff wanted then is forgotten")
	expect(await _choose(await _ahead()), "and the next choice")
	expect(await until(func() -> bool: return App.session.running, 40.0), "plays")


func test_a_game_chosen_as_the_headset_comes_off_waits_for_it() -> void:
	await _to_hub(func() -> void:
		_with_cat()
		HubMemory.get_or_make().played.assign([&"real_life", &"shelf", &"dots"]), true)
	expect(await _choose(await _ahead()), "chosen")
	App.hold_pause(&"facilitator", true)
	await wait(4.0)
	expect(not hub.cauldron_menu.in_game, "nothing starts with nobody there")
	App.hold_pause(&"facilitator", false)
	expect(await until(func() -> bool: return App.session.running, 40.0), "then it plays")


func _ahead() -> StringName:
	await _ready_to_choose()
	return hub.ring.leader().kind


func test_the_pet_turned_off_as_the_presents_rise_leaves_only_games() -> void:
	await _to_hub(_with_cat)
	expect(await until(func() -> bool: return App.session.running and App.session.trial != null, 60.0), "the desk plays")
	await _play_through()
	expect(await until(func() -> bool: return hub.ring.turning and hub.ring.impressions[0].item != null, 40.0), "presents rise")
	await _turn_pet(false)
	expect(await _ready_to_choose() and hub.ring.impressions.all(func(i: Impression) -> bool: return i.item == null), "games instead")


func test_the_pet_turned_off_as_the_games_rise_is_gone() -> void:
	await _to_hub(func() -> void:
		_with_cat()
		HubMemory.get_or_make().played.assign([&"real_life", &"shelf", &"dots"]), true)
	await _choose(await _ahead())
	await _play_through()
	expect(await until(func() -> bool: return hub.ring.opened and not hub.ring.turning and hub.ring.impressions[0].item != null, 40.0), "presents")
	Events.selected.emit(&"right", hub.ring.impressions[0].target, Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return hub.state == &"pet" and hub.ring.turning and hub.ring.impressions[0].item == null, 40.0), "given; the games rise")
	await _turn_pet(false)
	expect(await _ready_to_choose() and not _out(), "the pet is gone")
