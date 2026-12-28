extends Trial
## Tidy up: the alchemist's things fell off the shelf. Every
## cubby shows what belongs in it on a sticker: a printed shadow or outline,
## a shadow of its size, or a shadow in its colour, upright on the cubby's back
## wall. The child pinches a thing, carries it into a cubby and lets go. The right
## thing drops onto the board where it was let go, in front of its sticker; a
## wrong one does not fit and goes back to the bench. The round is
## done when everything is back. Trains matching shape, size and colour, and
## placing by sight (vision for action).
## In odd-colour rounds the different piece goes in the blank cubby.
## Adaptive colour practice ends each round at the first colour choice.
##
## No table needed: a small virtual bench with the shelf on its back edge stands
## in front of the child, in easy reach, facing the work surface (the real table,
## else straight ahead), level with its top when that is within reach so hands
## never go through a real table. It stays put for the whole block; the things
## lie on its front half.
##
## Axes: things (how many fell, driven), alike (pairs of look-alikes among them: an egg
## beside the ball, a drum beside the block; six shapes bring both), size (metres), match (0 shape,
## 1 size: one shape in different sizes, 2 colour: one shape in different colours,
## coloured stickers, 3 odd colour, 4 odd-colour practice), log2_colour_gap (how far apart the odd
## colour's hue is, as a power of two of the colour wheel), outline (1: the stickers show only the edge), clutter
## (how many junk bits lie jumbled among the things: sticks, coins, scraps that
## fit no sticker and cannot be picked; any clutter also scatters the things at
## random over the bench, so the child must pick them out of the mess).
## Hints: 1 the thing hops and its sticker wiggles, 2 its cubby shines and the
## guide says so. Help stays on for the things after it, until the round is done; it follows the
## thing in the child's hand.

const SHAPE := 0
const SIZE := 1
const COLOUR := 2
const ODD_COLOUR := 3
const COLOUR_PRACTICE := 4
const ODD_KEY := "odd"
const ODD_CELL := 1 # bottom centre

const SHAPES: Array[StringName] = [&"ball", &"block", &"cone", &"ring", &"gem"]
## Check-in things (axis [code]novel[/code]): shapes the child never trains on, so a
## check-in shows seeing, not remembering. Five, so no look-alikes.
const NOVEL_SHAPES: Array[StringName] = [&"pyramid", &"prism", &"capsule", &"disc", &"bar"]
const LOOK_ALIKES: Array[Array] = [[&"ball", &"egg"], [&"block", &"drum"]]
const COLOURS: Array[Color] = [Color(0.95, 0.3, 0.25), Color(0.25, 0.55, 0.95), Color(0.98, 0.8, 0.2),
	Color(0.35, 0.8, 0.4), Color(0.75, 0.4, 0.9), Color(0.95, 0.55, 0.2)]
const COLOUR_NAMES: Array[String] = ["red", "blue", "yellow", "green", "purple", "orange"]
## Sizes of a size round, times the size axis, smallest first: each a quarter bigger than the last.
const SIZES: Array[float] = [0.55, 0.69, 0.86, 1.08, 1.35]
const SIZE_NAMES: Array[String] = ["tiny", "small", "middle", "big", "huge"]

## The planned bench stays in the same place from the opening to the first visit.
static var shelf_frame := Transform3D.IDENTITY
static var shelf_below := 0.0
## While Onion leads the first visit it speaks for the shelf: the instruction, the first "fits" and the end.
static var onion_voice := false
## The bench, metres from the eyes: the shelf's front, the bench's near edge. Its top lies on the work surface.
const SHELF_AHEAD := 0.31
const BENCH_NEAR := 0.11
## A pinch this near a bit of junk means it.
const JUNK_REACH := 0.035
const PREFERRED_SETBACK := 0.08
## A cubby: width, height (taller, so the board above hides no sticker from eyes
## looking down), depth; the shelf has COLUMNS x ROWS of them. A card covers its
## back wall; the sticker is on it, STICKER_UP above the board, so the thing that
## stands in front covers it.
const CELL := 0.12
const CELL_HIGH := 0.14
const DEPTH := 0.09
const STICKER_UP := 0.012
const COLUMNS := 3
const ROWS := 2
const BOARD := 0.012
const PLINTH := 0.015
## Where the things lie: metres ahead of the eyes (nearest, farthest), and across.
const THINGS_NEAR := 0.16
const THINGS_FAR := 0.27
const THINGS_WIDE := 0.48
## A thing let go with its middle inside a cubby, or this far short of its mouth, is put there.
const MOUTH := 0.015
## Ignore brief pinch dropouts while the hand moves.
const RELEASE_DELAY := 0.12
## After putting a thing, that hand takes nothing for this long: it passes over the others on the way back.
const TAKE_PAUSE := 0.6
const ODD_HOME_LINE := "Yes! Now put it in this box."
## How much wider the outline sticker's edge is than the thing, times its size.
const OUTLINE := 0.2
## Where things and junk may lie on a cluttered bench (ahead of the eyes), and
## how far apart their centres stay.
const MESSY_NEAR := 0.13
const MESSY_FAR := 0.29
const MESSY_GAP := 0.05

