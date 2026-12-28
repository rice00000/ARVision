extends TestCase
## Profile.adapt: the 2-up / 1-down staircase, its bounds and its file. Levels
## compare as two-decimal strings: steps of 0.1 do not add up exactly.

const SKILL := &"test_skill"


func _run(results: Array, up_after := 2, step := 0.1) -> Array:
	var levels := []
	for success: bool in results:
		levels.append("%.2f" % Profile.adapt(SKILL, success, up_after, step))
	return levels


func test_two_right_in_a_row_step_up_one_miss_steps_down() -> void:
	expect_eq(Profile.level(SKILL), Profile.START_LEVEL, "starts at START_LEVEL")
	expect_eq(_run([true, true, true, false, true, true, false, false]),
		["0.30", "0.40", "0.40", "0.30", "0.30", "0.40", "0.30", "0.20"], "2-up / 1-down")


func test_a_miss_resets_the_streak() -> void:
	expect_eq(_run([true, false, true, true]), ["0.30", "0.20", "0.20", "0.30"], "a success before a miss does not count")


func test_the_level_stays_within_0_and_1() -> void:
	expect_eq(_run([false, false, false, false, false]), ["0.20", "0.10", "0.00", "0.00", "0.00"], "floor at 0")
	var climb := []
	for i in 30:
		climb.append(true)
	expect_eq(_run(climb).back(), "1.00", "ceiling at 1")
	expect_eq(_run([true, true]).back(), "1.00", "stays at 1")


func test_up_after_and_step_come_from_the_def() -> void:
	expect_eq(_run([true, true, true, true, true, true], 3, 0.05), ["0.30", "0.30", "0.35", "0.35", "0.35", "0.40"], "3-up, 0.05")


func test_skills_move_separately() -> void:
	Profile.adapt(&"a", true, 1, 0.1)
	Profile.adapt(&"b", false, 1, 0.1)
	expect(is_equal_approx(Profile.level(&"a"), 0.4), "a went up")
	expect(is_equal_approx(Profile.level(&"b"), 0.2), "b went down")


func test_progress_is_saved_and_wiped() -> void:
	Profile.adapt(SKILL, false, 2, 0.1)
	Profile.adapt(SKILL, true, 2, 0.1)
	Save.write()
	var saved: Dictionary = JSON.to_native(JSON.parse_string(FileAccess.get_file_as_string(Profile.path("save.json"))))
	expect(is_equal_approx(saved.nodes.levels.levels[SKILL], 0.2), "level on disk")
	expect_eq(saved.nodes.levels.streaks[SKILL], 1, "streak on disk, so a relaunch carries on mid-streak")
	Save.reload()
	expect(is_equal_approx(Profile.level(SKILL), 0.2), "read back")
	Profile.wipe()
	expect(not DirAccess.dir_exists_absolute(Profile.path()), "folder gone")
	expect_eq(Profile.level(SKILL), Profile.START_LEVEL, "levels forgotten")


func test_each_save_keeps_its_own_progress_and_switching_starts_a_fresh_game() -> void:
	await boot()
	var first := Profile.id
	App.main.progress.done = {&"tidy_shelf": [&"shadow"]}
	Profile.adapt(SKILL, false, 2, 0.1)
	var second := Profile.new_save("Ben")
	expect_eq(Profile.saves(), [first, second], "listed, oldest first")
	expect_eq([Profile.label(second), Profile.label(Profile.new_save())], ["Ben", "Save 2"], "named, else numbered")
	var world := App.world
	Profile.switch(second)
	await frames(2)
	expect_eq(Profile.id, second, "playing the new save")
	expect(App.world != world and is_instance_valid(App.world), "a fresh world")
	expect_eq([App.main.progress.done, Profile.level(SKILL)], [{}, Profile.START_LEVEL], "starts from nothing")
	App.main.progress.done = {&"break_wall": [&"mixed_flow"]}
	Profile.switch(first)
	await frames(2)
	expect_eq([App.main.progress.done, Profile.level(SKILL)], [{&"tidy_shelf": [&"shadow"]}, 0.2], "the first save as it was left")
	Profile.switch(second)
	await frames(2)
	expect_eq(App.main.progress.done, {&"break_wall": [&"mixed_flow"]}, "the second save was written when it was left")
	Profile.switch(first)
	await frames(2)


