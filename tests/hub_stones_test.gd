extends TestCase
## The hub's stones, games and levels, and the eye (design chat, Nov 18, `claude/DESIGN_STONES_AND_LEVELS.md`
## and the 9:54 update of `claude/DESIGN_EXIT_AND_HELP.md`).

const SHELF := preload("res://content/tasks/tidy_shelf.tres")

var entry: Entry


## Into the hub. [param prep] runs after boot, before the opening hands over (to set saved progress).
func _to_hub(prep := Callable(), first := &"", check_ins := false) -> WorkshopController:
	Engine.time_scale = 1.0
	await boot(null, &"intro", check_ins)
	app.autostart = true
	entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false
	if prep.is_valid():
		prep.call()
	entry.run()
	await until(func() -> bool: return entry.tools_ready and entry.zones_available(), 20.0)
	FirstVisit.start_with = first
	entry.call(&"_to_workshop", false)
	await until(func() -> bool: return App.main.current_scene == &"first_visit" and not App.main.switching, 30.0)
	await until(func() -> bool: return app.find_child("WorkshopController", true, false) != null, 10.0)
	return app.find_child("WorkshopController", true, false) as WorkshopController


## Games played on earlier visits.
func _played(ids: Array[StringName]) -> void:
	var memory := HubMemory.get_or_make()
	for id in ids:
		memory.played.append(id)


## Finished, and climbed to the top (so the next level is the one to play).
func _done(levels: Array[StringName]) -> void:
	App.main.progress.done[&"tidy_shelf"] = levels.duplicate()
	for id in levels:
		Ladders.move(SHELF.level_by_id(id).ladder(), 99)


func _open(hub: WorkshopController) -> bool:
	if not await until(func() -> bool: return hub.state == &"hub" and not hub.ring.turning and not app.get_tree().paused, 30.0):
		return false
	if not hub.ring.opened:
		Events.selected.emit(&"right", hub.cauldron_menu.target, Vector3.ZERO, Vector3.FORWARD)
	return await until(func() -> bool: return hub.ring.opened and not hub.ring.turning, 10.0)


func _pinch(target: Target) -> void:
	Events.selected.emit(&"right", target, Vector3.ZERO, Vector3.FORWARD)


func _piece(hub: WorkshopController, kind: StringName) -> Impression:
	for piece in hub.ring.impressions + hub.ring.places:
		if is_instance_valid(piece) and piece.kind == kind:
			return piece
	return null


func _finish_rounds() -> void:
	while App.session.running:
		if App.session.trial != null and App.session.trial.is_running():
			App.session.trial.finish(false)   # every round wrong: stones are for effort, never accuracy
		await frames(2)


func _stones() -> int:
	return App.module(&"Inventory").count(&"magic_stone")


func test_the_dots_with_nothing_right_still_earn_three_stones_and_no_trophy() -> void:
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life"]))
	expect(await _open(hub), "the menu opens")
	var dots := _piece(hub, &"dots")
	expect(dots != null and not dots.sealed, "the dots are open (the shelf was played on an earlier visit)")
	expect(hub.ring.door != null and hub.badge != null, "a later visit: the places row and the badge from the start")
	_pinch(dots.target)
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running, 60.0), "the dots play")
	Engine.time_scale = 4.0
	await _finish_rounds()
	expect(await until(func() -> bool: return hub.state == &"hub", 90.0), "back at the hub")
	Engine.time_scale = 1.0
	expect_eq(_stones(), 3, "3 stones for the first go, whatever the score")
	expect(App.main.progress.is_done(MotionVisit.WALL_TASK, MotionVisit.WALL_TASK.level_by_id(&"steady_flow")), "Steady Flow is marked done")
	expect(await until(func() -> bool: return hub.badge.count == 3 and not hub.badge.flying(), 10.0), "they fly into the badge: it shows 3")
	var magic := App.module(&"Magic")
	expect(magic == null or magic.find_child("LevelCelebration", true, false) == null, "no trophy in the workshop")


func test_leaving_a_game_by_the_x_earns_one_stone_and_never_marks_it_done() -> void:
	var hub := await _to_hub()
	expect(await _open(hub), "the menu opens")
	_pinch(_piece(hub, &"real_life").target)
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.trial != null, 30.0), "the desk plays")
	_pinch(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.stop_bubble != null, 5.0), "paused: the ✕ rises")
	expect(hub.eye_bubble != null, "the eye stays available during the desk game")
	await wait(0.7)
	_pinch(hub.stop_bubble.target)
	expect(await until(func() -> bool: return hub.state == &"hub", 40.0), "back at the hub")
	expect_eq(_stones(), 1, "one stone for trying")
	expect(not App.main.progress.is_done(SHELF, SHELF.level_by_id(&"outline")), "Ready to Study is not marked done")
	expect(not _piece(hub, &"shelf").sealed and _piece(hub, &"dots").sealed, "trying the desk opens Find Objects only")


