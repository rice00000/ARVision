extends TestCase
## Tidy up: the shelf's stickers, pinching and carrying a thing, putting it
## back right and wrong, help, and the sticker kinds.

const TIDY := preload("res://trials/tidy/tidy.tres")
const TRIAL := preload("res://trials/tidy/tidy_trial.gd")
const SHELF_TASK := preload("res://content/tasks/tidy_shelf.tres")


func _start(rounds := 1, difficulty := 0.0, pins: Dictionary = {}) -> Trial:
	await boot(plan_of(TIDY, rounds, false, difficulty, null, pins))
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	await wait(0.6) # the things have landed
	return App.session.trial


## Puts [param side]'s fingertip on [param point], coming from in front of the eyes.
func _tip_to(point: Vector3, side := &"right") -> void:
	var eye := App.head().global_position
	var along := (point - (eye + Vector3.DOWN * 0.2)).normalized()
	input.point(side, point - along * App.rig.pointer(side).tip_reach, point)
	await frames(2)


## Takes [param thing] and holds it at [param cell] until it is put (or not).
func _carry(trial: Trial, thing: Target, cell: int, side := &"right") -> void:
	await _tip_to(App.head().global_position + Vector3(0.0, -0.25, -0.15), side)
	await _tip_to(thing.global_position, side)
	input.press(side, &"trigger_click", true)
	await _tip_to(trial.get("_cell_point")[cell], side)
	input.press(side, &"trigger_click", false)
	await wait(TRIAL.RELEASE_DELAY + 0.2)


func _thing(trial: Trial, key: String) -> Target:
	var keys: Dictionary = trial.get("_key")
	return keys.find_key(key)


func _cell(trial: Trial, key: String) -> int:
	return (trial.get("_cell_key") as Array).find(key)


func test_the_shelf_grain_keeps_its_scale_on_each_face_without_triplanar_shading() -> void:
	var trial := await _start()
	var boards := 0
	for part in trial.get("_shelf").get_children():
		if not part is MeshInstance3D or part.material_override.albedo_texture != TRIAL.WOOD_TEXTURE:
			continue
		boards += 1
		expect(not part.material_override.uv1_triplanar, "the wood uses ordinary UVs on Quest")
		var arrays: Array = part.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			for edge in 3:
				var a := indices[i + edge]
				var b := indices[i + (edge + 1) % 3]
				expect(is_equal_approx(uv[a].distance_to(uv[b]), vertices[a].distance_to(vertices[b])), "no stretched grain")
	expect(boards > 0, "the shelf still has its wood texture")


func test_every_thing_has_its_sticker_and_all_are_in_reach() -> void:
	var trial := await _start(1, 1.0)
	var keys: Array = trial.get("_cell_key")
	var things: Array = trial.get("_things")
	expect_eq(things.size(), 6, "six things at the hardest")
	expect_eq(keys.filter(func(key: String) -> bool: return not key.is_empty()).size(), 6, "six stickers")
	for thing: Target in things:
		expect_eq(keys.count(trial.get("_key")[thing]), 1, "one sticker for %s" % thing.id)
	expect(trial.get("_key").values().has("egg") and trial.get("_key").values().has("drum"), "look-alikes at six")
	var eye := App.head().global_position
	var reach := 0.05 + 0.4 * (eye.y - App.rig.global_position.y)
	var toward_child: Vector3 = (trial.get("_frame") as Transform3D).basis.z * TRIAL.DEPTH * 0.5
	var mouths := (trial.get("_cell_point") as Array).map(func(point: Vector3) -> Vector3: return point + toward_child)
	for point: Vector3 in mouths + things.map(func(thing: Target) -> Vector3: return thing.global_position):
		var shoulder := eye + Vector3.DOWN * 0.2
		expect(point.distance_to(shoulder + Vector3.RIGHT * 0.13) < reach or point.distance_to(shoulder + Vector3.LEFT * 0.13) < reach,
			"within easy reach: %s" % point)
		expect(point.y < eye.y - 0.1, "below the eyes: %s" % point)


func test_a_thing_let_go_anywhere_in_its_cubby_drops_onto_the_board_right_there() -> void:
	var trial := await _start()
	var thing: Target = trial.get("_things")[0]
	var cell := _cell(trial, trial.get("_key")[thing])
	var frame: Transform3D = trial.get("_frame")
	var stands: Vector3 = trial.get("_cell_point")[cell] + frame.basis.x * 0.01
	await _tip_to(App.head().global_position + Vector3(0.0, -0.25, -0.15))
	await _tip_to(thing.global_position)
	input.press(&"right", &"trigger_click", true)
	await _tip_to(stands + frame.basis.y * 0.03)
	input.press(&"right", &"trigger_click", false)
	await wait(TRIAL.RELEASE_DELAY + 0.4)
	expect(trial.get("_placed").has(thing), "anywhere inside the cubby counts")
	expect(thing.global_position.distance_to(stands) < 0.002, "it drops straight down onto the board, not to the middle")


