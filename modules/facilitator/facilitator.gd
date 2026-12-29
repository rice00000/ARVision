class_name Facilitator
extends Module
## The staff page: one web page the headset itself serves ([StaffServer], page.html). Any phone, tablet or
## laptop on the same Wi-Fi opens it. Nobody needs it: a child alone gets through everything without it.
##
## [method state] is what is happening now, [method more] what the page folds away, and [method act] the only
## things the page can do ([member _actions]). Everything done is reported as "facilitator".
##
## In the headset there is only a card ([StaffCard]) with the page's address and code: at the start while no phone
## has connected at that address, on the left-hand menu pinch (desktop: M) and on Menu → Staff tools. While staff
## hold play paused it says so and offers Continue, so a phone that dies never leaves a child stuck.

## The filters a child's look can start from.
@export var views: Array[View] = []
## Starting points for a child's whole look (core/vision.gd).
@export var vision_presets: Array[VisionPreset] = []

## Look values the page steps through: View field -> [step, lowest, highest].
const FILTER_STEPS := {
	&"contrast": [0.2, 0.4, 3.0],
	&"brightness": [10.0, -50.0, 50.0],
	&"saturation": [0.25, 0.0, 2.0],
	&"dim": [0.1, 0.0, 0.9],
	&"focus_radius": [0.05, 0.0, 0.6],
}
const NAME_LENGTH := 20
const NUDGE := 0.02
## Seconds "Set from hands" waits for hands on the table.
const ALIGN_WAIT := 20.0
## Seconds after the last Easier / Harder before the round starts again on the new step, so several taps are one.
const STEP_SETTLES := 1.0
const LAST_ROUNDS := 10
## These need a round, which may have ended since the page last looked.
const IN_A_BLOCK: Array[StringName] = [&"repeat", &"hint", &"easier", &"harder", &"stay", &"adapt", &"skip"]
const TRAJECTORY_MODES: Array[StringName] = [&"off", &"compact", &"full"]
const CREDITS := "Study desk: wood by Rob Tuytel (Poly Haven), CC0."

## Packed data nobody fetched is thrown away after this long.
const UNCLAIMED_USEC := 600_000_000

var server := StaffServer.new()
var preview := preload("res://modules/facilitator/staff_cast.gd").new()
var card := StaffCard.new()
var research := preload("res://modules/research/research_run.gd").new()

