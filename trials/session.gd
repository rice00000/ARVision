class_name Session
extends Node
## Runs a [SessionPlan] block by block, round by round.
##
## A game plays each round on the child's step of its [Ladder]. A session plan's block has no ladder: its level
## is the facilitator's pin, the block's fixed difficulty or the child's staircase. After each scored, non-probe
## round the child moves on that ladder or staircase. A round counts as right only when
## it was solved on the first try without help: trials allow retries, so a
## solved round alone says little. Each block shows the real world through its
## [View]. The facilitator steers it through the public methods.
##
## With a plan (Main's, or from the command line) it runs that plan and
## offers to play it again. Without one, the World chooses tasks and plays each
## with [method play].
##
##   godot --path . -- --plan=res://content/sessions/demo.tres

## Said before the last round of a level with more than two rounds and a pause between them.
const LAST_ROUND := "Last one!"

## Axes staff fixed for ordinary play, by trial id, from the next round on. The staff page sets them for one child.
static var staff_pins: Dictionary[StringName, Dictionary] = {}

@export var plan: SessionPlan
## How the real world looks in blocks without their own [member Block.view]:
## the child's own filter (Vision).
var base_view: View:
	get:
		return Vision.view

var block_index := -1
## The block in progress, or null.
var block: Block
## Its trial scene, or null between blocks.
var trial: Trial
## Level pinned for the rest of this play (session plans, dev controls); NAN = not pinned.
var pinned := NAN
var running := false
## False after any skipped, failed, abandoned or probe round.
var won := false

var _skip := false
## The running round starts again, on the child's step as it is now.
var _again := false
## The whole plan ends after this block (the child chose Stop).
var _stop := false
var _dots: RoundDots


func _ready() -> void:
	App.session = self


## Plays [member plan], then offers to play it again.
func run() -> void:
	await play(plan)
	if won:
		Events.level_won.emit(StringName(plan.resource_path.get_file().get_basename()), 1)
	_offer_replay()


## Plays [param session_plan] once. The caller can show its own instructions and progress.
func play(session_plan: SessionPlan, announce_plan := true, show_round_dots := true) -> void:
	plan = session_plan
	pinned = NAN
	running = true
	won = not plan.blocks.is_empty() and not plan.is_endless()
	block_index = -1
	_skip = false
	_again = false
	_stop = false
	if announce_plan:
		await Events.say(plan.greeting, self)
	if not App.reality.is_settled:
		await App.reality.settled # toys placed before the table is known land on the lap
	for index in plan.blocks.size():
		if _stop:
			break
		block_index = index
		block = plan.blocks[index]
		await _run_block(announce_plan, show_round_dots)
	block = null
	running = false
	if announce_plan:
		await Events.say(plan.farewell, self)
	Events.session_finished.emit()


## A "Play again" ball in reach in front of the child; pressed, the plan runs again.
func _offer_replay() -> void:
	var button := ReplayButton.new()
	App.stage.add_child(button)
	button.global_position = App.reality.in_front(0.4, 0.15).origin
	Events.play(&"appear", button.global_position)
	Events.say("To play again, point at the yellow ball and pinch.")
	await button.pressed
	button.queue_free()
	Events.report(&"replay")
	run()


## The level the next round runs at: pinned, else the block's own.
func level() -> float:
	return block.level() if is_nan(pinned) else pinned


## Whether this block plays on the child's ladder.
func on_ladder() -> bool:
	return block.ladder != null and block.fixed_step == 0 and is_nan(pinned)


## Whether scored rounds move the child: on a ladder or the staircase, not a check-in, not pinned.
func adapts() -> bool:
	return not block.probe and block.fixed_step == 0 and is_nan(pinned) and (block.ladder != null or block.difficulty < 0.0)


## How a scored round moves the child: &"right" solved first time without
## help; &"neutral" solved first time with only the help that came by itself
## after a wait (a slow child is not pushed down for being slow); else &"wrong".
## Help the step shows from the start is not in [param hints].
func outcome(success: bool, tries: int, hints: int, asked: bool) -> StringName:
	if not success or tries > 0 or asked:
		return &"wrong"
	return &"right" if hints == 0 else &"neutral"


## Pins the level [param delta] away from now, for the rest of the session.
func nudge(delta: float) -> void:
	pin(level() + delta)


## Uses a fixed level from the next round until this play ends.
func pin(at_level: float, details: Dictionary = {}) -> void:
	pinned = clampf(at_level, 0.0, 1.0)
	Events.report(&"level_pinned", details.merged({level = pinned}, true))


## Back to the staircase.
func unpin() -> void:
	pinned = NAN
	Events.report(&"level_unpinned")


