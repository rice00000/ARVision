extends Node
## Signal bus (autoload "Events"): the only contract modules share.
##
## Emitters never know who listens, so any module can be unplugged without
## breaking the others. Everything a session does passes through here, which is
## also what the research log and the tests listen to.

# -- the child's input (sent by the rig's Pointers) ---------------------------

## A hand input changed. [param action] is the OpenXR action: trigger_click
## (pinch), grip_click (grasp), or menu_pressed (left-hand menu pinch).
signal button(hand: StringName, action: StringName, pressed: bool)
## The child pinched while pointing. [param target] is the virtual Target
## the ray hit, or null; the ray itself always comes along, so a trial can judge
## pointing at a real object that has no collider.
signal selected(hand: StringName, target: Target, origin: Vector3, direction: Vector3)
## Press and release on a side menu. Both belong to the target picked at press.
signal side_menu_pinch(hand: StringName, target: Target, pressed: bool)
## A fingertip entered a Target.
signal touched(hand: StringName, target: Target)
## A hand is sweeping: in [param seconds] it has gone from [param from] to
## [param to] without slowing down or turning back, at least
## Pointer.sweep_distance sideways, toward or away. Sent every tick the sweep
## goes on, so it can be answered at once. No pinch needed.
signal sweeping(hand: StringName, from: Vector3, to: Vector3, seconds: float)
## A hand that swept has slowed down and stayed slow: its sweeping is done.
signal swept(hand: StringName)
## The child asked for help (raised a hand).
signal help_requested
## A hand lost or regained tracking.
signal hand_tracking(hand: StringName, tracked: bool)

## Research recorder inputs. Object keys live for one round (or until removal).
signal trajectory_static(key: StringName, pose: Transform3D, metadata: Dictionary)
signal trajectory_dynamic(key: StringName, source: Callable, metadata: Dictionary)
signal trajectory_remove(key: StringName)
signal trajectory_marker(label: StringName, data: Dictionary)
signal tracking_recentered
signal raw_hand_button(hand: StringName, action: StringName, pressed: bool)
signal pause_changed(reason: StringName, held: bool, paused: bool)
signal round_preparing(condition: TrialCondition)
signal profile_closing

# -- what the child sees and hears --------------------------------------------

## The guide speaks. Voice shows it as a subtitle and reads it aloud.
signal said(text: String)
## A response was judged: &"good", &"bad" or &"hint". Feedback answers with a
## sound and a mark at [param at]: never colour alone.
signal feedback(kind: StringName, at: Vector3)
## A sound effect by name (modules/sound), from where it happens; [code]Vector3.INF[/code] for no place
## (screen-wide, like a scene change). Use [method play].
signal sound(cue: StringName, at: Vector3)
## How the real world is shown changed (passthrough filter, dimming, focus).
signal view_changed(view: Dictionary)

# -- measurement (sent by Trial and Session) ----------------------------------

## A round starts. [param condition] is TrialCondition.to_log(): everything it runs at.
signal trial_started(trial: StringName, condition: Dictionary)
## The child picked something in a round: [param data] has trial, round,
## target (what was asked for), picked, correct and seconds (since the round
## started, paused time not counted).
signal picked(data: Dictionary)
## A scored round is over. Abandoned rounds never send this.
signal trial_ended(skill: StringName, success: bool, data: Dictionary)
signal block_started(index: int, info: Dictionary)
signal session_finished
## A fully successful, scored level; repeats earn the same reward.
signal level_won(task: StringName, level: int, stones: int)
## False in the workshop (the hub's stones flying into the house's badge replace them; design chat, Nov 18):
## Wei's trophy and fanfare on [signal level_won] stay quiet.
var celebrate := true
signal inventory_changed
signal player_menu_requested
signal player_menu_toggled(open: bool)
## Open the menu straight at the child's room.
signal room_requested
signal home_toggled(open: bool)
## Staff tools: play Onion's room intro again (it opens the room).
signal room_intro_requested
signal room_changed(id: StringName)
signal room_repositioned
signal furniture_requested(id: StringName)
signal furniture_editing(active: bool)
signal furniture_store_requested

# -- the rest -----------------------------------------------------------------

## Real objects the CV module sees now (Array of Detection).
signal detected(detections: Array)
signal staff_tools_requested
## The facilitator panel opened or closed. Play pauses while it is open.
signal facilitator_toggled(open: bool)
signal intro_jump_requested(part: StringName)
signal intro_zones_requested
## The active scene is leaving: persistent modules clear their transient output.
signal scene_changing
## Any other fact worth a line in the research log.
signal reported(what: StringName, data: Dictionary)


## Pass [param speaker] and await to wait for its line. The player menu can pause and replay it.
func say(text: String, speaker: Node = null) -> void:
	if text.is_empty():
		return
	said.emit(text)
	if speaker == null:
		return
	var voice := App.module(&"Voice")
	if voice != null:
		while is_instance_valid(speaker) and (not speaker.can_process() or voice.speaking() == text):
			await get_tree().process_frame


func play(cue: StringName, at := Vector3.INF) -> void:
	sound.emit(cue, at)


func report(what: StringName, data: Dictionary = {}) -> void:
	reported.emit(what, data)
