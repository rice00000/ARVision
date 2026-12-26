extends TestCase
## The workshop and the opening, with everything a child, a headset and staff can do coming at any moment and in any
## order: whatever happened, a child who taps and pinches what is in sight is soon playing. `--seed=7` plays another order.

const ROUNDS := 12
const IN_THE_WORKSHOP: Array[String] = ["finish", "finish", "tap", "tap", "bubble", "bubble", "pause", "resume", "play",
	"stop", "pet", "off", "swap", "swap", "not_mine", "not_mine", "gear", "goodbye", "hub", "raise", "lose"]
const IN_THE_OPENING: Array[String] = ["wait", "wait", "pause", "resume", "off", "swap", "raise", "lose", "pet", "hint",
	"skip", "stop", "goodbye", "opening", "hub", "play", "new_child", "not_mine"]

var did: Array[String] = []
var _rng := RandomNumberGenerator.new()


func test_nothing_leaves_a_child_in_the_workshop_stuck() -> void:
	await _begin()
	(App.module(&"Companion") as Companion).load_state({pet = &"pet_cat"} if _rng.randf() < 0.7 else {})
	HubMemory.get_or_make().played.assign([[], [&"real_life"], [&"real_life", &"shelf", &"dots"]][_rng.randi() % 3])
	var entry: Entry = app.intro()
	entry.plan_at_start = false
	entry.run()
	while not (entry.tools_ready and entry.zones_available()):
		await frames(1)
	entry.call(&"_to_workshop", true)
	for i in ROUNDS:
		if not await _plays():
			break
		for k in _rng.randi_range(1, 4):
			await _something(IN_THE_WORKSHOP)
			await wait(_rng.randf_range(0.0, 4.0) * (1.0 if _rng.randf() < 0.6 else 0.1))
	PlayMode.reset_for_tests()
	Engine.time_scale = 1.0


func test_nothing_leaves_a_child_in_the_opening_stuck() -> void:
	await _begin()
	var entry: Entry = app.intro()
	entry.skip_setup = false
	entry.simulate_child = true
	entry.run()
	for i in 3:
		for k in _rng.randi_range(2, 6):
			await wait(_rng.randf_range(0.0, 25.0))
			await _something(IN_THE_OPENING)
		if not await _plays():
			break
		await staff("opening")
	PlayMode.reset_for_tests()
	Engine.time_scale = 1.0


func _begin() -> void:
	_rng.seed = 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			_rng.seed = int(arg.trim_prefix("--seed="))
	Engine.time_scale = 4.0
	await boot(null, &"intro")
	PlayMode.set_dev(false, "tests")   # as the child has it
	SetupMemory.path = ""
	PlayMode.testing = false   # every opening from now on plays as on the headset, with no grown-up's Start screen
	app.autostart = true
	(App.module(&"Handover") as Handover).enabled = true


func _something(things: Array[String]) -> void:
	var hub := App.hub
	var here := is_instance_valid(hub) and hub.is_inside_tree()
	var happened := things[_rng.randi() % things.size()]
	did.append(happened)
	match happened:
		"wait":
			pass
		"not_mine":
			(App.module(&"Handover") as Handover).answer(false)
		"finish":
			if App.session.trial != null and App.session.trial.is_running():
				App.session.trial.finish(true)
		"tap":
			if here:
				_pinch_at(hub.cauldron_menu.target)
		"bubble":
			if here:
				var seen: Array = hub.ring.impressions.filter(func(i: Impression) -> bool: return is_instance_valid(i) and i.is_visible_in_tree()).map(func(i: Impression) -> Target: return i.target)
				seen.append_array([hub.stop_bubble, hub.resume_bubble].filter(is_instance_valid).map(func(b: Impression) -> Target: return b.target))
				if not seen.is_empty():
					_pinch_at(seen[_rng.randi() % seen.size()])
		"play":
			var game: StringName = [&"real_life", &"shelf", &"dots", &"butterflies", &"stir"][_rng.randi() % 5]
			did[-1] += " " + game
			await staff("play", {game = game})
		"off", "swap":
			Events.headset_off.emit()
			await wait(_rng.randf_range(0.0, 3.0))
			if happened == "swap":
				App.module(&"Handover")._off_at -= Handover.AWAY
			Events.headset_worn.emit()
		"gear":
			if here and hub.carry.enabled:
				hub.carry.simulate(0.2)
		"raise":
			await raise_hand()
		"lose":
			input.track(&"right", false)
			await wait(0.5)
			input.track(&"right", true)
		"pet":
			await staff("pet", {id = Profile.id, on = not (App.module(&"Companion") as Companion).on})
		_:
			await staff(happened)


## A child, and an adult beside them, do the one thing there is to do until a game plays: within five minutes.
func _plays() -> bool:
	for i in 600:
		await wait(0.5)
		Engine.time_scale = 4.0   # a jump sets its own
		if not App.main.switching and App.main.intro() != null:
			App.main.intro().simulate_child = true   # goes through the opening by themselves
		var handover := App.module(&"Handover") as Handover
		var hub := App.hub
		if handover.asking:
			await staff("same_child")
		elif get_tree().paused:
			if is_instance_valid(hub) and hub.resume_bubble != null:
				_pinch_at(hub.resume_bubble.target)
			else:
				await staff("resume")
		elif not is_instance_valid(hub) or not hub.is_inside_tree() or App.main.switching:
			continue
		elif App.session.trial != null and App.session.trial.is_running():
			return true
		elif app.find_child("MotionTutorial", true, false) != null:
			var lesson := app.find_child("MotionTutorial", true, false) as MotionTutorial
			lesson.ball.thrown.emit(&"right", lesson._way(maxi(lesson.heading, 0)))
		elif hub.state == &"closed" or (hub.state == &"hub" and not hub.ring.opened and not hub.ring.turning):
			_pinch_at(hub.cauldron_menu.target)
		elif hub.state == &"restarting" and hub.carry.enabled and not hub.carry.has_been_picked_up():
			hub.carry.simulate(0.2)
		elif hub.state == &"hub" and hub.ring.opened and not hub.ring.turning:
			_pinch_at(hub.ring.leader().target)
	expect(false, "stuck after %s: %s" % [did.slice(-9), _where()])
	return false


func _pinch_at(target: Target) -> void:
	Events.selected.emit(&"right", target, Vector3.ZERO, Vector3.FORWARD)


func _where() -> Dictionary:
	var hub := App.hub
	return {scene = App.main.current_scene, switching = App.main.switching, paused = get_tree().paused, session = App.session.running,
		hub = hub.state if is_instance_valid(hub) else &"none",
		current = hub.current.id() if is_instance_valid(hub) and hub.current != null else &"",
		menu = [hub.ring.opened, hub.ring.turning, hub.ring.visible, hub.ring.impressions.size()] if is_instance_valid(hub) else [],
		gear = [hub.carry.enabled, hub.carry.has_been_picked_up()] if is_instance_valid(hub) else []}
