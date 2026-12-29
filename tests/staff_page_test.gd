extends TestCase
## The staff page: what it shows and can do (modules/facilitator/facilitator.gd), over a real connection too
## (staff_server.gd). A child never needs it.

const FIND := preload("res://trials/find/find.tres")

var page: Facilitator
var server: StaffServer


class FakeCast:
	var state := "stopped"
	var starts := 0

	func startCast() -> String:
		starts += 1
		state = "pending"
		return state

	func castStatus() -> String:
		return state

	func castFrame() -> PackedByteArray:
		return PackedByteArray([255, 216, 255, 217]) if state == "live" else PackedByteArray()

	func stopCast() -> void:
		state = "stopped"


func _boot(plan: SessionPlan = null, scene := &"find_object") -> void:
	await boot(plan, scene)
	page = App.module(&"Facilitator")


## The page's server on a free port, only for this computer.
func _serve(plan: SessionPlan = null) -> void:
	await _boot(plan)
	server = page.server
	server.save_path = "user://test_staff_page_%d.cfg" % OS.get_process_id()   # never this computer's own code
	server.code = "1234"
	expect_eq(server.start(0, "127.0.0.1"), OK, "the server starts")


## One request, like a browser's: [status, content type, body].
func _ask(method: String, route: String, code := "1234", body := "") -> Array:
	var answer := await _ask_bytes(method, route, code, body)
	return [answer[0], answer[1], answer[2].get_string_from_utf8()]


func _ask_bytes(method: String, route: String, code := "1234", body := "") -> Array:
	var peer := StreamPeerTCP.new()
	peer.connect_to_host("127.0.0.1", int(server.get("_server").get_local_port()))
	await until(func() -> bool:
		peer.poll()
		return peer.get_status() != StreamPeerTCP.STATUS_CONNECTING)
	peer.put_data(("%s %s HTTP/1.1\r\nHost: headset\r\nX-Code: %s\r\nContent-Length: %d\r\n\r\n%s"
		% [method, route, code, body.to_utf8_buffer().size(), body]).to_utf8_buffer())
	var bytes := PackedByteArray()
	await until(func() -> bool:
		peer.poll()
		if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED and peer.get_available_bytes() > 0:
			bytes.append_array(peer.get_data(peer.get_available_bytes())[1])
		return peer.get_status() != StreamPeerTCP.STATUS_CONNECTED)
	var split := StaffServer._head_end(bytes)
	var head := bytes.slice(0, split)
	return [int(head.get_string_from_utf8().get_slice(" ", 1)), StaffServer._header(head, "content-type"),
		bytes.slice(split), int(StaffServer._header(head, "content-length"))]


func test_a_phone_opens_the_page_and_steers_play() -> void:
	await _serve()
	var answer := await _ask("GET", "/", "")
	expect_eq([answer[0], answer[1]], [200, "text/html; charset=utf-8"], "the page itself needs no code")
	expect_eq(answer[2], FileAccess.get_file_as_string(StaffServer.PAGE), "all of it arrives")
	answer = await _ask("POST", "/do", "1234", JSON.stringify({do = "pause"}))
	expect_eq([answer[0], JSON.parse_string(answer[2]).paused, get_tree().paused], [200, true, true], "paused, and it says so")
	answer = await _ask("GET", "/state")
	expect_eq(JSON.parse_string(answer[2]).paused, true, "a paused headset still answers")
	await _ask("POST", "/do", "1234", JSON.stringify({do = "resume"}))
	expect(not get_tree().paused, "and plays on")
	answer = await _ask("GET", "/more")
	var catalog: Dictionary = JSON.parse_string(answer[2])
	expect_eq(catalog.games.map(func(game: Dictionary) -> String: return game.id),
		["real_life", "dots", "stir", "butterflies", "play_ball", "turn_to_fit"], "ordinary games")
	expect_eq(catalog.games[0].next, "outline", "a new child's first game is Ready to Study")
	expect_eq(catalog.games[0].levels.map(func(level: Dictionary) -> String: return level.id),
		["outline", "bookshelf", "sandwich"], "daily tasks only")
	var research: Array = catalog.research_games.map(func(game: Dictionary) -> String: return game.id)
	expect("visual_matching.shadow" in research and "colour_discrimination.odd_color_1" in research,
		"research still offers the geometric tasks")
	expect_eq((await _ask("GET", "/results"))[0], 200, "the dots results")
	expect_eq((await _ask("GET", "/project.godot"))[0], 404, "nothing else is served")
	expect_eq((await _ask("POST", "/do", "1234", JSON.stringify({do = "queue_free"})))[0], 404, "nothing else can be done")
	expect_eq((await _ask("POST", "/do", "1234", "not json"))[0], 404, "nor by a broken request")