const WOOD := Color(0.55, 0.36, 0.2)
const WOOD_TEXTURE := preload("res://trials/tidy/assets/plywood_diff_1k.jpg")
const CARD := Color(0.93, 0.91, 0.86)
const CARD_SIZE := Vector2(CELL - BOARD - 0.01, CELL_HIGH - 0.022)
const CARD_LIFT := 0.005
const INK := Color("#626a75")
const SHINE := Color(1.0, 0.85, 0.3)

var _rng := RandomNumberGenerator.new()
## Where the bench stands for this block: the eyes at the first round, facing the work surface.
var _frame: Transform3D
var _shelf: Node3D
## Metres the bench top lies below [member _frame].
var _below := 0.0
var _match := SHAPE
var _novel := false
var _alike := 0
var _outline := false
## Per cubby (COLUMNS x ROWS, bottom row first): the middle of its floor in the
## bench's frame, its card's material, what its sticker shows ("" = no sticker),
## where its thing stands in the middle of it, whether that is in.
var _floor: Array[Vector3] = []
var _cards: Array[StandardMaterial3D] = []
var _cell_key: Array[String] = []
var _cell_point: Array[Vector3] = []
var _filled: Array[bool] = []
var _stickers: Array[Node3D] = []
var _placement_outline: MeshInstance3D
var _odd_found := false
## This round's things, in the order help goes through them.
var _things: Array[Target] = []
var _key: Dictionary[Target, String] = {}
var _size: Dictionary[Target, float] = {}
## Thing -> how big it is as it stands: width, height, depth.
var _stands: Dictionary[Target, Vector3] = {}
var _home: Dictionary[Target, Vector3] = {}
## Thing -> its cubby, once it is in.
var _placed: Dictionary[Target, int] = {}
## Hand -> its thing and the thing's transform relative to the pinch at pickup.
var _carried: Dictionary[StringName, Target] = {}
var _grip_offset: Dictionary[StringName, Transform3D] = {}
## Hand -> when a released pinch becomes a deliberate let-go.
var _release_at: Dictionary[StringName, float] = {}
## Hand -> [method Trial.seconds] from which it may take a thing again.
var _free_at: Dictionary[StringName, float] = {}
var _puts: Array[Dictionary] = []
var _moves: Dictionary[Target, Tween] = {}
var _hop := Hop.new()
var _wiggle: Tween
var _demo := DemoHand.new()
var _junk: Array[Node3D] = []


func _ready() -> void:
	super()
	add_child(_demo)


func _setup(round_condition: TrialCondition) -> void:
	_clear()
	_rng.randomize()
	round_condition.set_value(&"seed", _rng.seed)
	_match = int(round_condition.value(&"match", SHAPE))
	_novel = round_condition.value(&"novel", 0.0) > 0.5
	_alike = roundi(round_condition.value(&"alike"))
	if _shelf == null:
		_build_shelf()
	_outline = round_condition.value(&"outline", 0.0) > 0.5
	var size: float = round_condition.value(&"size", 0.06)
	var looks: Array[Dictionary]
	if _match >= ODD_COLOUR:
		looks = _odd_colour_looks(size)
		if _match == ODD_COLOUR:
			_set_cubby(ODD_CELL, looks[0])
	else:
		looks = _looks(roundi(round_condition.value(&"things", 3.0)), size)
		var cells := range(COLUMNS * ROWS)
		cells.shuffle()
		for i in looks.size():
			_set_cubby(cells[i], looks[i])
			_sticker(cells[i], looks[i])
	var clutter := roundi(round_condition.value(&"clutter", 0.0))
	var spots := _spots(looks.size()) if clutter == 0 else _messy_spots(looks.size() + clutter)
	for i in clutter:   # it falls as the things do: what moves must not tell them apart
		_add_junk(spots[looks.size() + i])
		var rests := _junk[i].position
		_junk[i].position += _frame.basis.y * 0.12
		_junk[i].create_tween().tween_property(_junk[i], ^"position", rests, 0.5).set_trans(Tween.TRANS_BOUNCE)
		_junk[i].create_tween().tween_callback(Events.play.bind(&"drop", rests)).set_delay(0.28 + 0.03 * (looks.size() + i))
	for i in looks.size():
		var thing := _make_thing(looks[i], "thing_%d_%s" % [i, looks[i].key])
		add_child(thing)
		_home[thing] = spots[i] + _frame.basis.y * _stands[thing].y * 0.5
		if _match != COLOUR_PRACTICE:
			thing.global_transform = Transform3D(_frame.basis, _home[thing] + _frame.basis.y * 0.12)
			var drop := _move(thing, _home[thing], 0.5).set_trans(Tween.TRANS_BOUNCE)
			drop.parallel().tween_callback(Events.play.bind(&"drop", _home[thing])).set_delay(0.28 + 0.03 * i)   # lands, a small clatter
		else:
			thing.global_transform = Transform3D(_frame.basis, _home[thing])
	round_condition.set_value(&"stickers", ",".join(_cell_key))
	match _match:
		SIZE:
			instruct("Big toy, big shape. Small toy, small shape!", not onion_voice)
		COLOUR:
			instruct("Put each toy on the same colour!", not onion_voice)
		ODD_COLOUR:
			instruct("Two are the same colour. Pinch the other one!", not onion_voice)
		COLOUR_PRACTICE:
			instruct("Two are the same colour. Pinch the other one!" if round_condition.probe
					else "Two are the same colour. Pinch the other one! To finish, open Menu and choose End practice.", not onion_voice)
		_:
			instruct("Put each toy on the same shape!", not onion_voice)


