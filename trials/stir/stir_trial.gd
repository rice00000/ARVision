extends Trial
## Hidden shapes: flat see-through shapes of one colour lie over each other on a board. The guide names one and a
## card above shows it alone. A wave of the hand is a wind: one whole shape at a time sways and comes apart from the
## rest. The child pinches the one on the card.
##
## Trains telling whole things from the bits their crossings make. People who have just gained sight see the bits,
## and moving things is what joins them up (Ostrovsky et al. 2009, Project Prakash), so the motion fades step by step.
##
## Axes: things (how many shapes), sway (how far the wind moves one, metres), size (metres).
## A beginner's first round without help shows a wave: a pale hand sweeps past and one shape goes with it.
## Hints: 1 the asked shape sways on its own, 2 it also turns gold in front of the others.
## The log says how many waves it took ([code]waves[/code]): 0 = found while everything lay still.

const PAPER := Color(0.95, 0.93, 0.87)
const WOOD := Color(0.36, 0.24, 0.14)
## See-through colours: two of them over each other are clearly darker than one.
const TINTS: Array[Color] = [Color(0.55, 0.75, 0.97), Color(0.98, 0.74, 0.5), Color(0.62, 0.87, 0.6), Color(0.85, 0.68, 0.96)]
## The asked shape, and one picked instead of it, shown whole.
const GOLD := Color(1.0, 0.76, 0.2)
const GREY := Color(0.7, 0.71, 0.74)
const BOARD := Vector2(0.34, 0.26)
const CARD := 0.115
const CARD_GAP := 0.012
## The shape on the card, in shape sizes.
const SAMPLE := 0.75
## The board's middle: ahead of the eyes and below them, leaning back to face them.
const AHEAD := 0.34
const BELOW := 0.17
const LEAN := 20.0
## Its lowest edge stays this far above the work surface.
const CLEAR := 0.02
## How far each shape lies from the middle, in shape sizes: neighbours always cross.
const SPREAD := 0.42
## One wind: seconds it lasts, and seconds for one swing there and back.
const SWAY_SECONDS := 3.2
const SWING_SECONDS := 1.6
const HELP_SWAY := 0.035
## The shown wave: seconds before the hand comes, and for its way across.
const LESSON_AFTER := 1.2
const LESSON_SWEEP := 0.9
const LESSON_TIMES := 2
## Up to this step of the ladder.
const LESSON_STEPS := 3
## A pinch this near the board, and this near a shape's edge, picks it.
const PINCH_DEPTH := 0.07
const PINCH_NEAR := 0.025
## A sweep that set off this early is the hand settling from the last round.
const ARM_SECONDS := 0.5
const WRONG_SECONDS := 1.0
## A wave goes this much sideways (of 1): a hand reaching out to pinch is none.
const SIDEWAYS := 0.8

var _rng := RandomNumberGenerator.new()
var _board: Node3D
var _heap: Node3D
var _sample: StirShape
var _things: Array[StirShape] = []
var _home: Dictionary[StirShape, Vector3] = {}
var _asked: StirShape
## Which shape the next wind moves: all of them in turn.
var _turn := 0
var _swaying: StirShape
var _sway: Tween
var _swept_from: Dictionary[StringName, Vector3] = {}
var _waves := 0
## The child has been told what a wave does (the first round here that does not show the answer).
var _taught := false
var _demo := DemoHand.new()
var _lesson: Tween
## How far across the board the shown hand is, -1 to 1.
var _across := 0.0
var _picks: Array[String] = []

@onready var _trails: Dictionary[StringName, SweepTrail] = {&"left": $LeftTrail, &"right": $RightTrail}


func _ready() -> void:
	super()
	add_child(_demo)


func _setup(round_condition: TrialCondition) -> void:
	if _board == null:
		_build_board()
	_clear()
	_rng.randomize()
	round_condition.set_value(&"seed", _rng.seed)
	var size: float = round_condition.value(&"size")
	var count := int(round_condition.value(&"things"))
	var tint := TINTS[round_condition.round_index % TINTS.size()]
	var kinds := StirShape.NAMES.duplicate()
	var start := _rng.randf() * TAU
	for i in count:
		var thing := StirShape.new(kinds.pop_at(_rng.randi_range(0, kinds.size() - 1)), size, tint)
		_heap.add_child(thing)
		var at := Vector2.from_angle(start + TAU * i / count) * size * SPREAD
		_home[thing] = Vector3(at.x, at.y, 0.002 + 0.001 * i)
		thing.position = _home[thing]
		_things.append(thing)
	_asked = _things[_rng.randi_range(0, count - 1)]
	_turn = _rng.randi_range(0, count - 1)
	_sample = StirShape.new(_asked.kind, size * SAMPLE, tint)
	_board.add_child(_sample)
	_sample.position = Vector3(0.0, _card_up(), 0.002)
	round_condition.set_value(&"target", String(_asked.kind))
	round_condition.set_value(&"shapes", ",".join(_things.map(func(thing: StirShape) -> String: return String(thing.kind))))
	instruct("Look at the shape up here. Pinch the same one down there!", false)
	if not _taught and not round_condition.help_shown():
		_taught = true
		say("Find the %s! Wave your hand to move them." % _asked.kind)
		if round_condition.step <= LESSON_STEPS:
			round_condition.set_value(&"taught", true)
			_show_wave()
	else:
		say("Find the %s!" % _asked.kind)