func test_the_right_thing_drops_in_and_the_round_ends_when_all_are_back() -> void:
	var trial := await _start()
	var feedback := record(Events.feedback)
	var picked := record(Events.picked)
	var ended := record(Events.trial_ended)
	var things: Array = (trial.get("_things") as Array).duplicate()
	for thing: Target in things:
		var cell := _cell(trial, trial.get("_key")[thing])
		await _carry(trial, thing, cell)
		expect(trial.get("_placed").has(thing) or not trial.is_running(), "%s is in" % thing.id)
		expect(thing.global_position.distance_to(trial.get("_cell_point")[cell]) < 0.01, "in its cubby")
		await _tip_to(App.head().global_position + Vector3(0.0, -0.25, -0.15))
		await wait(TRIAL.TAKE_PAUSE)
	expect_eq(ended.size(), 1, "the round is over")
	expect(ended[0][1] and ended[0][2].first_try, "solved on the first try")
	expect_eq(ended[0][2].puts.size(), 3, "every put logged")
	expect_eq(picked.size(), 3, "a pick per put")
	expect(picked.all(func(args: Array) -> bool: return args[0].correct), "all right")
	expect_eq(feedback.filter(func(args: Array) -> bool: return args[0] == &"good").size(), 3, "a click each time")


func test_a_wrong_thing_does_not_fit_and_goes_back() -> void:
	var trial := await _start()
	var said := record(Events.said)
	var feedback := record(Events.feedback)
	var things: Array = trial.get("_things")
	var thing: Target = things[0]
	var home: Vector3 = trial.get("_home")[thing]
	var wrong := _cell(trial, trial.get("_key")[things[1]])
	await _carry(trial, thing, wrong)
	expect_eq(trial.tries, 1, "a try")
	expect_eq(feedback.back()[0], &"bad", "it does not fit")
	expect(said.back()[0].begins_with("Not the same shape"), "the guide says why: %s" % said.back()[0])
	expect(not trial.get("_placed").has(thing) and trial.get("_carried").is_empty(), "nor does it stay on the finger")
	await _tip_to(App.head().global_position + Vector3(0.0, -0.25, -0.15))
	await wait(0.5)
	expect(thing.global_position.distance_to(home) < 0.01, "back on the bench")


func test_holding_still_away_from_the_cubbies_keeps_it_in_the_hand() -> void:
	var trial := await _start()
	var thing: Target = trial.get("_things")[0]
	await _tip_to(App.head().global_position + Vector3(0.0, -0.25, -0.15))
	await _tip_to(thing.global_position)
	input.press(&"right", &"trigger_click", true)
	expect(trial.get("_carried").get(&"right") == thing, "a nearby pinch takes it")
	var other: Target = trial.get("_things")[1]
	await _tip_to(other.global_position)
	expect(trial.get("_carried").get(&"right") == thing, "a hand holds one thing at a time")
	expect(thing.global_position.distance_to(App.rig.pointer(&"right").tip()) < 0.001, "and it follows the finger")
	await wait(1.0)
	expect_eq(trial.tries, 0, "held still over the bench: nothing is judged")


func test_touch_and_distant_pinches_do_not_take_a_thing() -> void:
	var trial := await _start()
	var thing: Target = trial.get("_things")[0]
	await _tip_to(thing.global_position)
	expect(trial.get("_carried").is_empty(), "touching alone does not take it")
	await _tip_to(thing.global_position + Vector3.UP * 0.2)
	input.click(&"right", &"trigger_click")
	expect(trial.get("_carried").is_empty(), "pointing at it from afar does not take it")


func test_carry_keeps_the_contact_point_and_turns_with_the_hand() -> void:
	var trial := await _start()
	var thing: Target = trial.get("_things")[0]
	await _tip_to(thing.global_position + Vector3.RIGHT * 0.025)
	var before := thing.global_transform
	input.press(&"right", &"trigger_click", true)
	var pointer := App.rig.pointer(&"right")
	var offset := pointer.grip().affine_inverse() * before
	await frames(2)
	expect(thing.global_transform.is_equal_approx(before), "no jump at pickup")
	var hand := App.rig.hand(&"right").global_transform
	hand.basis = Basis(Vector3.UP, PI * 0.5) * hand.basis
	hand.origin += Vector3.UP * 0.1
	input.set_hand(&"right", hand)
	await frames(2)
	expect(thing.global_transform.is_equal_approx(pointer.grip() * offset), "position and rotation follow the same contact point")


