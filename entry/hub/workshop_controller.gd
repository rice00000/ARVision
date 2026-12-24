class_name WorkshopController
extends Node
## The workshop after the opening (Scene 7; Megan's visual pass, Nov 18, `claude/VISUAL_PASS_LOG.md`):
## hub → game → hub → … → the gear lifted out → closing.
##
## Kept simple for eyes that are still learning to see (Dec 23; docs/workshop.md): few things, big and solid, one
## pinch to play, one way out, and nothing that goes away by itself.
##
## * **The cauldron is the menu.** It glows when a hand comes near it or aims at it (the first few times Onion says
##   "Games"); one tap (touch or pinch) opens the bubble menu ([ImpressionRing]): each choice rises in its own
##   bubble. The first time, after the reveal, the menu opens by itself. Once open it stays open until a choice.
## * **At most three games** ([method _offer_games]): the one to play next straight ahead, the last two played beside
##   it. Games that aren't open yet are not shown; a new one rises with Onion's line after the game before it.
##   One pinch plays the child's next level at once. Staff can start any game and level from their page.
## * **The house below,** from after the first game: the Virtual Workshop, with the stones badge.
## * **Help:** a hand raised, or a pinch on Onion, shows what the hands can do here ([method _tour]). A child who
##   waits a while is shown a pinch without asking.
## * **Check-in:** when due, its own optional button above the games. It returns directly to this menu.
## * **Stones** (design chat, Nov 18): after every game its stones rise from the brew into the house's badge (effort,
##   not accuracy: 3 first time, 2 on a repeat, 1 for leaving early); the first time Onion says what they're for.
##   What's been played and one-time lines are saved per child (HubMemory).
## * **The gear** turns in its socket. Lifting it out ends the visit: Onion asks "All done for today?"; set back
##   in, nothing happens; let go anywhere else, the closing starts (the gear flies home into the cauldron).
## * **During a game** the cauldron sits in a clear place on the table. Pinch and release it to pause, or drag it:
##   ▶ goes on playing, ✕ goes back to the menu. Both wait as long as the child needs.
## * **Pause** (the Menu, the staff page) pauses the world and the running game.
##   Nothing in the hub times out, and a lost hand never counts as a choice.

signal _picked_signal
signal _game_resumed

const CUE_AFTER := 5.0          # seconds without a tap / choice before the teaching hand shows it (first visit)
const CUE_LATER := 15.0         # ...and once the child has played before
## Games shown at once: the next one and the last ones played.
const SHOWN := 3
const WELCOME := "Welcome to the workshop."
## Story chat, Nov 18 (locked): the stones, the first time they land in the house's badge.
const STONES_YOURS := "Oh, look! Some magic stones!"
const STONES_SPEND := "They're yours to spend in the Virtual Workshop."
## The workshop introduces itself after "Welcome to the workshop." (first visit), then the menu "clicks ready".
const PARTICULAR := "It's a bit particular, this place. Things wake up when they're ready."
const READY := "Well, this one's ready for us!"
## The dots' first unlock (replaces "There are more waiting.").
const DOTS_WOKE := "Oh! Looks like we've woken another one!"
const DOTS_AWAKE := "The Dots are awake. Shall we see what they're up to?"
const BREATH := 0.7             # seconds between Onion's lines (story chat: ~0.6-1 s)
## The other games' first unlocks (story chat revision, Nov 18), once per child.
const BUTTERFLIES_BACK := "The butterflies have returned. I wonder where they've been."
const CUP_DIFFERENT := "This one's a little different. We'll need something from your world."
const SHELF_AWAKE := "Oh! The shelf is ready, too."
const SHAPES_HIDING := "Some shapes are hiding in here. I wonder if a little wind would help."
const ODD_COLOR_AWAKE := "Someone has mixed up the colours. Can you spot the odd one?"
## The first time the child picks the house (not waited for: the child goes in at once).
const COME_ALONG := "Come along. There's something I'd like to show you."
const LEFT_EARLY := "We can come back to these."
const ALL_DONE := "All done for today?"
const GLOW_NEAR_FROM := 0.35            # a hand this close to the cauldron starts its glow...
const GLOW_NEAR_FULL := 0.12            # ...fully at this distance
const GEAR_SEAT := 0.008
const ONION_OVER := 0.14
const SUBTITLE_OVER := 14.0       # degrees: the subtitles clear the bubbles
## Sound labels (Megan, Nov 18): a bubble says its name ([method Impression.title_for]) when a hand comes to it.
const GAMES := "Games"          # the cauldron's label, the first few times a hand comes to it
const GAMES_TIMES := 3
const PAUSE_GUARD := 0.5        # the pause's bubbles ignore presses for their first half second (no double press)
const PAUSE_SCALE := 0.6
const PAUSE_GAP := 0.19         # metres between the ▶ and the ✕
const TOUR_STEP := 5.0          # seconds per help step (its line and one teaching-hand demo)
const TOUR_DIM := 0.25          # what help isn't showing fades a little (story chat: no dramatic dimming)
## Help in the hub (design and story chats, Nov 18): an opening line, then one line per control; no closing line
## (Onion nods).
const TOUR_OPENING := "Need a little reminder? I'll show you."
const TOUR_LINES: Dictionary[StringName, String] = {
	&"cauldron": "Tap the cauldron to find your games.",
	&"game": "Pinch a bubble to choose.",
	&"house": "This little house leads to your Virtual Workshop.",
	&"gear": "When you're ready to finish, lift the gear.",
}
const LABEL_QUIET := 1.2        # seconds of Onion's quiet before a label may play
const LABEL_SETTLE := 2.0       # no label in the hub's first seconds (a resting hand sits near)
## Dots needs both opening games so children with an earlier save that has only played the shelf still try the desk.
const PLAY_AFTER := {
	&"shelf": [&"real_life"],
	&"dots": [&"real_life", &"shelf"],
	&"stir": [&"dots"],
	&"butterflies": [&"stir"],
	&"odd_color": [&"butterflies"],
	&"turn_to_fit": [&"odd_color"],
}
## Games that stand where the gear's socket is: it fades while they play.
const BENCH_GAMES: Array[StringName] = [&"shelf", &"real_life", &"odd_color", &"stir"]

