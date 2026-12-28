extends TestCase
## One headset, several children (modules/handover): the question, both answers, and when it is not asked.

var handover: Handover
var said: Array


## The headset on a child's head with no grown-up's setup, as on the Quest.
func _put_on(prep := Callable()) -> Entry:
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	said = record(Events.said)
	handover = App.module(&"Handover")
	handover.enabled = true
	app.autostart = true
	if prep.is_valid():
		prep.call()
	var entry: Entry = app.intro()
	entry.skip_setup = false
	entry.simulate_child = true
	entry.run()
	return entry


func _been_here(pet := &"pet_dog") -> void:
	HubMemory.get_or_make().played.append(&"real_life")
	(App.module(&"Companion") as Companion).load_state({pet = pet})


func _heard(text: String) -> bool:
	return said.any(func(args: Array) -> bool: return args[0] == text)


func _in_workshop() -> bool:
	return await until(func() -> bool: return App.hub != null and App.hub.state == &"hub" and App.hub.ring.opened and not App.hub.ring.turning, 60.0)


func _pinch(id: String) -> void:
	await wait(0.7)
	await select((handover.find_child(id, true, false) as Target).global_position)


func test_it_is_my_pet_goes_straight_to_the_workshop() -> void:
	await _put_on(_been_here)
	expect(await until(func() -> bool: return handover.asking, 20.0), "it asks before anything else")
	expect(await until(func() -> bool: return _heard(Handover.MINE)), "\"Is this your pet?\"")
	expect(app.get_tree().paused, "everything waits")
	expect(not App.stage.visible, "with nothing in front of the question")
	expect(App.module(&"Facilitator").state().asking, "and the staff page shows it too")
	Engine.time_scale = 4.0
	await wait(20.0)
	expect(handover.asking, "as long as it takes")
	Engine.time_scale = 1.0
	var save := Profile.id
	await _pinch("handover_yes")
	expect(not handover.asking and not app.get_tree().paused, "✓: play goes on")
	Engine.time_scale = 4.0
	expect(await _in_workshop(), "in the workshop")
	Engine.time_scale = 1.0
	expect_eq(Profile.id, save, "on the same save")
	expect(_heard(WorkshopController.HELLO_AGAIN) and not _heard(WorkshopController.WELCOME), "with no opening")


func test_not_mine_starts_a_new_child_and_keeps_the_last_ones_save() -> void:
	await _put_on(_been_here)
	await until(func() -> bool: return handover.asking, 20.0)
	var last := Profile.id
	await _pinch("handover_no")
	expect(await until(func() -> bool: return Profile.id != last and App.main.current_scene == &"intro" and not App.main.switching, 20.0), "×: the opening, on a new save")
	expect(last in Profile.saves(), "the last child's save stays")
	expect_eq([HubMemory.get_or_make().played.size(), App.module(&"Companion").pet], [0, &""], "nothing of theirs shows")
	await wait(2.0)
	expect(not handover.asking, "a new child is not asked")


func test_a_failed_handover_keeps_the_previous_player_hidden_until_retry() -> void:
	await _put_on(_been_here)
	expect(await until(func() -> bool: return handover.asking, 20.0), "the headset asks")
	var first := Profile.id
	var blocked := Profile._index_path() + ".tmp"
	expect_eq(DirAccess.make_dir_absolute(blocked), OK, "block the profile list")
	handover.answer(false)
	await frames(2)
	expect(handover.asking and get_tree().paused and not App.stage.visible, "the old game stays hidden")
	expect_eq(Profile.saves(), [first], "no half-created save")
	DirAccess.remove_absolute(blocked)
	handover.answer(false)
	handover.answer(false)
	await frames(3)
	expect(Profile.id != first and not handover.asking, "the new child starts after storage recovers")
	expect_eq(Profile.saves().size(), 2, "a double tap makes only one save")


