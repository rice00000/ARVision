extends TestCase
## The workshop hub, Scenes 7–11 (Megan's visual pass, Nov 18; `claude/VISUAL_PASS_LOG.md`): the cauldron is the
## menu (a tap opens the fog menu), the first visit's welcome and game order, the exit token, lifting the gear out
## to finish, the dots' dimmed room and Onion's calm lines, and the closing. The child plays without a pet here;
## companion_test.gd has the pet.

var entry: Entry


## Into the hub as the opening's own flow leaves it (the first visit, with the welcome).
func _to_hub(played: Array[StringName] = []) -> WorkshopController:
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	App.module(&"Companion").on = false
	HubMemory.get_or_make().played.assign(played)
	app.autostart = true
	entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false
	entry.run()
	await until(func() -> bool: return entry.tools_ready and entry.zones_available(), 20.0)
	entry.call(&"_to_workshop", false)
	await until(func() -> bool: return App.main.current_scene == &"first_visit" and not App.main.switching, 30.0)
	await until(func() -> bool: return app.find_child("WorkshopController", true, false) != null, 10.0)
	return app.find_child("WorkshopController", true, false) as WorkshopController


func _said_line(said: Array, text: String) -> bool:
	return said.any(func(args: Array) -> bool: return args[0] == text)


func _in_hub(hub: WorkshopController) -> bool:
	return hub.state == &"hub" and not hub.ring.turning


## The child taps the cauldron (if the menu is closed) and waits for the fog to rise.
func _open(hub: WorkshopController) -> bool:
	if not await until(func() -> bool: return hub.state == &"hub" and not hub.ring.turning and not app.get_tree().paused, 30.0):
		return false
	if not hub.ring.opened:
		Events.selected.emit(&"right", hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)
	return await until(func() -> bool: return hub.ring.opened and not hub.ring.turning, 10.0)


func _choose(hub: WorkshopController, kind: StringName) -> bool:
	if not await until(func() -> bool: return _in_hub(hub) and hub.ring.impressions.any(func(i: Impression) -> bool: return is_instance_valid(i) and i.kind == kind), 30.0):
		return false
	if not await _open(hub):
		return false
	for impression in hub.ring.impressions:
		if impression.kind == kind:
			Events.selected.emit(&"right", impression.target, Vector3.ZERO, Vector3.FORWARD)
	return true


func _finish_rounds() -> void:
	while App.session.running:
		if App.session.trial != null and App.session.trial.is_running():
			App.session.trial.finish(true)
		await frames(2)


func test_the_welcome_leads_straight_into_everyday_objects() -> void:
	var said := record(Events.said)
	var hub := await _to_hub()
	expect(hub != null, "the hub runs in the first visit")
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.WELCOME), 20.0), "Onion: \"Welcome to the workshop.\"")
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.PARTICULAR), 20.0), "\"It's a bit particular, this place…\" (story chat, Nov 18)")
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.READY), 20.0), "the cauldron clicks ready: \"Well, this one's ready for us!\"")
	expect_eq(hub.ring.impressions.size(), 1, "one game to begin with, nothing locked in sight")
	var first := hub.ring.impressions[0]
	expect_eq(first.kind, &"real_life", "Everyday Objects comes first")
	expect_eq(first.label(), "Everyday Objects", "the name shown and spoken")
	expect(App.session.trial == null, "nothing plays before the line")
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.trial != null, 20.0), "then it starts by itself: nothing to choose yet")
	expect(not hub.ring.visible and not hub.ring.opened, "with no bubble on the way")


