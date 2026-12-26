extends TestCase
## The headset's smoothness in the log (modules/frame_rate).


func test_a_minute_of_frames_is_one_line_with_the_late_ones() -> void:
	await boot()
	var module: Node = App.module(&"FrameRate")
	expect(not module.is_processing(), "nothing to log without a headset")
	var reports := record(Events.reported)
	for i in 4319:   # 60 s at 72 Hz
		module.count(0.004, 1.0 / 72.0, 72.0)
	expect(reports.is_empty(), "not yet")
	module.count(0.004, 0.05, 72.0)
	expect_eq(reports.size(), 1, "one line")
	expect_eq(reports[0][0], &"frame_rate", "named")
	expect_eq([reports[0][1].slowest_ms, reports[0][1].late], [50.0, 0.0002], "the late frame is in it")
