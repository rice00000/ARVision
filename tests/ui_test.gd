extends TestCase

const FIND := preload("res://trials/find/find.tres")


func test_ui_requires_an_aimed_pinch_even_when_a_hand_passes_through_it() -> void:
	var plan := plan_of(FIND, 1)
	plan.blocks[0].ray = false
	await boot(plan)
	App.session.play(plan)
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var home: UITarget = App.rig.find_child("menu_open", true, false)
	var at := home.global_position
	var pointer := App.rig.pointer(&"right")
	var touched := record(Events.touched)
	input.point(&"right", at + Vector3.BACK * 0.2, at)
	await frames(3)
	input.point(&"right", at + Vector3.BACK * pointer.tip_reach, at)
	await frames(3)
	expect(touched.is_empty() and not App.menu_active(), "passing through the menu entry cannot open it")
	Events.touched.emit(&"right", home)
	await frames(2)
	expect(not App.menu_active(), "home has no touch listener")
	var raw_pinch := {paused = false}
	var on_button := func(_hand: StringName, action: StringName, pressed: bool) -> void:
		if action == &"trigger_click" and pressed: raw_pinch.paused = get_tree().paused
	Events.button.connect(on_button)
	await select(at)
	Events.button.disconnect(on_button)
	await frames(3)
	expect(App.module(&"Home").is_open, "an aimed pinch opens home in grab-only training")
	expect(raw_pinch.paused, "the menu pauses before gameplay hears the pinch")
	App.module(&"Home").close()


func test_a_staff_pause_puts_the_players_menu_away_until_someone_continues() -> void:
	await boot()
	var home := App.module(&"Home")
	var entry := App.rig.find_child("menu_open", true, false) as UITarget
	var card: StaffCard = (App.module(&"Facilitator") as Facilitator).card
	await staff("pause")
	expect(get_tree().paused and card.visible, "paused, and the card says so")
	expect(App.subtitle_slot() != null and card.is_ancestor_of(App.subtitle_slot()), "subtitles keep clear of it")
	expect(not entry.visible and entry.collision_layer == 0, "the player's Menu button is away")
	Events.selected.emit(&"right", entry, Vector3.ZERO, Vector3.FORWARD)
	await frames(2)
	expect(not home.is_open, "a queued press cannot open it")
	await wait(0.35)
	await select((card.find_child("staff_continue", true, false) as Target).global_position)
	await frames(2)
	expect(not get_tree().paused and not card.visible, "Continue in the headset ends a staff pause: a lost phone strands nobody")
	expect(entry.visible, "and the Menu button is back")


func test_the_menus_staff_tools_shows_where_the_page_is_and_play_goes_on() -> void:
	await boot(plan_of(FIND, 1))
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var trial := App.session.trial
	var home := App.module(&"Home")
	var card: StaffCard = (App.module(&"Facilitator") as Facilitator).card
	expect(not card.visible, "nothing about staff until someone asks")
	await select((App.rig.find_child("menu_open", true, false) as Target).global_position)
	await wait(0.35)
	await select((home.find_child("menu_staff_tools", true, false) as Target).global_position)
	await frames(2)
	expect(card.visible and not home.is_open, "the card with the page's address")
	expect(App.session.trial == trial and not get_tree().paused, "and the same round goes on")
	input.menu()
	await frames(2)
	expect(not card.visible and not get_tree().paused, "the left-hand menu pinch puts it away")
	input.menu()
	await frames(2)
	expect(card.visible, "and brings it back")
	card.set("_left", 0.05)
	await wait(0.2)
	expect(not card.visible, "it goes away by itself")


func test_the_openings_jumps_are_offered_only_in_the_opening() -> void:
	await boot(null, &"intro")
	var page := App.module(&"Facilitator") as Facilitator
	var intro := App.main.intro()
	intro.run()
	await until(func() -> bool: return intro.tools_ready)
	expect(page.more().developer.jumps.any(func(jump: Dictionary) -> bool: return jump.id == &"hello"), "jumps during setup")
	expect(not page.more().developer.zones, "no zones before the layout exists")
	await App.main.change_scene(&"find_object")
	expect_eq(page.more().developer.jumps, [], "none in another scene")


func test_shared_ray_focus_feedback_and_tracking_loss_work_while_paused() -> void:
	await boot()
	await staff("pause")
	var button: UITarget = App.module(&"Facilitator").find_child("staff_continue", true, false)
	var pointer := App.rig.pointer(&"right")
	var at := button.global_position
	var world_ui := EntryButton.new()
	app.add_child(world_ui)
	world_ui.setup("World UI", &"world_ui", Color.WHITE, Vector2(0.2, 0.1), 0.0)
	world_ui.global_position = at + Vector3.BACK * 0.15
	input.point(&"right", at + Vector3.BACK * 0.3, at)
	await frames(4)
	expect(get_tree().paused and button.hovered, "paused UI receives ray hover")
	expect(pointer.aimed == button, "in-world UI cannot intercept a modal panel's ray")
	expect(pointer.get_node(^"UIRay").visible and pointer.get_node(^"UICursor").visible, "ray and hit marker visible")
	expect(button.get_node(^"Focus").visible, "button has a shared focus outline")
	var sounds := record(Events.sound)
	var presses := func() -> int: return sounds.filter(func(args: Array) -> bool: return args[0] == &"ui_press").size()
	input.track(&"right", false)
	await frames(3)
	expect(not button.hovered and pointer.aimed == null, "tracking loss clears the focus immediately")
	expect(not pointer.get_node(^"UIRay").visible, "untracked hands have no ray")
	input.click(&"right", &"trigger_click")
	expect(presses.call() == 0 and get_tree().paused, "tracking loss cannot confirm a stale target")
	input.track(&"right", true)
	await wait(0.4)
	input.click(&"right", &"trigger_click")
	await frames(3)
	expect(not get_tree().paused, "the pinch presses it")
	expect_eq(presses.call(), 1, "one confirmation sound")


func test_ui_touches_and_nearby_grips_cannot_replay_a_session() -> void:
	await boot()
	var replay := ReplayButton.new()
	app.add_child(replay)
	replay.global_position = App.head().global_position + Vector3(0, -0.1, -0.5)
	var pressed := record(replay.pressed)
	var at := replay.global_position
	Events.touched.emit(&"right", replay)
	input.point(&"right", at + Vector3.BACK * 0.05, at + Vector3.BACK)
	await frames(3)
	input.click(&"right", &"grip_click")
	await frames(3)
	expect(pressed.is_empty(), "neither a touch event nor a nearby grip activates UI")
	await select(at)
	expect_eq(pressed.size(), 1, "a ray pinch replays once")


func test_gameplay_keeps_direct_touch_without_a_visible_ui_ray() -> void:
	await boot(plan_of(FIND, 1))
	var target := Target.sphere(&"toy", 0.05)
	app.add_child(target)
	target.global_position = Vector3(0, 0.9, -0.5)
	var pointer := App.rig.pointer(&"right")
	input.point(&"right", Vector3(0, 0.9, 0), target.global_position)
	await frames(3)
	expect(not pointer.get_node(^"UIRay").visible, "normal gameplay has no UI beam")
	var touched := record(Events.touched)
	input.point(&"right", target.global_position + Vector3.BACK * pointer.tip_reach, target.global_position)
	await frames(3)
	expect_eq(touched.size(), 1, "reaching still touches a toy")