func test_the_dots_pause_bubble_has_no_eye() -> void:
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life"]))
	expect(await _open(hub), "the menu opens")
	_pinch(_piece(hub, &"dots").target)
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running and App.session.trial != null, 60.0), "the dots play")
	_pinch(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.stop_bubble != null, 5.0), "paused: the ✕ rises")
	expect(hub.eye_bubble == null, "the ✕ alone: the dots' dim must stay the same every round")
	expect(is_equal_approx(App.reality.view.dim, MotionVisit.DIM.dim), "the room stays dimmed")
	await wait(0.6)
	_pinch(hub.cauldron_menu.target)   # carry on (never leave the world paused)
	expect(await until(func() -> bool: return not app.get_tree().paused, 5.0), "a second tap: it carries on")


func test_returning_after_the_desk_offers_shadow_match_in_one_press() -> void:
	var hub := await _to_hub(func() -> void: _played([&"real_life"]))
	expect(await _open(hub), "the menu opens")
	expect(hub.ring.front() == _piece(hub, &"shelf"), "Find Objects is centered on a later visit")
	_pinch(_piece(hub, &"shelf").target)
	expect(await until(func() -> bool: return hub.state == &"game" and hub.current.played_level != null, 20.0), "one press: the game starts")
	expect(hub.row == null, "no level row")
	expect_eq(hub.current.played_level.id, &"shadow", "Shadow Match, the first")


func test_with_levels_done_a_press_opens_the_games_own_row_and_nothing_starts_by_itself() -> void:
	var hub := await _to_hub(func() -> void:
		_played([&"shelf", &"real_life"])
		_done([&"shadow", &"size"]))
	expect_eq(_piece(hub, &"shelf").rows, 3, "the shelf has 3 rows (2 levels done)")
	expect(await _open(hub), "the menu opens")
	_pinch(_piece(hub, &"shelf").target)
	expect(await until(func() -> bool: return hub.row != null and hub.row.opened, 10.0), "the shelf's own row rises")
	expect(not hub.ring.visible, "the games and the places sank")
	var titles := hub.row.impressions.map(func(p: Impression) -> String: return p.title)
	expect_eq(titles, ["Shadow Match", "Size Match", "Clutter Search"], "the finished levels and the next one, in order")
	expect_eq(hub.row.centre, 2, "the next one (Clutter Search) sits straight ahead")
	expect(hub.row.leader().level.id == &"clutter", "and waits glowing")
	var big := hub.row.impressions[2].scale.x
	expect(big > hub.row.impressions[1].scale.x, "the biggest")
	expect(hub.row.impressions[1].scale.x >= big * 0.6, "the others at least 60 %")
	await wait(2.0)
	expect(hub.state == &"hub" and App.session.trial == null, "nothing starts by itself")
	_pinch(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.row == null and hub.ring.opened, 10.0), "a tap on the cauldron: back to the menu")
	_pinch(_piece(hub, &"shelf").target)
	expect(await until(func() -> bool: return hub.row != null and hub.row.opened, 10.0), "the row again")
	await wait(WorkshopController.ROW_WAIT + 1.5)
	expect(hub.row == null and hub.ring.opened and hub.state == &"hub", "8 s with no press: back to the menu, nothing started")
	_pinch(_piece(hub, &"shelf").target)
	expect(await until(func() -> bool: return hub.row != null and hub.row.opened, 10.0), "the row again")
	_pinch(hub.row.impressions[1].target)
	expect(await until(func() -> bool: return hub.state == &"game" and hub.current.played_level != null, 20.0), "a finished level, pressed")
	expect_eq(hub.current.played_level.id, &"size", "plays again: Size Match")


func test_the_next_level_is_saved_per_child() -> void:
	var hub := await _to_hub(func() -> void: _done([&"shadow", &"size"]))
	var shelf := hub.activities.filter(func(a: Summonable) -> bool: return a.id() == &"shelf")[0] as Summonable
	expect_eq(shelf.recommended().id, &"clutter", "after Size Match: Clutter Search")
	Save.write()
	App.main.progress.done = {}
	Save.reload()
	expect_eq(shelf.recommended().id, &"clutter", "after a reload of the save, still Clutter Search")
	_done([&"shadow", &"size", &"clutter", &"color", &"similar_shadows"])
	expect_eq(shelf.recommended().id, &"similar_shadows", "all done: the last one")


