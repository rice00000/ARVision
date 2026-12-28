extends TestCase
## Baked speech: every line the guide can say has files, and Voice plays them.

const FIND := preload("res://trials/find/find_trial.gd")
const POINT := preload("res://trials/point_real/point_real.tscn")


func _baked(text: String) -> void:
	var paths := BakedSpeech.paths_for(text)
	expect(not paths.is_empty(), "baked: %s" % text)
	for path in paths:
		expect(ResourceLoader.exists(path), "imported: %s" % path)


func test_every_session_line_is_baked() -> void:
	var defaults := SessionPlan.new()
	_baked(defaults.greeting)
	_baked(defaults.farewell)
	for file in DirAccess.get_files_at("res://content/sessions"):
		var plan: SessionPlan = load("res://content/sessions/" + file)
		if not plan.greeting.is_empty():
			_baked(plan.greeting)
		if not plan.farewell.is_empty():
			_baked(plan.farewell)
		for block in plan.blocks:
			if not block.intro.is_empty():
				_baked(block.intro)


func test_named_things_are_baked_in_their_lines() -> void:
	for shape in FIND.SHAPES:
		_baked("Find the %s!" % shape)
		_baked("Look for the %s, on your %s." % [shape, "left"])
	var trial := POINT.instantiate()
	var labels: PackedStringArray = trial.labels
	trial.free()
	for label in labels:
		_baked("Point at the %s and pinch your fingers." % label)
		_baked("The %s is on your %s." % [label, "front"])
	_baked("That's the %s. Find the %s!" % ["teddy bear", labels[0]])


func test_repeated_search_instructions_stay_in_hindi() -> void:
	var lines := PackedStringArray(["Look around the room."])
	for shape in FIND.SHAPES:
		lines.append("Find the %s!" % shape)
		lines.append("Find the %s with a different colour!" % shape)
	var trial := POINT.instantiate()
	for label in trial.labels:
		lines.append("Point at the %s and pinch your fingers." % label)
	trial.free()
	for line in lines:
		expect(BakedSpeech.shown(line, "hi") != line, "Hindi translation for %s" % line)
		var clip := BakedSpeech.stream(line, "hi")
		expect(clip != null and clip.get_length() > 0.0, "playable Hindi recording for %s" % line)


func test_every_place_menu_intro_is_baked() -> void:
	for file in DirAccess.get_files_at("res://content/places"):
		if file.ends_with(".tres"):
			var place: Place = load("res://content/places/" + file)
			_baked(place.arrive)


func test_voice_plays_the_line_and_cuts_off_the_last() -> void:
	await boot(plan_of(load("res://trials/find/find.tres"), 1))
	var player: AudioStreamPlayer = App.module(&"Voice").get("_player")
	Events.say("Find the ball!")
	expect(player.playing and player.stream is AudioStreamPlaylist, "two baked phrases play as one line")
	expect(player.stream.get_length() > 0.5, "with real audio")
	Events.say("Look around the room.")
	expect(player.playing and player.stream is AudioStreamOggVorbis, "a newer line replaces it")


func test_a_reminder_never_interrupts_or_cancels_someone_elses_line() -> void:
	await boot()
	var cue := preload("res://core/spoken_cue.gd").new()
	var voice := App.module(&"Voice")
	voice.skip()
	expect(cue.offer("Find the ball!"), "quiet")
	expect(not cue.offer("Look around the room."), "never queue or interrupt")
	Events.say("Find the ball!")
	cue.cancel()
	expect_eq(voice.speaking(), "Find the ball!", "same words, newer speaker")
	voice.skip()
	expect(cue.offer("Find the ball!"), "second step")
	Events.player_menu_toggled.emit(true)
	Events.player_menu_toggled.emit(false)
	expect_eq(voice.speaking(), "", "no stale reminder on resume")
	expect(cue.offer("Find the ball!"), "back to play")
	cue.cancel()
	expect_eq(voice.speaking(), "", "progress immediately stops this step's voice")


