class_name TaskLevel
extends Resource
## Stable within the task. Edit the title, project and rewards in the Inspector.

@export var id: StringName
@export var project: StringName
@export var title := ""
## Shown on the level's card for children who cannot read the title yet:
## content/tasks/pictures/, drawn by tools/card_pictures.py. Null = no picture.
@export var picture: Texture2D
@export_range(0, 9) var first_reward := 3
@export_range(0, 9) var repeat_reward := 2
@export var plan: SessionPlan


## The ladder this level is played on, or null (Turn to Fit runs its own activity).
func ladder() -> Ladder:
	return plan.blocks[0].ladder if plan else null