func test_the_shelf_grows_a_row_per_level_up_to_four() -> void:
	for done in 5:
		var piece := Impression.make(&"shelf")
		piece.set_rows(mini(1 + done, 4))
		expect_eq(piece.rows, mini(1 + done, 4), "%d done: %d rows" % [done, mini(1 + done, 4)])
		piece.free()


func test_the_eye_shows_the_looks_and_a_pinch_changes_the_real_room_and_is_saved() -> void:
	var reported := record(Events.reported)
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life"]))
	expect(await _open(hub), "the menu opens")
	var row := hub.ring.places.map(func(p: Impression) -> StringName: return p.kind)
	expect_eq(row, [&"help", &"eye", &"house", &"finish"], "? · eye · house · ✕")
	var eye_at := App.head().global_position
	var gaps := hub.ring.places.map(func(p: Impression) -> float: return p.bubble.global_position.distance_to(eye_at))
	expect(gaps.max() - gaps.min() < 0.04, "the row curves: every place about the same distance from the eyes (%s)" % [gaps.map(func(g: float) -> String: return "%.2f" % g)])
	_pinch(hub.ring.place_of(&"eye").target)
	expect(await until(func() -> bool: return hub.row != null and hub.row_kind == &"looks" and hub.row.opened, 10.0), "the looks rise")
	var looks := hub.row.impressions.map(func(p: Impression) -> StringName: return p.look)
	# Megan, Nov 18: Wei's Greyscale and Dim room too; Spotlight only in a game's pause bubble.
	expect_eq(looks, [&"normal", &"high_contrast", &"edges", &"black_white", &"greyscale", &"dim"], "the hub's six looks, no Spotlight")
	expect(hub.row.impressions[0].is_picked(), "the current look (Normal) is ringed")
	var edges: Impression = hub.row.impressions[2]
	_pinch(edges.target)
	await frames(3)
	expect_eq(App.reality.view.title, "Edges", "the real room changes at once")
	expect(edges.is_picked() and not hub.row.impressions[0].is_picked(), "the ring moves to it")
	expect(hub.row != null, "the looks stay up to try another")
	expect(reported.any(func(r: Array) -> bool: return r[0] == &"view_chosen" and r[1].get("look", "") == "edges"), "view_chosen is logged")
	_pinch(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.row == null and hub.ring.opened, 10.0), "a tap on the cauldron: the menu comes back")
	expect_eq(App.reality.view.title, "Edges", "the last look stays")
	expect_eq(App.session.base_view.title, "Edges", "it is the base view from now on")
	Save.write()
	HubMemory.get_or_make().look = &"normal"
	Save.reload()
	expect_eq(HubMemory.get_or_make().look, &"edges", "saved with the child's progress")


func test_the_dots_use_their_own_dim_and_the_childs_look_comes_back_after() -> void:
	var hub := await _to_hub(func() -> void:
		_played([&"shelf", &"real_life"])
		HubMemory.get_or_make().choose_look(&"high_contrast"))
	expect(await _open(hub), "the menu opens")
	expect_eq(App.session.base_view.title, "High contrast", "the saved look is the base view")
	_pinch(_piece(hub, &"dots").target)
	expect(await until(func() -> bool: return App.session.trial != null and is_equal_approx(App.reality.view.dim, MotionVisit.DIM.dim), 60.0), "the dots: their fixed dim")
	Engine.time_scale = 4.0
	await _finish_rounds()
	expect(await until(func() -> bool: return hub.state == &"hub", 90.0), "back at the hub")
	Engine.time_scale = 1.0
	expect_eq(App.reality.view.title, "High contrast", "the child's look is back")


func test_the_shelf_pause_eye_opens_the_looks_and_the_game_carries_on_after() -> void:
	var hub := await _to_hub(func() -> void: _played([&"real_life"]))
	expect(await _open(hub), "the menu opens")
	_pinch(_piece(hub, &"shelf").target)
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.trial != null, 30.0), "the shelf plays")
	_pinch(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.eye_bubble != null, 5.0), "eye · ✕")
	await wait(0.7)
	_pinch(hub.eye_bubble.target)
	expect(await until(func() -> bool: return hub.row != null and hub.row_kind == &"looks" and hub.row.opened, 10.0), "the looks rise")
	expect(app.get_tree().paused, "the game stays paused")
	_pinch(hub.row.impressions[1].target)
	await frames(3)
	expect_eq(App.reality.view.title, "High contrast", "the real room changes")
	_pinch(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.row == null and not app.get_tree().paused, 10.0), "a tap: the looks sink and the game carries on")
	expect(hub.state == &"game" and App.session.running, "the same game")


