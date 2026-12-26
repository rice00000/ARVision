class_name TrialDef
extends Resource
## One kind of measured round: the scene that runs it, the skill it trains, its
## difficulty axes, how help arrives and how the staircase moves. Lives next to
## its scene as trials/<kind>/<id>.tres; the file name is the trial id.

@export var title := ""
## Root extends [Trial]. One instance runs every round of a block.
@export var scene: PackedScene
## Staircase this trial moves. Trials training the same thing share one.
@export var skill: StringName = &""
@export var axes: Array[TrialAxis] = []
## Modules the trial cannot run without (node names under Main/Modules, e.g.
## &"Detector"). The session skips the block when one is unplugged.
@export var requires: Array[StringName] = []
## Free notes: which axis is driven and why, what is measured.
@export_multiline var notes := ""

@export_group("Staircase")
## For session plans; games climb a [Ladder] instead.
## Successes in a row before it gets harder (2-up / 1-down ~ 71% correct).
@export var up_after := 2
@export var step := 0.1

@export_group("Help")
## Seconds without progress before the next hint. -1 = only when asked. A ladder's step has its own wait
## ([member LadderStep.help_after]).
@export var hint_after := 8.0
## Added to [member hint_after] each round, so help fades as the child improves.
@export var hint_fade := 1.0
## Highest hint level this trial offers (see [method Trial._hint]).
@export var max_hint := 2
## Seconds before an unsolved round ends as a failure. 0 = never.
@export var time_limit := 0.0

var id: StringName:
	get:
		return StringName(resource_path.get_file().get_basename())


## The settings for one round at [param level]: the driven axis follows it. [param pins] fixes axes by name;
## axes tagged [member TrialAxis.scaled_by] grow with the child's Vision.
func condition(level: float, round_index: int, probe: bool, pins: Dictionary = {}) -> TrialCondition:
	return _condition(level, hint_after + hint_fade * round_index if hint_after >= 0.0 else hint_after, {},
		round_index, probe, pins)


## The settings for one round on [param step] (from 1) of [param ladder]: its values, over this trial's easy ones.
func step_condition(ladder: Ladder, step: int, round_index: int, probe: bool, pins: Dictionary = {}) -> TrialCondition:
	var here := ladder.steps[step - 1]
	var round_condition := _condition(0.0, here.help_after, here.values, round_index, probe, pins)
	round_condition.level = float(step - 1) / (ladder.steps.size() - 1)
	round_condition.ladder = ladder.id
	round_condition.step = step
	round_condition.steps = ladder.steps.size()
	return round_condition


func _condition(level: float, help_after: float, values: Dictionary, round_index: int, probe: bool, pins: Dictionary) -> TrialCondition:
	var round_condition := TrialCondition.new()
	round_condition.trial = id
	round_condition.skill = skill
	round_condition.level = level
	round_condition.help_after = help_after
	round_condition.round_index = round_index
	round_condition.probe = probe
	round_condition.size_scale = Vision.size_scale
	for axis in axes:
		var scale := Vision.scale(axis.scaled_by)
		if pins.has(axis.name):
			round_condition.set_value(axis.name, pins[axis.name])
		elif values.has(axis.name):
			round_condition.set_value(axis.name, axis.grown(values[axis.name], scale))
		else:
			round_condition.set_value(axis.name, axis.scaled(level, scale))
	return round_condition