func test_tutorials_follow_the_player_across_switches_and_a_wipe() -> void:
	await boot()
	var first := Profile.id
	var second := Profile.new_save()
	var memory := HubMemory.get_or_make()
	memory.first_time(&"opening")
	MotionTutorial.mark_taught()
	Profile.switch(second)
	await frames(2)
	expect(MotionTutorial.needed() and not memory.been_here(), "a new child gets both lessons")
	MotionTutorial.mark_taught()
	Profile.switch(first)
	await frames(2)
	expect(not MotionTutorial.needed() and memory.been_here(), "teaching another player never resets the first")
	Profile.switch(second)
	await frames(2)
	expect(not MotionTutorial.needed() and not memory.been_here(), "learning to throw alone never skips the opening")
	Profile.wipe()
	expect(MotionTutorial.needed() and not memory.been_here(), "a wiped profile starts fresh even with the same id")


func test_a_queued_write_does_not_recreate_a_wiped_save() -> void:
	Profile.adapt(SKILL, true, 1, 0.1)
	Profile.wipe()
	await frames(2)
	expect(not DirAccess.dir_exists_absolute(Profile.path()), "the previous frame cannot write after a wipe")


func test_focus_out_flushes_an_unfinished_frame() -> void:
	Profile.adapt(SKILL, true, 1, 0.1)
	Save.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	Save.reload()
	expect(is_equal_approx(Profile.level(SKILL), 0.4), "the pending change made it to disk before focus was lost")