func test_weis_room_from_the_house_has_no_menu_a_cauldron_to_go_back_and_teal_stones() -> void:
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life"]))
	expect(await _open(hub), "the menu opens")
	var home := App.module(&"Home")
	_pinch(hub.ring.door.target)
	expect(await until(func() -> bool: return home.is_open, 15.0), "Wei's room opens")
	await frames(3)
	var panel := home.get("_panel") as Node3D
	expect(panel.find_child("menu_back", true, false) == null, "no Menu: it led out of the workshop")
	var back := panel.find_child("menu_resume", true, false) as Node3D
	expect(back != null, "a way back")
	var captions := back.find_children("*", "Label3D", true, false).map(func(l: Label3D) -> String: return l.text)
	expect(captions.has("Workshop"), "it says Workshop (%s)" % [captions])
	expect(HomeUI.teal_stones, "the stones are teal in the workshop")
	_pinch(back as Target)
	expect(await until(func() -> bool: return not home.is_open, 10.0), "the cauldron takes the child back")
	expect(await until(func() -> bool: return hub.state == &"hub" and hub.ring.opened, 15.0), "to the workshop's menu")


func test_a_new_child_on_the_staff_page_starts_from_the_hello() -> void:
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life", &"dots"]))
	expect(await _open(hub), "the menu opens")
	var before := Profile.id
	await staff("new_child", {name = " Ben "})
	expect(await until(func() -> bool: return App.main.current_scene == &"intro" and not App.main.switching, 30.0), "back to the opening")
	expect(Profile.id != before and Profile.label() == "Ben", "a new save, named")
	expect(Profile.saves().has(before), "the old save is still there")
	expect(HubMemory.get_or_make().played.is_empty(), "nothing played: every game locked again")
	expect_eq(App.module(&"Inventory").count(&"magic_stone"), 0, "no stones")