var _results := ResultsView.new()
var _games: Array[Dictionary] = []
var _play_ladders: Array[Ladder] = []
## The rounds since the game began, newest last: &"right", &"helped" or &"wrong".
var _rounds: Array[StringName] = []
## What staff fixed about the ball (BallSettings), for this child until another one plays.
var _ball := BallSettings.defaults()
var _child_name := ""
var _reached := false
var _hands: FlatHands
## Data being packed for the page, by id, and those that are ready.
var _exports: Dictionary[String, DataExport] = {}
var _packed: Array[String] = []
var _align_left := 0.0
var _step_left := 0.0
var _actions: Dictionary[StringName, Callable] = {
	&"pause": _pause.bind(true), &"resume": _pause.bind(false),
	&"align": _align, &"up": _nudge.bind(NUDGE), &"down": _nudge.bind(-NUDGE), &"face": _face,
	&"repeat": _repeat_instruction, &"hint": _hint,
	&"easier": _harder.bind(-1), &"harder": _harder.bind(1), &"stay": _stay.bind(true),
	&"adapt": _stay.bind(false), &"skip": _skip, &"stop": _stop, &"play": _play, &"opening": _go.bind(&"opening"),
	&"hub": _go.bind(&"hub"),
	&"language": _language, &"preset": _preset, &"filter": _filter, &"look": _look, &"look_reset": Vision.reset,
	&"child": _child, &"new_child": _new_child, &"rename": _rename, &"remove": _remove, &"restore": _restore,
	&"same_child": _same_child, &"shared": _shared, &"pet": _pet,
	&"goodbye": _goodbye, &"check_in": _check_in,
	&"ladder": _ladder, &"ladder_stay": _ladder_stay, &"ball": _set_ball,
	&"trajectory": _trajectory, &"mode": _mode, &"jump": _jump, &"zones": _zones,
	&"cup_setup": _cup_setup, &"end": _end,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(card)
	add_child(research)
	add_child(_results)
	add_child(server)
	server.answer = _answer
	card.continue_pressed.connect(_pause.bind(false))
	for game in FirstVisit.games():
		add_child(game)
		_games.append({id = game.id(), title = Impression.title_for(game.id()), task = game.task(), levels = game.levels()})
		for level in game.task().play_levels():   # Includes the World menu's Mixed Flow.
			var ladder := level.ladder()
			if ladder and ladder not in _play_ladders:
				_play_ladders.append(ladder)
		game.free()
	_play_ladders.sort_custom(func(a: Ladder, b: Ladder) -> bool: return a.label < b.label)
	Events.button.connect(func(hand: StringName, action: StringName, pressed: bool) -> void:
		if hand == &"left" and action == &"menu_pressed" and pressed:
			research.pause("staff_card")
			card.toggle(server.address(), server.code))
	Events.staff_tools_requested.connect(func() -> void: card.open(server.address(), server.code))
	Events.block_started.connect(func(index: int, _info: Dictionary) -> void:
		if index == 0:
			_rounds.clear())
	Events.profile_closing.connect(func() -> void:
		_child_name = ""
		_rounds.clear()
		_hands = null
		_free_ball())
	Events.trial_ended.connect(_on_round)
	Events.scene_changing.connect(func() -> void: _step_left = 0.0)
	if not PlayMode.testing_now():
		for left in DirAccess.get_files_at(DataExport.FOLDER):   # packed but never fetched
			DirAccess.remove_absolute(DataExport.FOLDER.path_join(left))
		server.start()
		tell_staff()


## Shows where the page is when staff cannot know: no phone has connected yet, or the address is a new one.
func tell_staff() -> void:
	var at := server.address()
	if at and at != server.reached_at:
		card.open(at, server.code)


func _exit_tree() -> void:
	preview.stop()
	_free_ball()
	App.hold_pause(&"facilitator", false)


func _process(delta: float) -> void:
	if server.connected() != _reached:
		_reached = not _reached
		if _reached:
			card.shut_address()   # opened by hand later, it stays: another phone may need the code
		else:
			research.pause("disconnected")
	if _hands:
		_align_left -= delta
		if _hands.watch(delta, true):
			App.reality.align_plane(_hands.top.y)
			Events.say(FlatHands.FOUND)
			_hands = null
		elif _align_left <= 0.0:
			_hands = null
	if _step_left > 0.0 and not get_tree().paused:
		_step_left -= delta
		if _step_left <= 0.0:
			_play_new_step()


func paused() -> bool:
	return App.pause_reasons().has(&"facilitator")


# -- what the page shows ---------------------------------------------------------------------------------------

func _answer(route: String, asked: Dictionary) -> Variant:
	match route:
		"GET /state":
			return state()
		"GET /more":
			return more()
		"GET /results":
			return _results.about()
		"GET /graph":
			return await _results.picture(asked)
		"GET /export":
			return _export(asked)
		"GET /file":
			return _file(asked)
		"POST /cast":
			return preview.handle(asked)
		"POST /do":
			return act(asked)
	return null


## Starts packing the data, or says how far it is: {kind, save} (no save: all) -> {id}, {id} -> {id, progress, ready}.
func _export(asked: Dictionary) -> Variant:
	if not asked.has("id"):
		var export := DataExport.of_this_headset(StringName(str(asked.get("save", ""))))
		export.kind = StringName(str(asked.get("kind", "")))
		for old: String in _packed.filter(func(packed: String) -> bool: return Time.get_ticks_usec() - int(packed) > UNCLAIMED_USEC):
			_packed.erase(old)
			_exports.erase(old)
			DirAccess.remove_absolute("%s/%s.zip" % [DataExport.FOLDER, old])
		var id := str(Time.get_ticks_usec())
		export.path = "%s/%s.zip" % [DataExport.FOLDER, id]
		Events.report(&"facilitator", {do = "export", kind = export.kind})
		_exports[id] = export
		_pack(export, id)
		return {id = id}
	if not _exports.has(asked.id):
		return null
	return {progress = _exports[asked.id].progress, ready = asked.id in _packed}


## Beside play, on a thread of its own. One that failed (no room left) is gone, and the page says so.
func _pack(export: DataExport, id: String) -> void:
	var worker := Thread.new()
	worker.start(export.pack, Thread.PRIORITY_LOW)
	while worker.is_alive():
		await get_tree().process_frame
	var error: Error = worker.wait_to_finish()
	if error == OK:
		_packed.append(id)
	else:
		push_error("[Export] %s: %s" % [error_string(error), export.path])
		_exports.erase(id)
		DirAccess.remove_absolute(export.path)


## The packed file, once: the server deletes it after sending.
func _file(asked: Dictionary) -> FileAccess:
	var id := str(asked.get("id", ""))
	if id not in _packed:
		return null
	_packed.erase(id)
	var path := _exports[id].path
	_exports.erase(id)
	return FileAccess.open(path, FileAccess.READ)


## What is happening now. Asked for all the time, so nothing here reads a file.
func state() -> Dictionary:
	var hub := App.hub
	if _child_name.is_empty():
		_child_name = Profile.label()
	var handover := App.module(&"Handover") as Handover
	return {child = _child_name, place = _place(), done = hub != null and hub.state == &"closed",
		profile = Profile.id, save_failed = Save.failed() or Profile.index_failed() or Profile.open_failed,
		read_only = Save.read_only(), cast = preview.plugin != null,
		asking = handover != null and handover.asking, can_end = hub != null and hub.state in [&"hub", &"pet", &"game"],
		paused = paused(), away = App.pause_reasons().has(&"headset"),
		off = App.pause_reasons().has(&"off_head"),
		plane = {seated = App.reality.fixed_plane, cm = roundi(App.reality.plane_below_eye() * 100.0),
			set = App.reality.height_set, aligning = _hands != null},
		game = _game(), research = research.state()}


## Where the child is, in words.
func _place() -> String:
	var hub := App.hub
	if hub:
		return {&"closing": "Saying goodbye", &"closed": "Finished", &"check_in": "Check-in"}.get(hub.state, "Workshop")
	var intro := App.main.intro()
	if intro:
		return "Finding the seat" if intro.setting_up() else "Opening"
	return Main.SCENES[App.main.current_scene].title


## The game being played, or null.
func _game() -> Variant:
	var session := App.session
	var activity: Summonable = App.hub.current if App.hub else null
	if activity == null and session.block == null:
		return null
	var level := activity.played_level if activity else null
	var game := {title = Impression.title_for(activity.id()) if activity else session.block.trial.title,
		level = level.title if level else "", rounds = _rounds, playing = session.block != null}
	if session.block == null:
		return game   # Turn to fit, or a game's first or last words
	game.merge({blocks = session.plan.blocks.size(), block = session.block_index + 1,
		of = session.block.rounds, check_in = session.block.probe})
	if session.on_ladder():
		var ladder := session.block.ladder
		var step := Ladders.step(ladder)
		game.merge({step = step, steps = ladder.steps.size(), about = "%s, %s" % [ladder.steps[step - 1].label,
			ladder.steps[step - 1].help_label()], held = Ladders.held(ladder)})
	else:
		game.merge({step = roundi(session.level() * 10.0), steps = 10, about = "set by hand" if not is_nan(session.pinned)
			else "adapting", held = not is_nan(session.pinned)})
	if session.block.trial.id == BallSettings.TRIAL and not session.block.probe:
		game.ball = _ball
		if session.block.off_step():
			game.about = "Size or speed set by staff. The step waits."
	var trial := session.trial
	if trial and trial.condition:
		game.merge({round = trial.condition.round_index + 1, seconds = int(trial.seconds()), tries = trial.tries,
			round_id = trial.condition.round_id, can_repeat = trial.can_repeat(),
			hints = trial.hint_level, asked = trial.help_asked and trial.is_running(), can_hint = trial.can_hint()})
	return game


func _on_round(_skill: StringName, success: bool, data: Dictionary) -> void:
	_rounds.append(&"wrong" if not success else (&"right" if data.first_try else &"helped"))
	if _rounds.size() > LAST_ROUNDS:
		_rounds.pop_front()


## Everything the page folds away.
func more() -> Dictionary:
	var intro := App.main.intro()
	var trajectory := App.module(&"Trajectory")
	var check_ins := App.module(&"CheckIns") as CheckIns
	var companion := App.module(&"Companion") as Companion
	return {games = _games.map(_game_card), research_games = research.games, ball = BallSettings.options(),
		look = _look_card(), children = _children(), removed = _cards(Profile.removed()), shared = Profile.shared(),
		pet = {on = companion.on} if companion else null,
		ladders = _play_ladders.map(_ladder_card), skills = _skills(check_ins),
		check_in = {asked = check_ins.asked()} if check_ins else null,
		trajectory = {mode = trajectory.mode, modes = TRAJECTORY_MODES, status = trajectory.status_text()} if trajectory else null,
		developer = {mode = PlayMode.name(), jumps = _titles(Entry.PARTS) if intro and intro.tools_ready else [],
			zones = intro != null and intro.zones_available()},
		credits = CREDITS}


func _game_card(game: Dictionary) -> Dictionary:
	var progress := App.main.progress
	var next: TaskLevel = progress.next(game.task, game.levels)
	return {id = game.id, title = game.title, next = (next if next else game.levels.back()).id,
		levels = game.levels.map(func(level: TaskLevel) -> Dictionary:
			return {id = level.id, title = level.title, done = progress.is_done(game.task, level)})}


func _titles(from: Dictionary) -> Array:
	return from.keys().map(func(id: Variant) -> Dictionary: return {id = id, title = from[id]})


func _look_card() -> Dictionary:
	var view := Vision.view
	var spot := "off" if view.focus_radius <= 0.0 else "%d cm" % roundi(view.focus_radius * 100.0)
	return {languages = _titles(BakedSpeech.languages()), language = Vision.language, presets = vision_presets.map(func(preset: VisionPreset) -> String: return preset.label), preset = Vision.preset,
		filters = views.map(func(filter: View) -> String: return filter.title), filter = view.title,
		values = [["contrast", "Contrast", "%.1f" % view.contrast], ["brightness", "Brightness", "%+d" % roundi(view.brightness)],
			["saturation", "Colour", "%.2f" % view.saturation], ["dim", "Dim", "%.1f" % view.dim], ["focus_radius", "Spotlight", spot],
			["size", "Size of things", "x%.2f" % Vision.size_scale], ["help", "Wait before help", "x%.2f" % Vision.help_scale],
			["time", "Time limits", "x%.1f" % Vision.time_scale]],
		own_view = App.reality.view.title if App.session.block != null and not Vision.is_childs(App.reality.view) else ""}


func _children() -> Array:
	var saves := _cards(Profile.saves())
	saves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.now or (not b.now and a.played > b.played))
	return saves