func _show_wave() -> void:
	_lesson = create_tween()
	_lesson.tween_interval(LESSON_AFTER)
	for time in LESSON_TIMES:
		_lesson.tween_callback(func() -> void:
			_across = -1.0
			_demo.hold(_shown_hand))
		_lesson.tween_interval(DemoHand.FADE_SECONDS)
		_lesson.tween_callback(func() -> void: _blow(_things[_turn], condition.value(&"sway"), 1.0))
		_lesson.tween_property(self, ^"_across", 1.0, LESSON_SWEEP).set_trans(Tween.TRANS_SINE)
		_lesson.tween_callback(_demo.stop)
		_lesson.tween_interval(SWAY_SECONDS - LESSON_SWEEP + 0.2)
	_lesson.tween_callback(_arm_hint)


func _shown_hand() -> Vector3:
	return _board.to_global(Vector3(_across * BOARD.x * 0.45, -BOARD.y * 0.2, 0.07))


## The child does something: the lesson makes way.
func _end_lesson() -> void:
	if _lesson != null and _lesson.is_valid():
		_lesson.kill()
		_demo.stop()
		_still()


func choices() -> int:
	return _things.size()


func focus_point() -> Vector3:
	return _board.global_position


func at_hand(pinch: Vector3) -> bool:
	var at := _heap.to_local(pinch)
	return absf(at.z) <= PINCH_DEPTH and (_on_card(at) or absf(at.x) < BOARD.x * 0.5 and absf(at.y) < BOARD.y * 0.5)


func _on_card(at: Vector3) -> bool:
	return absf(at.x) < CARD * 0.5 and absf(at.y - _card_up()) < CARD * 0.5


func _on_sweeping(hand: StringName, from: Vector3, to: Vector3, duration: float) -> void:
	var across := _board.global_basis.x.dot((to - from).normalized())
	if seconds() - duration < ARM_SECONDS or absf(across) < SIDEWAYS:
		return
	_trails[hand].show_sweep(from, to)
	if _swept_from.get(hand, Vector3.INF) == from:
		return   # the same sweep, still going
	_swept_from[hand] = from
	_end_lesson()
	if _swaying != null:
		return
	_waves += 1
	if _waves <= _things.size():
		_arm_hint()   # still moving each shape once: the child is finding out alone
	var thing := _things[_turn]
	_turn = (_turn + 1) % _things.size()
	Events.report(&"stir_wave", {trial = condition.trial, round = condition.round_index, thing = thing.kind})
	_blow(thing, condition.value(&"sway"), signf(across))


## [param thing] swings from side to side as one, [param reach] metres, and settles; on and on when [param forever].
func _blow(thing: StirShape, reach: float, side: float, forever := false) -> void:
	_still()
	_swaying = thing
	Events.play(&"slide", thing.global_position)
	_sway = thing.create_tween()
	var seconds_ := SWING_SECONDS if forever else SWAY_SECONDS
	_sway.tween_method(func(t: float) -> void:
		thing.position.x = _home[thing].x + side * reach * sin(TAU * t / SWING_SECONDS) * (1.0 if forever else 1.0 - t / SWAY_SECONDS),
		0.0, seconds_, seconds_)
	if forever:
		_sway.set_loops()
	else:
		_sway.tween_callback(func() -> void: _swaying = null)


func _still() -> void:
	if _swaying != null:
		_sway.kill()
		_swaying.position.x = _home[_swaying].x
		_swaying = null


func _on_button(hand: StringName, action: StringName, pressed: bool) -> void:
	var pointer := App.rig.pointer(hand)
	if action != &"trigger_click" or not pressed or not pointer.tracked():
		return
	var at := _heap.to_local(pointer.grip().origin)
	if absf(at.z) > PINCH_DEPTH:
		return
	if _on_card(at):   # it only shows what to look for
		fumbles += 1
		say("This one only shows you. Pinch the same one down here!")
		_sample.create_tween().tween_property(_sample, ^"scale", Vector3.ONE, 0.6).from(Vector3.ONE * 1.25).set_trans(Tween.TRANS_BACK)
		return
	var thing := _pinched(Vector2(at.x, at.y))
	if thing != null:
		_pick(thing)


## The shape at [param point] on the board. Where several cross: the moving one, else the one whose middle is nearest.
func _pinched(point: Vector2) -> StirShape:
	var best: StirShape
	var least := INF
	for thing in _things:
		var from_middle := point - Vector2(thing.position.x, thing.position.y)
		var gap := thing.gap(from_middle)
		if gap > PINCH_NEAR:
			continue
		var score := gap * 100.0 + (0.0 if thing == _swaying else from_middle.length())
		if score < least:
			least = score
			best = thing
	return best


