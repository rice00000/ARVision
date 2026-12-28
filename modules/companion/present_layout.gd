extends RefCounted
## The four places on the pet's mat. Anything earned and not on the mat is in the cauldron.
## Two copies of the same present can stand in two places.

var slots: Array[StringName] = [&"", &"", &"", &""]


func restore(presents: Array[StringName], saved: Variant) -> void:
	slots = [&"", &"", &"", &""]
	if not saved is Array:
		# Earlier visits displayed the last four, each in its original place.
		for i in range(maxi(0, presents.size() - slots.size()), presents.size()):
			slots[i % slots.size()] = presents[i]
		return
	for i in mini(slots.size(), saved.size()):
		if saved[i] is String or saved[i] is StringName:
			place(presents, StringName(saved[i]), i)


## A new present fills an empty place or stays in the cauldron.
func receive(id: StringName) -> int:
	var spot := slots.find(&"")
	if spot != -1:
		slots[spot] = id
	return spot


## One bubble for each kind still in the cauldron, newest first.
func stored(presents: Array[StringName]) -> Array[StringName]:
	var remaining := presents.duplicate()
	for id in slots:
		remaining.erase(id)
	var kinds: Array[StringName] = []
	for i in range(remaining.size() - 1, -1, -1):
		if remaining[i] not in kinds:
			kinds.append(remaining[i])
	return kinds


## Take one out of the cauldron. The present it replaces is automatically back inside.
func place(presents: Array[StringName], id: StringName, to: int) -> bool:
	if to < 0 or to >= slots.size() or id == &"" or slots[to] == id or presents.count(id) <= slots.count(id):
		return false
	slots[to] = id
	return true


## Swap two places, or put a present back in the cauldron (to = -1).
func move(from: int, to: int) -> bool:
	if from < 0 or from >= slots.size() or slots[from] == &"" or to < -1 or to >= slots.size():
		return false
	if to == -1:
		slots[from] = &""
	elif slots[from] == slots[to]:
		return false
	else:
		var other := slots[to]
		slots[to] = slots[from]
		slots[from] = other
	return true