func _cards(saves: Array[StringName]) -> Array:
	return saves.map(func(save: StringName) -> Dictionary:
		return {id = save, name = Profile.label(save), played = Profile.played(save), now = save == Profile.id})


func _ladder_card(ladder: Ladder) -> Dictionary:
	return {id = ladder.id, title = ladder.label, step = Ladders.step(ladder), steps = ladder.steps.size(),
		held = Ladders.held(ladder), rounds = Ladders.rounds(ladder)}


## This child's session-plan skills and check-in scores, first and now: [what, level, scores].
func _skills(check_ins: CheckIns) -> Array:
	var rows := []
	var skills: Array[StringName] = Profile.skills()
	if check_ins:
		for skill in check_ins.skills():
			if not skill in skills:
				skills.append(skill)
	for skill in skills:
		var scores: Array[Dictionary] = check_ins.results(skill) if check_ins else ([] as Array[Dictionary])
		var change := ""
		if not scores.is_empty():
			change = "check-in %d/%d" % [scores[0].right, scores[0].rounds]
			if scores.size() > 1:
				change += ", now %d/%d" % [scores.back().right, scores.back().rounds]
		rows.append([CheckIns.skill_name(skill), "level %.2f" % Profile.level(skill) if skill in Profile.skills() else "", change])
	return rows