func test_a_child_who_opens_the_menu_during_the_welcome_chooses_and_is_shown_how() -> void:
	var said := record(Events.said)
	var hub := await _to_hub()
	expect(await _open(hub), "a tap on the cauldron")
	var first := hub.ring.impressions[0]
	expect(App.session.trial == null, "nothing plays until the child chooses")
	var cauldron := (App.main.get_node(^"Workshop") as Workshop).cauldron()
	expect(cauldron.visible, "the cauldron stays")
	expect(hub.cauldron_menu.engraving.is_visible_in_tree() and hub.cauldron_menu.engraving.get_parent() == cauldron, "the ☰ is engraved on the cauldron itself")
	var demo := hub.find_children("*", "DemoHand", true, false)
	expect(await until(func() -> bool: return not hub.cauldron_menu.is_lit(), 3.0), "the cauldron's glow goes while the menu is open")
	var eye := App.head().global_position
	expect(first.global_position.distance_to(eye) < 0.62, "the first bubble is within easy reach")
	expect(hub.ring.leader() == first, "the first game is centered and glowing")
	expect(await until(func() -> bool: return (demo[0] as DemoHand).visible, WorkshopController.CUE_AFTER + 4.0),
			"after ~5 s with no choice the hand shows aim-and-pinch")
	expect_eq(demo[0].get("_aim_at"), first.target, "the teaching hand points at Everyday Objects")
	expect(hub.stop_bubble == null, "no ✕ bubble in the hub")
	expect(not _said_line(said, WorkshopController.TOUR_LINES[&"game"]), "without words")


func test_a_hand_that_stays_on_a_bubble_is_told_to_pinch() -> void:
	var said := record(Events.said)
	var hub := await _to_hub()
	expect(await _open(hub), "a tap on the cauldron")
	var first := hub.ring.impressions[0]
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, first.target.global_position + Vector3(0.0, 0.0, 0.05)))
	expect(await until(func() -> bool: return hub.ring.lit == first, 5.0), "it lights up")
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.TOUR_LINES[&"game"]), 25.0), "told how to choose")


func test_after_the_desk_the_dots_come_by_themselves_with_their_lines() -> void:
	var said := record(Events.said)
	var hub := await _to_hub()
	expect(await _choose(hub, &"real_life"), "the child pinches Everyday Objects")
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.trial != null, 20.0), "the desk plays")
	expect_eq(hub.current.played_level.id, &"outline", "one pinch starts Ready to Study")
	expect_eq(App.session.trial.layout().things.size(), 1, "the first desk starts with the notebook alone")
	expect(hub.cauldron_menu.engraving.is_visible_in_tree(), "the ☰ engraved on the cauldron stays during the game")
	expect(hub.stop_bubble == null, "no ✕ until the child taps the cauldron")
	expect(not hub.ring.visible, "the menu drew into the cauldron for the game")
	expect(not hub.carry.enabled, "the gear can't be lifted during a game")
	Engine.time_scale = 4.0
	await _finish_rounds()
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.AWAKE[&"dots"]), 40.0), "Onion announces the next game")
	Engine.time_scale = 1.0
	expect(not hub.ring.visible, "with no bubble: it comes by itself")
	expect_eq(hub.ring.leader().kind, &"dots", "the dots lead")
	expect(await until(func() -> bool: return hub.state == &"game" and hub.current.id() == &"dots", 20.0), "The Dots")
	expect_eq(hub.ring.impressions.map(func(i: Impression) -> StringName: return i.kind), [&"real_life", &"dots"],
			"a child who opens the menu finds it beside the game just played, and nothing else")
	expect(not _said_line(said, "Thank you for helping."), "cut")
	expect(App.main.get_node(^"Magic").find_child("LevelCelebration", true, false) == null if App.main.has_node(^"Magic") else true, "no trophy in the workshop")
	expect(_said_line(said, WorkshopController.DOTS_AWAKE), "the child without a pet hears the invitation to play")


func test_a_cauldron_tap_in_a_game_pauses_it_and_its_x_ends_it_with_a_pinch_never_a_touch() -> void:
	var said := record(Events.said)
	var hub := await _to_hub()
	expect(await _choose(hub, &"real_life"), "the child pinches Everyday Objects")
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running and App.session.trial != null, 20.0), "the desk plays")
	Events.touched.emit(&"right", hub.cauldron_menu.target)   # a hand passing over the cauldron
	await wait(0.5)
	expect(hub.stop_bubble == null and not app.get_tree().paused, "a touch or hover over the cauldron never pauses a game")
	Events.selected.emit(&"right", hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)   # a pinch on the cauldron
	expect(await until(func() -> bool: return hub.stop_bubble != null, 5.0), "▶ and ✕ rise")
	expect(app.get_tree().paused, "the game pauses")
	await wait(0.7)
	Events.touched.emit(&"right", hub.stop_bubble.target)   # a hand passing through it
	await frames(3)
	expect(hub.stop_bubble != null and App.session.running, "a touch (a sweep through it) never counts")
	Events.selected.emit(&"right", hub.stop_bubble.target, Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return not App.session.running, 10.0), "a pinch ends the game")
	expect(not app.get_tree().paused, "the pause is over")
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.LEFT_EARLY), 15.0), "Onion: \"We can come back to these.\"")
	expect(await until(func() -> bool: return _in_hub(hub), 20.0), "back at the hub")
	expect(not _said_line(said, "There. Everything's found its place."), "no claim of success")