## Megan, Nov 18: the dots run with the ray off, so a real pinch at the cauldron selected nothing: no way out.
func test_the_cauldron_relocates_and_drags_clear_of_obstacles_before_a_release_can_pause() -> void:
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life"]))
	expect(await _open(hub), "the menu opens")
	_pinch(_piece(hub, &"dots").target)
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running and App.session.trial != null, 60.0), "the dots play")
	var pointer := App.rig.pointer(&"right")
	expect(not pointer.ray_on(), "the dots run with the ray off")
	var pot := hub.cauldron_menu
	var original := pot.global_position
	var obstacle := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.06, 0.12, 0.4)
	obstacle.mesh = box
	App.stage.add_child(obstacle)
	obstacle.global_position = original + Vector3.UP * 0.06
	pot.place_clear()
	var moved := pot.global_position
	expect(moved.distance_to(original) > 0.10, "the next layout parks the pot clear of a mesh even with no hitbox")
	var hand := Transform3D(Basis.IDENTITY, pot.target.global_position + Vector3.BACK * pointer.tip_reach)
	input.set_hand(&"right", hand)
	await frames(3)
	input.press(&"right", &"trigger_click", true)
	await frames(3)
	expect(hub.stop_bubble == null, "reaching and pinching begins a hold without pausing")
	var sweeps := record(Events.sweeping)
	var into_wall := (original - moved).normalized()
	var previous := moved
	var held_pose := hand
	for step in range(1, 13):
		held_pose = hand.translated(into_wall * (step * 0.03))
		input.set_hand(&"right", held_pose)
		await frames(2)
		expect(pot.global_position.distance_to(previous) <= 0.031, "drag motion stays within the hand movement")
		previous = pot.global_position
	var blocked := pot.global_position
	expect((blocked - original).dot(into_wall) < -0.10, "the pot stops on the near side even as the hand crosses the obstacle")
	# Push farther into the wall while moving towards the child. Only the sideways motion should carry through.
	held_pose = held_pose.translated(into_wall * 0.02 + Vector3.BACK * 0.04)
	input.set_hand(&"right", held_pose)
	await frames(3)
	var slid := pot.global_position
	expect(slid.z > blocked.z + 0.025, "the pot slides along the wall")
	expect((slid - blocked).dot(into_wall) <= 0.01, "sliding does not step through the wall")
	held_pose = held_pose.translated(-into_wall * 0.04)
	input.set_hand(&"right", held_pose)
	await frames(3)
	var pulled_back := pot.global_position
	expect((pulled_back - slid).dot(into_wall) < -0.025, "pulling back moves the pot immediately")
	expect(sweeps.is_empty(), "dragging the pot is not a dots answer")
	obstacle.free()
	await frames(3)
	expect(pot.global_position.is_equal_approx(pulled_back), "the stationary hand does not make the pot jump when an obstacle clears")
	input.press(&"right", &"trigger_click", false)
	expect(pot.global_position.is_equal_approx(pulled_back), "release keeps the last position")
	expect(hub.stop_bubble == null and not app.get_tree().paused, "releasing after a drag parks the pot")

	var table := App.reality.work_surface()
	var cover := MeshInstance3D.new()
	var whole_top := BoxMesh.new()
	whole_top.size = Vector3(table.size.x, 0.12, table.size.y)
	cover.mesh = whole_top
	App.stage.add_child(cover)
	cover.global_transform = table.transform.translated_local(Vector3.UP * 0.06)
	pot.place_clear()
	var extended := table.transform.affine_inverse() * pot.global_position
	var point := Vector2(extended.x, extended.z)
	var half := table.size * 0.5
	expect(is_zero_approx(extended.y), "the extension uses the same plane")
	expect(point.distance_to(point.clamp(-half, half)) >= WorkshopCauldronMenu.POT_RADIUS,
		"with the entire tabletop occupied the pot clears it on the extended plane")
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, pot.target.global_position + Vector3.BACK * pointer.tip_reach))
	await frames(3)
	input.press(&"right", &"trigger_click", true)
	await frames(3)
	expect(hub.stop_bubble == null, "a steady pinch waits for the release")
	input.press(&"right", &"trigger_click", false)
	expect(await until(func() -> bool: return hub.stop_bubble != null, 5.0), "a steady near-hand pinch release opens the ✕")
	App.module(&"Facilitator").act({do = "pause"})
	expect(App.menu_layer() == Pointer.MENU_LAYER, "staff can still pause: only their Continue can be pressed")
	App.module(&"Facilitator").act({do = "resume"})
	expect(App.menu_layer() == Pointer.SIDE_MENU_LAYER, "resuming gives control back to the cauldron")
	await wait(0.8)
	await _real_pinch_at(hub.stop_bubble.target)
	expect(await until(func() -> bool: return hub.state == &"hub" and not app.get_tree().paused, 20.0), "the ✕: back at the hub")


## Megan, Nov 18: a jump (Staff tools → Scenes) to a game keeps the whole menu: the shelf, the locked games.
func test_a_jump_to_the_dots_keeps_the_whole_menu() -> void:
	var hub := await _to_hub(Callable(), &"dots")
	expect(await until(func() -> bool: return hub.state == &"game", 30.0), "the dots start at once")
	expect(_piece(hub, &"shelf") != null, "the shelf is in the menu")
	var butterflies := _piece(hub, &"butterflies")
	expect(butterflies != null and butterflies.sealed, "the butterflies wait locked")
	expect(_piece(hub, &"dots") != null and not _piece(hub, &"dots").sealed, "the dots are open")
	hub.current.leave()
	expect(await until(func() -> bool: return hub.state == &"hub" and not hub.ring.turning, 60.0), "back at the hub")


## Aims the simulated right hand at [param target] and pinches (the real input path, not Events.selected).
func _real_pinch_at(target: Target) -> void:
	var eye := App.head().global_position
	var from := eye + Vector3.DOWN * 0.15
	App.sim_input.set_hand(&"right", Transform3D(Basis.looking_at(target.global_position - from), from))
	await frames(3)
	App.sim_input.press(&"right", &"trigger_click", true)
	await frames(2)
	App.sim_input.press(&"right", &"trigger_click", false)
	await frames(2)


## Megan, Nov 18 (2:04 pm): the shelf too; the cauldron only takes a pinch now (not a pass of the hand), so the
## pinch has to get there with the ray off.
func test_a_real_pinch_at_the_cauldron_pauses_the_shelf() -> void:
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life"]))
	expect(await _open(hub), "the menu opens")
	_pinch(_piece(hub, &"shelf").target)
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running and App.session.trial != null, 60.0), "the shelf plays")
	await wait(1.0)
	await _real_pinch_at(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.stop_bubble != null, 5.0), "a real pinch at the cauldron: paused, the ✕ rises")
	await wait(0.8)
	await _real_pinch_at(hub.stop_bubble.target)
	expect(await until(func() -> bool: return hub.state == &"hub" and not app.get_tree().paused, 20.0), "the ✕: back at the hub")