func test_only_releasing_in_a_cubby_places_the_thing() -> void:
	var trial := await _start()
	var thing: Target = trial.get("_things")[0]
	var cell := _cell(trial, trial.get("_key")[thing])
	await _tip_to(thing.global_position)
	input.press(&"right", &"trigger_click", true)
	await _tip_to(trial.get("_cell_point")[cell])
	await wait(0.8)
	expect(not trial.get("_placed").has(thing), "holding it in its cubby never steals it out of the hand")
	input.press(&"right", &"trigger_click", false)
	await wait(TRIAL.RELEASE_DELAY * 0.4)
	input.press(&"right", &"trigger_click", true)
	await wait(TRIAL.RELEASE_DELAY + 0.1)
	expect(trial.get("_carried").get(&"right") == thing, "a brief pinch dropout does not release it")
	input.press(&"right", &"trigger_click", false)
	await _tip_to(App.head().global_position + Vector3(0.0, -0.15, -0.15))
	await wait(TRIAL.RELEASE_DELAY + 0.2)
	expect(trial.get("_placed").has(thing), "it places where released even when the hand immediately pulls away")


func test_release_elsewhere_tracking_loss_and_pause_return_it_unscored() -> void:
	var trial := await _start()
	var thing: Target = trial.get("_things")[0]
	for reason in ["release", "tracking", "pause"]:
		await _tip_to(thing.global_position)
		input.press(&"right", &"trigger_click", true)
		await _tip_to(App.head().global_position + Vector3(0.0, -0.15, -0.15))
		match reason:
			"release":
				input.press(&"right", &"trigger_click", false)
				await wait(TRIAL.RELEASE_DELAY + 0.05)
			"tracking":
				input.track(&"right", false)
				await frames(2)
				input.press(&"right", &"trigger_click", false)
				input.track(&"right", true)
			"pause":
				App.hold_pause(&"menu", true)
				input.press(&"right", &"trigger_click", false)
				App.hold_pause(&"menu", false)
		await wait(TRIAL.TAKE_PAUSE + 0.3)
		expect(trial.get("_carried").is_empty(), "%s frees the hand" % reason)
		expect(thing.global_position.is_equal_approx(trial.get("_home")[thing]), "%s returns it to the bench" % reason)
		expect_eq(trial.tries, 0, "%s does not score an attempt" % reason)


func test_help_wiggles_then_lights_the_right_cubby() -> void:
	var trial := await _start()
	var said := record(Events.said)
	var thing: Target = trial.get("_things")[0]
	var cell := _cell(trial, trial.get("_key")[thing])
	var sticker: Node3D = trial.get("_stickers")[cell]
	await raise_hand()
	expect_eq(trial.hint_level, 1, "first hint")
	await wait(0.15)
	expect(absf(sticker.rotation.z) > 0.01, "its sticker wiggles")
	await raise_hand()
	expect_eq(trial.hint_level, 2, "second hint")
	expect_eq((trial.get("_cards") as Array)[cell].albedo_color, TRIAL.SHINE, "its cubby shines")
	expect(said.back()[0].contains("yellow box"), "and the guide says so")
	await _carry(trial, thing, cell)
	expect((trial.get("_cards") as Array).all(func(card: StandardMaterial3D) -> bool: return card.albedo_color == TRIAL.CARD),
		"then it goes: the next thing is the child's own to find")
	expect_eq([trial.help_level, trial.hint_level], [0, 2], "the round still says there was help")
	await raise_hand()
	expect_eq([trial.help_level, trial.hint_level], [1, 2], "and it starts gently again")


