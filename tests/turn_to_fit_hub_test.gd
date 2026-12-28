extends TestCase
## Turn to fit in the workshop hub (TurnToFitActivity + TurnToFitGame), driven like the hub drives it, with
## Megan's mug photos as the camera (no CV server). Decisions: claude/SCENE_REVIEW_DECISIONS.md → "Turn to fit".
##   godot --headless --xr-mode off --fixed-fps 60 --path . res://tests/run.tscn -- --profile=test --only=turn_to_fit_hub

const DATA := "res://tests/data/turn_to_fit/"
const VIEWS := ["left", "right", "toward"]

var _view := "left"
var _said: Array


func _photo(view: String) -> Image:
	return Image.load_from_file(DATA + "santa_%s.jpg" % view)


func _box(view: String) -> Rect2i:
	var b: Array = JSON.parse_string(FileAccess.get_file_as_string(DATA + "santa.json")).boxes[view]
	return Rect2i(int(b[0]), int(b[1]), int(b[2] - b[0]), int(b[3] - b[1]))


## Saves a cup setup for the player, as the grown-up's capture would (cards + the cup's colours).
func _save_setup() -> void:
	var shapes := {}
	for view: String in VIEWS:
		shapes[view] = ShapeCV.target_from_mask(Image.load_from_file(DATA + "santa_%s_sam.png" % view), _box(view)).shape
	var model := ShapeCV.learn_colours(_photo("left"), Image.load_from_file(DATA + "santa_left_sam.png"), _box("left"))
	DirAccess.make_dir_recursive_absolute(Profile.path())
	var file := FileAccess.open(Profile.path(TurnToFit.SAVE_FILE), FileAccess.WRITE)
	file.store_var({version = TurnToFit.SAVE_VERSION, shapes = shapes, model = model, saved = "test"})
	file.close()


func _activity() -> TurnToFitActivity:
	await boot(null, &"turn_to_fit")
	_said = record(Events.said)
	var activity := TurnToFitActivity.new()
	activity.server_override = true
	activity.use_server = false
	activity.threaded = false
	activity.frame_source = func() -> Image: return _photo(_view)
	app.add_child(activity)
	return activity


## The camera now sees [param view] ("" = no cup).
func _show(activity: TurnToFitActivity, view: String) -> void:
	_view = view if view != "" else "left"
	if activity.current != null:
		activity.current.tracker.set_box(_box(view) if view != "" else Rect2i())


func _said_line(line: String) -> bool:
	return _said.any(func(args: Array) -> bool: return args[0] == line)


## Plays the current round of [param game] to a fit (the card's view; blind: the ✓ press).
func _fit_round(activity: TurnToFitActivity) -> bool:
	var g := activity.current
	if not await until(func() -> bool: return g.phase == &"turn" and g.game.playing, 30.0):
		return false
	_show(activity, g.matcher.names[g.game.card])
	if g.game.help == FitGame.Help.BLIND:
		await wait(1.0)
		g.fits.press()
	return await until(func() -> bool: return g.phase != &"turn" or not g.game.playing, 30.0)


func test_offered_only_with_a_saved_setup_and_the_server_answering() -> void:
	var activity := await _activity()
	expect_eq(activity.id(), &"turn_to_fit", "its id (the cup's bubble kind)")
	expect(not activity.is_available(), "no saved setup: not offered")
	_save_setup()
	expect(activity.is_available(), "a saved setup and the server: offered")
	activity.server_override = false
	expect(not activity.is_available(), "the server isn't answering: not offered")


