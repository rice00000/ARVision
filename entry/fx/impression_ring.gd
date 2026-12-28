class_name ImpressionRing
extends Node3D
## The hub's menu: the cauldron's BUBBLE MENU (Megan, Nov 18; made simpler Dec 23 for eyes that are still learning
## to see: see docs/workshop.md).
##
## * **The cauldron is the menu.** The menu starts closed (invisible). The hub opens it ([method rise]) when the
##   child taps the cauldron; it sinks back in ([method sink]) before a game or the closing.
## * **Few, big and solid:** at most three games ([method show_games]), each on its own opaque disc with a dark rim,
##   never overlapping and never moving by themselves. The one to play next is straight ahead and biggest.
##   ONE pinch picks any; the chosen bubble pops.
## * **Chosen:** the bubble pops into droplets with a pop sound; the game's name appears over it in big retro
##   letters with a chime ([ChosenTitle]).
## * **Sound:** [method rise] and [method sink] play the brew's own (Sounds `brew_rise`, `brew_sink`), the sink's
##   gulp timed to the bubbles meeting the brew whatever the duration.
## * [signal hovered] when a hand comes to a bubble: the hub says its name (a sound label).

## The child chose [param impression].
signal chosen(impression: Impression)
## A hand came to [param impression] (aimed at it or close): the hub says its name.
signal hovered(impression: Impression)

const SPACING := 0.225          # metres between neighbours' middles along the arc (their bubbles never touch)
const ABOVE_RIM := 0.27         # the menu's middle over the cauldron's rim
const REACH := 0.44             # the menu's middle is pulled toward the child until it is this far from the eyes
const LEAN_MAX := 0.2           # ...but never more than this far forward of the cauldron's mouth
const FRONT_SCALE := 0.8        # the game straight ahead (a piece is 12-16 cm, its bubble 25 cm, at scale 1)
const SIDE_SCALE := 0.66
const OPEN_SECONDS := 1.2       # the bubbles rising when the menu opens
const NEAR_FROM := 0.25         # a hand this close starts to light a bubble...
const NEAR_FULL := 0.08         # ...fully at this distance
const HOVER_AT := 0.6           # this lit: the bubble says its name (again only after the hand left it)
const STAY_NEAR := 0.35         # a hand this close to the menu's middle keeps it where it is
## Following the child (Megan, Nov 18: "menu should follow user"). The menu turns around the cauldron to face
## them and its bubbles tilt toward their eyes, but calmly (nystagmus: nothing drifting under the eyes): only
## once they have moved FOLLOW_TURN around the cauldron or FOLLOW_MOVE metres, never while a hand is near a
## bubble, and as one slow glide.
const FOLLOW_TURN := deg_to_rad(20.0)
const FOLLOW_MOVE := 0.3
const FOLLOW_SECONDS := 0.8

## Every ring alive (for [method HubGlow.quiet_all]).
static var alive: Array[ImpressionRing] = []

## The games shown, left to right.
var impressions: Array[Impression] = []
## Which game sits straight ahead, the biggest: the one to play next.
var centre := 0
## True while the bubbles rise or sink.
var turning := false
## True while the menu is up (between [method rise] and [method sink]).
var opened := false
## The cauldron's mouth the menu sits over (INF: a menu placed by hand, which doesn't follow).
var mouth := Vector3.INF
var _eye := Vector3.INF          # the eyes the bubbles face (moves only with a follow glide)
var _follow: Tween
var _toward := Vector3.FORWARD   # flat direction from the menu toward the child
var _side := Vector3.RIGHT
var _quiet := false
var _waiting := 1.0
var _sounds: Sounds
## The one bubble lit now (aimed at or a hand near; Nov 19: lit means a pinch takes it), or null.
var lit: Impression
var _announced: Impression
var _choice: SceneTreeTimer   # one pop until the menu sinks or the choices change