func test_sizes_colours_and_outlines() -> void:
	var trial := await _start(1, 0.34, {&"match": 1.0})
	var keys: Array = trial.get("_key").values()
	expect_eq(keys.size(), 4, "four sizes")
	expect_eq(keys.map(func(key: String) -> String: return key.get_slice("_", 0)).reduce(
		func(same: bool, shape: String) -> bool: return same and shape == keys[0].get_slice("_", 0), true), true, "one shape")
	var sizes: Array = trial.get("_size").values()
	sizes.sort()
	expect(sizes[0] < sizes[1] * 0.85 and sizes[2] < sizes[3] * 0.85, "sizes well apart: %s" % [sizes])
	await shutdown()
	trial = await _start(1, 0.67, {&"match": 2.0})
	var colours: Array = (trial.get("_things") as Array).map(func(thing: Target) -> Color:
		return (thing.get_meta(&"material") as StandardMaterial3D).albedo_color)
	expect_eq(colours.size(), 5, "five things")
	expect_eq(colours.filter(func(colour: Color) -> bool: return colour == colours[0]).size(), 1, "each its own colour")
	var thing: Target = trial.get("_things")[0]
	var sticker: Node3D = trial.get("_stickers")[_cell(trial, trial.get("_key")[thing])]
	expect_eq((sticker.get_child(0).get_child(0) as MeshInstance3D).material_override.albedo_color, colours[0], "a sticker of its colour")
	await shutdown()
	trial = await _start(1, 0.0, {&"outline": 1.0})
	sticker = (trial.get("_stickers") as Array).filter(func(node: Node3D) -> bool: return node != null)[0]
	expect(sticker.get_child_count() >= 2, "an outline: the edge in ink, the inside in card")
	expect(sticker.get_child(0).scale.x > sticker.get_child(1).scale.x, "the ink a little bigger")


func test_clutter_scatters_junk_that_fits_no_sticker_among_the_things() -> void:
	var trial := await _start(1, 0.0, {&"clutter": 8.0})
	var junk: Array = trial.get("_junk")
	expect_eq(junk.size(), 8, "eight bits of junk")
	await shutdown()
	await boot(plan_of(TIDY, 1, false, 0.0, null, {&"clutter": 8.0}))
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	trial = App.session.trial
	junk = trial.get("_junk")
	var lying := junk.map(func(bit: Node3D) -> float: return bit.position.y)
	await wait(0.6)
	expect(range(8).all(func(i: int) -> bool: return junk[i].position.y < lying[i] - 0.05), "it falls as the things do, so moving tells nothing")
	var things: Array = trial.get("_things")
	var alone: Node3D = junk.filter(func(bit: Node3D) -> bool: return things.all(func(thing: Target) -> bool:
		return thing.global_position.distance_to(bit.global_position) > 0.09))[0]
	await _tip_to(alone.global_position)
	input.click(&"right", &"trigger_click")
	await frames(2)
	expect_eq([trial.condition.value(&"junk_pinched"), trial.tries, trial.fumbles], [1.0, 0, 0], "junk taken for a toy is counted, apart from tries")
	expect_eq(trial.get("_things").size(), 3, "the things are still there")
	var thing: Target = trial.get("_things")[0]
	await _carry(trial, thing, _cell(trial, trial.get("_key")[thing]))
	expect(trial.get("_placed").has(thing), "a thing in the mess still goes home")


func test_help_on_the_shelf_follows_the_thing_in_the_hand() -> void:
	var trial := await _start()
	trial.escalate()
	var stickers: Array = trial.get("_stickers")
	var moving := func(sticker: Node3D) -> bool: return sticker != null and absf(sticker.rotation.z) > 0.001
	var things: Array = trial.get("_things")
	for thing: Target in [things[2], things[1]]:
		var own: Node3D = stickers[_cell(trial, trial.get("_key")[thing])]
		await _tip_to(App.head().global_position + Vector3(0.0, -0.25, -0.15))
		await _tip_to(thing.global_position)
		input.press(&"right", &"trigger_click", true)
		await wait(0.1)
		expect_eq(stickers.filter(moving), [own], "its own cubby shows")
		await _tip_to(App.head().global_position + Vector3(0.0, -0.25, -0.15))
		input.press(&"right", &"trigger_click", false)
		await wait(TRIAL.RELEASE_DELAY + 0.6)
		expect(trial.get("_carried").is_empty() and stickers.filter(moving).size() == 1, "let go: help goes back to the next thing")


func test_odd_colour_levels_narrow_the_gap_with_three_blocks_and_one_blank_cubby() -> void:
	var previous_gap := INF
	for level_id in [&"odd_color_1", &"odd_color_2"]:
		await boot(SHELF_TASK.level_by_id(level_id).plan)
		App.session.run()
		await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
		var trial := App.session.trial
		var things: Array = trial.get("_things")
		var colours := things.map(func(thing: Target) -> Color:
			return (thing.get_meta(&"material") as StandardMaterial3D).albedo_color)
		expect_eq(things.size(), 3, "three blocks on each level")
		expect_eq(colours.count(colours[0]), 1, "only one odd colour")
		expect_eq(colours[1], colours[2], "the other two are identical")
		var delta: Color = colours[0] - colours[1]
		var gap := Vector3(delta.r, delta.g, delta.b).length()
		expect(gap > 0.0 and gap < previous_gap, "smaller colour gap on the next level")
		previous_gap = gap
		expect_eq((trial.get("_cell_key") as Array).count(""), 5, "one destination")
		expect_eq((trial.get("_stickers") as Array).count(null), 6, "no matching symbols")
		expect(not trial.get("_placement_outline").visible, "the outline waits for a correct pick")
		await shutdown()