func test_a_paused_game_waits_for_the_child_and_carries_on_with_the_arrow_or_a_second_tap() -> void:
	var hub := await _to_hub()
	expect(await _choose(hub, &"real_life"), "Everyday Objects is chosen")
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running and App.session.trial != null, 20.0), "the desk plays")
	Events.selected.emit(&"right", hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return hub.stop_bubble != null, 5.0), "paused")
	Events.selected.emit(&"right", hub.resume_bubble.target, Vector3.ZERO, Vector3.FORWARD)
	await wait(0.7)
	expect(hub.resume_bubble != null, "a press in the first half second is ignored")
	var gap := hub.resume_bubble.bubble.global_position.distance_to(hub.stop_bubble.bubble.global_position)
	expect(gap > Impression.BUBBLE_RADIUS * 2.0 * WorkshopController.PAUSE_SCALE, "▶ and ✕ stand apart")
	Engine.time_scale = 4.0
	await wait(20.0)
	Engine.time_scale = 1.0
	expect(hub.resume_bubble != null and app.get_tree().paused, "nothing goes away by itself: it waits for the child")
	Events.selected.emit(&"right", hub.resume_bubble.target, Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return hub.stop_bubble == null and not app.get_tree().paused, 5.0), "▶: the game goes on")
	expect(App.session.running and hub.state == &"game", "the same game, still running")
	Events.selected.emit(&"right", hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return hub.stop_bubble != null, 5.0), "paused again")
	await wait(0.3)
	Events.selected.emit(&"right", hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return hub.stop_bubble == null and not app.get_tree().paused, 3.0), "a second tap: it carries on")
	expect(App.session.running, "still running")


func test_lifting_the_gear_out_ends_the_visit_and_setting_it_back_does_nothing() -> void:
	var said := record(Events.said)
	var hub := await _to_hub()
	expect(await _open(hub), "the menu is open")
	expect(hub.carry.enabled, "the gear can be lifted out in the hub")
	hub.carry.picked_up.emit()   # the child lifts it
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.ALL_DONE), 10.0), "Onion: \"All done for today?\"")
	hub.carry.released.emit(true)   # set back in
	await frames(10)
	expect(hub.state == &"hub" and hub.ring.visible, "set back in: nothing happens")
	hub.carry.simulate(0.2)   # lifted and set back in for real
	expect(await until(func() -> bool: return hub.carry.has_been_picked_up(), 3.0), "lifted")
	expect(await until(func() -> bool: return not hub.carry.has_been_picked_up(), 3.0), "back in its socket, it can be lifted again")
	hub.carry.held = true
	hub.carry._let_go()   # the hand is lost from sight
	expect(await until(func() -> bool: return hub.carry.enabled and not hub.carry.has_been_picked_up(), 3.0) and hub.state == &"hub" and hub.get("_picked") == &"", "a lost hand decides nothing: the gear goes back in")
	Engine.time_scale = 4.0
	hub.carry.released.emit(false)   # let go elsewhere
	expect(await until(func() -> bool: return not hub.ring.visible, 15.0), "the menu sinks into the cauldron first")
	expect(await until(func() -> bool: return hub.state == &"closed", 90.0), "the closing plays")
	Engine.time_scale = 1.0
	expect(not _said_line(said, "Thank you for trying that with me."), "cut")
	expect(_said_line(said, "It's been lovely having you here."), "the goodbye opens with this")
	var workshop := App.main.get_node(^"Workshop") as Workshop
	expect(not (workshop.get("_mechanism") as Node3D).visible, "the empty socket faded into the table")