func test_incomplete_cards_and_truncated_progress_are_not_loaded() -> void:
	_save_setup()
	var setup := TurnToFitGame.load_setup()
	setup.shapes.left = PackedByteArray([1])
	expect(TurnToFitGame.write_record(TurnToFit.SAVE_FILE, setup), "wrote the damaged card fixture")
	expect(not TurnToFitGame.has_setup(), "the tracker never gets the short mask")
	var activity := await _activity()
	var outcomes := record(activity.finished)
	activity.summon()
	activity.leave()   # even a simultaneous stop cannot end it twice
	await frames(2)
	expect_eq(outcomes, [[&"left"]], "a missing setup at launch returns to the hub once")
	activity.fold()
	var file := FileAccess.open(Profile.path(TurnToFitGame.PROGRESS_FILE), FileAccess.WRITE)
	file.store_32(128)
	file.close()
	expect_eq(TurnToFitGame.progress(), {goes = 0}, "a truncated record cannot skip the first go")


func test_interrupted_first_go_retries_the_lesson_until_the_first_card() -> void:
	_save_setup()
	var activity := await _activity()
	var outcomes := record(activity.finished)
	for line: String in [TurnToFitGame.OPEN_LOOKING, TurnToFitGame.OPEN_TURN]:
		_said.clear()
		outcomes.clear()
		activity.summon()
		_show(activity, "left")
		expect(await until(func() -> bool: return _said_line(line), 20.0), "opening line: " + line)
		activity.leave()
		expect(await until(func() -> bool: return not outcomes.is_empty(), 15.0), "back to the hub")
		expect_eq(outcomes, [[&"left"]], "one early exit")
		expect_eq(TurnToFitGame.progress().goes, 0, "no card played yet")
		if line == TurnToFitGame.OPEN_LOOKING:
			expect(not _said_line(TurnToFitGame.OPEN_TURN), "the next instruction is cancelled")
		activity.fold()
		await frames(2)


func test_a_first_go_free_look_lines_five_rounds_check_in_and_ending() -> void:
	_save_setup()
	var activity := await _activity()
	var reported := record(Events.reported)
	var outcomes := record(activity.finished)
	_show(activity, "left")
	activity.summon()
	var g := activity.current
	_show(activity, "left")
	expect(await until(func() -> bool: return g.free_look, 5.0), "the first go starts with a free look")
	await wait(0.6)
	var line_colour: Vector3 = g.get("_window_material").get_shader_parameter(&"line")
	expect(not g.game.playing, "no card during the free look")
	_show(activity, "right")   # the cup turns: the free look ends
	expect(await until(func() -> bool: return not g.free_look, 8.0), "the free look ends when the cup turns")
	expect(await until(func() -> bool: return _said_line(TurnToFitGame.OPEN_TURN), 15.0), "then Onion's two lines")
	expect(_said_line(TurnToFitGame.OPEN_LOOKING), "\"This shadow is looking for its cup.\"")
	var helps: Array[String] = []
	for i in FitGo.TURN_ROUNDS:
		expect(await until(func() -> bool: return g.phase == &"turn" and g.game.playing, 30.0), "round %d starts" % (i + 1))
		helps.append(FitGame.HELP_NAMES[g.game.help])
		expect(await _fit_round(activity), "round %d fits" % (i + 1))
	expect_eq(helps, ["mirror", "mirror", "glimmer", "glimmer", "blind"] as Array[String], "the help fades over the go")
	expect(_said_line(TurnToFitGame.FIRST_BLIND), "the first blind round has its line")
	expect(await until(func() -> bool: return g.phase == &"pick" and g.game.playing, 30.0), "then the check-in")
	expect(await until(func() -> bool: return _said_line(TurnToFitGame.CHECK_IN), 10.0), "with its line")
	expect(g.get("_board").visible, "on the wide board")
	_show(activity, "right")
	await wait(1.0)
	var slot := g.game.cards.find(g.matcher.names.find("right"))
	Events.touched.emit(&"right", g.find_child("ttf_card_%d" % slot, true, false) as Target)
	expect(await until(func() -> bool: return not outcomes.is_empty(), 30.0), "the go ends")
	expect_eq(outcomes[0][0] if not outcomes.is_empty() else &"", &"done", "outcome")
	expect_eq(TurnToFitGame.progress().goes, 1, "the first go is saved once")
	expect(_said_line(TurnToFitGame.FOUND_PLACE), "5 of 5 fits: \"There. Everything's found its place.\"")
	var rounds := reported.filter(func(r: Array) -> bool: return r[0] == &"turn_to_fit_round")
	expect_eq(rounds.size(), 6, "6 rounds logged (5 turns + the check-in): %s" % [rounds.map(func(r: Array) -> String: return "%s/%s" % [r[1].get("mode", ""), r[1].get("result", "")])])
	expect_eq(line_colour, Vector3(TurnToFitGame.GOLD.r, TurnToFitGame.GOLD.g, TurnToFitGame.GOLD.b), "never green before a fit")
	activity.fold()