## Megan, Nov 18: in a game's pause bubble the eye offers Spotlight too (it lights round the game's focus); back
## in the hub the room shows Normal while Spotlight is the child's look.
func test_spotlight_is_offered_in_a_game_and_the_hub_shows_normal() -> void:
	var hub := await _to_hub()
	expect(await _open(hub), "the menu opens")
	_pinch(_piece(hub, &"real_life").target)
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running and App.session.trial != null, 30.0), "the desk plays")
	_pinch(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.eye_bubble != null, 5.0), "paused: eye · ✕")
	await wait(0.7)
	_pinch(hub.eye_bubble.target)
	expect(await until(func() -> bool: return hub.row != null and hub.row_kind == &"looks" and hub.row.opened, 10.0), "the looks rise")
	var looks := hub.row.impressions.map(func(p: Impression) -> StringName: return p.look)
	expect(looks.has(&"spotlight"), "Spotlight is offered in a game")
	var spotlight: Impression = hub.row.impressions[looks.find(&"spotlight")]
	_pinch(spotlight.target)
	await frames(3)
	expect_eq(App.reality.view.title, "Spotlight", "the game shows it")
	expect_eq(hub.memory.look, &"spotlight", "and it's the child's look")
	_pinch(hub.cauldron_menu.target)   # leave the looks: the game carries on
	expect(await until(func() -> bool: return hub.row == null and not app.get_tree().paused, 10.0), "the game carries on")
	await _finish_rounds()
	expect(await until(func() -> bool: return hub.state == &"hub", 40.0), "back at the hub")
	expect_eq(App.reality.view.title, "Normal", "the hub shows the room Normal")


## Megan, Nov 18: the room stayed dark after a jump cut the dots off mid-haze. The hub begins in the child's look.
func test_the_hub_begins_in_the_childs_look_whatever_was_left_on_the_room() -> void:
	var dark := View.new()
	dark.dim = 0.6
	var hub := await _to_hub(func() -> void: App.reality.apply_view(dark))
	expect(await until(func() -> bool: return hub.state == &"hub", 20.0), "the hub")
	expect(is_zero_approx(App.reality.view.dim), "no dim left on the room")


func test_an_earlier_shelf_save_keeps_its_progress_and_can_play_the_desk() -> void:
	var hub := await _to_hub(func() -> void:
		_played([&"shelf"])
		_done([&"shadow"])
		Save.write()
		Save.reload())
	expect(await _open(hub), "the menu opens")
	var real_life := _piece(hub, &"real_life")
	expect(real_life != null and not real_life.sealed, "Everyday Objects is open")
	expect(not _piece(hub, &"shelf").sealed, "the earlier save keeps access to Find Objects")
	expect(_piece(hub, &"dots").sealed, "the dots still wait for Everyday Objects")
	expect(real_life.find_child("drawn_real_life", true, false) != null, "its bubble wears Ready to Study's drawing")
	var pot := hub.workshop.cauldron()
	var table_pose := pot.global_transform
	_pinch(real_life.target)
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.running and App.session.trial != null, 30.0), "the desk plays")
	expect(pot.is_visible_in_tree(), "the same pot stays visible during play")
	expect_eq(hub.cauldron_menu.target.collision_layer, Pointer.SIDE_MENU_LAYER, "the cauldron is out of gameplay physics queries")
	expect_eq(real_life.target.collision_layer, 0, "the hidden workshop bubbles leave no colliders on the table")
	var table := App.reality.work_surface()
	var parked := pot.global_position
	expect(is_zero_approx((table.transform.affine_inverse() * parked).y), "the pot rests on the work surface")
	var board := App.session.trial.get_node(^"Desk").get_child(0) as MeshInstance3D
	var bounds := board.get_aabb()
	var at := board.to_local(parked)
	var nearest := at.clamp(bounds.position, bounds.end)
	expect(Vector2(at.x - nearest.x, at.z - nearest.z).length() >= WorkshopCauldronMenu.POT_RADIUS,
		"the parked pot clears the desk board")
	input.look_at(App.head().global_position + Vector3(0.3, -0.45, -0.6))
	await frames(3)
	expect(pot.global_position.is_equal_approx(parked), "turning the head leaves the pot parked")
	expect_eq(hub.current.played_level.id, &"outline", "Ready to Study, the first")
	expect(String(App.session.trial.get_script().resource_path).contains("desk"), "Wei's desk")
	Engine.time_scale = 4.0
	await _finish_rounds()
	expect(await until(func() -> bool: return hub.state == &"hub", 90.0), "back at the hub")
	Engine.time_scale = 1.0
	expect(pot.global_transform.is_equal_approx(table_pose), "the pot returns to its original table pose")
	expect(App.main.progress.is_done(SHELF, SHELF.level_by_id(&"shadow")), "Shadow Match stays done")
	expect(App.main.progress.is_done(SHELF, SHELF.level_by_id(&"outline")), "Ready to Study is marked done")
	expect(not _piece(hub, &"dots").sealed, "the dots open directly once both games have been tried")
	expect(_stones() > 0, "stones for it")