## Where [param count] things lie on the bench: a jumbled zigzag across it, near and far in turn,
## so they never touch whatever their sizes.
func _spots(count: int) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var step := THINGS_WIDE / count
	var middle := (THINGS_NEAR + THINGS_FAR) * 0.5
	var zig := (THINGS_FAR - THINGS_NEAR) * 0.5 - 0.015
	for i in count:
		var x := (i + 0.5) * step - THINGS_WIDE * 0.5 + _rng.randf_range(-0.012, 0.012)
		var z := middle
		if _match != COLOUR_PRACTICE:
			z += (zig if i % 2 == 0 else -zig) + _rng.randf_range(-0.012, 0.012)
		spots.append(_frame * Vector3(x, -_below, -z))
	spots.shuffle()
	return spots


## [param count] random spots over the bench, [constant MESSY_GAP] apart where they fit.
func _messy_spots(count: int) -> Array[Vector3]:
	var local: Array[Vector3] = []
	for i in count:
		var best := Vector3.ZERO
		for attempt in 30:
			best = Vector3(_rng.randf_range(-THINGS_WIDE * 0.5, THINGS_WIDE * 0.5), -_below, -_rng.randf_range(MESSY_NEAR, MESSY_FAR))
			if local.all(func(other: Vector3) -> bool: return other.distance_to(best) >= MESSY_GAP):
				break
		local.append(best)
	var spots: Array[Vector3] = []
	for spot in local:
		spots.append(_frame * spot)
	return spots