func test_a_first_go_with_no_cup_ends_by_itself() -> void:
	_save_setup()
	var activity := await _activity()
	var outcomes := record(activity.finished)
	_show(activity, "")
	activity.summon()
	expect(await until(func() -> bool: return _said_line(TurnToFitGame.CUP_MISSING), 20.0), "it asks for the cup")
	expect(await until(func() -> bool: return not outcomes.is_empty(), 90.0), "and does not wait for ever")
	expect_eq(outcomes[0][0] if outcomes else &"", &"left", "nothing scored")
	expect_eq(_said.count([TurnToFitGame.CUP_MISSING]), 2, "one repeat, then quiet until the go ends")
	activity.fold()


func test_a_later_go_has_no_free_look_and_no_opening_lines() -> void:
	_save_setup()
	TurnToFitGame.save_progress({goes = 1})
	var activity := await _activity()
	_show(activity, "left")
	activity.summon()
	var g := activity.current
	_show(activity, "left")
	expect(await until(func() -> bool: return g.phase == &"turn" and g.game.playing, 10.0), "straight to the first card")
	expect(not _said_line(TurnToFitGame.OPEN_LOOKING), "no opening lines")
	activity.leave()
	activity.fold()


func test_leaving_early_logs_the_round_as_interrupted() -> void:
	_save_setup()
	TurnToFitGame.save_progress({goes = 1})
	var activity := await _activity()
	var reported := record(Events.reported)
	var outcomes := record(activity.finished)
	_show(activity, "left")
	activity.summon()
	var g := activity.current
	_show(activity, "left")
	await until(func() -> bool: return g.phase == &"turn" and g.game.playing, 10.0)
	activity.leave()
	expect(await until(func() -> bool: return not outcomes.is_empty(), 15.0), "it ends")
	expect_eq(outcomes[0][0] if not outcomes.is_empty() else &"", &"left", "outcome: left")
	expect(_said_line(TurnToFitGame.COME_BACK), "\"We can come back to these.\"")
	var rounds := reported.filter(func(r: Array) -> bool: return r[0] == &"turn_to_fit_round")
	expect(not rounds.is_empty() and rounds[-1][1].result == "interrupted", "the round is logged as interrupted")
	activity.fold()


func test_the_cup_request_waits_before_repeating_and_stops_when_the_cup_appears() -> void:
	_save_setup()
	TurnToFitGame.save_progress({goes = 1})
	var activity := await _activity()
	activity.summon()
	_show(activity, "")
	expect(await until(func() -> bool: return _said_line(TurnToFitGame.CUP_MISSING), 15.0), "\"Hold the cup up, where I can see it.\"")
	var g := activity.current
	g.tracker.set_process(false)
	var voice := App.module(&"Voice")
	await until(func() -> bool: return voice.speaking() == "")
	g._step(PackedByteArray(), TurnToFitGame.ASK_AGAIN_AFTER - 0.5)
	expect_eq(_said.count([TurnToFitGame.CUP_MISSING]), 1, "time to get the cup")
	g._step(PackedByteArray(), 0.6)
	expect_eq(voice.speaking(), TurnToFitGame.CUP_MISSING, "one more chance to hear it")
	g._step(g.matcher.targets[(g.game.card + 1) % VIEWS.size()], 0.2)
	expect_eq(voice.speaking(), "", "no stale request once the cup comes into view")
	activity.leave()
	activity.fold()