func test_levels_megan_has_not_drawn_show_their_own_drawing_in_the_games_frame() -> void:
	var hub := await _to_hub(func() -> void:
		_played([&"shelf", &"real_life"])
		_done([&"outline"]))
	expect(await _open(hub), "the menu opens")
	_pinch(_piece(hub, &"real_life").target)
	expect(await until(func() -> bool: return hub.row != null and hub.row.opened, 10.0), "the Everyday Objects level row rises")
	var titles := hub.row.impressions.map(func(p: Impression) -> String: return p.title)
	expect_eq(titles, ["Ready to Study", "Bookshelf Match"], "the finished level and the next one")
	expect(hub.row.impressions.all(func(p: Impression) -> bool: return p.find_child("drawn_real_life", true, false) != null),
			"each wears its level's drawing")
	_pinch(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.row == null and hub.ring.opened, 10.0), "back to the menu")


func test_parked_check_ins_are_offered_nowhere() -> void:
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life", &"dots"]))
	expect(await _open(hub), "the menu opens")
	await wait(0.5)
	expect(not hub.check_in_board.offer.visible, "no check-in above the games")
	expect_eq(App.module(&"Facilitator").more().check_in, null, "and none on the staff page")


func test_a_due_check_in_is_optional_and_its_offer_is_outside_the_game() -> void:
	var reported := record(Events.reported)
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life"]), &"", true)
	var offer := hub.check_in_board.offer
	expect(not offer.visible and offer.target.collision_layer == 0, "no target while the menu is closed")
	expect(await _open(hub), "the menu opens")
	expect(await until(func() -> bool: return offer.visible), "the due check-in appears in the hub")
	_pinch(_piece(hub, &"shelf").target)
	expect(await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running(), 30.0), "the game plays")
	expect(not App.session.trial.condition.probe, "choosing Shelf starts regular training")
	expect(not offer.visible and offer.target.collision_layer == 0, "no check-in target during a game")
	expect(not reported.any(func(r: Array) -> bool: return r[0] == &"check_in_started"), "no automatic check-in")


func test_the_check_in_keeps_progress_across_blocks_and_returns_without_game_rewards() -> void:
	var spoken := record(Events.said)
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life"]), &"", true)
	expect(await _open(hub), "the menu opens")
	var board := hub.check_in_board
	expect(await until(func() -> bool: return board.offer.visible), "the table check-in is due")
	await _real_pinch_at(board.offer.target)
	expect(await until(func() -> bool: return board.back.is_visible_in_tree() and App.session.trial != null, 10.0),
			"pinching the separate entry starts the check-in")
	var progress := board.find_child("Progress", true, false) as Label3D
	expect_eq(progress.text, "Round 1 of 7", "shows the whole plan")
	expect(hub.current == null and not hub.ring.opened, "no game selected")
	for i in 3:
		App.session.trial.finish(true)
		expect(await until(func() -> bool: return progress.text == "Round %d of 7" % (i + 2), 10.0), "next round")
	expect_eq(App.session.trial.def.skill, &"colour_discrimination", "the fourth round starts the colour tasks")
	expect(spoken.has(["Pinch the block with a different colour."]), "the colour instruction is read aloud")
	expect(not spoken.any(func(line: Array) -> bool: return "End practice" in line[0]), "no training exit instructions")
	await _finish_rounds()
	expect(await until(func() -> bool: return hub.state == &"hub" and hub.ring.opened, 10.0), "completion returns to the games")
	var check_ins := App.module(&"CheckIns") as CheckIns
	expect_eq(check_ins.history.size(), 1, "one saved assessment")
	expect(check_ins.history[0].done, "all rounds are recorded")
	expect_eq(_stones(), 0, "a check-in earns no game reward")
	expect(not board.offer.visible and not board.back.is_visible_in_tree(), "completed offer and status are cleared")