# -- what the page can do -----------------------------------------------------------------------------------------

## Does what [param asked] names ({"do": "pause", ...}) and returns the state after it, or null for something
## the page cannot do.
func act(asked: Dictionary) -> Variant:
	var what := StringName(str(asked.get("do", "")))
	if what == &"research":
		if not App.main.switching and not Profile.switching:
			research.act(asked)
			if research.active():
				_hands = null
				_pause(false)
				card.shut_address()
		return state()
	if research.active():
		return state()   # A stale ordinary tab cannot switch saves or move the child's ladder.
	if not _actions.has(what):
		return null
	if not App.main.switching and not Profile.switching and (App.session.block or what not in IN_A_BLOCK):
		# A phone can still be showing the previous round, even on a restart at the same step.
		if what == &"repeat":
			var trial := App.session.trial
			if not trial or not trial.condition or str(asked.get("round_id", "")) != trial.condition.round_id or not trial.can_repeat():
				return state()
		var details := asked.duplicate()
		details.erase("name")   # a child's name stays out of the research log
		Events.report(&"facilitator", details)
		var action := _actions[what]
		if action.get_argument_count() == 0:
			action.call()
		else:
			action.call(asked)
	return state()


func _pause(on: bool) -> void:
	if on:
		card.pause()
	else:
		card.carry_on()
	App.hold_pause(&"facilitator", on)


