extends RefCounted
## Onion follows the real moving notebook. The desk's own teaching hand handles pickup,
## movement and release, so the child can join in before the invitation finishes.

const WATCH := "Watch me. I pinch the notebook, move it to its picture, and let go."
const TURN := "Your turn. Pinch the notebook and move it to its picture."
const RELEASE := "Open your fingers over the picture."

var _guide: Workshop
var _invite: Tween
var _cue := preload("res://core/spoken_cue.gd").new()


static func needed(round_condition: TrialCondition) -> bool:
	if round_condition.probe or round_condition.step == 0 or round_condition.round_index != 0:
		return false
	var block := App.session.block
	return block != null and block.ladder != null and not Ladders.held(block.ladder) and Ladders.rounds(block.ladder) == 0


func watch(model: Node3D) -> void:
	if App.hub:
		_guide = App.hub.workshop
		if _guide:
			_guide.attend(model)
	Events.say(WATCH)
	_invite = model.create_tween()
	_invite.tween_interval(Trial.SHOW_HELP_AFTER + DemoHand.CARRY_BACK + DemoHand.FADE_SECONDS)
	_invite.tween_callback(func() -> void: _cue.offer(TURN))


func taken() -> void:
	if not _invite:
		return
	_invite.kill()
	_invite = null
	_cue.cancel()
	Events.say(RELEASE)


func cheer() -> void:
	if is_instance_valid(_guide):
		_guide.cheer()


func stop() -> void:
	if _invite:
		_invite.kill()
	_cue.cancel()
	if is_instance_valid(_guide):
		_guide.attend(null)
	var voice := App.module(&"Voice")
	if voice and voice.speaking() in [WATCH, RELEASE]:
		voice.skip()