func test_without_the_code_nothing_is_told_or_done() -> void:
	await _serve()
	expect_eq((await _ask("GET", "/state", ""))[0], 401, "no code: asked for it")
	expect_eq((await _ask("POST", "/do", "9999", JSON.stringify({do = "pause"})))[0], 401, "a wrong one")
	expect(not get_tree().paused, "did nothing")
	for i in StaffServer.TRIES - 1:
		await _ask("GET", "/state", "9999")
	expect_eq((await _ask("GET", "/state"))[0], 429, "after five wrong ones even the right one waits")
	server.set("_wrong", {"127.0.0.1": [StaffServer.TRIES, Time.get_ticks_msec() - StaffServer.LOCKED_MS]} as Dictionary[String, Array])
	expect_eq((await _ask("GET", "/state"))[0], 200, "a minute")


func test_cast_needs_pairing_consent_and_the_requesting_tab() -> void:
	await _serve()
	var viewer := "abc0123456789def".repeat(2)
	var start := JSON.stringify({action = "start", viewer = viewer})
	var frame := JSON.stringify({action = "frame", viewer = viewer})
	var stop := JSON.stringify({action = "stop", viewer = viewer})
	expect_eq(page.state().cast, false, "no projection plugin on desktop")
	var cast := FakeCast.new()
	page.preview.plugin = cast
	expect_eq(page.state().cast, true, "headset can share")
	expect_eq((await _ask("POST", "/cast", "", start))[0], 401, "no pairing, no prompt")
	expect_eq(cast.starts, 0, "no permission dialog yet")
	for i in 2:
		var pending := await _ask("POST", "/cast", server.code, start)
		expect_eq(JSON.parse_string(pending[2]).status, "pending", "wait for the user")
	expect_eq(cast.starts, 1, "one system prompt")
	cast.state = "denied"
	var refused := await _ask("POST", "/cast", server.code, frame)
	expect_eq(JSON.parse_string(refused[2]).status, "denied", "no automatic retry on denial")
	await _ask("POST", "/cast", server.code, start)
	cast.state = "live"
	for request in [start, frame, stop]:
		var other := await _ask("POST", "/cast", server.code, request.replace(viewer, "f".repeat(32)))
		expect_eq(JSON.parse_string(other[2]).status, "busy", "another tab cannot inherit access")
	var image := await _ask_bytes("POST", "/cast", server.code, frame)
	expect_eq([image[0], image[1], image[2]], [200, "image/jpeg", cast.castFrame()], "exact JPEG bytes")
	expect_eq(server.last_seen, 0, "preview cannot suppress the research disconnect pause")
	await _ask("POST", "/cast", server.code, stop)
	expect_eq(cast.state, "stopped", "stop releases the projection")
	var after := await _ask("POST", "/cast", server.code, frame)
	expect_eq(JSON.parse_string(after[2]).status, "stopped", "no stale frames")


## What the page does: ask, wait until it is packed, fetch it once.
func _download(kind: String, save := "") -> Array:
	var id: String = JSON.parse_string((await _ask("GET", "/export?kind=%s&save=%s" % [kind, save]))[2]).id
	var state := {}
	while not state.get("ready", false):
		state = JSON.parse_string((await _ask("GET", "/export?id=" + id))[2])
	var answer := await _ask_bytes("GET", "/file?id=" + id)
	expect_eq((await _ask("GET", "/file?id=" + id))[0], 404, "it goes out once")
	return answer


func _zip_path() -> String:
	return "user://test_export_%d.zip" % OS.get_process_id()


func _open_zip(bytes: PackedByteArray) -> ZIPReader:
	FileAccess.open(_zip_path(), FileAccess.WRITE).store_buffer(bytes)
	var zip := ZIPReader.new()
	expect_eq(zip.open(_zip_path()), OK, "it opens")
	return zip


