class_name Ladder
extends Resource
## A game's difficulty as steps, easiest first: the first is one a child who has just gained sight can do, and
## each next step changes one thing about the game while help fades along the way. Lives in content/ladders/; the file name is its id, which saves and logs
## use, so keep it once children have played. A [Block] plays on one ([member Block.ladder]); [code]Ladders[/code]
## (autoload) remembers which step each child stands on.

## Shown to staff.
@export var label := ""
## Ladders that train alike: a child who has climbed one starts higher on the others.
@export var group: StringName = &""
@export var steps: Array[LadderStep] = []

var id: StringName:
	get:
		return StringName(resource_path.get_file().get_basename())
