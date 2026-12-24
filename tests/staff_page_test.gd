extends TestCase
## The staff page: what it shows and can do (modules/facilitator/facilitator.gd), over a real connection too
## (staff_server.gd). A child never needs it.

const FIND := preload("res://trials/find/find.tres")

var page: Facilitator
var server: StaffServer


func _boot(plan: SessionPlan = null, scene := &"find_object") -> void:
	await boot(plan, scene)
	page = App.module(&"Facilitator")


## The page's server on a free port, only for this computer.
func _serve() -> void:
	await _boot()
	server = page.server
	server.save_path = "user://test_staff_page_%d.cfg" % OS.get_process_id()   # never this computer's own code
	server.code = "1234"
	expect_eq(server.start(0, "127.0.0.1"), OK, "the server starts")


## One request, like a browser's: [status, content type, body].
func _ask(method: String, route: String, code := "1234", body := "") -> Array:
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
		bytes.slice(split).get_string_from_utf8()]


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
	expect_eq(JSON.parse_string(answer[2]).games.size(), 7, "every game")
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


func test_the_address_card_goes_when_the_page_connects() -> void:
	await _serve()
	Events.staff_tools_requested.emit()
	expect(page.card.visible, "the card shows the address and the code")
	expect(not get_tree().paused, "and pauses nothing")
	await _ask("GET", "/state")
	await frames(2)
	expect(not page.card.visible, "it has done its job")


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
	await staff("play", {game = "shelf", level = "size"})
	expect(await until(func() -> bool:
		return App.hub != null and App.hub.current != null and App.hub.current.id() == &"shelf", 60.0), "straight to the shelf game")
	expect(await until(func() -> bool: return App.session.block != null, 60.0), "it plays")
	expect_eq(App.hub.current.played_level.id, &"size", "at the level asked for")
	expect_eq(page.state().game.level, App.hub.current.played_level.title, "and the page says which")
	await staff("stop")
	expect(await until(func() -> bool: return App.hub.state == &"hub" and App.hub.current == null, 60.0), "stopped: back at the workshop")
	expect_eq(page.state().game, null, "no game")
	await staff("play", {game = "butterflies"})
	expect(await until(func() -> bool:
		return App.hub.current != null and App.hub.current.id() == &"butterflies", 60.0), "another one, sealed or not")
