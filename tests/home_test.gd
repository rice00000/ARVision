extends TestCase

const FIND := preload("res://trials/find/find.tres")


func _home() -> Node:
	return App.module(&"Home")


func _press(id: String) -> void:
	await wait(0.35)
	var target: Target = app.find_child(id, true, false)
	expect(target != null, "button exists: " + id)
	if target: await select(target.global_position)
	await frames(3)


func test_home_opens_during_grab_only_training_and_resumes_same_round() -> void:
	var plan := plan_of(FIND, 1)
	plan.blocks[0].ray = false
	await boot(plan)
	App.session.play(plan)
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var trial := App.session.trial
	var before := trial.seconds()
	await _press("menu_open")
	expect(_home().is_open and get_tree().paused, "the menu opens even without a trial ray")
	expect(App.stage.visible, "the menu starts over the current activity")
	await wait(0.5)
	expect(trial.seconds() - before < 0.4, "training clock paused")
	await _press("menu_resume")
	expect(not get_tree().paused and App.stage.visible, "play goes on")
	expect(App.session.trial == trial and trial.is_running(), "same unscored round continues")


func test_the_level_picker_waits_behind_player_and_staff_menus() -> void:
	await boot()
	input.set_head(Transform3D(Basis(Vector3.UP, deg_to_rad(19.0)), App.head().global_position))
	await frames(2)
	await _press("menu_open")
	await _press("menu_resume") # reanchor the side button while looking left of the table
	var entry := App.rig.get_node(^"menu_open") as UITarget
	var side_pose := entry.global_transform
	var started := record(Events.trial_started)
	App.world.run()
	expect(await until(func() -> bool: return App.world.menu != null and App.world.menu.get("_open"), 15.0), "level picker ready")
	var menu := App.world.menu
	expect_eq((menu.get_child(2) as Label3D).text, "Levels", "the panel heading")
	var back := menu.get_child(0) as MeshInstance3D
	var card := menu.get_node(^"task_tidy_shelf_similar_shadows") as Target
	var at := card.global_position
	var half_panel := (back.mesh as QuadMesh).size * 0.5
	var in_menu := menu.global_transform.affine_inverse() * entry.global_transform
	var half_button := ((entry.get_child(0) as CollisionShape3D).shape as BoxShape3D).size * 0.5 * in_menu.basis.get_scale()
	var local := in_menu.origin
	expect(local.x - half_button.x > half_panel.x * 0.5 and local.x + half_button.x < half_panel.x,
		"the Menu button fits the right of the header while looking left")
	expect(local.y - half_button.y > card.position.y + TaskMenu.CARD.y * 0.5 and local.y + half_button.y < half_panel.y,
		"the Menu button fits above the level cards")
	await _press("menu_open")
	expect(_home().is_open and not menu.is_visible_in_tree(), "the player menu hides the level picker")
	await _press("menu_games")
	await _press("menu_back")
	expect(_home().page == &"menu" and not menu.is_visible_in_tree(), "coming back from the games keeps the level picker hidden")
	await _press("menu_resume")
	expect(App.world.menu == menu and menu.is_visible_in_tree() and not get_tree().paused, "the same level picker comes back")
	expect_eq(card.global_position, at, "the level card stays in place")
	expect(started.is_empty(), "the menus did not choose a level")
	await select(at)
	expect(await until(func() -> bool: return started.size() == 1), "the restored level card starts its round")
	await wait(0.25)
	expect(entry.global_transform.is_equal_approx(side_pose), "the button returns to its side position after the panel folds")


func test_story_voice_waits_while_home_speaks() -> void:
	await boot()
	var voice := App.module(&"Voice")
	Events.say("Look around the room.")
	var finished := record(voice.line_finished)
	_home().open()
	expect(not finished.any(func(e: Array) -> bool: return e[0] == "Look around the room."), "story line not ended by home")
	_home().close()
	expect_eq(voice.speaking(), "Look around the room.", "same story instruction replays")


func test_player_games_offer_only_playable_training_and_switch_once() -> void:
	await boot()
	await _press("menu_open")
	await _press("menu_games")
	var panel := _home()
	expect_eq(panel.find_children("menu_game_*", "Target", true, false).size(), 1, "only the other training game can be picked")
	await _press("menu_game_global_motion")
	expect(await until(func() -> bool: return app.current_scene == &"global_motion" and not app.switching), "the other game opens")
	expect(not panel.is_open and not get_tree().paused, "the scene change closes the menu")