func test_all_data_downloads_as_one_whole_file() -> void:
	await _serve(plan_of(FIND, 1, false, 0.4))
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	await staff("hint")
	await select((App.session.trial.get("_target") as Target).global_position)
	expect(await until(func() -> bool: return App.session.block == null), "a round is played")
	await staff("rename", {id = Profile.id, name = "P07"})
	var recording := Crypto.new().generate_random_bytes(3 * StaffServer.PIECE + 7)   # many pieces, and an odd end
	DirAccess.make_dir_recursive_absolute(Profile.path("trajectory"))
	FileAccess.open(Profile.path("trajectory/a.mcap"), FileAccess.WRITE).store_buffer(recording)
	expect_eq((await _ask("GET", "/export?kind=everything", "9999"))[0], 401, "not without the code")
	var answer := await _download("everything")
	expect_eq([answer[0], answer[1], answer[2].size()], [200, "application/zip", answer[3]], "every byte that was promised")
	var zip := _open_zip(answer[2])
	var raw := "raw/%s/" % Profile.id
	expect(zip.read_file(raw + "trajectory/a.mcap") == recording, "the recording, bit for bit")
	expect(zip.file_exists(raw + "logs/" + Log.file_path.get_file()), "the log")
	expect(zip.read_file("README.md").size() > 1000, "what the columns mean")
	var lines := zip.read_file("rounds.csv").get_string_from_utf8().strip_edges().split("\r\n")
	expect_eq(lines.size(), 2, "one round")
	var columns := lines[0].trim_prefix(char(0xFEFF)).split(",")
	var cells := lines[1].split(",")
	var row := {}
	for i in DataExport.ROUND.size():
		row[columns[i]] = cells[i]
	expect_eq([row.child, row.trial, row.outcome, row.first_try, row.staff_hints], ["P07", "find", "solved", "0", "1"], "the round")
	expect(float(row.eye_distance_m) > 0.2 and float(row.size_deg) > 0.0, "with its size as seen")
	expect(zip.read_file("picks.csv").get_string_from_utf8().contains("P07"), "the pick")
	zip.close()
	DirAccess.remove_absolute(_zip_path())
	expect(await until(func() -> bool: return DirAccess.get_files_at(DataExport.FOLDER).is_empty()), "nothing left on the headset")


func test_head_and_hands_of_one_child_download_as_a_table() -> void:
	for mode: StringName in [&"compact", &"full"]:
		await _serve(plan_of(FIND, 1, false, 0.4))
		App.module(&"Trajectory").clock_usec = func() -> int: return Engine.get_process_frames() * 16667   # game time
		App.module(&"Trajectory").set_mode(mode)
		App.session.run()
		await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
		var id := App.session.trial.condition.round_id
		await wait(1.0)
		var head := App.reality.placement_frame().affine_inverse() * App.head().global_position
		await select((App.session.trial.get("_target") as Target).global_position)
		await until(func() -> bool: return App.session.block == null)
		App.module(&"Trajectory").stop()
		var zip := _open_zip((await _download("movement", Profile.id))[2])
		expect(not Array(zip.get_files()).any(func(name: String) -> bool: return name.begins_with("raw")), "no raw files")
		var rows := zip.read_file("movement.csv").get_string_from_utf8().trim_prefix(char(0xFEFF)).strip_edges().split("\r\n")
		var columns := rows[0].split(",")
		var samples := Array(rows).filter(func(row: String) -> bool: return row.contains(id))   # the other mode's round is there too
		expect(samples.size() > 10, "%s: many samples (%d)" % [mode, samples.size()])
		var cells: PackedStringArray = samples[10].split(",")
		expect_eq(cells.size(), columns.size(), "%s: a cell for every column" % mode)
		expect_eq(cells[3], "find", "%s: which game" % mode)
		expect(Vector3(float(cells[6]), float(cells[7]), float(cells[8])).distance_to(head) < 0.02, "%s: the head, in metres" % mode)
		expect(zip.read_file("rounds.csv").get_string_from_utf8().contains(id), "%s: the same id in the rounds" % mode)
		zip.close()
		DirAccess.remove_absolute(_zip_path())
		await shutdown()


func test_saves_are_renamed_removed_and_brought_back() -> void:
	await _boot()
	var mine := Profile.id
	var other := Profile.new_save("P08")
	await staff("rename", {id = other, name = " P09 "})
	expect_eq(Profile.label(other), "P09", "renamed")
	await staff("rename", {id = other, name = " "})
	expect_eq(Profile.label(other), "P09", "never to nothing")
	await staff("remove", {id = mine})
	expect(mine in Profile.saves(), "the loaded one stays")
	await staff("remove", {id = other})
	expect_eq([Profile.saves(), Profile.removed()], [[mine], [other]], "off the list")
	expect(DataExport.of_this_headset().saves.any(func(save: Dictionary) -> bool: return save.name == "P09"), "but in the data")
	expect(Profile.new_save() != other, "a new child never gets its files")
	await staff("restore", {id = other})
	expect_eq([other in Profile.saves(), Profile.removed()], [true, []], "and back")