func test_a_pause_outside_the_player_menu_also_stops_an_action_reminder() -> void:
	await boot()
	var cue := preload("res://core/spoken_cue.gd").new()
	var voice := App.module(&"Voice")
	voice.skip()
	for reason in [&"facilitator", &"cauldron", &"handover"]:
		expect(cue.offer("Find the ball!"), "before pause")
		App.hold_pause(reason, true)
		expect_eq(voice.speaking(), "", "cancel on %s pause" % reason)
		expect(not cue.offer("Find the ball!"), "no new reminder during pause")
		App.hold_pause(reason, false)
		expect_eq(voice.speaking(), "", "no old reminder on resume")
		voice.skip()
	Events.say("Look around the room.")
	App.hold_pause(&"facilitator", true)
	expect_eq(voice.speaking(), "Look around the room.", "ordinary speech keeps its own playback rules")
	App.hold_pause(&"facilitator", false)


func test_the_voice_says_when_a_line_ends_and_whether_it_was_cut_off() -> void:
	await boot(plan_of(load("res://trials/find/find.tres"), 1))
	var voice := App.module(&"Voice")
	var ended := record(voice.line_finished)
	Events.say("Look around the room.")
	expect(await until(func() -> bool: return ended.size() == 1, 15.0), "a line that plays out says so")
	expect(ended[0][0] == "Look around the room." and ended[0][1] == true, "with its text, completed")
	Events.say("Find the ball!")
	Events.say("Look around the room.")
	expect(ended.size() >= 2 and ended[1][0] == "Find the ball!" and ended[1][1] == false, "a newer line cuts it off: not completed")
	expect(await until(func() -> bool: return ended.size() == 3, 15.0), "and the newer one ends too")


func test_a_line_with_no_baked_clip_does_not_crash_the_voice_and_still_ends() -> void:
	await boot(plan_of(load("res://trials/find/find.tres"), 1))
	var voice := App.module(&"Voice")
	var ended := record(voice.line_finished)
	Events.say("Zzzz a line nobody ever baked.")
	expect(await until(func() -> bool: return ended.size() == 1, 15.0), "the story can proceed without the clip")
	expect(ended[0][1] == true, "completed")
	Events.say("Look around the room.")
	expect(await until(func() -> bool: return ended.size() == 2, 15.0), "and the voice still works afterwards")


func test_the_guide_speaks_hindi_and_falls_back_to_english() -> void:
	await boot(plan_of(load("res://trials/find/find.tres"), 1))
	var voice := App.module(&"Voice")
	var ended := record(voice.line_finished)
	Vision.set_language("hi")
	Events.say("It fits!")
	expect((voice.get("_player") as AudioStreamPlayer).stream == load(BakedSpeech.paths_for("It fits!", "hi")[0]), "the guide speaks Hindi")
	expect(await until(func() -> bool: return ended.size() == 1, 15.0), "it ends")
	expect_eq(ended[0][0], "It fits!", "under the name the stories wait for")
	expect_eq(BakedSpeech.shown("Yes! That's the star.", "hi"), "हाँ! यह तारा है।", "a line made of sentences")
	expect_eq(BakedSpeech.shown("Open the staff tools.", "hi"), "Open the staff tools.", "no Hindi: English")
	Vision.set_language("en")
	expect_eq(BakedSpeech.shown("It fits!", "en"), "It fits!", "English again")


func test_every_translated_clip_is_there() -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BakedSpeech.INDEX))
	for language: String in index.translations:
		var lines: Dictionary = index.translations[language].lines
		expect(lines.values().all(func(line: Array) -> bool: return ResourceLoader.exists(line[1])), "%s: every clip" % language)
	for shape in StirShape.NAMES:
		for line in ["Find the %s! Wave your hand to move them.", "Yes! That's the %s.", "Look, the %s is moving. Pinch it!"]:
			expect(BakedSpeech.shown(line % shape, "hi") != line % shape, "Hindi: %s" % (line % shape))