func _pick(thing: StirShape) -> void:
	_end_lesson()
	_picks.append(String(thing.kind))
	pick(_asked.kind, thing.kind)
	_still()
	if thing == _asked:
		judge(&"good", thing.global_position)
		say("Yes! That's the %s." % thing.kind)
		thing.stand_out(GOLD)
		thing.create_tween().tween_property(thing, ^"position:z", 0.06, 0.4).set_trans(Tween.TRANS_SINE)
		finish(true, {picks = _picks.duplicate(), waves = _waves})
		return
	judge(&"bad", thing.global_position)
	count_try()
	say("That's the %s. Find the %s!" % [thing.kind, _asked.kind])
	thing.stand_out(GREY)   # the whole of what was picked
	var back := thing.create_tween()
	back.tween_interval(WRONG_SECONDS)
	back.tween_callback(func() -> void:
		thing.lie_down(_home[thing].z)
		if is_running() and help_level > 0:
			_help())


func _hint(_level: int) -> void:
	_end_lesson()
	_help()
	if help_level > 1:
		say("Look, the %s is moving. Pinch it!" % _asked.kind)
	judge(&"hint", _asked.global_position)


func _help() -> void:
	_blow(_asked, HELP_SWAY, 1.0, true)
	if help_level > 1:
		_asked.stand_out(GOLD)


func _teardown() -> void:
	_end_lesson()
	_still()


func _clear() -> void:
	_still()
	for thing in _things:
		thing.queue_free()
	_things.clear()
	_home.clear()
	_swept_from.clear()
	_picks.clear()
	_waves = 0
	if _sample != null:
		_sample.queue_free()


## Where everything is, for the simulated child and tests.
func layout() -> Dictionary:
	return {asked = String(_asked.kind), waves = _waves, moving = String(_swaying.kind) if _swaying != null else "",
		board = _board.global_position, size = _asked.size,
		things = _things.map(func(thing: StirShape) -> Dictionary: return {key = String(thing.kind), centre = thing.global_position,
			clear = thing.global_transform * _clear_point(thing)})}


## The point of [param thing] farthest from every other shape: where a careful child pinches.
func _clear_point(thing: StirShape) -> Vector3:
	var best := Vector2.ZERO
	var most := -1.0
	for corner in thing.outline:
		var point := corner * 0.7
		var room := INF
		for other in _things:
			if other != thing:
				room = minf(room, other.gap(point + Vector2(thing.position.x - other.position.x, thing.position.y - other.position.y)))
		if thing.gap(point) == 0.0 and room > most:
			most = room
			best = point
	return Vector3(best.x, best.y, 0.0)


# -- building -------------------------------------------------------------------

func _card_up() -> float:
	return BOARD.y * 0.5 + CARD_GAP + CARD * 0.5


## The board on its stand and the card above it, once per block, facing the work surface.
func _build_board() -> void:
	var surface := App.reality.work_surface()
	var seat := App.reality.facing_surface(surface)
	var table := surface.transform.origin.y - seat.origin.y
	var lowest := BOARD.y * 0.5 * cos(deg_to_rad(LEAN)) + CLEAR
	var up := maxf(-BELOW, table + lowest)
	var stand := Node3D.new()
	stand.name = "Stand"
	add_child(stand)
	stand.global_transform = seat.translated_local(Vector3(0.0, table, -AHEAD))
	_box(stand, Vector3(BOARD.x + 0.04, 0.012, 0.12), Vector3(0.0, 0.006, -0.03), WOOD)
	_box(stand, Vector3(0.03, up - table, 0.02), Vector3(0.0, (up - table) * 0.5, -0.03), WOOD)
	_board = Node3D.new()
	_board.name = "Board"
	add_child(_board)
	_board.global_transform = seat.translated_local(Vector3(0.0, up, -AHEAD)).rotated_local(Vector3.RIGHT, -deg_to_rad(LEAN))
	for panel: Array in [[BOARD, 0.0], [Vector2(CARD, CARD), _card_up()]]:
		var size: Vector2 = panel[0]
		_box(_board, Vector3(size.x + 0.016, size.y + 0.016, 0.01), Vector3(0.0, panel[1], -0.007), WOOD)
		_box(_board, Vector3(size.x, size.y, 0.002), Vector3(0.0, panel[1], -0.001), PAPER)
	_heap = Node3D.new()
	_heap.name = "Heap"
	_board.add_child(_heap)
	var subtitle := Marker3D.new()   # the guide's words go over the card, not on it
	subtitle.name = "SubtitleSlot"
	subtitle.position = Vector3(0.0, _card_up() + CARD * 0.5 + 0.05, 0.0)
	subtitle.add_to_group(App.SUBTITLE_SLOT)
	_board.add_child(subtitle)


func _box(parent: Node3D, size: Vector3, at: Vector3, colour: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	mesh.material_override = material
	mesh.position = at
	parent.add_child(mesh)