## Megan, Nov 18: after the goodbye a tap on the cauldron starts again: Onion and the socket come back, the gear
## pops out, the child sets it in; no hello, no lines; then the menu opens.
func test_after_the_goodbye_a_cauldron_tap_restarts_with_the_gear_to_set_back() -> void:
	var said := record(Events.said)
	var reported := record(Events.reported)
	var hub := await _to_hub()
	expect(await _open(hub), "the menu is open")
	var workshop := App.main.get_node(^"Workshop") as Workshop
	var gear := workshop.gear_node()
	var original := gear.global_position
	var sounds: Sounds = workshop.get("_sounds")
	Engine.time_scale = 4.0
	gear.global_position += Vector3(0.24, 0.10, 0.0)
	hub.carry._release()   # let go well away from the socket
	expect(await until(func() -> bool: return hub.state == &"closed", 90.0), "the closing plays")
	Engine.time_scale = 1.0
	var lines := said.size()
	Events.selected.emit(&"right", hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)   # a tap on the cauldron
	expect(await until(func() -> bool: return hub.state == &"restarting", 5.0), "it starts again")
	expect(reported.any(func(r: Array) -> bool: return r[0] == WorkshopController.RESTARTED), "logged")
	expect(await until(func() -> bool: return hub.carry.enabled and workshop.gear_node().visible, 10.0), "the gear popped out, ready to pick up")
	expect((workshop.get("_mechanism") as Node3D).visible, "the socket is back")
	expect(workshop.onion.visible, "Onion is back")
	hub.carry.held = true
	hub.carry.call(&"_let_go")   # the hand is lost with the gear in it
	expect(not hub.carry.has_docked(), "the gear doesn't go in by itself")
	await hub.carry.settled
	expect_eq(sounds.played.count(&"gear_drop"), 1, "a soft landing when it misses the socket")
	expect(not sounds.played.has(&"seat"), "no false success on the table")
	hub.carry.simulate(0.2)   # the child sets it back in
	await hub.carry.docked
	expect_eq(sounds.played.count(&"gear_lift"), 1, "the restart has the lift sound too")
	expect_eq(sounds.played.count(&"seat"), 1, "one click on contact")
	expect(gear.global_position.is_equal_approx(original), "the click and the gear return to the original socket")
	expect(hub.find_child("place_signal", true, false) != null, "the same ring as in the opening")
	expect(await until(func() -> bool: return hub.state == &"hub" and hub.ring.opened, 20.0), "the gear in: the menu opens")
	expect_eq(said.size(), lines, "no hello and no lines")
	expect(not _said_line(said.slice(lines), WorkshopController.ALL_DONE), "picking the gear up was not \"All done for today?\"")


func test_the_dots_dim_the_room_and_onion_answers_a_wrong_throw() -> void:
	var said := record(Events.said)
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	MotionTutorial.forget()
	app.autostart = true
	entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false
	entry.run()
	await until(func() -> bool: return entry.tools_ready and entry.zones_available(), 20.0)
	FirstVisit.start_with = &"motion"
	entry.call(&"_to_workshop", true)
	await until(func() -> bool: return App.main.current_scene == &"first_visit" and not App.main.switching, 30.0)
	expect(await until(func() -> bool: return _said_line(said, "So many little dots. It all looks a bit jumbled, doesn't it?"), 60.0), "Onion's intro to the dots")
	var arrived := App.main.find_children("*", "MotionCloud", true, false)
	expect(not arrived.is_empty(), "the dots come in as Onion speaks (Megan, Nov 18)")
	Engine.time_scale = 4.0
	expect(await until(func() -> bool: return App.main.find_child("MotionTutorial", true, false) != null, 60.0), "then the throw is taught")
	MotionTutorial.mark_taught()
	(App.main.find_child("MotionTutorial", true, false) as MotionTutorial).stop()
	expect(await until(func() -> bool:
		var found := App.main.get_node_or_null(^"FirstVisit/Visit/Motion") as MotionVisit
		return found != null and found.in_motion() and App.session.trial != null, 90.0), "the dots rounds run")
	var visit := App.main.get_node_or_null(^"FirstVisit/Visit/Motion") as MotionVisit
	expect(is_equal_approx(App.reality.view.dim, MotionVisit.DIM.dim), "the room is dimmed to 60 %% for the rounds (%.2f)" % App.reality.view.dim)
	expect(is_equal_approx(Lantern.dimmed, MotionVisit.DIM.dim), "the lanterns dim with the room (Megan, Nov 18 4:43)")
	Events.report(&"motion_wrong", {})
	expect(await until(func() -> bool: return _said_line(said, MotionVisit.WRONG_LINE), 10.0), "a wrong throw gets Onion's calm line")
	expect(not _said_line(said, "Not that way. They went this way. Try again."), "not Wei's")
	await take_ball(&"right")
	input.track(&"right", false)
	await wait(MotionTutorial.Motion.NUDGE_AFTER + 0.2)
	expect(_said_line(said, MotionTutorial.Motion.WALL_GRAB_LINE), "help find the ball after tracking is lost")
	expect(not _said_line(said, MotionTutorial.Motion.NUDGE_LINE), "no reminder to watch dots without the ball")
	input.track(&"right", true)
	await _finish_rounds()
	expect(await until(func() -> bool: return not visit.in_motion() and App.reality.view.dim < 0.01, 30.0), "the haze clears once after the last round")
	expect(Lantern.dimmed < 0.01, "the lanterns are back to full as the haze clears")
	Engine.time_scale = 1.0
	FirstVisit.start_with = &""


