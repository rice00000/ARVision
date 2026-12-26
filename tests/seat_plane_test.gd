extends TestCase
## The fixed work plane and the start without a grown-up: the seat, the hands on the table, a child who moves.

const TABLE := 0.33

var entry: Entry


func _seat() -> void:
	await boot()
	App.reality.take_seat()


func _plane() -> Vector3:
	return App.reality.work_surface().transform.origin


## Both hands flat, [param below] the eyes.
func _lay_hands(below: float, sides: Array = [&"left", &"right"]) -> void:
	for side: StringName in sides:
		var at := Vector3(-0.12 if side == &"left" else 0.12, -below, -0.36)
		var frame := App.reality.placement_frame()
		frame.origin = App.head().global_position
		var pose := frame.translated_local(at)
		input.set_hand(side, pose.translated_local(Vector3(0.0, 0.0, App.rig.pointer(side).tip_reach)))


func _open() -> void:
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	app.autostart = true
	entry = app.intro()
	entry.skip_setup = false
	entry.run()


func test_the_plane_stays_where_the_child_sat_down() -> void:
	await _seat()
	var eye := App.head().global_position
	var before := _plane()
	expect(is_equal_approx(eye.y - before.y, Reality.BELOW_EYE), "40 cm below the eyes")
	input.look_at(eye + Vector3(1.0, -0.4, 0.2))
	App.rig.head.global_position += Vector3(0.1, 0.05, 0.0)
	expect_eq(_plane(), before, "looking round and leaning do not move it")


func test_hands_on_the_table_bring_the_world_to_it() -> void:
	await _seat()
	var plane := _plane()
	var eye := App.head().global_position
	var segments := record(Events.tracking_recentered)
	App.reality.align_plane(eye.y - TABLE)
	expect_eq(_plane(), plane, "nothing in the virtual world moves")
	expect(is_equal_approx(App.head().global_position.y - plane.y, TABLE), "the child does: the plane is at the table")
	expect(is_equal_approx(App.reality.placement_frame().origin.y, App.head().global_position.y), "the seat follows the eyes")
	App.reality.nudge_plane(0.02)
	expect(is_equal_approx(App.reality.plane_below_eye(), TABLE - 0.02), "2 cm up")
	expect_eq(segments.size(), 2, "the recorder starts a new segment each time")


func test_a_child_who_sits_somewhere_else_finds_the_world_in_front_of_them() -> void:
	await _seat()
	var seat := App.reality.placement_frame()
	input.set_head(App.head().global_transform.translated(Vector3(0.7, 0.1, 0.4)).rotated_local(Vector3.UP, 1.2))
	App.reality.sit_again()
	expect(App.reality._live_frame().is_equal_approx(seat), "back at the seat, the usual height")
	App.reality.align_plane(App.head().global_position.y - TABLE)
	input.set_head(App.head().global_transform.translated(Vector3(-0.5, 0.0, 0.2)))
	App.reality.sit_again()
	expect(is_equal_approx(App.reality.plane_below_eye(), TABLE), "a height that was set stays")
	App.reality.take_seat()
	expect(is_equal_approx(App.reality.plane_below_eye(), Reality.BELOW_EYE), "a new child starts from the usual one")


func test_flat_hands_are_told_from_hands_in_the_air_or_on_the_knees() -> void:
	await _seat()
	for case: Array in [[TABLE, false, 2, true], [0.62, false, 2, false], [0.62, true, 2, true],
			[TABLE, false, 1, false], [TABLE, true, 1, true], [0.1, true, 2, false]]:
		var hands := FlatHands.new()
		input.track(&"right", true)
		_lay_hands(case[0], [&"left", &"right"].slice(0, case[2]))
		if case[2] == 1:
			input.track(&"right", false)
		await wait(App.rig.pointer(&"left").rest_seconds + 0.1)
		var found := hands.watch(FlatHands.QUESTION, case[1])   # not before the question is out
		for i in 70:
			found = found or hands.watch(1.0 / 60.0, case[1])
		expect_eq(found, case[3], "%s hands %.2f m down, grown-up there: %s" % [case[2], case[0], case[1]])
		if found:
			expect(absf(App.head().global_position.y - hands.top.y - case[0] - FlatHands.FINGER) < 0.002, "the top is just under the fingers")


func test_with_a_grown_up_there_one_hand_on_the_table_is_enough() -> void:
	await _seat()
	_lay_hands(TABLE, [&"left"])
	_lay_hands(0.62, [&"right"])
	await wait(App.rig.pointer(&"left").rest_seconds + 0.1)
	var hands := FlatHands.new()
	hands.watch(FlatHands.QUESTION, true)
	var found := false
	for i in 70:
		found = found or hands.watch(1.0 / 60.0, true)
	expect(found and absf(App.head().global_position.y - hands.top.y - TABLE - FlatHands.FINGER) < 0.002, "the one on the table, not the one in the lap")