## The menu facing [param eye], its middle at [param middle] ([method spot] gives the usual place), under
## [param parent], made open.
static func make(parent: Node, choices: Array[Impression], middle: Vector3, eye: Vector3, mouth_at := Vector3.INF) -> ImpressionRing:
	var ring := ImpressionRing.new()
	ring.name = "impression_ring"
	parent.add_child(ring)
	ring.global_position = middle
	ring._toward = Vector3(eye.x - middle.x, 0.0, eye.z - middle.z).normalized()
	ring._side = ring._toward.cross(Vector3.UP).normalized()
	ring.mouth = mouth_at
	ring._eye = eye
	ring.opened = true   # the hub hides it and opens it with a tap
	ring.show_games(choices, (choices.size() - 1) / 2)
	return ring


## Shows [param games], left to right, with number [param ahead] straight in front of the child. The others wait
## hidden; pets and presents not chosen are gone.
func show_games(games: Array[Impression], ahead: int) -> void:
	_choice = null
	for old in impressions:
		if old.item != null:
			old.queue_free()
		elif old not in games:
			old.hide()
	lit = null
	_announced = null
	impressions = games
	centre = ahead
	for game in games:
		_take(game)
		game.show()
	_place()


## Where the menu's middle goes: over the cauldron's [param mouth], pulled toward the child at [param eye] so the
## bubbles sit within touch reach (REACH from the eyes), but never more than LEAN_MAX forward of the mouth.
static func spot(mouth: Vector3, eye: Vector3) -> Vector3:
	var over := mouth + Vector3.UP * ABOVE_RIM
	var toward := Vector3(eye.x - over.x, 0.0, eye.z - over.z).normalized()
	var lean := clampf(over.distance_to(eye) - REACH, 0.0, LEAN_MAX)
	return over + toward * lean


## Faces the menu to the child's eyes at [param eye] at once: over the mouth, leaning toward them.
func aim(eye: Vector3) -> void:
	if mouth != Vector3.INF:
		global_position = spot(mouth, eye)
	var flat := Vector3(eye.x - global_position.x, 0.0, eye.z - global_position.z)
	if flat.length() > 0.01:
		_toward = flat.normalized()
		_side = _toward.cross(Vector3.UP).normalized()
	_eye = eye


## True when the child at [param eye] has moved far enough from the eyes the menu faces to follow them.
func _strayed(eye: Vector3) -> bool:
	if _eye == Vector3.INF:
		return true
	var pivot := mouth if mouth != Vector3.INF else global_position
	var was := Vector2(_eye.x - pivot.x, _eye.z - pivot.z)
	var now := Vector2(eye.x - pivot.x, eye.z - pivot.z)
	if was.length() > 0.05 and now.length() > 0.05 and absf(was.angle_to(now)) > FOLLOW_TURN:
		return true
	return eye.distance_to(_eye) > FOLLOW_MOVE


