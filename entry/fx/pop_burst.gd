class_name PopBurst
extends Node3D
## Hello's playful pop (Effects chat, Nov 17; Megan approved "Playful Pop + subtle clockwork magic"):
## as Onion pops out of the cauldron (pop A), a few small bubbles of the brew lift off the mouth, drift
## up past Onion, swell a little and fade. Seven bubbles, about a second, no flash, nothing near
## the eyes.

## circle_01 of Kenney's Particle Pack (CC0), made white and 1.9 times as strong: theirs is a dim grey made for
## additive blending, and vanishes on a light table.
const BUBBLE := preload("res://entry/fx/kenney/bubble.png")
const COUNT := 7
const SECONDS := 1.2   # was 0.9: the bubbles need the time to clear Onion (build chat, Nov 17)
const TINT := Color(0.86, 0.97, 0.88)   # the sage brew, lightened


## Bubbles from [param mouth] (the brew's middle) under [param parent]; frees itself.
static func play(parent: Node, mouth: Vector3, radius := 0.04, seed := 1) -> PopBurst:
	var burst := PopBurst.new()
	burst.name = "pop_burst"
	parent.add_child(burst)
	burst.global_position = mouth
	burst._start(radius, seed)
	return burst


func _start(radius: float, seed: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed
	for i in COUNT:
		var bubble := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * random.randf_range(0.018, 0.032)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.albedo_texture = BUBBLE
		material.albedo_color = Color(TINT, 0.0)
		quad.material = material
		bubble.mesh = quad
		bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bubble)
		var angle := TAU * i / COUNT + random.randf_range(-0.3, 0.3)
		# From the rim, drifting outward: Onion fills the middle of the mouth as it pops up, and hid
		# bubbles that started inside 70 % of the radius (build chat, Nov 17, seen in the opening).
		var start := Vector3(cos(angle), 0.0, sin(angle)) * radius * random.randf_range(0.8, 1.0) + Vector3.UP * 0.01
		var end := start * 2.6 + Vector3.UP * random.randf_range(0.10, 0.15)   # clear of Onion, still far below the eyes
		bubble.position = start
		bubble.scale = Vector3.ONE * 0.6
		var delay := random.randf_range(0.0, 0.12)
		var seconds := SECONDS * random.randf_range(0.75, 1.0)
		var tween := create_tween().set_parallel()
		tween.tween_property(bubble, "position", end, seconds).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(bubble, "scale", Vector3.ONE * 1.1, seconds).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(material, "albedo_color:a", 0.85, seconds * 0.2).set_delay(delay)
		tween.tween_property(material, "albedo_color:a", 0.0, seconds * 0.8).set_delay(delay + seconds * 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	var done := create_tween()
	done.tween_interval(SECONDS + 0.2)
	done.tween_callback(queue_free)
