extends TestCase
## Scene 1. The opening calls HelloFx for the bubbles and the ticking cog.
## Individual effects have their own tests in tests/fx/hello_fx_test.gd.


func test_in_the_opening_the_rattle_ticks_the_cog_and_the_pop_lets_bubbles_out() -> void:
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	app.autostart = true
	var entry: Entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false
	entry.run()
	await until(func() -> bool: return entry.tools_ready and entry.get("_cog") != null, 20.0)
	var cog: Node3D = entry.get("_cog")
	var before := cog.rotation.y
	entry.jump_to(&"hello")
	expect(await until(func() -> bool: return absf(cog.rotation.y - before) > deg_to_rad(3.0), 10.0), "the cog ticks with the rattle")
	expect(await until(func() -> bool: return entry.find_child("pop_burst", true, false) != null, 10.0), "bubbles when Onion pops up")
	var burst := entry.find_child("pop_burst", true, false)
	expect(burst.is_in_group(&"entry_transient"), "a jump clears them")


func test_the_pop_bubbles_are_not_hidden_inside_onion() -> void:
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	app.autostart = true
	var entry: Entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false
	entry.run()
	await until(func() -> bool: return entry.tools_ready, 20.0)
	entry.jump_to(&"hello")
	expect(await until(func() -> bool: return entry.find_child("pop_burst", true, false) != null, 10.0), "the pop")
	await wait(0.35)
	var burst := entry.find_child("pop_burst", true, false) as Node3D
	var onion := (entry.get("_orb") as Node3D).global_position
	var clear := 0
	for bubble: Node3D in burst.get_children():
		var flat := Vector2(bubble.global_position.x - onion.x, bubble.global_position.z - onion.z).length()
		if flat > 0.05 or bubble.global_position.y > onion.y + 0.05:
			clear += 1
	expect(clear >= PopBurst.COUNT - 1, "the bubbles are out beside or above Onion (%d of %d clear)" % [clear, PopBurst.COUNT])


func test_hello_has_no_nearly_ready_and_one_second_of_quiet() -> void:
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	app.autostart = true
	var entry: Entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false
	entry.run()
	await until(func() -> bool: return entry.tools_ready, 20.0)
	var said := record(Events.said)
	var sounds: Sounds = entry.get("_sounds")
	entry.jump_to(&"all")
	await until(func() -> bool: return bool(entry.get("_part_running")), 10.0)
	var start := Engine.get_process_frames()
	await until(func() -> bool: return sounds.played.has(&"pre_rattle"), 10.0)
	var quiet := (Engine.get_process_frames() - start) / 60.0
	expect(quiet > 0.8 and quiet < 1.4, "about 1 s of quiet before the rattle (%.2f s)" % quiet)
	expect(await until(func() -> bool: return said.any(func(a: Array) -> bool: return a[0] == "I'm Onion, by the way."), 30.0), "Onion introduces itself")
	expect(said.any(func(a: Array) -> bool: return a[0] == "Nearly ready."), "\"Nearly ready.\" is back (story chat, Nov 18)")


## Visual pass (Megan, Nov 18): the floating ☰ Menu leaves the child's view from the opening on.
func test_the_floating_menu_is_hidden_in_the_opening() -> void:
	Engine.time_scale = 1.0
	await boot(null, &"intro")
	app.autostart = true
	var entry: Entry = app.get_node(^"Intro/Entry")
	entry.plan_at_start = false
	entry.run()
	await until(func() -> bool: return entry.tools_ready, 20.0)
	entry.jump_to(&"hello")
	await wait(2.0)
	var home := App.module(&"Home")
	expect(home != null and home.get("hide_entry") == true, "the opening hides the floating Menu")
	var button: Node3D = home.get("_entry")
	expect(button != null and not button.visible, "no ☰ Menu in view during Hello")
