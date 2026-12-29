class_name Block
extends Resource
## A run of rounds of one trial, under one view of the real world.

@export var trial: TrialDef
## -1 repeats until the player or facilitator ends the block.
@export var rounds := 5
## Unscored check-in: no help, the staircase does not move. Run the same probe
## before and after training for a pre / post comparison.
@export var probe := false
## A game: every round plays on the child's own step of this ladder, and moves them on it.
## Empty = a session plan's block, at [member difficulty] or on the skill's staircase.
@export var ladder: Ladder
## A private, one-based step for this play only. Zero uses the child's adaptive ladder.
## Runtime only. Assign on a copy, never on the shared level resource.
var fixed_step := 0
## Without a ladder: the level for every round, 0-1. Negative = the child's staircase level.
@export_range(-1.0, 1.0) var difficulty := -1.0
## Axes fixed for this block, by name (e.g. &"match": 1.0), over the TrialDef's and the ladder's values.
@export var pins: Dictionary[StringName, float] = {}
## How the real world is shown. Empty = normal.
@export var view: View
## Opens the first wall lesson or introduces a probe block.
@export var intro := ""
## Point and pinch from afar with the hand ray. Off: the child reaches out and
## grabs (touch, pinch on it, or close the hand on it); the ray then shows only
## for menus.
@export var ray := true
## Seconds between rounds.
@export var pause_between := 1.5
## Seconds after the last round. A negative value uses [member pause_between].
@export var pause_after := -1.0


## The 0-1 level this child plays the block at now.
func level() -> float:
	if fixed_step > 0:
		return float(fixed_step - 1) / (ladder.steps.size() - 1)
	if ladder:
		return Ladders.climbed(ladder)
	return difficulty if difficulty >= 0.0 else Profile.level(trial.skill)


## What staff fixed about this trial for ordinary play. A research group and a check-in never see it.
func staff_pins() -> Dictionary:
	return {} if fixed_step > 0 or probe else Session.staff_pins.get(trial.id, {})


## Whether staff fixed something the ladder's steps change, so a round says nothing about the child's step.
func off_step() -> bool:
	return ladder != null and staff_pins().keys().any(func(axis: StringName) -> bool:
		return ladder.steps.any(func(step: LadderStep) -> bool: return step.values.has(axis)))


## The settings of round [param round_index] for this child; [param pinned] is a level staff fixed (NAN = none).
func condition(round_index := 0, pinned := NAN) -> TrialCondition:
	var by_staff := staff_pins()
	var all := pins.merged(by_staff, true)
	var made: TrialCondition
	if ladder and is_nan(pinned):
		made = trial.step_condition(ladder, fixed_step if fixed_step > 0 else Ladders.step(ladder), round_index, probe, all)
	else:
		made = trial.condition(level() if is_nan(pinned) else pinned, round_index, probe, all)
	if by_staff:
		made.set_value(&"set_by_staff", " ".join(by_staff.keys()))
	return made