func _align() -> void:
	_hands = FlatHands.new()
	_align_left = ALIGN_WAIT
	Events.say(FlatHands.ASK)


func _nudge(by: float) -> void:
	App.reality.nudge_plane(by)


func _face() -> void:
	App.reality.sit_again()


func _repeat_instruction() -> void:
	App.session.trial.repeat_instruction()


func _hint() -> void:
	if App.session.trial and App.session.trial.can_hint():
		App.session.trial.escalate()


func _harder(by: int) -> void:
	if App.session.on_ladder():
		Ladders.move(App.session.block.ladder, by)
		_step_left = STEP_SETTLES
	else:
		App.session.nudge(0.1 * by)


## The running round starts again if staff moved the child to another step meanwhile.
func _play_new_step() -> void:
	var session := App.session
	if session.trial and session.on_ladder() and session.trial.condition.step != Ladders.step(session.block.ladder):
		session.restart_round()


## Keeps the child on this step, or lets them climb and fall with their rounds again.
func _stay(on: bool) -> void:
	var session := App.session
	if session.block.ladder and is_nan(session.pinned):
		Ladders.hold(session.block.ladder, on)
	elif on:
		session.nudge(0.0)
	else:
		session.unpin()


func _skip() -> void:
	App.session.skip_block()


func _stop() -> void:
	_pause(false)
	if App.hub:
		App.hub.stop_game()
	elif App.session.block:
		App.session.stop()


## Starts a game at a level (none: the one that comes next for this child), from anywhere.
func _play(asked: Dictionary) -> void:
	var game := StringName(str(asked.get("game", "")))
	var level := StringName(str(asked.get("level", "")))
	# A stale page must not start an unlisted level from a shared task.
	if not _games.any(func(card: Dictionary) -> bool:
		return card.id == game and (level == &"" or card.levels.has(card.task.level_by_id(level)))):
		return
	_pause(false)
	if game == &"turn_to_fit" and not TurnToFitGame.has_setup():
		App.main.change_scene(&"turn_to_fit")
	elif App.hub == null or not App.hub.play(game, level):
		FirstVisit.start_level = level
		Entry.go_to(game)


func _go(place: StringName) -> void:
	_pause(false)
	Entry.redo_next = place == &"opening"
	Entry.go_to(place)


func _language(asked: Dictionary) -> void:
	var to := str(asked.get("to"))
	if BakedSpeech.languages().has(to):
		Vision.set_language(to)


func _preset(asked: Dictionary) -> void:
	for preset in vision_presets:
		if preset.label == asked.get("to"):
			Vision.use_preset(preset)


func _filter(asked: Dictionary) -> void:
	for filter in views:
		if filter.title == asked.get("to"):
			Vision.set_view(filter)


## One step of a look value: {field, by = 1 or -1}.
func _look(asked: Dictionary) -> void:
	var field := StringName(str(asked.get("field", "")))
	var by := signf(float(asked.get("by", 1)))
	match field:
		&"size":
			Vision.set_size_scale(Vision.size_scale + 0.25 * by)
		&"help":
			Vision.set_help_scale(Vision.help_scale + 0.25 * by)
		&"time":
			Vision.set_time_scale(Vision.time_scale + 0.5 * by)
		_:
			var view: View = Vision.view.duplicate()
			var limits: Array = FILTER_STEPS[field]
			view.set(field, clampf(snappedf(view.get(field) + limits[0] * by, 0.01), limits[1], limits[2]))
			view.title = "Custom"
			Vision.set_view(view)


