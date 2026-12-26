class_name ItemDef
extends Resource
## A pet, or a present for one ([Companion]). The scene is visual only.

enum Kind {PRESENT, PET}
const DIR := "res://content/items/"
@export var title := ""
@export var kind := Kind.PRESENT
@export var scene: PackedScene

var id: StringName:
	get: return StringName(resource_path.get_file().get_basename())

## Keeps the item scenes loaded.
static var _catalogue: Dictionary[StringName, ItemDef] = {}


static func warm_up() -> void:
	if not _catalogue.is_empty():
		return
	for file in ResourceLoader.list_directory(DIR):
		if file.ends_with(".tres"):
			var item := load(DIR + file) as ItemDef
			_catalogue[item.id] = item


static func find(item_id: StringName) -> ItemDef:
	return _catalogue.get(item_id)