func test_back_to_games_stops_a_motion_check_in_with_the_ray_off() -> void:
	var hub := await _to_hub(func() -> void: _played([&"shelf", &"real_life", &"dots"]), &"", true)
	var check_ins := App.module(&"CheckIns") as CheckIns
	var motion := preload("res://content/places/motion.tres")
	check_ins.ask(motion)
	expect(await _open(hub), "the menu opens")
	var board := hub.check_in_board
	expect(await until(func() -> bool: return board.offer.visible), "the requested check-in appears")
	await _real_pinch_at(board.offer.target)
	expect(await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running(), 10.0),
			"the selected check-in starts")
	expect_eq(App.session.trial.def.skill, &"global_motion", "the request takes priority")
	expect(not App.rig.pointer(&"right").ray_on(), "motion play has no regular ray")
	await _real_pinch_at(board.back.target)
	expect(await until(func() -> bool: return hub.state == &"hub" and hub.ring.opened, 10.0), "back returns to the game menu")
	expect(not App.session.running and App.session.trial == null, "no round left running")
	expect_eq(check_ins.history.size(), 1, "one attempt recorded")
	expect(not check_ins.history[0].done and not check_ins.due(motion), "unfinished and eligible again after a delay")
	expect_eq(_stones(), 0, "leaving a check-in earns no game reward")


## Nov 19: picking Ready to Study opened the table's shelf check-in first; it measures shelf shapes and odd colour.
func test_everyday_objects_goes_straight_to_its_level_with_no_check_in() -> void:
	var reported := record(Events.reported)
	var hub := await _to_hub(func() -> void: HubMemory.get_or_make().played.append_array([&"shelf", &"real_life"]), &"", true)
	expect(await _open(hub), "the menu opens")
	_pinch(_piece(hub, &"real_life").target)
	expect(await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running(), 30.0), "a game plays")
	expect(String(App.session.trial.get_script().resource_path).contains("desk"), "Ready to Study's desk")
	expect(not reported.any(func(r: Array) -> bool: return r[0] == &"check_in_started"), "no check-in")


## Nov 19 (laptop test): on Wei's desk, pinching a notebook with the cauldron behind it paused the game (Stop ·
## Looks rose and nothing could be picked up); and pinching inside the ✕ did nothing.
func test_picking_up_a_desk_thing_never_pauses_and_a_pinch_inside_the_x_presses_it() -> void:
	var hub := await _to_hub()
	expect(await _open(hub), "the menu opens")
	await _real_pinch_at(_piece(hub, &"real_life").target)
	expect(await until(func() -> bool: return hub.state == &"game" and App.session.trial != null and App.session.trial.is_running(), 30.0), "Ready to Study plays")
	var reported := record(Events.reported)
	var keys: Dictionary = App.session.trial.get(&"_keys")
	var at := (keys.find_key("notebook") as Target).global_position
	var toward := (hub.cauldron_menu.target.global_position - at).normalized()
	input.point(&"right", at - toward * App.rig.pointer(&"right").tip_reach, at)
	await frames(3)
	App.sim_input.press(&"right", &"trigger_click", true)
	await frames(3)
	expect(reported.any(func(r: Array) -> bool: return r[0] == &"taken"), "the notebook is picked up")
	await wait(0.5)
	expect(hub.stop_bubble == null and not app.get_tree().paused, "and the game never paused")
	App.sim_input.press(&"right", &"trigger_click", false)
	await wait(1.0)
	await _real_pinch_at(hub.cauldron_menu.target)
	expect(await until(func() -> bool: return hub.stop_bubble != null, 5.0), "a pinch aimed at the cauldron still pauses")
	await wait(0.8)
	var x := hub.stop_bubble.target.global_position
	App.sim_input.set_hand(&"right", Transform3D(Basis.looking_at(Vector3.FORWARD), x))
	await frames(3)
	App.sim_input.press(&"right", &"trigger_click", true)
	await frames(2)
	App.sim_input.press(&"right", &"trigger_click", false)
	expect(await until(func() -> bool: return hub.state == &"hub" and not app.get_tree().paused, 20.0), "a pinch with the fingertip in the ✕: back at the hub")