func test_a_turn_prompt_waits_for_a_still_cup_and_quiet_voice_without_scoring() -> void:
	_save_setup()
	TurnToFitGame.save_progress({goes = 1})
	var activity := await _activity()
	activity.summon()
	var g := activity.current
	g.tracker.set_process(false)
	expect(await until(func() -> bool: return g.phase == &"turn"), "waiting for a turn")
	var a := g.matcher.targets[(g.game.card + 1) % VIEWS.size()]
	var b := g.matcher.targets[(g.game.card + 2) % VIEWS.size()]
	var voice := App.module(&"Voice")
	g._step(a, TurnToFitGame.STILL_AFTER - 0.5)
	g._step(b, 1.0)
	expect(not _said_line(TurnToFitGame.OPEN_TURN), "a change of view buys more quiet time")
	Events.say("Yes!")
	g._step(b, TurnToFitGame.STILL_AFTER)
	expect_eq(voice.speaking(), "Yes!", "never speaks over another line")
	voice.skip()
	g._step(b, 0.2)
	expect_eq(voice.speaking(), TurnToFitGame.OPEN_TURN, "a reminder for the current step")
	g._step(a, 0.2)
	expect_eq(voice.speaking(), "", "turning the cup stops the reminder")
	g._step(a, TurnToFitGame.STILL_AFTER)
	expect_eq(_said.count([TurnToFitGame.OPEN_TURN]), 1, "one turn reminder per card")
	expect(g.game.playing and g.game.rounds.is_empty() and g.game.help == FitGame.Help.MIRROR, "no answer or hint")
	expect(is_equal_approx(g.game.time, 3.0 * TurnToFitGame.STILL_AFTER + 0.9), "the round clock keeps running")
	activity.leave()
	activity.fold()


func test_a_blind_turn_repeats_the_button_instruction_and_check_ins_stay_quiet() -> void:
	_save_setup()
	TurnToFitGame.save_progress({goes = 1})
	var activity := await _activity()
	activity.summon()
	var g := activity.current
	g.tracker.set_process(false)
	expect(await until(func() -> bool: return g.phase == &"turn"), "waiting for a turn")
	g.game.set_help(FitGame.Help.BLIND)
	g.go.turns = FitGo.TURN_ROUNDS - 1
	g._step(g.matcher.targets[g.game.card], TurnToFitGame.STILL_AFTER)
	var voice := App.module(&"Voice")
	expect_eq(voice.speaking(), TurnToFitGame.FIRST_BLIND, "repeat the rule even when the view fits")
	expect(g.game.playing and not g.game.shows_live(), "no answer given away")
	g.game.commit()
	expect_eq(voice.speaking(), "", "the turn reminder ends at the reveal")
	g._after_reveal()
	expect_eq(g.phase, &"pick", "the check-in follows")
	voice.skip()
	_said.clear()
	g._step(PackedByteArray(), TurnToFitGame.ASK_AGAIN_AFTER)
	g._step(g.matcher.targets[0], TurnToFitGame.STILL_AFTER)
	expect(_said.is_empty(), "no reminders during the check-in")
	activity.leave()
	activity.fold()


func test_it_pauses_with_the_world() -> void:
	_save_setup()
	TurnToFitGame.save_progress({goes = 1})
	var activity := await _activity()
	activity.process_mode = Node.PROCESS_MODE_ALWAYS   # like the hub's controller
	_show(activity, "left")
	activity.summon()
	var g := activity.current
	_show(activity, "toward")
	await until(func() -> bool: return g.phase == &"turn" and g.game.playing, 10.0)
	get_tree().paused = true
	var time := g.game.time
	await wait(1.5)
	expect_eq(g.game.time, time, "no time passes while paused")
	get_tree().paused = false
	activity.leave()
	activity.fold()


func test_the_lines_are_in_the_voice_list() -> void:
	var lines: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/voice/speech.tts")).lines
	for line: String in TurnToFitGame.LINES:
		expect(line in lines, "speech.tts lists \"%s\"" % line)
