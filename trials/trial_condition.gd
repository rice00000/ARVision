class_name TrialCondition
extends RefCounted
## The exact settings one round runs at. A trial reads difficulty from here and
## nowhere else, and adds anything else it decides (the target, a seed) with
## [method set_value], so the log can replay the round.

var trial: StringName = &""
var skill: StringName = &""
## The 0-1 level these values were resolved from; on a ladder, how far up it the step is.
var level := 0.0
## The [Ladder] played, its step (from 1) and how many it has; empty and 0 in a session plan.
var ladder: StringName = &""
var step := 0
var steps := 0
## Seconds without progress before help comes by itself, before [member Vision.help_scale]. 0 = all the help shows
## from the start, -1 = only when asked.
var help_after := -1.0
## 0-based round in the block.
var round_index := 0
var round_id := ""
## Unscored check-in: no help, and the staircase does not move.
var probe := false
## The child's [member Vision.size_scale], already in the values.
var size_scale := 1.0
## How the real world was shown (View.to_log()).
var view: Dictionary = {}

var _values: Dictionary[StringName, Variant] = {}


func value(axis: StringName, default: Variant = 0.0) -> Variant:
	return _values.get(axis, default)


func set_value(axis: StringName, new_value: Variant) -> void:
	_values[axis] = new_value


## All the help shows from the start: part of the step, not something the child needed.
func help_shown() -> bool:
	return help_after == 0.0 and not probe


## Everything above as one dictionary for the log.
func to_log() -> Dictionary:
	return {trial = trial, skill = skill, level = level, ladder = ladder, step = step, steps = steps,
		help_after = help_after, round = round_index, round_id = round_id, probe = probe, view = view, size_scale = size_scale,
		values = _values.duplicate()}