func _child(asked: Dictionary) -> void:
	var save := StringName(str(asked.get("id", "")))
	if save in Profile.saves() and save != Profile.id:
		_pause(false)
		Profile.switch(save, true)


func _new_child(asked: Dictionary) -> void:
	Events.report(&"fresh_start", {from = String(Profile.id)})
	_pause(false)
	Profile.start_new(str(asked.get("name", "")).strip_edges().left(NAME_LENGTH))


func _rename(asked: Dictionary) -> void:
	var save := StringName(str(asked.get("id", "")))
	var title := str(asked.get("name", "")).strip_edges().left(NAME_LENGTH)
	if save in Profile.saves() and title:
		Profile.rename(save, title)
		_child_name = ""


## Off the list; its files stay for the export, and it can come back.
func _remove(asked: Dictionary) -> void:
	var save := StringName(str(asked.get("id", "")))
	if save in Profile.saves() and save != Profile.id:
		Profile.remove(save)


func _restore(asked: Dictionary) -> void:
	var save := StringName(str(asked.get("id", "")))
	if save in Profile.removed():
		Profile.restore(save)


## Staff answer for the child: this is the one named on the page.
func _same_child() -> void:
	(App.module(&"Handover") as Handover).answer(true)


## Whether the headset asks who is playing.
func _shared() -> void:
	Profile.set_shared(not Profile.shared())


## The pet, for this child: on or off (a study arm without it). A page that still shows the last child changes nothing.
func _pet(asked: Dictionary) -> void:
	if StringName(str(asked.get("id", ""))) == Profile.id:
		(App.module(&"Companion") as Companion).turn(asked.get("on") == true)


## Time is up: the game stops and the workshop says goodbye.
func _goodbye() -> void:
	_pause(false)
	if App.hub:
		App.hub.say_goodbye()


## Any game's difficulty, before it is played too: {id, by}.
func _ladder(asked: Dictionary) -> void:
	for ladder: Ladder in _play_ladders:
		if ladder.id == StringName(str(asked.get("id", ""))):
			Ladders.move(ladder, int(signf(float(asked.get("by", 1)))))
			_step_left = STEP_SETTLES


func _ladder_stay(asked: Dictionary) -> void:
	for ladder: Ladder in _play_ladders:
		if ladder.id == StringName(str(asked.get("id", ""))):
			Ladders.hold(ladder, bool(asked.get("on", true)))


## The ball from the next round on: {"set": {"size": "16", "colour": "red"}}. Without "set", as the game has it.
func _set_ball(asked: Dictionary) -> void:
	var chosen := BallSettings.changed(_ball if asked.has("set") else BallSettings.defaults(), asked.get("set", {}))
	if chosen:
		_ball = chosen
		Session.staff_pins[BallSettings.TRIAL] = BallSettings.pins(chosen)


func _free_ball() -> void:
	_ball = BallSettings.defaults()
	Session.staff_pins.erase(BallSettings.TRIAL)


func _check_in() -> void:
	(App.module(&"CheckIns") as CheckIns).ask()


func _trajectory(asked: Dictionary) -> void:
	var mode := StringName(str(asked.get("to", "")))
	if mode in TRAJECTORY_MODES:
		App.module(&"Trajectory").set_mode(mode)


func _mode() -> void:
	PlayMode.toggle("staff page")


func _jump(asked: Dictionary) -> void:
	var part := StringName(str(asked.get("to", "")))
	if part not in Entry.PARTS and part not in Entry.HUB_JUMPS and part != &"all":
		return
	_pause(false)
	Events.intro_jump_requested.emit(part)


func _zones() -> void:
	Events.intro_zones_requested.emit()


func _cup_setup() -> void:
	_pause(false)
	App.main.change_scene(&"turn_to_fit")


func _end() -> void:
	Events.report(&"session_ended", {by = "staff_page"})
	if Save.write():
		get_tree().quit()
