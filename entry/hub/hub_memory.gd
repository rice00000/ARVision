class_name HubMemory
extends Node
## What the workshop hub remembers per child (saved with their progress, key "hub"; design chat, Nov 18,
## `claude/DESIGN_STONES_AND_LEVELS.md`): which games they have played (so the next game opens one at a time,
## across visits) and which one-time lines Onion has said.

const NORMAL := preload("res://content/views/normal.tres")

var save_key := "hub"
## Game ids played at least once (finished or left), the longest ago first.
var played: Array[StringName] = []
## One-time lines already said (&"welcome", &"shelf_awake").
var said: Array[StringName] = []


## The one memory, under the app's main node (made on first use).
static func get_or_make() -> HubMemory:
	if App.main == null:
		return null
	var memory := App.main.get_node_or_null(^"HubMemory") as HubMemory
	if memory == null:
		memory = HubMemory.new()
		memory.name = "HubMemory"
		App.main.add_child(memory)
	return memory


func save_state() -> Dictionary:
	return {played = played.map(func(id: StringName) -> String: return String(id)),
			said = said.map(func(id: StringName) -> String: return String(id))}


func load_state(data: Dictionary) -> void:
	played.clear()
	for id: Variant in data.get("played", []):
		played.append(StringName(str(id)))
	said.clear()
	for id: Variant in data.get("said", []):
		said.append(StringName(str(id)))


func mark_played(id: StringName) -> void:
	played.erase(id)
	played.append(id)
	Save.request()


## True the first time (and remembers it).
func first_time(line: StringName) -> bool:
	if line in said:
		return false
	said.append(line)
	Save.request()
	return true


## This child has been in the workshop before, or started a game in it (staff can send them straight to one).
func been_here() -> bool:
	return &"opening" in said or &"welcome" in said or &"game" in said or not played.is_empty()


## What the room shows in the hub (no game): the child's own filter, but Normal for one that lights only a game's focus.
func room_view() -> View:
	return Vision.view if Vision.view.focus_radius == 0.0 else NORMAL
