extends TestCase
## A missed instruction should come back without a button or gesture.

var said: Array


func _start() -> Entry:
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	said = record(Events.said)
	app.autostart = true
	var entry: Entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false
	entry.run()
	expect(await until(func() -> bool: return entry.tools_ready and entry.zones_available(), 20.0), "the room is ready")
	return entry


func _count(text: String) -> int:
	return said.count([text])


func test_tapping_ends_the_reminder_and_a_jump_cancels_the_next_one() -> void:
	var entry := await _start()
	var voice := App.module(&"Voice")
	await jump_to_intro_part(&"touch")
	expect(await until(func() -> bool: return _count(Entry.TAP_LINE) == 2, 15.0), "a second invitation to tap")
	entry._on_target(entry._cauldron_target)
	expect(voice.speaking() != Entry.TAP_LINE, "the tap stops the invitation")
	await jump_to_intro_part(&"pickup")
	expect(await until(func() -> bool: return _count(Entry.PICKUP_LINE) == 2, 15.0), "just how to pinch")
	await jump_to_intro_part(&"hello")
	expect(voice.speaking() != Entry.PICKUP_LINE, "no old reminder after a jump")


func test_a_missed_placement_changes_to_a_pickup_after_a_drop() -> void:
	var entry := await _start()
	var voice := App.module(&"Voice")
	var reports := record(Events.reported)
	await jump_to_intro_part(&"place")
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, Carry.middle_of(entry._gear) + Vector3.BACK * 0.05))
	await frames(2)
	input.press(&"right", &"trigger_click", true)
	expect(await until(func() -> bool: return entry._carry.held), "holding the gear")
	expect(await until(func() -> bool: return _count(Entry.PLACE_LINE) == 2, 15.0), "how to release it")
	expect_eq(entry._demo._mode, DemoHand.Mode.LOWER_RELEASE, "shows where to let go")
	input.track(&"right", false)
	expect(await until(func() -> bool: return not entry._carry.held), "set down after tracking loss")
	expect(voice.speaking() != Entry.PLACE_LINE, "no longer told to release")
	expect(await until(func() -> bool: return _count(Entry.PICKUP_LINE) == 1, 15.0), "now pick it up")
	expect_eq(entry._demo._mode, DemoHand.Mode.PINCH_LIFT, "shows the new action")
	await wait(Entry.REMIND_AFTER * 2.0)
	expect_eq(_count(Entry.PICKUP_LINE), 1, "not a loop")
	expect(not reports.any(func(args: Array) -> bool: return args[0] == &"entry_helped"), "still the child's turn")


func test_a_child_can_miss_the_pet_invitation_and_still_learn_the_pinch() -> void:
	var entry := await _start()
	entry._to_workshop()
	expect(await until(func() -> bool: return _count(WorkshopController.WHO) == 1, 30.0), "asked to choose a pet")
	var hub: WorkshopController = App.hub
	var line: String = WorkshopController.TOUR_LINES[&"game"]
	App.hold_pause(&"test", true)
	await wait(WorkshopController.CUE_AFTER + Entry.REMIND_AFTER + 1.0)
	expect_eq(_count(line), 0, "waiting while paused does not trigger a cue")
	App.hold_pause(&"test", false)
	expect(await until(func() -> bool: return _count(line) == 1, 20.0), "the pinch is explained without a hover")
	expect_eq(hub._demo._mode, DemoHand.Mode.AIM_PINCH, "the hand demonstrates the gesture")
	Events.selected.emit(&"right", hub.ring.leader().target, Vector3.ZERO, Vector3.FORWARD)
	expect(App.module(&"Voice").speaking() != line, "choosing stops the cue")
	expect_eq(hub._demo._mode, DemoHand.Mode.NONE, "no hand over the chosen pet")


func test_restart_waits_for_the_child_and_teaches_the_current_gear_action() -> void:
	var entry := await _start()
	App.module(&"Companion").on = false
	entry._to_workshop()
	expect(await until(func() -> bool: return App.hub != null and App.hub.state == &"hub", 20.0), "in the workshop")
	var hub: WorkshopController = App.hub
	hub.say_goodbye()
	Engine.time_scale = 4.0
	expect(await until(func() -> bool: return hub.state == &"closed", 60.0), "the visit ends")
	Engine.time_scale = 1.0
	Events.selected.emit(&"right", hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return _count(Entry.PICKUP_LINE) == 1, 25.0), "reminded how to take the gear")
	expect_eq(hub._demo._mode, DemoHand.Mode.PINCH_LIFT, "the hand is over the gear")
	var gear := hub.workshop.gear_node()
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, Carry.middle_of(gear) + Vector3.BACK * 0.05))
	await frames(2)
	input.press(&"right", &"trigger_click", true)
	expect(await until(func() -> bool: return hub.carry.held), "taken")
	expect(App.module(&"Voice").speaking() != Entry.PICKUP_LINE, "the pickup cue is over")
	expect(await until(func() -> bool: return _count(Entry.PLACE_LINE) == 1, 20.0), "reminded how to place it")
	expect_eq(hub._demo._mode, DemoHand.Mode.LOWER_RELEASE, "the hand is over the socket")
	expect(hub.carry.held and not hub.carry.has_docked(), "still in the child's hand")