func test_odd_colour_scores_the_choice_before_placement_and_only_once_after_success() -> void:
	var trial := await _start(2, 0.0, {&"match": 3.0, &"log2_colour_gap": -3.0})
	var picked := record(Events.picked)
	var ended := record(Events.trial_ended)
	var cue: MeshInstance3D = trial.get("_placement_outline")
	var decoy := _thing(trial, "same")
	await _tip_to(decoy.global_position)
	input.click(&"right", &"trigger_click")
	expect_eq(picked.size(), 1, "the wrong pinch is recorded immediately")
	expect(not cue.visible and trial.get("_carried").is_empty(), "the decoy stays on the bench")
	var odd := _thing(trial, "odd")
	await _tip_to(odd.global_position)
	input.press(&"right", &"trigger_click", true)
	expect_eq(picked.size(), 2, "the correct pinch is recorded before the put")
	expect(cue.visible and ended.is_empty(), "the cubby appears while the round continues")
	input.press(&"right", &"trigger_click", false)
	await wait(TRIAL.RELEASE_DELAY + TRIAL.TAKE_PAUSE + 0.3)
	expect(trial.get("_carried").is_empty() and cue.visible, "a dropped block returns with the destination still visible")
	var demo: DemoHand = trial.get("_demo")
	expect(demo.visible, "and a hand shows it going there")
	expect(await until(func() -> bool: return demo.shown_frame(odd).origin.distance_to(trial.get("_cell_point")[_cell(trial, "odd")]) < 0.05, 6.0), "into the box")
	await _carry(trial, odd, _cell(trial, "odd"))
	expect_eq(picked.map(func(args: Array) -> bool: return args[0].correct), [false, true], "re-gripping and putting do not count as choices")
	expect_eq(ended.size(), 1, "placing just the odd block ends the round")
	expect_eq(ended[0][2].puts.size(), 1, "placement is logged separately")
	expect(not ended[0][2].first_try, "the first choice was wrong")
	expect_eq([ended[0][2].answers, ended[0][2].tries], [2, 1], "two choices, one wrong; putting it away is no answer")
	await until(func() -> bool: return trial.is_running())
	expect(not cue.visible, "the next round starts with the outline hidden")


func test_adaptive_colour_climbs_its_ladder_from_the_first_unaided_choice() -> void:
	var plan := SHELF_TASK.level_by_id(&"odd_color_adaptive").plan
	await boot(plan)
	var ended := record(Events.trial_ended)
	App.session.play(plan)
	var steps := [1, 2, 3, 2, 2, 3, 2, 1]
	for i in steps.size():
		var active := func() -> bool:
			var trial := App.session.trial
			return trial != null and trial.is_running() and trial.condition.round_index == i
		expect(await until(active), "round %d starts" % i)
		var trial := App.session.trial
		expect_eq(trial.condition.step, steps[i], "round %d is on the child's step" % i)
		if i == steps.size() - 1:
			break
		if i == 5:
			await raise_hand(&"left")
			expect_eq(trial.hint_level, 1, "the child can ask for help")
		var thing := _thing(trial, "same" if i in [2, 6] else "odd")
		await _tip_to(thing.global_position)
		input.click(&"right", &"trigger_click")
		expect_eq(ended.size(), i + 1, "one pinch ends each round")
	expect_eq(ended.map(func(args: Array) -> bool: return args[2].first_try),
		[true, true, false, true, true, false, false], "wrong and assisted picks both step down")
	expect(ended[2][2].values.colour_gap < ended[1][2].values.colour_gap, "higher difficulty narrows the hue gap")
	expect(is_equal_approx(ended[3][2].values.colour_gap, ended[1][2].values.colour_gap), "a miss widens it again")
	App.session.skip_block()
	expect_eq(ended.size(), 7, "abandoning the live round is unscored")
	Save.write()
	Save.reload()
	expect_eq([Ladders.step(plan.blocks[0].ladder), Ladders.rounds(plan.blocks[0].ladder)], [1, 7], "the child's step persists")
