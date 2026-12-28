extends TestCase
## The dots results on the staff page (modules/results/results_view.gd).

const MotionTrial := preload("res://trials/motion/motion_trial.gd")
const RANDOM := preload("res://trials/motion/motion.tres")
const LOGS := "user://test_results/"

var view: ResultsView


## Writes [param visits] (file name -> rounds) as logs and reads them; the last one is this visit.
func _read(visits: Dictionary) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(LOGS)
	for file in DirAccess.get_files_at(LOGS):
		DirAccess.remove_absolute(LOGS + file)
	for visit: String in visits:
		var log_file := FileAccess.open(LOGS + visit + ".jsonl", FileAccess.WRITE)
		for line: Dictionary in visits[visit]:
			log_file.store_line(JSON.stringify(line))
	if view == null:
		view = ResultsView.new()
		add_child(view)
	return view.about(LOGS, LOGS + String(visits.keys().back()) + ".jsonl")


func _group(about: Dictionary, id: String) -> Dictionary:
	return about.groups.filter(func(group: Dictionary) -> bool: return group.id == id)[0]


func test_it_opens_on_the_latest_rounds_group_and_draws_this_visit_or_all() -> void:
	expect_eq(_read({"1": []}).open, "play", "play, with nothing logged")
	var about := _read({"1": [_round(1, 0.9)], "2": [_round(1, 0.9), _round(2, 0.5)]})
	expect_eq([about.open, _group(about, "play").rounds, _group(about, "dev").rounds], ["play", 3, 0], "three play rounds")
	view.show_graph({kind = "outcomes", group = "play", scope = "visit"})
	expect_eq([view.graph().kind, view.graph().rounds.size(), view.graph().context], [&"outcomes", 2, "Play (this visit)"], "this visit")
	view.show_graph({kind = "timing", group = "play", scope = "all"})
	expect_eq([view.graph().kind, view.graph().rounds.size(), view.graph().context], [&"timing", 3, "Play (all visits)"], "all visits")
	view.show_graph({kind = "outcomes", group = "dev", scope = "all"})
	expect(view.graph().rounds.is_empty(), "another group is never pooled in")


func test_a_dev_round_shows_only_under_dev() -> void:
	await boot(plan_of(RANDOM, 2, false, 0.4, null, {&"direction": 1.0}))
	App.session.run()
	await until(func() -> bool: return App.session.trial != null and App.session.trial.is_running())
	await wait(0.5)
	App.session.skip_block()
	await frames(2)
	view = App.module(&"Facilitator").get("_results")
	var about := view.about()
	expect_eq([about.open, _group(about, "dev").rounds, _group(about, "play").rounds], ["dev", 1, 0],
		"the test's dev round, from this visit's log, is not counted as play")
	view.show_graph({kind = "outcomes", group = "dev", scope = "visit"})
	expect_eq(view.graph().rounds.size(), 1, "and it is what the graph draws")


func test_switching_profiles_drops_the_drawn_and_cached_rounds() -> void:
	await boot()
	view = App.module(&"Facilitator").get("_results")
	Log.write(_round(1, 0.9))
	view.about()
	var query := {kind = "outcomes", group = "play", scope = "all"}
	view.show_graph(query)
	expect_eq(view.graph().rounds.size(), 1, "the first child's graph is on screen")
	var next := Profile.new_save()
	Profile.switch(next)
	await frames(2)
	expect_eq(Profile.id, next, "the second save is active")
	expect(view.graph().rounds.is_empty(), "the displayed rounds are gone")
	view.show_graph(query)
	expect(view.graph().rounds.is_empty(), "even a graph request before the next results query sees no old data")


## Hub review, Nov 17: graph 3 waits for two coherence levels (Steady Flow is always 90 %).
func test_the_coherence_graph_waits_for_two_coherence_levels() -> void:
	expect(not _group(_read({"1": [_round(1, 0.9), _round(2, 0.9), _round(3, 0.92)]}), "play").coherence, "one level (90 %)")
	var play := _group(_read({"1": [_round(1, 0.9), _round(2, 0.5)]}), "play")
	expect(play.coherence, "two levels")
	expect_eq(play.tasks, ["Spell wall"], "and the tasks to choose from")


## Hub review, Nov 17: rounds in the dimmed room (Scene 9) are their own group.
func test_dimmed_rounds_never_pool_with_undimmed() -> void:
	var rounds := MotionResults.rounds_in([_round(1, 0.9), _round(2, 0.9, 0.6), _round(3, 0.9, 0.6)])
	expect_eq(rounds.map(func(r: Dictionary) -> String: return r.group), ["play", "play_dim", "play_dim"], "dimmed apart")
	expect_eq(MotionResults.groups_in(rounds), ["play", "play_dim", "pinned", "dev", "older"] as Array[String],
		"the dimmed group is offered only when it has rounds")
	expect_eq(MotionResults.group_title("play_dim"), "Play, dimmed room", "its title")
	expect_eq(MotionResults.in_group(rounds, "play").size(), 1, "play shows only the undimmed round")


func test_wait_for_light_and_immediate_throws_have_separate_graphs_across_visits() -> void:
	var old := _round(1, 0.9, 0.6)
	old.data.log_version = 4
	var now := _round(1, 0.5, 0.6)
	now.data.attempts[0].look_seconds = 0.75
	now.data.attempts[0].answer_seconds = 0.25
	var about := _read({"1": [old], "2": [now]})
	expect_eq(about.open, "play_dim", "latest visit uses the new rule")
	expect(not _group(about, "play_dim").coherence, "the older coherence level stays out")
	expect_eq(_group(about, "play_v4_dim").title, "Play, wait for light, dimmed room", "labelled separately")
	view.show_graph({kind = "timing", group = "play_dim", scope = "all"})
	expect_eq(MotionResults.median_first_throw(view.graph().rounds), {median_s = 0.75, n = 1}, "from dot onset")
	view.show_graph({kind = "timing", group = "play_v4_dim", scope = "all"})
	expect_eq(MotionResults.median_first_throw(view.graph().rounds), {median_s = 2.0, n = 1}, "old timing still available")


static func _round(serial: int, coherence: float, dim := 0.0) -> Dictionary:
	return {type = "trial_end", success = true, data = {trial = "motion_demo", round = serial, log_version = MotionTrial.LOG_VERSION,
		session_mode = "play", level_pinned = false, level_source = "fixed", round_serial = serial, heading = "left",
		coherence_start = coherence, view_dim = dim,
		attempts = [{correct = true, coherence_shown = coherence, help = 0, look_seconds = 2.0}], first_attempt_correct = true}}