var workshop: Workshop
var activities: Array[Summonable] = []
var ring: ImpressionRing
## While a game is paused at the cauldron: ▶ ("Keep playing") and ✕ ("Stop"). Null otherwise.
var resume_bubble: Impression
var stop_bubble: Impression
var cauldron_menu: WorkshopCauldronMenu
## The child lifts the gear out to finish.
var carry: Carry
var lanterns: Array[Lantern] = []   # the workshop's warm lanterns (decor only, never pressed)
var ambience: HubAmbience           # the quiet fireplace crackle under the hub
var current: Summonable
var state := &"idle"            # &"hub", &"game", &"check_in", &"home", &"closing", &"closed"
var check_in_board: WorkshopCheckIn
var _offered_check_in: Place
var played: Array[StringName] = []
## Saved per child: games played, one-time lines (design chat, Nov 18).
var memory: HubMemory
## The stones badge on the house.
var badge: StonesBadge
## The menu has been opened by the child at least once.
var ever_opened := false
var _picked: StringName = &""
var _demo: DemoHand
var _exited := false
var _opening := false
var _poking: Dictionary = {}    # side -> the fingertip is inside the cauldron's reach
var _games_said := 0
var _hub_since := 0.0           # when the hub last began waiting (seconds)
var _quiet_since := 0.0         # when Onion last finished a line (a story line: sound labels don't count)
var _labels: Dictionary = {}    # the sound labels said so far (text → true), so they never hold up the next one
var _label_turn := 0            # bumped by each new label: a cut label doesn't go on to say its count
var _label_now := ""            # the label being said (with its count), "" once it has finished
var _clock := 0.0               # game time, seconds (unpaused)
var _clock_real := 0.0          # time that runs while paused too (the pause bubble's own clock)
var _paused_at := 0.0            # when the pause's bubbles came (_clock_real)
var _pause_answer := &""         # &"stop", &"resume" or &"" (not yet)
var _game_paused := false
var _touring := false
var _tour_id := 0
var _cauldron_hover := false
var _pause_lit: Impression       # the pause bubble lit now (▶ or ✕), or null
var _asked_for: Summonable        # the game staff chose on their page: the hub starts it as soon as it can
var _pinch_frame := -1              # the frame a lit bubble last took a pinch (the ray's select of it is the same pinch)
var _pieces: Dictionary[StringName, Impression] = {}   # every game's bubble, shown or not


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # sees the pause come and go
	App.hub = self
	Events.headset_worn.connect(func() -> void:
		if state == &"closed":   # put on again after the goodbye: the next child, or the next day
			Entry.go_to(&"opening"))


# --- Staff, from their page --------------------------------------------------------------------------

## Starts the game [param id] at [param level_id] (empty: the one that comes next for this child), locked or not.
## A game being played stops first. False when the hub cannot: a goodbye, a check-in, the Virtual Workshop.
func play(id: StringName, level_id: StringName) -> bool:
	if state not in [&"hub", &"game"]:
		return false
	_asked_for = _activity(id)
	_asked_for.level = _asked_for.task().level_by_id(level_id)
	stop_game()
	return true


## Runs the workshop until the closing has played. [param first]: a DEV jump's game to start with
## (&"shelf" / &"dots"; &"motion" = &"dots"), or &"". [param welcome]: the opening's own flow (first visit).
## [param closing]: the visit's closing (MotionVisit.closing). [param home]: goes to Wei's room and back.
func run(on: Workshop, list: Array, first := &"", welcome := false, closing := Callable(), home := Callable()) -> void:
	workshop = on
	for a in list:
		activities.append(a as Summonable)
		add_child(a)
	_demo = DemoHand.new()
	add_child(_demo)
	var voice := App.module(&"Voice")
	if voice != null and voice.has_signal(&"line_finished"):
		voice.line_finished.connect(func(text: String, _completed: bool) -> void:
			if not _labels.has(text):
				_quiet_since = _clock)
		Events.said.connect(func(text: String) -> void:
			if not _labels.has(text):
				_quiet_since = INF)   # Onion speaking now: wait for its end
	memory = HubMemory.get_or_make()
	if memory != null:
		played = memory.played   # the same array: what's played is saved as it happens
	_build_ring()
	check_in_board = WorkshopCheckIn.new()
	add_child(check_in_board)
	Events.trial_started.connect(_on_check_in_round)
	cauldron_menu = WorkshopCauldronMenu.new()
	add_child(cauldron_menu)
	cauldron_menu.build(workshop.cauldron() if workshop != null else null, _mouth(), App.reality.placement_frame().origin)
	_build_carry()
	_hang_lanterns()
	ambience = HubAmbience.make(self)
	if first == &"motion":
		first = &"dots"
	var activity := _activity(first)
	for game in activities:
		_pieces[game.id()] = _make_piece(game)
	_offer_games()
	if workshop != null:
		workshop.attend(_rim())
	if not played.is_empty():
		_show_house(_stones())   # a later visit: the house is there from the start
	if activity != null:
		ever_opened = true   # a jump: the child is past the first tap; the game starts at once
		await _run(activity)
	elif welcome:
		_welcome()   # not awaited: talk never blocks play (story chat, Nov 18)
	while true:
		await _visit(home)
		state = &"closing"
		await _closing_starts()
		if closing.is_valid():
			await closing.call()
		await _dim_lanterns()   # the lanterns go out one by one (story chat), after "Well. I'll do my best."
		state = &"closed"
		if not await _restart():   # Megan, Nov 18: a tap on the cauldron starts again (the gear pops out)
			break


## The hub's own loop, until the visit ends (the gear lifted out and let go).
func _visit(home: Callable) -> void:
	while true:
		_picked = &""
		var choice := await _hub()
		if choice == &"check_in":
			await _run_check_in(_offered_check_in)
			continue
		if choice == &"gear_finish":
			break
		if choice == &"gear_home":
			if home.is_valid():
				if memory == null or memory.first_time(&"house_come"):
					Onion.line(COME_ALONG, self)   # not awaited: the child goes in at once (story chat)
				state = &"home"
				carry.stop()
				_show_lanterns(false)
				ambience.fade_out()
				await ring.sink(_mouth(), 0.9)   # the bubbles sink: nothing over the Virtual Workshop
				await home.call()
				_show_lanterns(true)
				await ring.rise(_mouth())
			continue
		await _run(_activity(choice))


# --- Restart after the goodbye (Megan, Nov 18) -------------------------------------------------------

