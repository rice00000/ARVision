extends RefCounted
## A short reminder belongs to one step. It never queues behind other speech.

static func available() -> bool:
	var voice := App.module(&"Voice")
	return voice != null and not App.get_tree().paused and voice.speaking().is_empty()


func offer(line: String) -> bool:
	if line.is_empty() or not available():
		return false
	var voice := App.module(&"Voice")
	Events.say(line)
	voice.reminder = self
	return true


func cancel() -> void:
	var voice := App.module(&"Voice")
	if voice and voice.reminder == self:
		voice.skip()
