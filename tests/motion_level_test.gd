extends TestCase
## The spell wall shows the current difficulty separately from the nine rounds.

const WALL := preload("res://trials/motion/motion_demo.tres")
const STEADY := preload("res://content/ladders/global_motion.steady_flow.tres")
const MIXED := preload("res://content/ladders/global_motion.mixed_flow.tres")


func _play(ladder: Ladder, probe := false, first_visit := false) -> RoundDots:
	var plan := plan_of(WALL, 9, probe)
	plan.blocks[0].ladder = ladder
	await boot(plan)
	if first_visit:
		MotionTutorial.forget()
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	return App.stage.get_node(^"RoundDots")


func test_the_meter_shows_the_step_even_when_coherence_does_not_change() -> void:
	Ladders.move(STEADY, 2)
	var row := await _play(STEADY)
	var meter: Node3D = row.get_node(^"Difficulty")
	var number: Label3D = meter.get_node(^"Step")
	var cloud_share: float = App.session.trial.condition.value(&"coherence")
	expect_eq(number.text, "3/7", "starts on this child's step")
	var fourth: MeshInstance3D = row._bars[3]
	var short_mark := fourth.scale.y
	var normal := meter.scale.x
	Vision.set_size_scale(2.0)
	Ladders.move(STEADY, 1)
	App.session.restart_round()
	await frames(2)
	expect_eq(App.session.trial.condition.value(&"coherence"), cloud_share, "steps three and four share a coherence")
	expect_eq(number.text, "4/7", "changing step updates the same round")
	expect(fourth.scale.y > short_mark and meter.scale.x > normal, "a new bar rises and the profile enlarges the display")
	expect_eq(row.solved(), 0, "no extra round was won")
	App.session.trial.escalate()
	expect_eq(number.text, "4/7", "help changes the dots without changing the level")
	App.session.pin(0.5)
	App.session.restart_round()
	await frames(2)
	expect(row.visible and not meter.visible, "a pinned coherence has no ladder step")


func test_teaching_and_check_ins_do_not_show_a_difficulty() -> void:
	var row := await _play(MIXED, false, true)
	expect_eq((row.get_node(^"Difficulty/Step") as Label3D).text, "1/8", "uses this ladder's length")
	expect(not row.visible, "practice has no round or difficulty")
	(App.session.trial.get_node(^"MotionTutorial") as MotionTutorial).stop()
	expect(row.visible, "the round resumes")
	await shutdown()
	row = await _play(STEADY, true)
	expect(not row.has_node(^"Difficulty"), "no cue during a probe")
	await shutdown()
	row = await _play(null)
	expect(not row.has_node(^"Difficulty"), "no invented steps for a session plan")


func test_dev_readout_separates_this_round_from_the_next_pin() -> void:
	Ladders.move(STEADY, 2)
	await _play(STEADY)
	var controls := EntryMotionDev.new(App.session.block)
	add_child(controls)
	controls.pin(50.0)
	var text := controls._readout.text
	expect(text.contains("80.0%") and text.contains("35.0 mm"), "the current dots")
	expect(text.contains("Next 50.0% (pinned)"), "the pin only applies next round")
	App.session.trial.escalate()
	controls._refresh()
	expect(controls._readout.text.contains("100.0%") and controls._readout.text.contains("(help)"), "help is visible to staff")


func test_the_largest_meter_stays_above_the_dots_and_in_view() -> void:
	Vision.set_size_scale(2.0)
	var row := await _play(STEADY)
	var meter: MeshInstance3D = row.get_node(^"Difficulty")
	var condition := App.session.trial.condition
	var outer := MotionCloud.half_size(condition) + Vector3.ONE * (MotionCloud.MARGIN + float(condition.value(&"dot_radius")))
	var cloud_top := outer.y / (MotionCloud.distance(condition) - outer.z)
	var seat := App.reality.placement_frame().affine_inverse()
	var bottom := seat * row.to_global(Vector3.DOWN * 0.025)
	var top := seat * meter.to_global(Vector3.UP * (meter.mesh as QuadMesh).size.y * 0.5)
	expect(bottom.y / -bottom.z > cloud_top, "both rows clear even the nearest large dots")
	expect(top.y / -top.z < tan(deg_to_rad(75.0 / 2.0)), "the top fits the desktop camera")