const RESTARTED := &"visit_restarted"
var _restart_tapped := false
var _seat_at := Vector3.INF   # where the gear sits in its socket (kept from the visit, for the restart)


## The lanterns dim one by one, farthest first (the goodbye's end).
func _dim_lanterns() -> void:
	var eye := App.head().global_position
	var order := lanterns.filter(func(l: Lantern) -> bool: return is_instance_valid(l) and l.visible)
	order.sort_custom(func(a: Lantern, b: Lantern) -> bool: return a.global_position.distance_to(eye) > b.global_position.distance_to(eye))
	Lantern.quiet = true
	for lantern: Lantern in order:
		create_tween().tween_property(lantern, ^"lit", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
		await get_tree().create_timer(0.35, false).timeout


## After the goodbye: waits for a tap on the cauldron (no time limit; the grown-up ends the session in Staff
## tools). Then the closing plays backwards: no hello, no lines. Onion pops back up, the socket rises, the gear
## pops out onto the table; the child sets it back in (the teaching hand shows how after a moment), the gears
## turn, the lanterns glow, and the menu opens. Saved progress carries on. False only if the scene is leaving.
func _restart() -> bool:
	_restart_tapped = false
	while not _restart_tapped:
		await get_tree().process_frame
		if not is_inside_tree():
			return false
	state = &"restarting"
	print("HUB restart")
	Events.report(RESTARTED, {})
	var socket := workshop.socket_at() if workshop != null else _mouth()
	var seat := _seat_at if _seat_at != Vector3.INF else socket + Vector3.UP * GEAR_SEAT
	if workshop != null:
		workshop.onion_back(_onion_spot())
		await workshop.socket_back()
		var eye := App.reality.placement_frame().origin
		var toward := Vector3(eye.x - socket.x, 0.0, eye.z - socket.z).normalized()
		await workshop.gear_out(Vector3(socket.x, seat.y - GEAR_SEAT, socket.z) + toward * 0.14)   # clear of the socket, toward the child
	var gear := workshop.gear_node() if workshop != null else null
	if gear != null:
		carry.begin(gear, seat)
		var waited := 0.0
		var shown := false
		while not carry.has_docked():
			await get_tree().process_frame
			if not is_inside_tree():
				return false
			waited += get_process_delta_time()
			if not shown and waited > CUE_AFTER and not carry.held:
				shown = true
				_demo.pinch_lift(gear)   # how to put it back: no words
			if carry.held:
				_demo.stop()
		_demo.stop()
	# Quick wake-up: the gears turn, the lanterns glow again, the fire comes back; then the menu.
	if workshop != null:
		workshop.start_gears()
	Lantern.quiet = false
	for lantern in lanterns:
		lantern.visible = true
		lantern.appear(1.0)
	ambience.hub()
	await get_tree().create_timer(0.8, false).timeout
	state = &"hub"
	_hub_since = _clock
	await ring.rise(_mouth())
	ring.wake()
	return true


# --- The hub ---------------------------------------------------------------------------------------

## The hub: waits for a choice in the menu, or the gear lifted out. Opens the menu on the child's tap.
func _hub() -> StringName:
	state = &"hub"
	_hub_since = _clock
	if memory != null and App.reality != null:
		# The child's filter, every time the hub begins (Megan, Nov 18: the room stayed dark after a jump that cut the
		# dots off mid-haze; the dots' 60 % dim lives on the room, which outlasts scenes).
		App.reality.apply_view(memory.room_view())
	Lantern.quiet = false   # the lanterns breathe again (and the odd ember rises)
	ambience.hub()
	SceneMarker.show_text("Hub")
	_subtitles_at(SUBTITLE_OVER)
	_refresh_check_in_offer()
	if ring.opened:
		ring.wake()
	_begin_carry()
	if workshop != null:
		workshop.float_to(_onion_spot(), 1.0)
	var waited := 0.0
	var cued := &""
	while _picked == &"" and (_asked_for == null or _opening):
		await get_tree().process_frame
		if get_tree().paused or _opening:
			continue
		waited += get_process_delta_time()
		if not ring.opened:
			if _welcoming:
				waited = 0.0   # the teaching hand waits for Onion's welcome to finish
			if not ever_opened and cued != &"tap" and waited > CUE_AFTER:
				cued = &"tap"
				_demo.tap(_rim())   # shows a tap at the cauldron: no words
			continue
		if cued == &"tap":
			_demo.stop()
			cued = &""
			waited = 0.0
		if ring.lit != null or _touring:
			waited = 0.0   # a hand is choosing, or help is showing it already
		if cued == &"" and waited > (CUE_AFTER if played.is_empty() else CUE_LATER):
			cued = &"pinch"
			_demo.aim_pinch(ring.leader().target)
	_stop_tour()
	_demo.stop()
	_subtitles_at(NAN)
	if _asked_for != null:
		_picked = _asked_for.id()
		_asked_for = null
	print("HUB choice: ", _picked)
	return _picked


## [param elevation] degrees over the horizon, or NAN: where the child looks.
func _subtitles_at(elevation: float) -> void:
	var voice := App.module(&"Voice")
	if voice != null:
		voice.fixed_elevation = elevation


## The child tapped the cauldron: the fog rises with the pieces (the menu is open until a choice).
func _open_menu() -> void:
	if state != &"hub" or ring.opened or _opening or get_tree().paused:
		return
	_opening = true
	ever_opened = true
	_demo.stop()
	print("HUB menu opens")
	Events.report(&"hub_menu_opened", {})
	await ring.rise(_mouth())
	_refresh_check_in_offer()
	_opening = false


## The bubble of [param activity].
func _make_piece(activity: Summonable) -> Impression:
	var piece := activity.make_impression() as Impression
	var levels := activity.levels()
	if levels.size() == 1:
		piece.level = levels[0]
	if piece.kind == &"shelf":
		piece.set_rows(_shelf_rows())   # one row more for each shelf level finished
	return piece


## Puts the games to choose from in the menu: straight ahead the one to play next (the first open game not played
## yet, else the one left alone longest), beside it the last ones played.
func _offer_games() -> void:
	var open := activities.filter(_unlocked).map(func(game: Summonable) -> StringName: return game.id())
	var fresh := open.filter(func(id: StringName) -> bool: return id not in played)
	var known := played.filter(func(id: StringName) -> bool: return id in open)   # the longest ago first
	var next: StringName = known.pop_front() if fresh.is_empty() else fresh[0]
	var shown := known.slice(-(SHOWN - 1))
	var ahead := mini(1, shown.size())
	shown.insert(ahead, next)
	var pieces: Array[Impression] = []
	pieces.assign(shown.map(func(id: StringName) -> Impression: return _pieces[id]))
	ring.show_games(pieces, ahead)


func _run(activity: Summonable) -> void:
	if activity == null:
		return
	state = &"game"
	if badge != null:
		badge.land_all()
	Lantern.quiet = true    # steady glow, no embers: nothing moves on its own beside a task
	ambience.game()
	current = activity
	_exited = false
	carry.stop()
	await HubGlow.quiet_all(0.3)
	if ring.opened or ring.visible:
		await ring.sink(_mouth(), 0.9)   # Megan, Nov 18: the pieces sink into the cauldron with the fog during a game
	if workshop != null:
		workshop.attend(null)
	print("HUB game: ", activity.id())
	# Wei's bench board can reach the socket at the front right too (Megan's laptop test, Nov 18): it always fades
	# under the board during the shelf, as before (the layout's zones miss the board's real edge on some tables).
	var under_bench := activity.id() in BENCH_GAMES and workshop != null
	if under_bench:
		workshop.hide_socket(true)
	var reach := workshop.layout.reach_used() if workshop != null and workshop.layout != null else EntryLayout.REACH_USUAL
	cauldron_menu.begin_game(activity, reach)
	activity.summon(_workspace())
	cauldron_menu.place_clear()
	var outcome: StringName = await activity.finished
	if under_bench:
		workshop.hide_socket(false)
	if _game_paused:
		_pause_answer = &"resume"
		await _game_resumed
	print("HUB ", activity.id(), " finished: ", outcome)
	Events.report(&"hub_activity_finished", {activity = activity.id(), outcome = outcome})
	if memory != null:
		memory.mark_played(activity.id())
	elif not played.has(activity.id()):
		played.append(activity.id())
	var stones_before := _stones()
	var grew := activity.id() == &"shelf" and activity.played_level != null \
			and not App.main.progress.is_done(activity.task(), activity.played_level)
	var stones := _award(activity, outcome)
	grew = grew and not _exited and stones > 0
	activity.fold()
	cauldron_menu.end_game()
	current = null
	ever_opened = true
	var before := ring.impressions
	_offer_games()
	if ring.door == null:
		_show_house(stones_before)   # from after the first game
	else:
		badge.set_count(stones_before)
	await ring.rise(_mouth())   # and the menu rises again by itself, back at the hub
	var woke := ring.leader()
	if woke in before or woke.kind in played:
		woke = null
	else:
		_play(&"unlock", woke.global_position)
	_subtitles_at(SUBTITLE_OVER)
	_after_game(woke, stones, grew)   # not awaited: presses on the bubbles work while Onion talks and stones fly


## Offer one due check-in at a time, once the child has played a game at its place.
## A staff request takes precedence. Either way, the player starts it explicitly.
func _refresh_check_in_offer() -> void:
	_offered_check_in = null
	var check_ins := App.module(&"CheckIns") as CheckIns
	if check_ins == null:
		return
	for activity in activities:
		if activity.id() not in played:
			continue
		var place := activity.place()
		if place == null or not check_ins.due(place) or place.check_in.round_count() <= 0:
			continue
		if check_ins.requested_for(place):
			_offered_check_in = place
			return
		if _offered_check_in == null:
			_offered_check_in = place


func _can_pick_check_in() -> bool:
	return state == &"hub" and _picked == &"" and ring.opened and not ring.turning \
			and not _touring and not carry.held and not get_tree().paused


func _run_check_in(place: Place) -> void:
	var check_ins := App.module(&"CheckIns") as CheckIns
	if check_ins == null or place == null or not check_ins.due(place):
		return
	state = &"check_in"
	SceneMarker.show_text("Check-in")
	carry.stop()
	Lantern.quiet = true
	ambience.game()
	await HubGlow.quiet_all(0.15)
	await ring.sink(_mouth(), 0.45)
	var at_bench := workshop != null and CheckIns.key(place) == &"table"
	if workshop != null:
		workshop.attend(null)
	if at_bench:
		workshop.hide_socket(true)
	check_in_board.begin(place)
	var completed := await check_ins.run(place, false)
	if at_bench:
		workshop.hide_socket(false)
	if completed:
		check_in_board.complete()
		Events.say(place.check_in.farewell)
	else:
		check_in_board.returning()
	await ring.rise(_mouth(), 0.8)
	check_in_board.clear_status()


func _on_check_in_round(_trial: StringName, condition: Dictionary) -> void:
	if state != &"check_in" or not condition.probe:
		return
	var session := App.session
	var index: int = condition.round
	for i in session.block_index:
		index += session.plan.blocks[i].rounds
	if index == 0:
		check_in_board.place_status(session.trial.focus_point())
	check_in_board.show_round(index, condition.skill)
	if index == 0 and condition.skill == &"global_motion":
		Events.say("Magic dots! Sweep your hand the way they flow.")


## Ends the game being played, if there is one: its ✕, or staff. Its round is dropped (interrupted).
func stop_game() -> void:
	if current == null or _exited:
		return
	if _game_paused:   # the pause closes first, then comes back here
		_pause_answer = &"stop"
		return
	_exited = true
	print("HUB exit: ", current.id())
	Events.report(&"task_exited", {activity = current.id()})
	current.leave()


func _closing_starts() -> void:
	var gear := workshop.gear_node() if workshop != null else null
	if gear != null:
		_seat_at = gear.global_position + Vector3.UP * GEAR_SEAT   # for a restart
	carry.stop()
	_demo.stop()
	ambience.fade_out(3.0)
	if ring.visible:
		await ring.sink(_mouth())   # Scene 10: the bubbles sink quietly into the cauldron first


# --- Building ----------------------------------------------------------------------------------------

func _build_ring() -> void:
	var mouth := _mouth()
	var eye := App.reality.placement_frame().origin
	ring = ImpressionRing.make(self, [] as Array[Impression], ImpressionRing.spot(mouth, eye), eye, mouth)
	ring.visible = false   # closed: the child's tap on the cauldron opens it
	ring.opened = false
	ring.chosen.connect(func(impression: Impression) -> void:
		_pick(&"gear_home" if impression == ring.door else impression.kind))
	ring.hovered.connect(func(impression: Impression) -> void:
		# A soft glass tink, a note higher up the scale for each bubble along the arc, then its name.
		var step := ring.impressions.find(impression)
		_play(&"hover_tink", impression.global_position, Sounds.step(step if step >= 0 else -2))
		if impression == ring.door:
			# Its name, then the count (design chat, Nov 18: "Seven stones"). The teaser line is cut.
			_label(impression.label(), false, StonesBadge.spoken(badge.count if badge != null else _stones()))
			return
		_label(impression.label()))
	Events.help_requested.connect(_tour)
	Events.selected.connect(func(_hand: StringName, target: Target, _o: Vector3, _d: Vector3) -> void: _on_press(target, true))
	Events.side_menu_pinch.connect(_on_side_menu_pinch)
	Events.trial_started.connect(func(_trial: StringName, _condition: Dictionary) -> void:
		if cauldron_menu.in_game:
			cauldron_menu.place_clear())
	Events.touched.connect(func(_hand: StringName, target: Target) -> void: _on_press(target, false))
	Events.button.connect(_on_lit_pinch)
	Events.reported.connect(func(what: StringName, data: Dictionary) -> void:
		if what == &"check_in_asked":
			_refresh_check_in_offer()
		elif what == &"player_menu" and data.get("button") == &"menu_cheat":
			_cheat())


## A bubble already lit by proximity also takes a pinch when the ray misses it.
func _on_lit_pinch(_side: StringName, action: StringName, pressed: bool) -> void:
	if not pressed or action != &"trigger_click" or App.menu_layer() == Pointer.MENU_LAYER \
			or _pinch_frame == Engine.get_process_frames():
		return
	var lit := _lit()
	if lit != null:
		_on_press(lit.target, true)
		_pinch_frame = Engine.get_process_frames()


func _on_side_menu_pinch(hand: StringName, target: Target, pressed: bool) -> void:
	var confirm := cauldron_menu.pinch(hand, pressed) if target == cauldron_menu.target else pressed
	if confirm:
		_on_press(target, true)


func _on_press(target: Target, pinched: bool) -> void:
	if target == null or (pinched and _pinch_frame == Engine.get_process_frames()):
		return   # this pinch already went to the lit bubble
	if check_in_board != null and target == check_in_board.offer.target:
		if pinched and _offered_check_in != null and _can_pick_check_in() and check_in_board.offer.visible:
			_pinch_frame = Engine.get_process_frames()
			check_in_board.show_offer(null)
			_pick(&"check_in")
		return
	if check_in_board != null and target == check_in_board.back.target:
		if pinched and state == &"check_in" and not get_tree().paused \
				and check_in_board.back.is_visible_in_tree() and App.session.running:
			_pinch_frame = Engine.get_process_frames()
			check_in_board.returning()
			var voice := App.module(&"Voice")
			if voice != null:
				voice.skip()
			App.session.stop()
		return
	if stop_bubble != null and target in [stop_bubble.target, resume_bubble.target]:
		if pinched and _clock_real - _paused_at >= PAUSE_GUARD:   # a pinch only: a sweep through never counts
			_pause_answer = stop_bubble.kind if target == stop_bubble.target else resume_bubble.kind
		return
	var on_cauldron := target == cauldron_menu.target
	if on_cauldron and state == &"closed":
		_restart_tapped = true   # after the goodbye: start again
		return
	if on_cauldron and state == &"game":
		if pinched and cauldron_menu.in_game:
			if _game_paused:
				_pause_answer = &"resume"
			elif not get_tree().paused:
				_pause_game()
		return
	if state != &"hub" or get_tree().paused:
		return
	_stop_tour()   # any real action ends the help at once (and happens as usual)
	if on_cauldron:
		_open_menu()   # the cauldron takes a tap (Scene 2 taught it) or a pinch
		return
	if not pinched:
		return   # a bubble is chosen by a pinch (a click on the desktop) only: never by a touch or a hand passing by (Megan, Nov 18)
	var impression := ring.impression_for(target)
	if impression != null:
		ring.press(impression)


## The bubble a pinch takes now: the pause's lit one, else (in the hub) the menu's.
func _lit() -> Impression:
	if stop_bubble != null:
		return _pause_lit
	if state == &"hub" and ring != null and not get_tree().paused:
		return ring.lit
	return null


## The gear in its socket can be lifted out (Carry): out = the visit ends.
func _build_carry() -> void:
	carry = Carry.new()
	carry.name = "HubCarry"
	add_child(carry)
	carry.seat_depth = GEAR_SEAT
	carry.dock_feedback = false
	var gear := workshop.gear_node() if workshop != null else null
	var socket: Node3D = workshop.get("_mechanism") if workshop != null else null
	if gear != null and socket != null and is_instance_valid(socket):
		var pot := workshop.cauldron()
		var eye := App.reality.placement_frame().origin
		carry.configure(socket.global_position.y - 0.012, eye,
				maxf(eye.distance_to(socket.global_position), 0.45) + 0.15,
				socket.rotation.y, pot.global_position if pot != null else Vector3.INF, 0.2)
		carry.follow(pot, socket)
	carry.picked_up.connect(func() -> void:
		if state == &"restarting":
			return   # putting the gear back after the goodbye: not "All done for today?"
		_stop_tour()
		_play(&"gear_lift", _gear_at())
		if workshop != null:
			workshop.slow_gears(2.5)   # the workshop starts slowing (story chat); setting the gear back wakes it
		print("HUB gear lifted")
		Onion.line(ALL_DONE, self))
	carry.docked.connect(func() -> void:
		_play(&"seat", _gear_at())
		_play(&"power_up", _gear_at())
		if workshop != null:
			workshop.start_gears()
		_spin_gear(true))
	carry.released.connect(func(docked: bool) -> void:
		if not docked:
			print("HUB gear out: the visit ends")
			_pick(&"gear_finish"))


func _begin_carry() -> void:
	var gear := workshop.gear_node() if workshop != null else null
	if gear == null or not gear.visible:
		return
	carry.begin(gear, gear.global_position + Vector3.UP * GEAR_SEAT)


func _spin_gear(on: bool) -> void:
	var gear := workshop.gear_node() if workshop != null else null
	if gear == null:
		return
	for spin: GearSpin in gear.find_children("*", "GearSpin", true, false):
		spin.running = on


## One lantern behind and above the cauldron, plus a few on the scanned walls (Megan, Nov 18). They fade in.
func _hang_lanterns() -> void:
	lanterns = Lantern.take_from_reveal(self)   # lit by the reveal already (Megan, Nov 18): they just stay
	if not lanterns.is_empty():
		return
	var middle := workshop.layout.table.origin if workshop != null and workshop.layout != null else _mouth() + Vector3.LEFT * 0.4
	lanterns = Lantern.hang_style(self, _mouth(), App.reality.placement_frame().origin, middle)
	for lantern in lanterns:
		lantern.appear(2.0)


func _show_lanterns(on: bool) -> void:
	for lantern in lanterns:
		lantern.visible = on
	var rafters := get_node_or_null(^"Rafters") as Node3D
	if rafters != null:
		rafters.visible = on


func _pick(id: StringName) -> void:
	_stop_tour()
	if _picked == &"" and state == &"hub":
		_picked = id
		_picked_signal.emit()


# --- Pause ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock_real += delta
	if not get_tree().paused:
		_clock += delta
	_cauldron_step(delta)
	if check_in_board != null:
		check_in_board.visible = not get_tree().paused
		var offer := _offered_check_in if _can_pick_check_in() else null
		if offer != null:
			check_in_board.place_offer(ring.global_position)
		check_in_board.show_offer(offer)


## The cauldron glows while the menu is closed in the hub and a hand comes near or aims at it; a fingertip
## going into its reach taps it.
func _cauldron_step(delta: float) -> void:
	if cauldron_menu == null:
		return
	if cauldron_menu.in_game:
		cauldron_menu.update_glow(0.0, delta)
		return
	var open_to_tap := state == &"hub" and not ring.opened and not _opening and not get_tree().paused
	var targetable := open_to_tap or state == &"closed"
	cauldron_menu.set_target_layer(Pointer.TARGET_LAYER if targetable else 0)
	var want := 0.0
	if open_to_tap and App.rig:
		for side: StringName in [&"left", &"right"]:
			var pointer := App.rig.pointer(side)
			if pointer == null:
				continue
			if pointer.aimed == cauldron_menu.target:
				want = 1.0
			if pointer.tracked() and open_to_tap:
				var gap := pointer.tip().distance_to(cauldron_menu.target.global_position)
				want = maxf(want, clampf(inverse_lerp(GLOW_NEAR_FROM, GLOW_NEAR_FULL, gap), 0.0, 1.0))
				var inside := gap <= cauldron_menu.radius
				var was: bool = _poking.get(side, false)
				_poking[side] = inside
				if inside and not was and App.xr != null:
					_on_press(cauldron_menu.target, false)   # a headset fingertip into the pot (desktop: the click)
	if open_to_tap and not ever_opened:
		want = maxf(want, 0.4)   # the first time it waits glowing softly ("you can tap me")
	# The sound label: a hand coming to the cauldron, the first few times, "Games".
	if want >= 0.6 and not _cauldron_hover and open_to_tap:
		_cauldron_hover = true
		if _games_said < GAMES_TIMES:
			_games_said += 1
			_label(GAMES)
	elif want < 0.45:
		_cauldron_hover = false
	cauldron_menu.update_glow(want, delta)


## Says a bubble's (or the cauldron's) name, quietly: only when Onion has been quiet for a moment
## ([constant LABEL_QUIET] s) and not in the hub's first [constant LABEL_SETTLE] s, so a label never stacks
## on a line (Megan, Nov 18, issue 5). A newer label cuts an older one at once, and labels never make each other
## wait (Megan, Nov 18 5:14). True if it was said.
func _label(text: String, anywhere := false, then := "") -> bool:
	if text == "" or (state != &"hub" and not anywhere):
		return false
	var now := _clock
	if now - _hub_since < LABEL_SETTLE or now - _quiet_since < LABEL_QUIET:
		return false
	if text == _label_now:
		return false   # the same bubble again: its name is still going (with its count)
	var voice := App.module(&"Voice")
	if voice != null and voice.has_method(&"speaking") and voice.speaking() != "":
		# Megan, Nov 18 5:14: the name must match where the hand is now. A label still playing is cut and the new
		# one plays at once; one of Onion's lines is never talked over.
		if not _labels.has(voice.speaking()) or not voice.has_method(&"skip"):
			return false
		voice.skip()
	print("HUB label: ", text)
	_labels[text] = true
	if then != "":
		_labels[then] = true
	_label_turn += 1
	var turn := _label_turn
	_label_now = text
	(func() -> void:
		await Onion.line(text, self)
		if not is_instance_valid(self):
			return   # the hub went (a scene change) mid-name
		if then != "" and turn == _label_turn:   # not cut by the next bubble's name: then its count
			await get_tree().create_timer(0.3, false).timeout   # a short breath, then the count
			if turn == _label_turn:
				await Onion.line(then, self)
		if is_instance_valid(self) and turn == _label_turn:
			_label_now = "").call()
	return true


# --- The house and the stones (design chat, Nov 18, `claude/DESIGN_STONES_AND_LEVELS.md`) -------------------

## Previously played games stay unlocked, including games opened from the staff page.
func _unlocked(activity: Summonable) -> bool:
	var id := activity.id()
	var before: Array = PLAY_AFTER.get(id, [])
	return activity.is_available() and (id in played or before.all(func(game: StringName) -> bool: return game in played))


## The house below the games, its stones badge showing [param stones].
func _show_house(stones: int) -> void:
	var house := Impression.make(&"house")
	ring.set_door(house)
	badge = StonesBadge.attach(house, stones)


## The menu's Cheat button (testing; Home adds the 50 stones): every game played and open, every level finished.
func _cheat() -> void:
	for activity in activities:
		if memory != null:
			memory.mark_played(activity.id())
		elif not played.has(activity.id()):
			played.append(activity.id())
		if activity.task() != null:
			App.main.progress.finish_all(activity.task())
	_offer_games()
	_pieces[&"shelf"].set_rows(_shelf_rows(), 0.4)
	_refresh_check_in_offer()
	if badge != null:
		(func() -> void: badge.set_count(_stones())).call_deferred()   # Home adds the stones after its report


## The shelf piece's rows: 1 + shelf levels finished, at most 4.
func _shelf_rows() -> int:
	var shelf := _activity(&"shelf")
	return mini(1 + (shelf.done_levels().size() if shelf != null else 0), 4)


func _stones() -> int:
	var inventory := App.module(&"Inventory")
	return inventory.count(&"magic_stone") if inventory != null else 0


## A game's stones (§3: effort, never accuracy): its level's first / repeat reward (Wei's TaskProgress, which
## also marks it done) when it ran to its end, whatever the score; 1 when the child left it by the ✕ (the level
## isn't marked done). Returns how many.
func _award(activity: Summonable, outcome: StringName) -> int:
	if _exited:
		var inventory := App.module(&"Inventory")
		if inventory == null:
			return 0
		inventory.add(&"magic_stone", 1)
		Events.report(&"stones_for_trying", {activity = activity.id()})
		return 1
	if outcome == &"interrupted" or activity.task() == null or activity.played_level == null:
		return 0
	return App.main.progress.complete(activity.task(), activity.played_level)


## The earning moment (§2, §4): [param stones] rise from the brew into the house's badge, one clink each; a
## first-time shelf level grows the shelf a row; the first time ever, Onion says what they're for.
## The first visit's welcome (story chat, Nov 18): "Welcome to the workshop.", a fond look round, "It's a bit
## particular…", the cauldron clicks ready and the menu opens by itself, "Well, this one's ready for us!". Not awaited:
## a tap on the cauldron works throughout, and the rest stops once the menu is open.
var _welcoming := false
func _welcome() -> void:
	_welcoming = true
	await Onion.line(WELCOME, self)
	if workshop != null and not ring.opened:
		for look: Vector3 in [Vector3(-0.8, 0.5, -1.2), Vector3(0.8, 0.4, -1.2)]:   # affectionately round the room
			workshop.attend(App.head().global_position + App.head().global_basis * look)
			await get_tree().create_timer(1.0, false).timeout   # slow glances: a fond look, not a twitch
		workshop.attend(null)
	if not ring.opened and not _opening:
		await Onion.line(PARTICULAR, self)
	if not ring.opened and not _opening:
		await get_tree().create_timer(BREATH, false).timeout
		_play(&"unlock", _mouth())   # the mechanism clicks ready
		cauldron_menu.glow = 1.0
		# The menu opens by itself with the next playable game in front.
		_open_menu()
		if workshop != null:
			workshop.attend(_mouth() + Vector3.UP * 0.25)
		await Onion.line(READY, self)
		if workshop != null:
			workshop.attend(null)
	_welcoming = false


## After a game, once the menu is back (not awaited): a game that just opened gets its lines (the dots, the first
## time: "Oh! Looks like we've woken another one!" / "The Dots are awake…"; story chat, Nov 18), then the stones.
func _after_game(woke: Impression, stones: int, grew: bool) -> void:
	var other_line := {&"shelf": SHELF_AWAKE, &"butterflies": BUTTERFLIES_BACK, &"turn_to_fit": CUP_DIFFERENT,
			&"odd_color": ODD_COLOR_AWAKE, &"stir": SHAPES_HIDING}
	if woke != null and woke.kind in other_line and (memory == null or memory.first_time(StringName("%s_awake" % woke.kind))):
		woke.touched()
		if workshop != null:
			workshop.attend(woke.global_position)
		await Onion.line(other_line[woke.kind], self)
		if workshop != null:
			workshop.attend(null)
		if state != &"hub":
			if badge != null:
				badge.land_all()
			return
		await get_tree().create_timer(BREATH, false).timeout
	if woke != null and woke.kind == &"dots" and (memory == null or memory.first_time(&"dots_awake")):
		if workshop != null:
			workshop.attend(woke.global_position)
		await Onion.line(DOTS_WOKE, self)
		if state == &"hub":
			await get_tree().create_timer(BREATH, false).timeout
			await Onion.line(DOTS_AWAKE, self)
		if workshop != null:
			workshop.attend(null)
		if state != &"hub":
			if badge != null:
				badge.land_all()
			return
		await get_tree().create_timer(BREATH, false).timeout
	await _stones_rise(stones, grew)


func _stones_rise(stones: int, grew: bool) -> void:
	if badge == null or stones <= 0:
		return
	var mine := badge
	await mine.fly_in(self, _mouth() + Vector3.UP * 0.03, stones, func(at: Vector3) -> void:
		_play(&"stone_clink", at))
	if not is_instance_valid(mine) or state != &"hub":
		return
	if grew:
		_pieces[&"shelf"].set_rows(_shelf_rows(), 0.4)
	if memory != null and &"stones" in memory.said:
		return
	var house := ring.door
	if house == null or not ring.opened:
		return
	if memory != null:
		memory.first_time(&"stones")
	if workshop != null:
		workshop.attend(house.global_position)   # Onion turns to the house; it glows while Onion speaks
	house.set_waiting(0.8)
	await Onion.line(STONES_YOURS, self)
	await get_tree().create_timer(BREATH, false).timeout
	await Onion.line(STONES_SPEND, self)
	if is_instance_valid(house):
		house.set_waiting(0.0)


# --- Pausing a game at the cauldron -----------------------------------------------------------------------

## The cauldron pauses play until the child pinches ▶ or ✕ (or the cauldron again: the same as ▶).
func _pause_game() -> void:
	_game_paused = true
	App.hold_pause(&"cauldron", true)
	var answer := await _ask_pause()
	_game_paused = false
	App.hold_pause(&"cauldron", false)
	_game_resumed.emit()
	if answer == &"stop":
		stop_game()


## Lights the one pause bubble aimed at or nearest a hand (as the menu's), so the lit one is what a pinch takes.
func _light_pause(bubbles: Array[Impression]) -> void:
	var best := 0.0
	_pause_lit = null
	if _clock_real - _paused_at < PAUSE_GUARD:
		bubbles = []   # still rising: nothing lit yet, so nothing lit ever ignores a pinch
	for piece in bubbles:
		var near := 0.0
		for hand: StringName in [&"left", &"right"]:
			var pointer := App.rig.pointer(hand)
			if pointer == null or not pointer.tracked():
				continue
			if pointer.aimed == piece.target:
				near = 1.0
			var gap := pointer.global_position.distance_to(piece.target.global_position)
			near = maxf(near, clampf(inverse_lerp(ImpressionRing.NEAR_FROM, ImpressionRing.NEAR_FULL, gap), 0.0, 1.0))
		if near > best:
			best = near
			_pause_lit = piece
	for piece in bubbles:
		piece.set_near(best if piece == _pause_lit else 0.0)


## Raises ▶ · ✕ from the brew and waits, as long as it takes: &"resume" or &"stop". Runs while the world is paused.
func _ask_pause() -> StringName:
	_pause_answer = &""
	resume_bubble = Impression.make(&"resume")
	stop_bubble = Impression.make(&"stop")
	var bubbles: Array[Impression] = [resume_bubble, stop_bubble]
	for piece in bubbles:
		piece.target_layer = Pointer.SIDE_MENU_LAYER
		piece.add_bubble()
		add_child(piece)
	var mouth := cauldron_menu.mouth_position()
	var eye := App.head().global_position
	var top := ImpressionRing.spot(mouth, eye)   # over the cauldron the child just pinched, like the menu
	var toward := Vector3(eye.x - top.x, 0.0, eye.z - top.z).normalized()
	var right := Vector3.UP.cross(toward).normalized()   # the child's right
	var spots: Array[Vector3] = [top - right * PAUSE_GAP * 0.5, top + right * PAUSE_GAP * 0.5]
	var move := func(k: float) -> void:   # 0 in the brew, 1 in place
		for i in bubbles.size():
			var size := PAUSE_SCALE * lerpf(0.2, 1.0, k)
			var at := mouth.lerp(spots[i], k) - Vector3.UP * Impression.MIDDLE.y * size
			bubbles[i].look_at_from_position(at, at + toward, Vector3.UP, true)
			bubbles[i].scale = Vector3.ONE * size
	create_tween().tween_method(move, 0.0, 1.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_play(&"brew_rise", mouth)
	_paused_at = _clock_real
	var labelled := {}
	while _pause_answer == &"":
		await get_tree().process_frame
		_light_pause(bubbles)
		for piece in bubbles:
			if not labelled.get(piece, false) and _hand_near(piece.target, 0.12):
				labelled[piece] = _label(piece.label(), true)
	_pause_lit = null
	var popped := stop_bubble if _pause_answer == &"stop" else resume_bubble
	popped.touched()
	popped.pop()
	_play(&"brew_sink", mouth)
	var sink := create_tween()
	sink.tween_method(move, 1.0, 0.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await sink.finished
	for piece in bubbles:
		piece.queue_free()
	stop_bubble = null
	resume_bubble = null
	return _pause_answer


func _hand_near(target: Target, within: float) -> bool:
	for side: StringName in [&"left", &"right"]:
		var pointer := App.rig.pointer(side)
		if pointer.aimed == target or pointer.global_position.distance_to(target.global_position) < within:
			return true
	return false


# --- Help in the hub (design chat, Nov 18) ------------------------------------------------------------------

## A raised hand or a pinch on Onion: what the hands can do here, one thing at a time. The thing shown stays bright
## while the rest dims a little, the teaching hand shows the action, Onion says the line; ~5 s each, on by itself.
## Any real action stops it.
func _tour() -> void:
	if _touring or _welcoming or state != &"hub" or _picked != &"" or _opening or get_tree().paused:
		return
	_touring = true
	_tour_id += 1
	var mine := _tour_id
	print("HUB help starts")
	var steps: Array[StringName] = [&"cauldron"]
	if ring.opened:
		steps.assign([&"game", &"house", &"gear"] if ring.door != null else [&"game", &"gear"])
	var gear := workshop.gear_node() if workshop != null else null
	await Onion.line(TOUR_OPENING, self)
	if mine != _tour_id or state != &"hub":
		return
	await get_tree().create_timer(BREATH, false).timeout
	for step in steps:
		if mine != _tour_id or state != &"hub":
			break
		var shown: Impression = {&"game": ring.leader(), &"house": ring.door}.get(step)
		for piece in ring._all():
			piece.set_dim(0.0 if piece == shown else TOUR_DIM)
		_play(&"hover_tink", _mouth(), Sounds.step(-1))
		if step == &"cauldron":
			_demo.tap(_rim())
		elif shown != null:
			_demo.aim_pinch(shown.target)
		elif gear != null:
			_demo.pinch_lift(gear)
		var began := _clock
		Onion.line(TOUR_LINES[step], self)
		while _clock - began < TOUR_STEP and mine == _tour_id:
			await get_tree().process_frame
	if mine == _tour_id:
		_end_tour()
		if workshop != null:
			workshop.cheer()   # a reassuring nod; no closing line


func _stop_tour() -> void:
	if _touring:
		_tour_id += 1
		print("HUB help stopped")
		_end_tour()


func _end_tour() -> void:
	_touring = false
	_demo.stop()
	for piece in ring._all():
		piece.set_dim(0.0)


# --- Helpers -------------------------------------------------------------------------------------------

func _activity(id: StringName) -> Summonable:
	for a in activities:
		if a.id() == id:
			return a
	return null


## The cauldron's rim at the child's side (where the teaching hand taps).
func _rim() -> Vector3:
	var mouth := _mouth()
	var eye := App.head().global_position
	return mouth + Vector3(eye.x - mouth.x, 0.0, eye.z - mouth.z).normalized() * 0.06 + Vector3.UP * 0.01


func _gear_at() -> Vector3:
	var gear := workshop.gear_node() if workshop != null else null
	return gear.global_position if gear != null else _mouth()


func _play(sound: StringName, at: Vector3, pitch := 1.0) -> void:
	var sounds: Variant = workshop.get("_sounds") if workshop != null else null
	if sounds != null and is_instance_valid(sounds):
		(sounds as Sounds).play(sound, at, pitch)


func _mouth() -> Vector3:
	if workshop != null and is_instance_valid(workshop):
		return workshop.mouth()
	return App.reality.in_front(0.6, 0.4).origin


## Where Onion waits in the hub: beside the cauldron (the layout's reveal spot), high enough to look over the bubbles.
func _onion_spot() -> Vector3:
	if workshop != null and workshop.layout != null:
		return workshop.layout.onion_reveal + Vector3.UP * ONION_OVER
	return workshop.onion_position() if workshop != null else Vector3.ZERO


## Wei's bench frame (where the opening planned the shelf), or straight ahead.
func _workspace() -> Transform3D:
	if workshop != null and workshop.layout != null:
		return workshop.layout.bench
	return App.reality.placement_frame()


func _exit_tree() -> void:
	App.hub = null
	if _game_paused:
		App.hold_pause(&"cauldron", false)
	Lantern.quiet = false