## The socket sits at the table's front right (Megan, Nov 18; was right of middle, Nov 17 late). It fades under Wei's
## bench during Ready to Study (the board can reach it there too).
func test_the_socket_sits_front_right_and_hides_under_the_bench_during_the_desk() -> void:
	var hub := await _to_hub([&"real_life"])
	var workshop := App.main.get_node(^"Workshop") as Workshop
	var socket := workshop.get("_mechanism") as Node3D
	var eye := App.head().global_position
	var to := Vector3(socket.global_position.x - eye.x, 0.0, socket.global_position.z - eye.z)
	var ahead := -App.head().global_basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var angle := rad_to_deg(ahead.signed_angle_to(to.normalized(), Vector3.DOWN))
	expect(angle > 20.0, "the socket is to the child's right, out of the middle (%d degrees)" % roundi(angle))
	expect(to.length() < 0.5, "and near the table's near edge (%.2f m)" % to.length())
	expect(await _choose(hub, &"real_life"), "the child pinches Everyday Objects")
	expect(await until(func() -> bool: return hub.state == &"game" and not socket.visible and App.session.running, 10.0), "the socket fades during the desk game")
	Engine.time_scale = 4.0
	await _finish_rounds()
	expect(await until(func() -> bool: return _in_hub(hub), 40.0), "back at the hub")
	Engine.time_scale = 1.0
	expect(socket.visible, "the socket is back")


## Issue 5: a label never plays on top of a line, nor in the hub's first moments.
func test_a_hand_at_a_bubble_says_its_name_and_never_talks_over_onion() -> void:
	var said := record(Events.said)
	var hub := await _to_hub([&"real_life"])
	expect(await _open(hub), "the menu is open")
	var voice := App.module(&"Voice")
	await until(func() -> bool: return voice.speaking() == "", 20.0)
	await wait(WorkshopController.LABEL_SETTLE + WorkshopController.LABEL_QUIET + 2.0)
	var dots: Impression = hub.ring.impressions.filter(func(i: Impression) -> bool: return i.kind == &"dots")[0]
	var desk: Impression = hub.ring.impressions.filter(func(i: Impression) -> bool: return i.kind == &"real_life")[0]
	hub.ring.hovered.emit(dots)
	await frames(2)
	expect_eq(voice.speaking(), "The Dots", "a hand at the dots: their name")
	hub.ring.hovered.emit(desk)   # Megan, Nov 18 5:14: the name matches where the hand is now
	await frames(2)
	expect_eq(voice.speaking(), "Everyday Objects", "the next bubble's name plays at once, cutting the last one")
	await wait(3.0)
	var named := said.filter(func(args: Array) -> bool: return args[0] == "Everyday Objects").size()
	Onion.line(WorkshopController.READY, hub)
	await frames(2)
	hub.ring.hovered.emit(desk)
	await frames(2)
	expect_eq(said.filter(func(args: Array) -> bool: return args[0] == "Everyday Objects").size(), named, "no label while Onion is still speaking")
	expect_eq(voice.speaking(), WorkshopController.READY, "Onion's line goes on")


