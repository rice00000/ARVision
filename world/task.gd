class_name Task
extends Resource
## Something the child can choose at a [Place].
## Lives in content/tasks/; the file name is its id.
## All levels remain available by ID to researchers and historical records.

@export var title := ""
## Authored order. Each project numbers its own entries in this order.
@export var levels: Array[TaskLevel] = []
## Optional ordered subset for normal play. Leave empty to offer every authored level.
@export var play_ids: Array[StringName] = []

var id: StringName:
	get:
		return StringName(resource_path.get_file().get_basename())


func level_by_id(level_id: StringName) -> TaskLevel:
	for level in levels:
		if level.id == level_id:
			return level
	return null


func play_levels() -> Array[TaskLevel]:
	if play_ids.is_empty():
		return levels
	var choices: Array[TaskLevel] = []
	for level_id in play_ids:
		var level := level_by_id(level_id)
		if level:
			choices.append(level)
	return choices


func project_number(level: TaskLevel) -> int:
	var number := 0
	for candidate in levels:
		if candidate.project == level.project:
			number += 1
		if candidate == level:
			return number
	return number