func test_staff_can_answer_or_pick_the_child_on_their_page() -> void:
	await _put_on(_been_here)
	var reports := record(Events.reported)
	await until(func() -> bool: return handover.asking, 20.0)
	await staff("same_child")
	expect(not handover.asking and not app.get_tree().paused, "staff say yes")
	handover.same_child()
	await frames(2)
	expect(handover.asking, "asked again")
	await staff("new_child", {name = "P08"})
	expect(await until(func() -> bool: return Profile.label() == "P08" and not App.main.switching, 20.0), "staff pick another child")
	expect(not handover.asking and not app.get_tree().paused, "that answers it")
	expect_eq(reports.filter(func(r: Array) -> bool: return r[0] == &"handover").map(func(r: Array) -> Dictionary: return r[1]), [{same = true}],
			"only the first one was the child on the headset")


func test_it_asks_when_the_headset_was_off_for_a_while() -> void:
	await _put_on(_been_here)
	await until(func() -> bool: return handover.asking, 20.0)
	await staff("same_child")
	Engine.time_scale = 4.0
	expect(await _in_workshop(), "in the workshop")
	Engine.time_scale = 1.0
	Events.headset_off.emit()
	Events.headset_worn.emit()
	await wait(Handover.SETTLE + 0.5)
	expect(not handover.asking, "a moment off to fix the strap: no question")
	Events.headset_off.emit()
	handover._off_at -= Handover.AWAY + 1.0
	Events.headset_worn.emit()
	expect(handover.asking and app.get_tree().paused, "longer: whose turn is it? Nothing goes on for the last child, not even while the card is on its way")
	expect(not App.hub.ring.is_visible_in_tree(), "with no bubble in front of the question")
	await wait(Handover.SETTLE)
	await _pinch("handover_pet")
	expect(not handover.asking and App.hub.state == &"hub", "a pinch on the pet is a yes too: right where they were")
	expect(App.hub.ring.is_visible_in_tree() and App.stage.visible, "with everything back in sight")


func test_one_childs_own_headset_never_asks() -> void:
	await _put_on(_been_here)
	await until(func() -> bool: return handover.asking, 20.0)
	await staff("same_child")
	expect(App.module(&"Facilitator").more().shared, "asking is on until staff turn it off")
	await staff("shared")
	expect(await handover.same_child(), "off: it is always the same child")
	expect(not handover.asking, "and no question")


func test_a_child_without_a_pet_is_asked_in_words() -> void:
	await _put_on(func() -> void: _been_here(&""))
	expect(await until(func() -> bool: return handover.asking, 20.0), "asked")
	expect(_heard(Handover.BEEN_HERE), "\"Have you been here before?\"")


func test_another_child_in_the_middle_of_a_visit_gets_a_save_of_their_own() -> void:
	await _put_on(_been_here)
	await until(func() -> bool: return handover.asking, 20.0)
	await staff("same_child")
	Engine.time_scale = 4.0
	expect(await _in_workshop(), "in the workshop")
	Engine.time_scale = 1.0
	var last := Profile.id
	Events.headset_off.emit()
	handover._off_at -= Handover.AWAY + 1.0
	Events.headset_worn.emit()
	await wait(Handover.SETTLE)
	await _pinch("handover_no")
	expect(await until(func() -> bool: return Profile.id != last and App.main.current_scene == &"intro" and not App.main.switching, 20.0), "×: the opening, on a new save")


func test_a_game_staff_started_from_the_opening_is_a_visit_too() -> void:
	await _put_on()
	await staff("play", {game = "butterflies"})
	expect(await until(func() -> bool: return App.hub != null and App.hub.cauldron_menu.in_game, 30.0), "a new child is sent straight to a game")
	App.hub.stop_game()   # while Onion is still talking
	await wait(6.0)
	expect(not App.session.running, "stopped before it began: it never begins")
	Events.headset_off.emit()
	handover._off_at -= Handover.AWAY + 1.0
	Events.headset_worn.emit()
	expect(handover.asking, "and whoever puts the headset on next is asked")


func test_another_child_while_the_table_is_found_is_asked_too() -> void:
	var entry := await _put_on(_been_here)
	await until(func() -> bool: return handover.asking, 20.0)
	await staff("same_child")
	expect(await until(func() -> bool: return entry.setting_up() and not entry.will_ask(), 5.0), "answered; now the table")
	Events.headset_off.emit()
	handover._off_at -= Handover.AWAY + 1.0
	Events.headset_worn.emit()
	expect(handover.asking, "asked again")