func test_a_head_settles_when_it_holds_still_and_in_the_end_anyway() -> void:
	var still := Stillness.new()
	var here := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.1, 0.0))
	var ticks := 0
	while not still.watch(0.1, here):
		ticks += 1
	expect(ticks >= 9 and ticks <= 11, "a second of stillness: %d" % ticks)
	still.restart()
	ticks = 0
	while not still.watch(0.1, here.translated(Vector3(0.05 * (ticks % 2), 0.0, 0.0))):
		ticks += 1
	expect(absf(ticks * 0.1 - Stillness.LONG_ENOUGH) < 0.2, "a child who never holds still is not kept waiting: %d" % ticks)


func test_with_nobody_there_the_opening_finds_the_table_and_starts_itself() -> void:
	var said := record(Events.said)
	await _open()
	await until(func() -> bool: return said.any(func(line: Array) -> bool: return line[0] == FlatHands.ASK))
	expect(entry.find_child("entry_step_next", true, false) == null, "no setup panel for a grown-up")
	_lay_hands(TABLE)
	expect(await until(func() -> bool: return entry._part_running, 20.0), "the opening starts by itself")
	expect(absf(App.reality.plane_below_eye() - TABLE - FlatHands.FINGER) < 0.005, "on the table under the hands")
	expect(said.any(func(line: Array) -> bool: return line[0] == FlatHands.FOUND), "and says so")
	var layout := entry._layout
	expect(is_equal_approx(layout.bench_below, App.reality.plane_below_eye() - 0.01), "the bench stands on it too")


func test_with_no_table_and_no_answer_the_opening_starts_on_the_usual_plane() -> void:
	await _open()
	input.track(&"left", false)
	expect(await until(func() -> bool: return entry._part_running, 30.0), "nobody has to do anything")
	expect(is_equal_approx(App.reality.plane_below_eye(), Reality.BELOW_EYE), "the usual height")
	expect(App.reality.surfaces(&"table").is_empty(), "no real table is read")


func test_a_place_asked_for_later_keeps_the_seat_and_asks_nothing() -> void:
	await _open()
	input.track(&"left", false)
	await until(func() -> bool: return entry._part_running, 30.0)
	App.reality.align_plane(App.head().global_position.y - TABLE)
	var said := record(Events.said)
	Entry.go_to(&"hub")
	expect(await until(func() -> bool: return app.current_scene == &"first_visit", 30.0), "straight to the workshop")
	expect(is_equal_approx(App.reality.plane_below_eye(), TABLE), "on the same plane")
	expect(not said.any(func(line: Array) -> bool: return line[0] == FlatHands.ASK), "the table question is not asked again")


## The child pinches the bubble straight ahead.
func _choose() -> bool:
	if not await until(func() -> bool: return App.hub.state == &"hub" and App.hub.ring.opened and not App.hub.ring.turning, 60.0):
		return false
	var state := App.hub.state
	Events.selected.emit(&"right", App.hub.ring.leader().target, Vector3.ZERO, Vector3.FORWARD)
	return await until(func() -> bool: return App.hub.state != state, 10.0)


## Nobody but a child, from putting the headset on to the goodbye, and then the next child.
func test_a_child_alone_gets_through_the_whole_visit() -> void:
	await _open()
	entry.simulate_child = true
	var staff_did := record(Events.reported)
	Engine.time_scale = 4.0
	expect(await until(func() -> bool: return (entry.get("_orb") as Onion).cue, 40.0), "Onion asks for the first tap")
	Events.selected.emit(&"right", entry.find_child("entry_cauldron", true, false), Vector3.ZERO, Vector3.FORWARD)
	expect(await until(func() -> bool: return App.hub != null and App.hub.state == &"hub" and App.hub.ring.opened, 60.0), "to the workshop's menu")
	if App.hub == null:
		return
	expect(await _choose(), "a pet is chosen")
	expect(await until(func() -> bool: return App.session.running, 60.0), "its first wish starts by itself")
	while App.session.running:
		if App.session.trial != null and App.session.trial.is_running():
			App.session.trial.finish(true)
		await frames(2)
	expect(await until(func() -> bool: return App.hub.state == &"hub" and App.hub.ring.opened, 60.0), "and ends back at the menu")
	expect(await _choose(), "with a present for the pet")
	expect(await until(func() -> bool: return App.hub.state == &"hub" and App.hub.ring.opened and not App.hub.ring.turning, 60.0), "and the games again")
	App.hub.carry.released.emit(false)   # the gear lifted out and let go: enough for today
	expect(await until(func() -> bool: return App.hub.state == &"closed", 60.0), "the goodbye")
	Engine.time_scale = 1.0
	expect(not staff_did.any(func(args: Array) -> bool: return args[0] == &"facilitator"), "staff did nothing")
	Events.headset_worn.emit()
	expect(await until(func() -> bool: return app.current_scene == &"intro" and not app.switching, 20.0), "put on again: the opening, for the next child")
