extends Node
## Ladders (autoload "Ladders"): which step of each game's [Ladder] this child stands on, kept in their save.
## Steps count from 1, the easiest.
##
## After each scored round [method climb] moves the child by how it went:
## [codeblock]
## right     up a step: every time until the first miss (a quick start), then after two in a row
## neutral   stays: solved first time, but only once help came by itself
## wrong     down a step
## [/codeblock]
## which settles near 71% right. A child who has never played a ladder starts it part of the way up as far as
## they got on the others of its [member Ladder.group]. Staff can move a child ([method move]) and keep them
## on a step ([method hold]).

const FOLDER := "res://content/ladders/"
const UP_AFTER := 2
## Of how far the child has climbed the group's other ladders, on average.
const HEAD_START := 0.5
## Ready for the next game once this far up...
const READY_AT := 0.7
## ...or once this many rounds were not right: the ladder has found the child's step, so nobody waits below
## [constant READY_AT] for ever.
const FOUND_AFTER := 4

var save_key := "ladders"
## Every ladder there is, by label.
var all: Array[Ladder] = []

## Ladder id -> {step, streak, settled, held, rounds, stalls}. Settled: past the quick start. Stalls: rounds not right.
var _places: Dictionary[StringName, Dictionary] = {}


func _ready() -> void:
	for file in ResourceLoader.list_directory(FOLDER):
		all.append(load(FOLDER + file))
	all.sort_custom(func(a: Ladder, b: Ladder) -> bool: return a.label < b.label)


func save_state() -> Dictionary:
	return {places = _places}


func load_state(data: Dictionary) -> void:
	_places.assign(data.get("places", {}))


## The step this child plays [param ladder] on. A ladder may have lost steps since the child last played.
func step(ladder: Ladder) -> int:
	if _places.has(ladder.id):
		return clampi(_places[ladder.id].step, 1, ladder.steps.size())
	var played := all.filter(func(other: Ladder) -> bool: return other.group == ladder.group and rounds(other) > 0)
	if played.is_empty():
		return 1
	var sum := 0.0
	for other: Ladder in played:
		sum += climbed(other)
	return 1 + floori(sum / played.size() * HEAD_START * (ladder.steps.size() - 1))


## How far up [param ladder] the child is: 0 on its first step, 1 on its last.
func climbed(ladder: Ladder) -> float:
	return float(step(ladder) - 1) / (ladder.steps.size() - 1)


## Scored rounds this child has played on [param ladder].
func rounds(ladder: Ladder) -> int:
	return _places[ladder.id].rounds if _places.has(ladder.id) else 0


## Whether the child can go on to the next game.
func ready(ladder: Ladder) -> bool:
	return climbed(ladder) >= READY_AT or (_places.has(ladder.id) and _places[ladder.id].stalls >= FOUND_AFTER)


func held(ladder: Ladder) -> bool:
	return _places.has(ladder.id) and _places[ladder.id].held


## Moves the child after a scored round that went [param outcome] ([method Session.outcome]). Returns their step.
func climb(ladder: Ladder, outcome: StringName) -> int:
	var place := _place(ladder)
	place.rounds += 1
	if not place.held:
		match outcome:
			&"right":
				place.streak += 1
				if not place.settled or place.streak >= UP_AFTER:
					_step_to(ladder, place.step + 1)
			&"wrong":
				_step_to(ladder, place.step - 1)
				place.settled = true
		place.stalls += int(outcome != &"right")
	Save.request()
	return place.step


## Staff put the child [param by] steps higher or lower; from there they climb without the quick start.
func move(ladder: Ladder, by: int) -> void:
	var place := _place(ladder)
	var before: int = place.step
	_step_to(ladder, before + by)
	place.settled = true
	_report(ladder, before)


## Staff keep the child on their step, or let them climb again.
func hold(ladder: Ladder, on: bool) -> void:
	var place := _place(ladder)
	place.held = on
	_report(ladder, place.step)


func _step_to(ladder: Ladder, to: int) -> void:
	var place := _places[ladder.id]
	place.step = clampi(to, 1, ladder.steps.size())
	place.streak = 0


## Where the child stands on [param ladder], from now on their own rather than a head start.
func _place(ladder: Ladder) -> Dictionary:
	var here := step(ladder)
	var place: Dictionary = _places.get_or_add(ladder.id,
		{step = here, streak = 0, settled = false, held = false, rounds = 0, stalls = 0})
	place.step = here
	return place


func _report(ladder: Ladder, before: int) -> void:
	Events.report(&"step_set", {ladder = ladder.id, before = before, after = step(ladder),
		steps = ladder.steps.size(), held = held(ladder)})