func _put_text(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_bad_progress_recovers_the_last_commit_and_ignores_a_partial_write() -> void:
	await boot()
	HubMemory.get_or_make().mark_played(&"shelf")
	MotionTutorial.mark_taught()
	var path := Profile.path(Save.FILE)
	var previous := FileAccess.get_file_as_string(path)
	Profile.adapt(SKILL, true, 1, 0.1)
	Save.write()
	var committed := FileAccess.get_file_as_string(path)
	_put_text(path + ".tmp", previous)
	_put_text(path, "{")
	Save.reload()
	expect_eq(FileAccess.get_file_as_string(path), committed, "the latest committed backup restores the main file")
	expect(not MotionTutorial.needed() and HubMemory.get_or_make().been_here(), "both lessons survive")
	expect(is_equal_approx(Profile.level(SKILL), 0.4), "the uncommitted temporary file was not loaded")
	DirAccess.remove_absolute(path)
	Save.reload()
	expect_eq(FileAccess.get_file_as_string(path), committed, "missing main file recovers too")
	_put_text(path, JSON.stringify(JSON.from_native({version = Save.VERSION, nodes = {"hub": 1}})))
	Save.reload()
	expect_eq(FileAccess.get_file_as_string(path), committed, "a malformed node never reaches load_state")
	var invalid: Dictionary = JSON.to_native(JSON.parse_string(committed))
	invalid.nodes.ladders.places[&"broken"] = {step = 1}
	_put_text(path, JSON.stringify(JSON.from_native(invalid)))
	Save.reload()
	expect_eq(FileAccess.get_file_as_string(path), committed, "incomplete ladder data is recovered before starting a game")


func test_two_unreadable_copies_are_never_overwritten_by_auto_save() -> void:
	await boot()
	var other := Profile.new_save()
	var path := Profile.path(Save.FILE)
	_put_text(path, "broken")
	_put_text(path + ".bak", "also broken")
	Save.reload()
	Profile.adapt(SKILL, false, 1, 0.1)
	await frames(2)
	expect(Save.failed(), "unreadable progress is reported")
	expect_eq(FileAccess.get_file_as_string(path), "broken", "original kept")
	expect_eq(FileAccess.get_file_as_string(path + ".bak"), "also broken", "backup kept")
	expect(App.module(&"Facilitator").state().read_only, "staff know that the startup save is unusable")
	Profile.switch(other)
	await frames(2)
	expect(Profile.id == other and not Save.failed(), "a damaged startup save cannot lock out other children")
	expect_eq(FileAccess.get_file_as_string(path), "broken", "switching away preserves the unreadable file")


func test_failed_writes_hold_the_active_player_until_a_retry_succeeds() -> void:
	await boot()
	var first := Profile.id
	var other := Profile.new_save()
	var path := Profile.path(Save.FILE)
	Save.write()
	var previous := FileAccess.get_file_as_string(path)
	Profile.adapt(SKILL, true, 1, 0.1)
	expect_eq(DirAccess.make_dir_absolute(path + ".tmp"), OK, "block temporary save")
	Profile.switch(other)
	await frames(2)
	expect_eq(Profile.id, first, "keep the unsaved game in memory")
	expect_eq(FileAccess.get_file_as_string(path), previous, "the last commit is safe")
	expect(App.module(&"Facilitator").state().save_failed, "staff see the error")
	DirAccess.remove_absolute(path + ".tmp")
	Profile.switch(other)
	await frames(2)
	expect_eq(Profile.id, other, "retry can switch")
	expect(not App.module(&"Facilitator").state().save_failed, "error cleared")
	Profile.switch(first)
	await frames(2)
	expect(is_equal_approx(Profile.level(SKILL), 0.4), "retry wrote the pending progress")


func test_a_damaged_target_never_replaces_the_active_player() -> void:
	await boot()
	var first := Profile.id
	var other := Profile.new_save()
	var path := Profile.ROOT + String(other) + "/" + Save.FILE
	_put_text(path, "broken")
	Profile.switch(other)
	await frames(2)
	expect(Profile.id == first and Profile.open_failed, "stay on the working save")
	expect_eq(FileAccess.get_file_as_string(path), "broken", "target left intact")


func test_the_index_publishes_only_successful_edits_and_recovers_names() -> void:
	await boot()
	var first := Profile.id
	var other := Profile.new_save("P08")
	var path := Profile._index_path()
	expect_eq(DirAccess.make_dir_absolute(path + ".tmp"), OK, "block temporary index")
	Profile.rename(other, "P09")
	expect_eq(Profile.label(other), "P08", "failed rename rolled back")
	expect_eq(Profile.new_save("P10"), &"", "no phantom new save")
	Profile.switch(other)
	await frames(2)
	expect(Profile.id == first and Profile.index_failed(), "a failed index commit cancels the switch")
	DirAccess.remove_absolute(path + ".tmp")
	Profile.switch(other)
	await frames(2)
	var committed := FileAccess.get_file_as_string(path)
	_put_text(path, "[profiles]\nsaves=42\n")
	Profile._book = null
	expect_eq(Profile.saves(), [first, other], "player list restored")
	expect_eq(Profile.label(other), "P08", "name restored")
	expect_eq(Profile._index().get_value("profiles", "current"), String(other), "last selected profile restored")
	expect_eq(FileAccess.get_file_as_string(path), committed, "repaired index")


func test_new_save_skips_folders_missing_from_the_index() -> void:
	var orphan := Profile._unused_id()
	var folder := Profile.ROOT + String(orphan)
	DirAccess.make_dir_absolute(folder)
	expect(Profile.new_save() != orphan, "no child inherits an unlisted folder")
	expect(DirAccess.dir_exists_absolute(folder), "old folder is preserved")
	DirAccess.remove_absolute(folder)


func test_switch_during_a_fade_finishes_once_and_captures_the_last_change() -> void:
	await boot()
	var next := Profile.new_save()
	var first := Profile.id
	var closed := record(Events.profile_closing)
	App.main.change_scene(&"global_motion")
	Profile.switch(next)
	Profile.switch(next)
	Profile.adapt(SKILL, true, 1, 0.1)
	expect(await until(func() -> bool: return Profile.id == next), "the request survives a scene fade")
	expect_eq(closed.size(), 1, "one handover")
	expect_eq(Profile.level(SKILL), Profile.START_LEVEL, "the second child starts fresh")
	Profile.switch(first)
	await frames(2)
	expect(is_equal_approx(Profile.level(SKILL), 0.4), "the last change stayed with the first child")