func test_changing_player_from_a_plan_keeps_the_old_scene_until_the_switch() -> void:
	await _boot(plan_of(FIND, 1))
	var first := Profile.id
	var old_place: String = page.state().place
	var answer: Dictionary = page.act({do = "new_child", name = "P09"})
	expect_eq([answer.profile, answer.place], [first, old_place], "the immediate response describes one player and scene")
	page.act({do = "new_child", name = "P10"})
	await frames(3)
	expect_eq([Profile.saves().size(), Profile.label()], [2, "P09"], "repeated actions do not queue multiple restarts")
	expect(App.main.intro() != null and App.main.plan == null, "a new child never inherits the last plan")
	expect(MotionTutorial.needed(), "the previous player's lesson stays behind")


func test_off_the_head_play_waits_and_the_page_goes_on() -> void:
	await _boot(plan_of(FIND, 1))
	Events.headset_off.emit()
	expect(get_tree().paused and page.state().off, "nobody wears it: no round runs on alone")
	Events.headset_worn.emit()
	expect(not get_tree().paused and not page.state().off, "back on")


func test_the_address_card_goes_when_the_page_connects() -> void:
	await _serve()
	Events.staff_tools_requested.emit()
	expect(page.card.visible, "the card shows the address and the code")
	expect(not get_tree().paused, "and pauses nothing")
	await _ask("GET", "/state")
	await frames(2)
	expect(not page.card.visible, "it has done its job")
	Events.staff_tools_requested.emit()
	await _ask("GET", "/state")
	await frames(2)
	expect(page.card.visible, "opened again for a second phone, it stays")


func test_a_bookmark_works_until_the_address_changes_and_then_the_headset_shows_the_new_one() -> void:
	await _serve()
	page.tell_staff()
	expect(page.card.visible, "no phone yet: the card comes by itself")
	await _ask("GET", "/state")
	await frames(2)
	page.tell_staff()
	expect(not page.card.visible, "a phone knows this address: nothing to show")
	var later := StaffServer.new()
	later.save_path = server.save_path
	add_child(later)
	expect_eq([later.code, later.reached_at], ["1234", server.address()], "the next start: the same code, and it knows the address")
	later.free()
	DirAccess.remove_absolute(server.save_path)
	server.reached_at = "10.9.9.9:8080"
	page.tell_staff()
	expect(page.card.visible, "another address than last time: shown again")


func test_the_state_follows_the_round() -> void:
	await _boot(plan_of(FIND, 2, false, 0.4))
	expect_eq([page.state().game, page.state().paused], [null, false], "no game yet")
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var game: Dictionary = page.state().game
	expect_eq([game.title, game.round, game.of, game.tries, game.can_hint], [FIND.title, 1, 2, 0, true], "round 1 of 2")
	Events.help_requested.emit()
	expect(page.state().game.asked, "a child who asks for help is seen at once")
	expect_eq((await staff("hint")).game.hints, 2, "one more hint")
	await select((App.session.trial.get("_target") as Target).global_position)
	await until(func() -> bool: return page.state().game.round == 2)
	expect_eq(page.state().game.rounds, [&"helped"] as Array[StringName], "the round, with help")
	await staff("skip")
	expect(await until(func() -> bool: return App.session.block == null), "skipped to the end")
	var before := page.state()
	for late in Facilitator.IN_A_BLOCK:
		await staff(late)
	expect_eq(page.state(), before, "a tap that comes after the last round does nothing")


func test_staff_can_repeat_only_the_current_instruction_without_giving_a_hint() -> void:
	await _serve(plan_of(FIND, 2, false, 0.4))
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	var trial := App.session.trial
	var request := {do = "repeat", round_id = page.state().game.round_id}
	var reports := record(Events.reported)
	var said := record(Events.said)
	expect(not page.state().game.can_repeat, "the first instruction still has the floor")
	page.act(request)
	expect(await until(func() -> bool: return page.state().game.can_repeat), "ready when quiet")
	page.act({do = "repeat"})
	await staff("pause")
	expect(not page.state().game.can_repeat, "paused")
	page.act(request)
	await staff("resume")
	expect(said.is_empty(), "busy, incomplete and paused requests say nothing")
	var response := await _ask("POST", "/do", "1234", JSON.stringify(request))
	expect_eq(response[0], 200, "a phone can repeat")
	expect(not JSON.parse_string(response[2]).game.can_repeat, "another tap cannot talk over it")
	expect_eq(said, [["Find the %s!" % trial.condition.value(&"target")]], "the current target")
	expect(trial.unaided() and not trial.help_asked, "still unaided")
	await select((trial.get("_target") as Target).global_position)
	expect(await until(func() -> bool: return page.state().game.round == 2 and page.state().game.can_repeat), "ready again")
	expect(page.state().game.round_id != request.round_id, "each round has its own id")
	said.clear()
	page.act(request)
	expect(said.is_empty(), "a late tap never speaks in a new round")
	var repeats := reports.filter(func(args: Array) -> bool: return args[0] == &"facilitator" and args[1].get("do") == "repeat")
	expect_eq(repeats.size(), 1, "only the accepted tap is logged")