## One bit of junk lying at [param at]: a stick, a coin or a scrap, any colour, turned any way.
func _add_junk(at: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	match _rng.randi_range(0, 2):
		0:
			var stick := CylinderMesh.new()
			stick.top_radius = 0.006
			stick.bottom_radius = 0.006
			stick.height = _rng.randf_range(0.07, 0.12)
			mesh.mesh = stick
			mesh.rotation = Vector3(PI / 2.0, 0.0, 0.0)
		1:
			var coin := CylinderMesh.new()
			coin.top_radius = _rng.randf_range(0.018, 0.03)
			coin.bottom_radius = coin.top_radius
			coin.height = 0.008
			mesh.mesh = coin
		_:
			var scrap := BoxMesh.new()
			scrap.size = Vector3(_rng.randf_range(0.03, 0.06), 0.01, _rng.randf_range(0.02, 0.04))
			mesh.mesh = scrap
	var material := StandardMaterial3D.new()
	material.albedo_color = COLOURS[_rng.randi_range(0, COLOURS.size() - 1)].lerp(WOOD, _rng.randf_range(0.0, 0.5))
	mesh.material_override = material
	var holder := Node3D.new()
	holder.name = "Junk_%d" % _junk.size()
	holder.add_child(mesh)
	add_child(holder)
	holder.global_transform = Transform3D(_frame.basis.rotated(_frame.basis.y, _rng.randf() * TAU), at + _frame.basis.y * 0.006)
	_junk.append(holder)


## What fell this round: {key, shape, size, colour}, at most one per sticker the shelf can show.
func _looks(count: int, size: float) -> Array[Dictionary]:
	var looks: Array[Dictionary] = []
	var pool := NOVEL_SHAPES if _novel else SHAPES
	var shape: StringName = pool[_rng.randi_range(0, pool.size() - 1)]
	var colours := range(COLOURS.size())
	colours.shuffle()
	match _match:
		SIZE:
			count = mini(count, SIZES.size())
			var colour := COLOURS[colours[0]]
			for i in count: # well apart: smallest and largest always, the rest between
				var step := roundi(float(i) * (SIZES.size() - 1) / maxf(count - 1, 1))
				looks.append({key = "%s_%s" % [shape, SIZE_NAMES[step]], shape = shape, size = size * SIZES[step], colour = colour})
		COLOUR:
			count = mini(count, COLOURS.size())
			for i in count:
				looks.append({key = "%s_%s" % [shape, COLOUR_NAMES[colours[i]]], shape = shape, size = size, colour = COLOURS[colours[i]]})
		_:
			var shapes := pool.duplicate()
			shapes.shuffle()
			if _novel:
				count = mini(count, pool.size())
			else: # the look-alikes first, then any others
				var pairs := LOOK_ALIKES.duplicate()
				pairs.shuffle()
				var alike: Array = pairs.slice(0, 2 if count > SHAPES.size() else _alike).reduce(
					func(both: Array, pair: Array) -> Array: return both + pair, [])
				shapes.assign(alike + shapes.filter(func(other: StringName) -> bool: return not other in alike))
			for i in mini(count, COLUMNS * ROWS):
				looks.append({key = String(shapes[i]), shape = shapes[i], size = size, colour = COLOURS[colours[i % colours.size()]]})
	return looks


func _odd_colour_looks(size: float) -> Array[Dictionary]:
	# A blue and a hue this far from it, equally light and strong.
	var hue := _rng.randf_range(0.65, 0.72)
	var gap := pow(2.0, condition.value(&"log2_colour_gap"))
	var blue := Color.from_ok_hsl(hue, 0.8, 0.65)
	var other := Color.from_ok_hsl(hue - gap, 0.8, 0.65)
	condition.set_value(&"colour_gap", gap)
	var blue_is_odd := _rng.randf() < 0.5
	var odd := blue if blue_is_odd else other
	var pair := other if blue_is_odd else blue
	condition.set_value(&"odd_colour", odd.to_html(false))
	condition.set_value(&"pair_colour", pair.to_html(false))
	return [{key = ODD_KEY, shape = &"block", size = size, colour = odd},
		{key = "same", shape = &"block", size = size, colour = pair},
		{key = "same", shape = &"block", size = size, colour = pair}]


func _on_button(hand: StringName, action: StringName, pressed: bool) -> void:
	if action != &"trigger_click":
		return
	if not pressed:
		if _carried.has(hand):
			_carried[hand].global_transform = App.rig.pointer(hand).grip() * _grip_offset[hand]
			_release_at[hand] = seconds() + RELEASE_DELAY
		return
	_release_at.erase(hand)
	if _carried.has(hand) or seconds() < _free_at.get(hand, 0.0):
		return
	var pointer := App.rig.pointer(hand)
	if not pointer.tracked():
		return
	var pinch := pointer.grip().origin
	var nearest: Target
	var distance := INF
	for thing in _things:
		if _placed.has(thing) or thing in _carried.values():
			continue
		var gap := minf(_hop.reach(thing, pinch).distance_to(thing.global_position), pinch.distance_to(_demo.shown_frame(thing).origin))
		if gap <= _size[thing] * 0.7 + 0.02 and gap < distance:
			nearest = thing
			distance = gap
	if nearest:
		_take(hand, nearest)
	else:
		_try_junk(pinch)


## Junk taken for a toy: it stays, and the log counts it ([code]v_junk_pinched[/code]). No answer, so no try.
func _try_junk(pinch: Vector3) -> void:
	for junk in _junk:
		if pinch.distance_to(junk.global_position) <= JUNK_REACH:
			condition.set_value(&"junk_pinched", condition.value(&"junk_pinched", 0.0) + 1.0)
			say("That is not a toy. Find the toys!")
			return


## Keep the contact point: a thing never jumps to the centre of the hand.
func _take(hand: StringName, thing: Target) -> void:
	step_changed()
	if _match >= ODD_COLOUR:
		if not _odd_found:
			pick(ODD_KEY, _key[thing])
			if _match == COLOUR_PRACTICE:
				var right := _key[thing] == ODD_KEY
				judge(&"good" if right else &"bad", thing.global_position)
				if not right:
					count_try()
					# Lift the answer briefly so the child can compare it with the pair.
					_move(_things[0], _home[_things[0]] + _frame.basis.y * 0.04, 0.25)
				finish(right)
				return
			if _key[thing] != ODD_KEY:
				judge(&"bad", thing.global_position)
				count_try()
				say("Look again. Which colour is different?")
				return
			_odd_found = true
			answers += 1   # this is the answer; putting it away is not
			_placement_outline.show()
			_arm_hint()
			say(ODD_HOME_LINE)
		elif _key[thing] != ODD_KEY:
			return
	if _moves.has(thing):
		_moves[thing].kill()
		_moves.erase(thing)
	var grip := App.rig.pointer(hand).grip()
	var shown := _demo.shown_frame(thing)
	if grip.origin.distance_to(shown.origin) < grip.origin.distance_to(thing.global_position):
		thing.global_transform = shown   # taken out of the teaching hand
	_demo.stop()
	_hop.caught(thing, grip.origin)
	_carried[hand] = thing
	_grip_offset[hand] = grip.affine_inverse() * thing.global_transform
	Events.play(&"grab", thing.global_position)
	Events.report(&"taken", {thing = _key[thing], hand = hand})
	_refresh_hint()


func _step_line() -> String:
	if _odd_found:
		return ODD_HOME_LINE
	if _match == COLOUR_PRACTICE:
		return "Two are the same colour. Pinch the other one!"
	return _instruction


func _show_action() -> void:
	# The first visit has its own hand. Never pick an example in an odd-one-out task.
	if not onion_voice and _match < ODD_COLOUR and _carried.is_empty() and _focus():
		_demo.pinch_lift(_focus(), true)


func _physics_process(_delta: float) -> void:
	if not is_running():
		return
	for hand: StringName in _carried.keys():
		var thing := _carried[hand]
		var pointer := App.rig.pointer(hand)
		if not pointer.tracked():
			_miss(hand)
			continue
		if not _release_at.has(hand):
			thing.global_transform = pointer.grip() * _grip_offset[hand]
			carrying(hand, thing.global_position)
		if seconds() >= _release_at.get(hand, INF):
			var cell := _cell_at(thing.global_position)
			if cell >= 0:
				_put(hand, cell)
			else:
				Events.play(&"slide", thing.global_position)
				_miss(hand)


func _on_tracking(hand: StringName, tracked: bool) -> void:
	if not tracked and _carried.has(hand):
		_miss(hand)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		for hand: StringName in _carried.keys():
			_return(hand)


## Let go outside the cubbies or lost from sight: no answer.
func _miss(hand: StringName) -> void:
	fumbles += 1
	_return(hand)
	if _odd_found:
		_show_odd_home()


## The odd one is found, but the child does not know where it goes: a hand carries it there.
func _show_odd_home() -> void:
	say(ODD_HOME_LINE)
	_placement_outline.show()
	var at := Transform3D(_frame.basis, _home[_things[0]])
	_demo.carry(_things[0].get_child(-1), at, Transform3D(_frame.basis,
		_frame * (_floor[ODD_CELL] + Vector3.UP * _stands[_things[0]].y * 0.5)))


## Puts it back without scoring.
func _return(hand: StringName) -> void:
	var thing := _carried[hand]
	_let_go(hand)
	_move(thing, _home[thing], 0.25)
	_refresh_hint()


func _let_go(hand: StringName) -> void:
	step_changed()
	_carried.erase(hand)
	_grip_offset.erase(hand)
	_release_at.erase(hand)
	_free_at[hand] = seconds() + TAKE_PAUSE


func choices() -> int:
	return _things.size() if _match >= ODD_COLOUR else _things.size() - _placed.size()


## The free cubby with a sticker that [param point] (a thing's middle) is in, or within
## [constant MOUTH] of its mouth; -1 for none.
func _cell_at(point: Vector3) -> int:
	var local := _frame.affine_inverse() * point
	for cell in _cell_key.size():
		var from_floor := local - _floor[cell]
		if not _cell_key[cell].is_empty() and not _filled[cell] and absf(from_floor.x) <= CELL * 0.5 \
				and from_floor.y >= -BOARD and from_floor.y <= CELL_HIGH and absf(from_floor.z) <= DEPTH * 0.5 + MOUTH:
			return cell
	return -1


## Where [param thing] comes to stand in [param cell]: straight down onto the board from where it
## was let go, kept inside the cubby's walls.
func _rest(thing: Target, cell: int) -> Vector3:
	var stands := _stands[thing]
	var room_x := maxf((CELL - BOARD - stands.x) * 0.5, 0.0)
	var room_z := maxf((DEPTH - stands.z) * 0.5, 0.0)
	var from_floor := _frame.affine_inverse() * thing.global_position - _floor[cell]
	return _frame * (_floor[cell] + Vector3(clampf(from_floor.x, -room_x, room_x), stands.y * 0.5, clampf(from_floor.z, -room_z, room_z)))


## [param hand] lets go of its thing in [param cell]: it drops onto the board, or it does not fit and goes back.
func _put(hand: StringName, cell: int) -> void:
	var thing: Target = _carried[hand]
	_let_go(hand)
	var right := _cell_key[cell] == _key[thing]
	if _match != ODD_COLOUR:
		pick(_cell_key[cell], _key[thing])
	_puts.append({thing = _key[thing], slot = _cell_key[cell], correct = right, seconds = snappedf(seconds(), 0.01)})
	Events.report(&"put", _puts.back())
	if not right:
		judge(&"bad", thing.global_position)
		Events.play(&"slide", thing.global_position)
		_move(thing, _home[thing], 0.35)
		_refresh_hint()
		count_try()
		match _match:
			SIZE:
				say("Not the same size. Look again!")
			COLOUR:
				say("Not the same colour. Look again!")
			_:
				say("Not the same shape. Look again!")
		return
	_placed[thing] = cell
	_filled[cell] = true
	var rest := _rest(thing, cell)
	_move(thing, rest, 0.25).set_trans(Tween.TRANS_BOUNCE)
	Events.play(&"place", rest)
	if _match == ODD_COLOUR:
		Events.feedback.emit(&"good", rest)
	else:
		judge(&"good", rest)
	_unhint()
	if _match == ODD_COLOUR or _placed.size() == _things.size():
		if _match == ODD_COLOUR:
			say("It fits!")
		elif not onion_voice:
			say("All tidy! Everything is back home.")
		finish(true, {puts = _puts.duplicate()})
		return
	if not onion_voice:
		say("It fits!")
	help_worked()
	_refresh_hint()


func _hint(level: int) -> void:
	if _match >= ODD_COLOUR:
		if _odd_found and _carried.is_empty():
			_show_odd_home()
		elif _odd_found:
			say(ODD_HOME_LINE)
		else:
			if not condition.help_shown():
				say("Two colours are the same. Which one is different?")
			if level >= 2:
				_hop.start(_things[0], _home[_things[0]])
		return
	_show_hint(level)
	if level >= 2 and not condition.help_shown():
		say("Look! Put it in the yellow box.")
	judge(&"hint", _cell_point[_cell_of(_focus())])


## The thing help is about: one in a hand, else the first not yet in.
func _focus() -> Target:
	if not _carried.is_empty():
		return _carried.values()[0]
	for thing in _things:
		if not _placed.has(thing):
			return thing
	return null


## The free cubby whose sticker shows [param thing].
func _cell_of(thing: Target) -> int:
	for cell in _cell_key.size():
		if _cell_key[cell] == _key[thing] and not _filled[cell]:
			return cell
	return -1


## Help that is on follows what the child does: the thing in the hand, else the next one.
func _refresh_hint() -> void:
	if help_level > 0 and _match < ODD_COLOUR and is_running():
		_show_hint(help_level)


func _show_hint(level: int) -> void:
	_unhint()
	var thing := _focus()
	var cell := _cell_of(thing)
	_wiggle = create_tween().set_loops()
	_wiggle.tween_property(_stickers[cell], ^"rotation:z", 0.2, 0.2).set_trans(Tween.TRANS_SINE)
	_wiggle.tween_property(_stickers[cell], ^"rotation:z", -0.2, 0.4).set_trans(Tween.TRANS_SINE)
	_wiggle.tween_property(_stickers[cell], ^"rotation:z", 0.0, 0.2).set_trans(Tween.TRANS_SINE)
	if not thing in _carried.values():
		_hop.start(thing, _home[thing])
	if level >= 2:
		_cards[cell].albedo_color = SHINE
		var material: StandardMaterial3D = thing.get_meta(&"material")
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 1.5


## Stops every hint: stickers still, cubbies and things unlit, a hopping thing back down.
func _unhint() -> void:
	_demo.stop()
	if _placement_outline:
		_placement_outline.hide()
	if _wiggle:
		_wiggle.kill()
		_wiggle = null
	_hop.stop()
	for sticker in _stickers:
		if sticker:
			sticker.rotation.z = 0.0
	for card in _cards:
		card.albedo_color = CARD
	for thing in _things:
		(thing.get_meta(&"material") as StandardMaterial3D).emission_enabled = false


func _teardown() -> void:
	_unhint()
	_carried.clear()
	_grip_offset.clear()
	_release_at.clear()


func focus_point() -> Vector3:
	return _frame * Vector3(0.0, -_below + 0.1, -SHELF_AHEAD)


## The round as the simulated child sees it: things, cubbies and what their stickers show.
func layout() -> Dictionary:
	var things := []
	for thing in _things:
		var hand: StringName = _carried.find_key(thing) if thing in _carried.values() else &""
		things.append({id = thing.id, key = _key[thing], centre = thing.global_position, size = _size[thing],
			home = _home[thing], placed = _placed.has(thing), carried = hand})
	var cells := []
	for cell in _cell_key.size():
		cells.append({id = "cell_%d" % cell, key = _cell_key[cell], position = _cell_point[cell], filled = _filled[cell]})
	return {match = _match, outline = _outline, things = things, cells = cells, release_delay = RELEASE_DELAY}


func _clear() -> void:
	_unhint()
	for thing in _things:
		thing.queue_free()
	_things.clear()
	for junk in _junk:
		junk.queue_free()
	_junk.clear()
	_key.clear()
	_size.clear()
	_stands.clear()
	_home.clear()
	_placed.clear()
	_carried.clear()
	_grip_offset.clear()
	_release_at.clear()
	_free_at.clear()
	_moves.clear()
	_puts.clear()
	_odd_found = false
	for cell in _stickers.size():
		if _stickers[cell]:
			_stickers[cell].queue_free()
			_stickers[cell] = null
		_cell_key[cell] = ""
		_filled[cell] = false
		_cell_point[cell] = _frame * (_floor[cell] + Vector3.UP * CELL_HIGH * 0.5)


## Moves [param thing] to [param to] in [param seconds]; the tween, to shape it.
func _move(thing: Target, to: Vector3, seconds: float) -> Tween:
	if _moves.has(thing):
		_moves[thing].kill()
	var tween := create_tween()
	tween.tween_property(thing, ^"global_transform", Transform3D(_frame.basis, to), seconds)
	tween.finished.connect(func() -> void: _moves.erase(thing))
	_moves[thing] = tween
	return tween


# -- building -------------------------------------------------------------------

## The bench and the shelf, once per block, facing the work surface from the eyes.
func _build_shelf() -> void:
	if shelf_frame != Transform3D.IDENTITY:
		_frame = shelf_frame
		_below = shelf_below
	else:
		var table := App.reality.work_surface()
		var seat := App.reality.facing_surface(table)
		var eye := seat.origin
		var table_setback := (table.closest_point(eye) - eye).dot(-seat.basis.z) - BENCH_NEAR
		# Leave reach for thin pieces that sit deeper in the top cubbies.
		var eye_height := eye.y - App.rig.global_position.y
		var reach_setback := clampf(0.52 * (eye_height - 1.0), 0.01, 0.14)
		var setback := minf(maxf(PREFERRED_SETBACK, table_setback), reach_setback)
		_frame = seat.translated_local(Vector3.FORWARD * setback)
		_below = eye.y - table.transform.origin.y - 0.01
	_shelf = Node3D.new()
	_shelf.name = "Shelf"
	add_child(_shelf)
	_shelf.global_transform = _frame
	var wide := COLUMNS * CELL + BOARD
	var high := PLINTH + ROWS * (CELL_HIGH + BOARD)
	var back := -(SHELF_AHEAD + DEPTH)
	var near := BENCH_NEAR
	var bench := StandardMaterial3D.new()
	bench.albedo_color = WOOD.lightened(0.15)
	_box(Vector3(THINGS_WIDE + 0.06, 0.012, -back - near + 0.01), Vector3(0.0, -_below - 0.006, (back - near) * 0.5), bench)
	if _match == COLOUR_PRACTICE:
		return
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = WOOD_TEXTURE
	wood.roughness = 0.95
	wood.uv1_scale = Vector3.ONE * 2.0
	_box(Vector3(wide, high, 0.01), Vector3(0.0, -_below + high * 0.5, back - 0.005), wood)
	for row in ROWS + 1:
		var y := -_below + PLINTH + row * (CELL_HIGH + BOARD) - BOARD * 0.5
		_box(Vector3(wide, BOARD, DEPTH), Vector3(0.0, y, back + DEPTH * 0.5), wood)
	for column in COLUMNS + 1:
		var x := (column - COLUMNS * 0.5) * CELL
		# Turn the grain along the length of the dividers.
		_box(Vector3(high - PLINTH, BOARD, DEPTH), Vector3(x, -_below + PLINTH + (high - PLINTH) * 0.5, back + DEPTH * 0.5), wood, PI * 0.5)
	_box(Vector3(wide, PLINTH, DEPTH), Vector3(0.0, -_below + PLINTH * 0.5, back + DEPTH * 0.5), wood)
	var paper := QuadMesh.new()
	paper.size = CARD_SIZE
	for cell in COLUMNS * ROWS:
		var floor_middle := Vector3((cell % COLUMNS - (COLUMNS - 1) * 0.5) * CELL,
			-_below + PLINTH + (cell / COLUMNS) * (CELL_HIGH + BOARD), back + DEPTH * 0.5)
		_floor.append(floor_middle)
		var card := MeshInstance3D.new()
		card.name = "Card_%d" % cell
		card.mesh = paper
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := _flat(CARD)
		card.material_override = material
		card.position = Vector3(floor_middle.x, floor_middle.y + CARD_LIFT + CARD_SIZE.y * 0.5, back + 0.001)
		_shelf.add_child(card)
		_cards.append(material)
		_cell_key.append("")
		_cell_point.append(_frame * (floor_middle + Vector3.UP * CELL_HIGH * 0.5))
		_filled.append(false)
		_stickers.append(null)
	if _match == ODD_COLOUR:
		_placement_outline = MeshInstance3D.new()
		_placement_outline.name = "PlacementOutline"
		var border := QuadMesh.new()
		border.size = Vector2(CELL - BOARD - 0.024, 0.062)
		_placement_outline.mesh = border
		_placement_outline.material_override = _flat(SHINE)
		_placement_outline.position = Vector3(_floor[ODD_CELL].x, _floor[ODD_CELL].y + STICKER_UP + border.size.y * 0.5, back + 0.002)
		var inside := MeshInstance3D.new()
		var centre := QuadMesh.new()
		centre.size = border.size - Vector2.ONE * 0.012
		inside.mesh = centre
		inside.material_override = _cards[ODD_CELL]
		inside.position.z = 0.001
		_placement_outline.add_child(inside)
		_placement_outline.hide()
		_shelf.add_child(_placement_outline)


func _set_cubby(cell: int, look: Dictionary) -> void:
	_cell_key[cell] = look.key
	_cell_point[cell] = _frame * (_floor[cell] + Vector3.UP * _extent(look.shape, look.size).y * 0.5)


## The sticker of [param look] upright on [param cell]'s back wall, just above the board: the
## thing's outline as seen from the front, behind where the thing stands.
func _sticker(cell: int, look: Dictionary) -> void:
	var sticker := Node3D.new()
	sticker.name = "Sticker"
	_shelf.add_child(sticker)
	sticker.position = _floor[cell] + Vector3(0.0, STICKER_UP + _extent(look.shape, look.size).y * 0.5, -DEPTH * 0.5 + 0.002)
	var ink: Color = look.colour if _match == COLOUR else INK
	sticker.add_child(_flat_copy(look.shape, look.size, 1.0 + OUTLINE if _outline else 1.0, ink, 0.0))
	if _outline:
		sticker.add_child(_flat_copy(look.shape, look.size, 1.0, CARD, 0.001))
		if look.shape == &"ring": # a bigger copy outlines only the outer edge: draw the hole's too
			var hole := TorusMesh.new()
			hole.outer_radius = look.size * 0.28
			hole.inner_radius = hole.outer_radius - look.size * OUTLINE * 0.4
			var edge := MeshInstance3D.new()
			edge.mesh = hole
			edge.material_override = _flat(ink)
			edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			edge.rotation.x = PI / 2.0
			edge.scale = Vector3(1.0, 0.02, 1.0)
			edge.position.z = 0.002
			sticker.add_child(edge)
	_stickers[cell] = sticker


## [param shape] squashed flat against the card, [param scale] times [param size], [param ahead] in front.
func _flat_copy(shape: StringName, size: float, scale: float, colour: Color, ahead: float) -> Node3D:
	var flat := Node3D.new()
	flat.scale = Vector3(scale, scale, 0.02)
	flat.position.z = ahead
	var mesh := _mesh(shape, size)
	mesh.material_override = _flat(colour)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flat.add_child(mesh)
	return flat


func _make_thing(look: Dictionary, thing_id: String) -> Target:
	var thing := Target.sphere(StringName(thing_id), look.size * 0.7)
	var material := StandardMaterial3D.new()
	material.albedo_color = look.colour
	if _match >= ODD_COLOUR:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	thing.set_meta(&"material", material)
	var mesh := _mesh(look.shape, look.size)
	mesh.material_override = material
	thing.add_child(mesh)
	_things.append(thing)
	_key[thing] = look.key
	_size[thing] = look.size
	_stands[thing] = _extent(look.shape, look.size)
	return thing


## [param shape] as it stands on the shelf: a ring stands up, so its hole faces the child.
static func _mesh(shape: StringName, size: float) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = Shapes.mesh(shape, size)
	if shape == &"ring":
		mesh.rotation.x = PI / 2.0
	return mesh


## How big [param shape] is as it stands: width, height, depth.
static func _extent(shape: StringName, size: float) -> Vector3:
	var mesh := _mesh(shape, size)
	var extent := (mesh.transform * mesh.mesh.get_aabb()).size
	mesh.free()
	return extent


func _box(size: Vector3, at: Vector3, material: StandardMaterial3D, angle := 0.0) -> void:
	var box := BoxMesh.new()
	box.size = size
	var part := MeshInstance3D.new()
	part.mesh = _wood_mesh(box) if material.albedo_texture else box
	part.material_override = material
	part.position = at
	part.rotation.z = angle
	_shelf.add_child(part)


## Each board face lies on one axis. Project the grain once in local metres so the first
## shelf frame on Quest can use the ordinary textured material without a triplanar shader.
static func _wood_mesh(box: BoxMesh) -> ArrayMesh:
	var arrays := box.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in vertices.size():
		var p := vertices[i]
		match normals[i].abs().max_axis_index():
			Vector3.AXIS_X: uv[i] = Vector2(-p.z, -p.y)
			Vector3.AXIS_Y: uv[i] = Vector2(p.x, p.z)
			Vector3.AXIS_Z: uv[i] = Vector2(p.x, -p.y)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _flat(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	return material