## Megan, Nov 18: a bubble is chosen by a click or pinch only, never by a touch or a hand passing by.
func test_a_touch_on_a_bubble_never_chooses_it() -> void:
	var hub := await _to_hub()
	await until(func() -> bool: return hub.state == &"hub" and not hub.ring.turning and not app.get_tree().paused, 30.0)
	Events.selected.emit(&"right", hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return hub.ring.opened and not hub.ring.turning, 10.0), "the menu is open")
	var first := hub.ring.impressions[0]
	Events.touched.emit(&"right", first.target)
	await wait(1.0)
	expect_eq(hub.state, &"hub", "a touch didn't choose it")
	Events.selected.emit(&"right", first.target, Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return hub.state == &"game", 10.0), "a pinch does")


## The desktop's dev skip (Megan, Nov 18): opens the menu, wins a game's rounds.
func test_the_dev_skip_moves_through_the_hub() -> void:
	var hub := await _to_hub()
	var skip := DevSkip.new()
	app.add_child(skip)
	await until(func() -> bool: return hub.state == &"hub" and not hub.ring.turning and not app.get_tree().paused, 30.0)
	skip.skip()
	expect(await until(func() -> bool: return hub.ring.opened, 10.0), "skip opens the menu")
	expect(await _choose(hub, &"real_life"), "Everyday Objects is chosen")
	await until(func() -> bool: return hub.state == &"game" and App.session.running, 30.0)
	skip.skip()
	expect(await until(func() -> bool: return hub.state == &"hub", 90.0), "skip wins the rounds: back at the hub")
	Engine.time_scale = 1.0



## Help in the hub: a raised hand. One thing at a time, the rest dimmed; a real action stops it.
func test_asking_for_help_shows_one_thing_at_a_time_and_a_real_action_stops_it() -> void:
	var said := record(Events.said)
	var hub := await _to_hub()
	expect(await _choose(hub, &"real_life"), "Everyday Objects is chosen")
	await until(func() -> bool: return hub.state == &"game" and App.session.running, 20.0)
	await _finish_rounds()
	expect(await _open(hub), "the child opens the menu before the next game starts")
	await wait(2.0)
	Events.help_requested.emit()
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.TOUR_OPENING), 30.0), "\"Need a little reminder? I'll show you.\"")
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.TOUR_LINES[&"game"]), 10.0), "first: pinch a bubble")
	var beside := hub.ring.impressions[0]   # the desk, beside the dots
	expect(beside != hub.ring.leader() and beside._body.find_children("*", "GeometryInstance3D", true, false).any(func(m: GeometryInstance3D) -> bool: return m.transparency > 0.2), "the others dim a little")
	expect(await until(func() -> bool: return _said_line(said, WorkshopController.TOUR_LINES[&"gear"]), 20.0), "last: the gear")
	expect(not _said_line(said, WorkshopController.TOUR_LINES[&"cauldron"]), "the menu is open: nothing about opening it")
	expect(await until(func() -> bool: return not hub._touring, 10.0), "then it ends")
	expect(beside._body.find_children("*", "GeometryInstance3D", true, false).all(func(m: GeometryInstance3D) -> bool: return m.transparency < 0.01), "nothing dimmed after")
	Events.help_requested.emit()
	expect(await until(func() -> bool: return hub._touring, 5.0), "again")
	hub.carry.picked_up.emit()   # a real action
	await frames(2)
	expect(not hub._touring, "a real action stops it at once")
	hub.carry.released.emit(true)


## The hand asks Onion: a pinch on it while it is quiet is a request for help; while it talks, it only cuts the line.
func test_a_pinch_on_onion_asks_for_help() -> void:
	var hub := await _to_hub([&"real_life"])
	expect(await _open(hub), "the menu is open")
	var asked := record(Events.help_requested)
	var voice := App.module(&"Voice")
	await until(func() -> bool: return voice.speaking() == "", 20.0)
	await wait(1.0)
	var onion := (App.main.get_node(^"Workshop") as Workshop).onion.global_position
	var from := App.head().global_position
	Events.say(WorkshopController.READY)
	await wait(0.6)
	Events.selected.emit(&"right", null, from, (onion - from).normalized())
	expect_eq(asked.size(), 0, "while it talks: the line is cut, nothing more")
	await wait(1.0)
	Events.selected.emit(&"right", null, from, (onion - from).normalized())
	expect_eq(asked.size(), 1, "while it is quiet: help")
	expect(hub._touring, "and Onion shows what to do")