## One slow glide to face [param eye]: round the cauldron the short way (never through it).
func _follow_to(eye: Vector3) -> void:
	if _follow != null and _follow.is_running():
		return
	var pivot := mouth if mouth != Vector3.INF else global_position
	var from := _eye
	var a0 := Vector2(from.x - pivot.x, from.z - pivot.z)
	var a1 := Vector2(eye.x - pivot.x, eye.z - pivot.z)
	var turn := a0.angle_to(a1)
	_follow = create_tween()
	_follow.tween_method(func(k: float) -> void:
		var flat := a0.rotated(turn * k).normalized() * lerpf(a0.length(), a1.length(), k)
		aim(Vector3(pivot.x + flat.x, lerpf(from.y, eye.y, k), pivot.z + flat.y))
		_place(), 0.0, 1.0, FOLLOW_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## The game straight ahead: where the waiting glow and the teaching hand go. Null with no games.
func leader() -> Impression:
	return impressions[centre] if not impressions.is_empty() else null


## The bubble whose target is [param target], or null.
func impression_for(target: Target) -> Impression:
	for impression in impressions:
		if impression.target == target:
			return impression
	return null


## Accept one pinch per open menu. The bubble pops now and [signal chosen] follows.
func press(impression: Impression) -> bool:
	if turning or not opened or _choice != null or impression not in impressions:
		return false
	_choose(impression)
	return true


func _choose(impression: Impression) -> void:
	var pop := get_tree().create_timer(0.6)   # the pop, then the name, then the game
	_choice = pop
	lit = null
	impression.touched()
	impression.pop()
	# Its name over it, in big retro letters, with a chime (Megan, Nov 18).
	var top := impression.bubble.global_position + Vector3.UP * (Impression.BUBBLE_RADIUS * impression.scale.y + 0.015)
	ChosenTitle.show_over(get_parent(), impression.label(), top, App.head().global_position)
	await pop.timeout
	if _choice == pop and is_instance_valid(impression):   # staff may have changed the menu meanwhile
		chosen.emit(impression)


## Fades every halo; the menu stays and can be woken with [method wake].
func quiet(seconds := 0.8) -> void:
	_quiet = true
	lit = null
	_announced = null
	var tween := create_tween()
	tween.tween_method(func(f: float) -> void:
		_waiting = f
		for impression in impressions:
			impression.set_near(0.0)
		_place(), 1.0, 0.0, seconds)


## The menu closes: the bubbles sink back into the cauldron's [param mouth] and are gone (before a game or
## the closing).
func sink(mouth: Vector3, seconds := 1.0) -> void:
	_choice = null
	_quiet = true
	turning = true
	lit = null
	_announced = null
	var pieces := impressions
	var starts: Array[Vector3] = []
	var sizes: Array[Vector3] = []
	for impression in pieces:
		starts.append(impression.global_position)
		sizes.append(impression.scale)
	_sound(&"brew_sink", mouth, maxf(0.0, seconds - Sounds.BREW_LAND))   # its gulp as they meet the brew
	var tween := create_tween()
	tween.tween_method(func(k: float) -> void:
		for i in pieces.size():
			if is_instance_valid(pieces[i]):
				pieces[i].global_position = starts[i].lerp(mouth, k)
				pieces[i].scale = sizes[i] * lerpf(1.0, 0.2, k)
				pieces[i].set_waiting(0.0)
				pieces[i].set_near(0.0), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tween.finished
	visible = false
	opened = false
	turning = false


## The menu opens: the bubbles rise out of the cauldron's [param mouth] to their places (the child's tap on
## the cauldron; back after a game).
func rise(mouth: Vector3, seconds := OPEN_SECONDS, with_sound := true) -> void:
	visible = true
	turning = true
	_quiet = false
	_waiting = 1.0
	for impression in impressions:
		impression.reset_bubble()
	if App.rig and App.head() != null:
		aim(App.head().global_position)   # open facing where the child is now, not where they were
	_place()
	var pieces := impressions
	var ends: Array[Vector3] = []
	var sizes: Array[Vector3] = []
	for impression in pieces:
		ends.append(impression.global_position)
		sizes.append(impression.scale)
	if with_sound:
		_sound(&"brew_rise", mouth)
	var tween := create_tween()
	tween.tween_method(func(k: float) -> void:
		for i in pieces.size():
			if is_instance_valid(pieces[i]):
				pieces[i].global_position = mouth.lerp(ends[i], k)
				pieces[i].scale = sizes[i] * lerpf(0.2, 1.0, k)
				pieces[i].set_near(0.0), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tween.finished
	opened = true
	turning = false
	wake()


## Plays [param key] at [param at] after [param delay] s.
func _sound(key: StringName, at: Vector3, delay := 0.0) -> void:
	if _sounds == null:
		_sounds = Sounds.new()
		add_child(_sounds)
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	_sounds.play(key, at)


## Lights the middle bubble again (after [method quiet]).
func wake() -> void:
	_quiet = false
	_waiting = 1.0
	_place()


## True while any bubble's halo is lit.
func is_lit() -> bool:
	return impressions.any(func(i: Impression) -> bool:
		return i.is_visible_in_tree() and i._halo.visible and i._halo_light.albedo_color.a > 0.003)


func _enter_tree() -> void:
	alive.append(self)


func _exit_tree() -> void:
	alive.erase(self)


static func tracked_pointers() -> Array[Pointer]:
	var pointers: Array[Pointer] = []
	if App.rig:
		for hand: StringName in [&"left", &"right"]:
			var pointer := App.rig.pointer(hand)
			if pointer and pointer.tracked():
				pointers.append(pointer)
	return pointers


## The one bubble of [param pieces] a pinch would take now, or null, and [code]near[/code], how surely (0 to 1): the one a
## ray hits, else the one nearest a hand.
static func focus_of(pieces: Array[Impression], pointers: Array[Pointer]) -> Dictionary:
	var focus: Impression
	var best := 0.0
	for impression in pieces:
		if not impression.is_visible_in_tree():
			continue
		var score := 0.0
		for pointer in pointers:
			if pointer.aimed is UITarget:
				continue
			if pointer.aimed == impression.target:
				score = 2.0 # A ray hit wins over proximity, which tops out at 1.0.
				break
			var gap := pointer.global_position.distance_to(impression.target.global_position)
			score = maxf(score, clampf(inverse_lerp(NEAR_FROM, NEAR_FULL, gap), 0.0, 1.0))
		if score > best:
			best = score
			focus = impression
	return {piece = focus, near = minf(best, 1.0)}


func _process(delta: float) -> void:
	if _quiet or not visible:
		return
	var pointers := tracked_pointers()
	var hand_near := false
	for pointer in pointers:
		if pointer.global_position.distance_to(global_position) < STAY_NEAR:
			hand_near = true
	var pieces := impressions
	var focus: Impression
	var strength := 0.0
	if opened and not turning and _choice == null:
		var found := focus_of(pieces, pointers)
		focus = found.piece
		strength = found.near
	lit = focus
	for impression in pieces:
		var cue := strength if impression == lit else 0.0
		impression.set_near(cue)
		_swell(impression, cue, delta)
	if focus != _announced or strength < 0.15:
		_announced = null
	if strength >= HOVER_AT and _announced == null:
		_announced = focus
		hovered.emit(focus)
	hand_near = hand_near or focus != null
	# Follow the child (only when calm: open, still, no hand near).
	if opened and not turning and not hand_near and App.rig and App.head() != null:
		var eye := App.head().global_position
		if _strayed(eye):
			_follow_to(eye)


## Eases [param impression]'s hover swell toward [param want] (~0.15 s) and resizes it round its middle.
func _swell(impression: Impression, want: float, delta: float) -> void:
	var was := impression.swell
	impression.swell = move_toward(was, want, delta / 0.15)
	if is_equal_approx(was, impression.swell) or impression.base_size <= 0.0:
		return
	var middle := impression.global_transform * Impression.MIDDLE
	impression.scale = Vector3.ONE * impression.base_size * (1.0 + Impression.HOVER_SWELL * impression.swell)
	impression.global_position += middle - impression.global_transform * Impression.MIDDLE   # it grows round its middle


func _take(impression: Impression) -> void:
	if impression.get_parent() == null:
		add_child(impression)
	impression.add_bubble()


## Every bubble at its place: the games on a still arc round the child's eyes (Megan, Nov 18: all the same distance
## and one height), the one straight ahead bigger.
func _place() -> void:
	var centre_at := Vector3(_eye.x, global_position.y, _eye.z)
	var reach := centre_at.distance_to(global_position)
	for i in impressions.size():
		var game := impressions[i]
		var angle := (i - centre) * SPACING / reach
		_stand(game, FRONT_SCALE if i == centre else SIDE_SCALE,
				centre_at + (-_toward * cos(angle) - _side * sin(angle)) * reach)   # -_side is the child's right
		game.set_waiting(_waiting * 0.6 if i == centre and not turning and not _quiet else 0.0)


## Stands [param piece] at [param size] with its bubble's middle at [param at], facing the child.
func _stand(piece: Impression, size: float, at: Vector3) -> void:
	piece.base_size = size
	piece.global_position = at
	_face(piece)
	piece.scale = Vector3.ONE * size * (1.0 + Impression.HOVER_SWELL * piece.swell)
	piece.global_position += at - piece.global_transform * Impression.MIDDLE   # tilted round its middle


## Turns a bubble to the child's eyes (tilted up or down to them too), or flat toward them without eyes.
func _face(piece: Impression) -> void:
	var to := _eye - piece.global_position if _eye != Vector3.INF else _toward
	if to.length() < 0.01 or absf(to.normalized().dot(Vector3.UP)) > 0.98:
		to = _toward
	piece.look_at(piece.global_position + to, Vector3.UP, true)