## The child chose Stop: the running round is dropped and the rest of this play
## (every block left) ends; nothing is finished or rewarded.
func stop() -> void:
	_stop = true
	Events.report(&"stopped", {block = block_index})
	skip_block()


## Drops the running round unscored and plays it again on the child's step as it is now: staff just moved them.
func restart_round() -> void:
	if trial and trial.is_running():
		_again = true
		trial.abandon(&"restarted")


## Ends the current block now; its running round is dropped unscored.
func skip_block() -> void:
	won = false
	_skip = true
	if trial:
		trial.abandon(&"stopped" if _stop else &"skipped")


func _run_block(announce_plan: bool, show_round_dots: bool) -> void:
	var def := block.trial
	var missing := def.requires.filter(func(module_name: StringName) -> bool: return App.module(module_name) == null)
	if not missing.is_empty():
		won = false
		Events.report(&"block_skipped", {trial = def.id, missing = missing})
		return
	App.reality.apply_view(block.view if block.view else base_view)
	Events.block_started.emit(block_index, {trial = def.id, rounds = block.rounds, probe = block.probe,
		vision = Vision.to_log()})
	trial = def.scene.instantiate()
	trial.def = def
	trial.grab = not block.ray
	trial.tutorial_intro = block.intro
	trial.use_progress = block.fixed_step == 0
	App.stage.add_child(trial)
	if show_round_dots and block.rounds > 1:
		var show_steps := def.id == &"motion_demo" and block.ladder != null and not block.probe
		_dots = RoundDots.new(block.rounds, block.ladder.steps.size() if show_steps else 0)
		App.stage.add_child(_dots)
		_dots.place(App.reality.in_front(0.85, -0.36))
	if announce_plan and block.probe:
		await Events.say(block.intro, self)
	var round_index := 0
	var solved := 0
	var scored := 0
	while not _skip and (block.rounds < 0 or round_index < block.rounds):
		var condition := block.condition(round_index, pinned)
		var off_step := block.off_step()   # staff can free the ball again before this round ends
		condition.view = App.reality.view.to_log()
		trial.begin(condition)
		if _dots:
			_dots.show_round(round_index, condition.step, condition.size_scale)
		var result: Array = await trial.ended
		if _again:
			_again = false
			continue
		scored += int(result[1])
		solved += int(result[0] and result[1])
		if block.ladder == null: # a game is finished when half its rounds are solved (below)
			won = won and result[0] and result[1] and not block.probe
		var moved := on_ladder() and condition.step != Ladders.step(block.ladder)   # by staff, during this round
		if result[1] and adapts() and not moved and not off_step and (result[0] or trial.too_hard()):
			_adapt(result[0])
		if _dots:
			_dots.finish_round(round_index, result[0] and result[1])
		round_index += 1
		var delay := block.pause_between
		if round_index == block.rounds and block.pause_after >= 0.0:
			delay = block.pause_after
		# Levels that flow round to round with no pause (the swarm) keep flowing: the dots show it.
		if show_round_dots and not _skip and block.rounds > 2 and round_index == block.rounds - 1 and block.pause_between > 0.0:
			await _say_last_round()
		if not _skip and delay > 0.0:
			await get_tree().create_timer(delay, false).timeout
	if block.ladder and (block.probe or _skip or scored == 0 or solved * 2 < scored):
		won = false
	if _dots:
		_dots.queue_free()
		_dots = null
	trial.queue_free()
	trial = null
	_skip = false


## Moves the child after the round just scored, on the block's ladder or the skill's staircase.
func _adapt(success: bool) -> void:
	var how := outcome(success, trial.tries, trial.needed_hints(), trial.help_asked)
	if how == &"right" and trial.maybe_luck():
		how = &"neutral"
	var first_try := success and trial.unaided()
	if block.ladder:
		var before := Ladders.step(block.ladder)
		var after := Ladders.climb(block.ladder, how)
		Events.report(&"step", {ladder = block.ladder.id, first_try = first_try, outcome = how, before = before,
			after = after, steps = block.ladder.steps.size(), held = Ladders.held(block.ladder)})
		return
	var def := block.trial
	var before := Profile.level(def.skill)
	var after := before if how == &"neutral" else Profile.adapt(def.skill, how == &"right", def.up_after, def.step)
	Events.report(&"level", {skill = def.skill, first_try = first_try, outcome = how, before = before, step = def.step,
		after = after})


## "Last one!" between the last two rounds, once what the guide is saying ends
## (never cutting off the round's own praise).
func _say_last_round() -> void:
	var voice := App.module(&"Voice")
	var waited := 0.0
	while voice != null and not voice.speaking().is_empty() and waited < 4.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	await Events.say(LAST_ROUND, self)