## The menu never shows more than three games: the next one ahead, the last two played beside it. Once all are open,
## the one left alone longest comes next.
func test_games_open_one_by_one_and_then_take_turns() -> void:
	var hub := await _to_hub()
	var shown := func() -> Array: return hub.ring.impressions.map(func(i: Impression) -> StringName: return i.kind)
	expect_eq(shown.call(), [&"real_life"], "the first visit: one game")
	for kind: StringName in [&"real_life", &"dots", &"stir"]:
		expect(await _choose(hub, kind), "%s is chosen" % kind)
		expect(await until(func() -> bool: return hub.state == &"game" and App.session.running, 60.0), "%s plays" % kind)
		await _finish_rounds()
		expect(await _open(hub), "back at the hub after %s" % kind)
		await wait(2.0)
	expect_eq(shown.call(), [&"dots", &"butterflies", &"stir"], "the butterflies opened, between the last two played")
	expect(await _choose(hub, &"butterflies"), "the butterflies are chosen")
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running, 30.0), "Wei's butterflies play")
	await _finish_rounds()
	expect(await until(func() -> bool: return _in_hub(hub), 90.0), "and back to the hub")
	hub.played.assign(hub.activities.map(func(a: Summonable) -> StringName: return a.id()))
	hub._offer_games()
	expect_eq(hub.ring.leader().kind, &"real_life", "all played: the one left alone longest is next")
	hub.memory.mark_played(&"real_life")
	hub._offer_games()
	expect_eq(hub.ring.leader().kind, &"dots", "then the next one")
	expect_eq(hub.ring.impressions.size(), 3, "never more than three")


func test_the_menu_opens_facing_the_child_and_follows_them_calmly_round_the_cauldron() -> void:
	var hub := await _to_hub()
	expect(await _open(hub), "the menu opens")
	var ring := hub.ring
	var facing := func() -> float:
		var eye := App.head().global_position
		var flat := Vector3(eye.x - ring.global_position.x, 0.0, eye.z - ring.global_position.z).normalized()
		return rad_to_deg(ring._toward.angle_to(flat))
	expect(facing.call() < 5.0, "it opens facing the child (%.0f°)" % facing.call())
	var toward: Vector3 = ring._toward
	App.rig.global_position += App.rig.global_basis.x * 0.1   # a small sway: the menu stays still
	await wait(1.2)
	expect(ring._toward.is_equal_approx(toward), "a small sway moves nothing")
	var mouth := ring.mouth
	var from := App.rig.global_position
	var round := Vector3(from.x - mouth.x, 0.0, from.z - mouth.z).rotated(Vector3.UP, deg_to_rad(70.0))
	App.rig.global_position = Vector3(mouth.x + round.x, from.y, mouth.z + round.z)   # the child walks round
	expect(await until(func() -> bool: return ring._follow != null and ring._follow.is_running(), 2.0), "the menu glides after them")
	await wait(ImpressionRing.FOLLOW_SECONDS + 0.3)
	expect(facing.call() < 5.0, "it faces them again (%.0f°)" % facing.call())
	var front := ring.impressions[0]
	var to_eye := (App.head().global_position - front.global_position).normalized()
	expect(front.global_basis.z.normalized().dot(to_eye) > 0.95, "the bubbles turn to the child's eyes, never edge-on")


func test_every_game_has_a_coloured_model_in_its_bubble() -> void:
	for kind in Impression.PIECES:
		var model := Impression.PIECES[kind].instantiate()
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		expect(not meshes.is_empty(), "%s has a model" % kind)
		for mesh: MeshInstance3D in meshes:
			var look := mesh.mesh.surface_get_material(0)
			expect_eq(look.resource_path if look else "", "res://content/pets/soft.tres", "%s: its import uses the material that shows its colours" % kind)
		model.free()
