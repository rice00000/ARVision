class_name BallSettings
extends RefCounted
## What staff can fix about the ball, in ordinary play and in research mode: the choices the staff page shows and the
## axes they pin (ball.tres). The first choice of each is what the game does by itself.

const TRIAL := &"ball"
const FIELDS: Array[Dictionary] = [
	{id = "size", title = "Size", axis = &"size", choices = [["step", "Follows the step", NAN], ["5", "5 cm", 0.05],
		["7", "7 cm, tennis", 0.07], ["10", "10 cm", 0.1], ["13", "13 cm", 0.13], ["16", "16 cm", 0.16],
		["20", "20 cm", 0.2], ["24", "24 cm, football", 0.24], ["30", "30 cm", 0.3]]},
	{id = "colour", title = "Colour", axis = &"colour", choices = [["any", "Changes", NAN], ["yellow", "Yellow", 0.0],
		["white", "White", 1.0], ["orange", "Orange", 2.0], ["red", "Red", 3.0], ["pink", "Pink", 4.0],
		["green", "Green", 5.0], ["blue", "Blue", 6.0], ["purple", "Purple", 7.0]]},
	{id = "pattern", title = "Pattern", axis = &"pattern", choices = [["any", "Changes", NAN], ["plain", "Plain", 0.0],
		["stripes", "Striped", 1.0]]},
	{id = "speed", title = "Speed", axis = &"seconds", choices = [["step", "Follows the step", NAN],
		["4", "4 s, very slow", 4.0], ["3", "3 s, slow", 3.0], ["2.2", "2.2 s, medium", 2.2],
		["1.6", "1.6 s, fast", 1.6], ["1.2", "1.2 s, very fast", 1.2]]},
	{id = "sound", title = "Sound", axis = &"rattle", choices = [["on", "Rattles", NAN], ["off", "Silent", 0.0]]},
]


static func defaults() -> Dictionary:
	var chosen := {}
	for field in FIELDS:
		chosen[field.id] = field.choices[0][0]
	return chosen


## [param asked] over [param now], or empty if it names something the ball does not have.
static func changed(now: Dictionary, asked: Variant) -> Dictionary:
	if not asked is Dictionary:
		return {}
	var chosen := now.duplicate()
	for id: Variant in asked:
		if not chosen.has(id) or _choice(id, asked[id]).is_empty():
			return {}
		chosen[id] = asked[id]
	return chosen


## The axes fixed by [param chosen]; what the game decides by itself is left out.
static func pins(chosen: Dictionary) -> Dictionary[StringName, float]:
	var fixed: Dictionary[StringName, float] = {}
	for field in FIELDS:
		var value: float = _choice(field.id, chosen[field.id])[2]
		if not is_nan(value):
			fixed[field.axis] = value
	return fixed


## For the staff page's lists.
static func options() -> Array:
	return FIELDS.map(func(field: Dictionary) -> Dictionary: return {id = field.id, title = field.title,
		choices = field.choices.map(func(choice: Array) -> Dictionary: return {id = choice[0], title = choice[1]})})


static func _choice(id: String, wanted: Variant) -> Array:
	for field in FIELDS:
		if field.id == id:
			for choice: Array in field.choices:
				if wanted is String and choice[0] == wanted:
					return choice
	return []