func test_staff_cannot_repeat_during_a_check_in() -> void:
	await _boot(plan_of(FIND, 1, true))
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	App.module(&"Voice").skip()
	var game: Dictionary = page.state().game
	expect(game.check_in and not game.can_repeat, "no repeat during a check-in")
	var said := record(Events.said)
	page.act({do = "repeat", round_id = game.round_id})
	expect(said.is_empty(), "even a direct request is ignored")


func test_continue_in_the_headset_is_not_an_answer() -> void:
	for def: TrialDef in [FIND, preload("res://trials/motion/motion.tres")]:
		await _boot(plan_of(def, 1))
		App.session.run()
		await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
		await wait(0.6)
		await staff("pause")
		await wait(0.35)
		await select((page.card.find_child("staff_continue", true, false) as Target).global_position)
		await wait(0.5)
		expect(not get_tree().paused, "%s goes on" % def.title)
		expect(App.session.trial.is_running() and App.session.trial.tries == 0, "%s: the press is not a try" % def.title)
		await shutdown()


func test_every_action_is_logged_without_a_name() -> void:
	await _boot()
	var reports := record(Events.reported)
	await staff("up")
	await staff("new_child", {name = "Ben"})
	var logged := reports.filter(func(args: Array) -> bool: return args[0] == &"facilitator")
	expect_eq(logged.map(func(args: Array) -> Dictionary: return args[1]), [{do = "up"}, {do = "new_child"}], "what was done")
	expect(not JSON.stringify(reports).contains("Ben"), "a child's name stays out of the research log")


func test_the_height_is_set_from_the_page() -> void:
	await _boot()
	App.reality.take_seat()
	var before := App.reality.plane_below_eye()
	await staff("up")
	expect(is_equal_approx(App.reality.plane_below_eye(), before - 0.02), "2 cm up")
	expect((await staff("down")).plane.set, "set by hand")
	expect(is_equal_approx(App.reality.plane_below_eye(), before), "and down")
	expect((await staff("align")).plane.aligning, "waiting for a hand on the table")
	input.track(&"left", false)
	input.set_hand(&"right", Transform3D(Basis.IDENTITY, App.head().global_position + Vector3(0.15, -0.55, -0.35)))
	expect(await until(func() -> bool: return not page.state().plane.aligning, 10.0), "found")
	expect(absf(App.reality.plane_below_eye() - 0.55) < 0.03, "at the hand: %.2f m" % App.reality.plane_below_eye())


func test_a_game_starts_from_the_opening_and_changes_in_the_workshop() -> void:
	await _boot(null, &"intro")
	app.autostart = true
	App.main.intro().plan_at_start = false
	App.main.intro().run()
	await until(func() -> bool: return App.main.intro().tools_ready)
	await staff("pause")
	await staff("play", {game = "shelf", level = "size"})
	await staff("play", {game = "odd_color"})
	await staff("play", {game = "real_life", level = "shadow"})
	await staff("jump", {to = "shelf"})
	expect(page.paused() and App.main.intro() != null, "stale game and level requests leave the opening undisturbed")
	await staff("play", {game = "real_life", level = "sandwich"})
	expect(await until(func() -> bool:
		return App.hub != null and App.hub.current != null and App.hub.current.id() == &"real_life", 60.0), "straight to Everyday Objects")
	expect(await until(func() -> bool: return App.session.block != null, 60.0), "it plays")
	expect_eq(App.hub.current.played_level.id, &"sandwich", "at the level asked for")
	expect(not App.hub.play(&"real_life", &"odd_color_1") and not App.hub.play(&"shelf", &"shadow"),
		"neither a retired game nor an unlisted level can replace the running game")
	expect_eq(page.state().game.level, App.hub.current.played_level.title, "and the page says which")
	await staff("stop")
	expect(await until(func() -> bool: return App.hub.state == &"hub" and App.hub.current == null, 60.0), "stopped: back at the workshop")
	expect_eq(page.state().game, null, "no game")
	await staff("play", {game = "butterflies"})
	expect(await until(func() -> bool:
		return App.hub.current != null and App.hub.current.id() == &"butterflies", 60.0), "another one, sealed or not")
