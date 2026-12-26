class_name TaskLevel
extends Resource
## Stable within the task. Edit the title and project in the Inspector.

@export var id: StringName
@export var project: StringName
@export var title := ""
## What the child's pet asks for and what it is happy about after, in Onion's words (docs/pet.md).
@export var wish := ""
@export var thanks := ""
## Shown on the level's card for children who cannot read the title yet:
## content/tasks/pictures/, drawn by tools/card_pictures.py. Null = no picture.
@export var picture: Texture2D
@export var plan: SessionPlan


## The ladder this level is played on, or null (Turn to Fit runs its own activity).
func ladder() -> Ladder:
	return plan.blocks[0].ladder if plan else null
