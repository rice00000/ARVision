class_name LadderStep
extends Resource
## One step of a [Ladder]: what a round is made of here, and when help comes.

## What staff read on the panel, e.g. "3 things, big". Never spoken, so not "title" (content titles are baked as speech).
@export var label := ""
## The trial's axes at this step, by name: &"things": 3.0. An axis left out stays at its easy value.
@export var values: Dictionary[StringName, float] = {}
## Seconds without progress before help comes by itself. 0 = all the help shows from the start of the round;
## -1 = only when the child asks (raised hand).
@export var help_after := 10.0


## The step's help in words, for staff.
func help_label() -> String:
	if help_after < 0.0:
		return "help only if asked"
	return "help showing" if help_after == 0.0 else "help after %d s" % roundi(help_after)
