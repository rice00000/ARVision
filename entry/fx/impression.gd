class_name Impression
extends Node3D
## The small, solid stand-in for one hub activity (Effects chat, Nov 17): what the child touches to choose
## it. Big (12-16 cm), solid, one strong colour each with a dark outline, and a silhouette of its own, so
## telling them apart is never a vision test: the shelf is a square frame, the dots a cloud,
## the cup a cup with a handle. Their sounds differ too (see [method touched]).
##
## The hub asks for one through [method make] from [code]Summonable.make_impression()[/code]. In the
## hub they float in a ring above the cauldron ([ImpressionRing], Megan Nov 17): a soft halo behind the
## front one (waiting), a softer one on any the hand aims at or comes near ([method set_near]).

## What stands for each game: what the child will handle in it; and the paused game's ✕ and ▶ (tools/models/games.py).
const PIECES: Dictionary[StringName, PackedScene] = {
	&"shelf": preload("res://content/games/shelf.glb"), &"dots": preload("res://content/games/dots.glb"),
	&"turn_to_fit": preload("res://content/games/turn_to_fit.glb"), &"butterflies": preload("res://content/games/butterflies.glb"),
	&"real_life": preload("res://content/games/real_life.glb"), &"odd_color": preload("res://content/games/odd_color.glb"),
	&"stir": preload("res://content/games/stir.glb"), &"play_ball": preload("res://content/games/play_ball.glb"),
	&"stop": preload("res://content/games/stop.glb"), &"resume": preload("res://content/games/resume.glb"),
}

## A key of [constant PIECES] or an item's id.
var kind := &""
## The pet or present it stands for, or null: a game.
var item: ItemDef
## The single level this bubble represents, if any.
var level: TaskLevel
## The shelf piece's rows (1..4): it grows a row with each shelf level finished (design chat, Nov 18).
var rows := 2
## The size it stands at (the mesh's own size is its full size).
var size := Vector3.ONE

var _waiting := 0.0
var _near := 0.0
var _piece: Node3D          # a game's own model
var _alive := 0.0           # seconds a hand has been near
var _pet: AnimationPlayer   # a pet's clips: the one the hand aims at asks to be chosen
var _sounds: Sounds
var _halo: MeshInstance3D
var _halo_light: StandardMaterial3D
var _body: Node3D
## Its bubble in the hub's menu: a solid pale disc behind the piece with a dark rim. Null until [method add_bubble].
var bubble: Node3D
var _difficulty_bar: MeshInstance3D
## The hover cue (Megan, Nov 18 5:29, option B): a warm glow round the outside of the bubble, its rim turning gold,
## and the bubble swelling a little ([member swell], applied by the ring). The old halo sat behind the frost, unseen.
const HOVER_GOLD := Color(0.79, 0.54, 0.12)          # the rim at full hover (#C98A1E)
const HOVER_BRASS := Color(1.0, 0.80, 0.38)          # the difficulty arc
const HOVER_SWELL := 0.08                            # +8 % at full hover
var _rim_light: ShaderMaterial
var _outer_glow: MeshInstance3D
var _outer_glow_light: ShaderMaterial
## 0..1, eased toward how near the hand is: the ring scales the bubble by 1 + HOVER_SWELL * swell.
var swell := 0.0
## The size the ring last placed it at (before the swell).
var base_size := 0.0
## What a pinch or touch hits: id [code]impression_<kind>[/code] (the hub hears it through
## [signal Events.selected] / [signal Events.touched] and passes it to [method ImpressionRing.press]).
var target: Target
## The target's layer while the piece is visible.
var target_layer := Pointer.TARGET_LAYER

const OUTLINE := Color(0.06, 0.05, 0.05)
const GLOW := Color(1.0, 0.86, 0.55)


## A new impression of [param of_kind], standing on its base at its origin, front (+Z) to the child.
static func make(of_kind: StringName) -> Impression:
	var impression := Impression.new()
	impression.kind = of_kind
	impression.name = "impression_%s" % of_kind
	impression._body = Node3D.new()
	impression.add_child(impression._body)
	if PIECES.has(of_kind):
		impression._piece = PIECES[of_kind].instantiate()
		impression._piece.position = MIDDLE
		impression._body.add_child(impression._piece)
		impression.set_rows(2)
	impression._make_halo()
	impression.target = Target.sphere(StringName("impression_%s" % of_kind), 0.1)
	impression.target.position.y = 0.075
	impression.add_child(impression.target)
	return impression


func _ready() -> void:
	if item != null:
		var stand := Node3D.new()
		stand.position = MIDDLE
		stand.rotation.x = 0.0 if item.kind == ItemDef.Kind.PET else 0.4   # flat things show their top
		_body.add_child(stand)
		var model := Companion.stand_model(item, ITEM_SIZE, stand, true)
		if item.kind == ItemDef.Kind.PRESENT:   # a ball as big as a bowl, not as wide
			var seen := HomeUI.bounds_of(stand).size
			stand.scale = Vector3.ONE * clampf(0.78 * seen.x / sqrt(seen.x * seen.y), 0.78, 1.0)
		else:
			_pet = CompanionPet.clips(model)
			_pet.play(&"idle")
			_pet.seek(randf() * _pet.current_animation_length)   # never three blinking as one
	visibility_changed.connect(_sync_target)
	_sync_target()


func _sync_target() -> void:
	target.collision_layer = target_layer if is_visible_in_tree() else 0


## A pet or a present to choose ([param what]).
static func make_item(what: ItemDef) -> Impression:
	var impression := make(what.id)
	impression.item = what
	return impression


## Its base on the table, metres (x across, y = depth), for the hub's spacing.
static func footprint(of_kind: StringName) -> Vector2:
	match of_kind:
		&"shelf":
			return Vector2(0.16, 0.08)
		&"dots":
			return Vector2(0.19, 0.05)
		&"turn_to_fit":
			return Vector2(0.16, 0.12)
		&"stop", &"resume":
			return Vector2(0.12, 0.03)
		&"butterflies":
			return Vector2(0.15, 0.04)
	return Vector2(0.16, 0.16)


## The soft halo behind it while it waits to be chosen (the ring's front one); 0 = off.
func set_waiting(strength: float) -> void:
	_waiting = clampf(strength, 0.0, 1.0)
	_update_halo()


## 0..1 as the hand aims at it or comes close (the "that one" cue): a softer halo, on any choice,
## side ones too. Choosing stays a press.
func set_near(amount: float) -> void:
	_near = clampf(amount, 0.0, 1.0)
	_update_halo()
	if _pet != null:
		_pet.play(&"ask" if _near > 0.5 else &"idle", 0.2)


## Just its own sound (the ring plays it when a turn brings this one to the front). A present has its sound when it
## lands by the pet.
func sound() -> void:
	if item != null:
		if item.kind == ItemDef.Kind.PET:
			Events.play(StringName("%s_ask" % item.id), global_position)
		return
	if _sounds == null:
		_sounds = Sounds.new()
		add_child(_sounds)
	_sounds.play(StringName("impression_%s" % kind), global_position)


## The child chose it: its own sound and a short warm pulse, the "I heard you" acknowledgement.
func touched() -> void:
	sound()
	var pulse := create_tween()
	pulse.tween_property(_body, "scale", Vector3.ONE * 1.08, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	pulse.tween_property(_body, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_SINE)
	PlaceSignal.play(self, global_position, Vector3.UP, 0.1, false)


func _update_halo() -> void:
	if bubble != null and _rim_light != null:
		_outer_glow.visible = _near > 0.01
		_outer_glow_light.set_shader_parameter(&"strength", _near)
		_rim_light.set_shader_parameter(&"colour", INK.lerp(HOVER_GOLD, _near))
	var alpha := 0.5 * _waiting + 0.3 * _near
	_halo.visible = alpha > 0.0
	_halo_light.albedo_color.a = alpha


# --- The bubble (the hub's menu, Megan Nov 18) -----------------------------------------------------

const BUBBLE_RADIUS := 0.125        # round the piece's middle (pieces 12-16 cm wide, up to 8 cm deep: they fit inside from any side; Megan, Nov 18: the shelf poked out at 0.11)
const MIDDLE := Vector3(0.0, 0.075, 0.0)
const DIFFICULTY_ARC := preload("res://entry/fx/bubble_difficulty.gdshader")
const RIM := preload("res://entry/fx/bubble_rim.gdshader")
const INSIDE := preload("res://entry/fx/bubble_inside.gdshader")
const FROST := Color(0.96, 0.97, 0.96)
const BEHIND_PET := Color(0.09, 0.23, 0.27)       # dark: the white panda, the orange dog and the pale cat all stand out
const BEHIND_PRESENT := Color(0.23, 0.12, 0.27)   # dark too, for bright presents; not the games' white
const POP_DROPS := 7
const ITEM_SIZE := 0.145             # a pet's or a present's longest side
## What the chosen bubble's title says (and the sound label).
const TITLES := {&"shelf": "Find Objects", &"dots": "The Dots", &"turn_to_fit": "Turn to Fit", &"butterflies": "Butterflies",
		&"real_life": "Everyday Objects", &"odd_color": "Odd Color", &"stir": "Hidden Shapes", &"play_ball": "Play Ball",
		&"stop": "Stop", &"resume": "Keep playing"}
const INK := Color(0.114, 0.114, 0.133)   # #1D1D22 (design chat, Nov 18)


## Its name, shown and said.
func label() -> String:
	return item.title if item != null else title_for(kind)


## The name shown and said for [param of_kind].
static func title_for(of_kind: StringName) -> String:
	return TITLES.get(of_kind, String(of_kind).capitalize())


## Puts the piece in its menu bubble: a solid pale disc behind it and a dark rim, so it stands out from any wall
## (nothing see-through: telling overlapping things apart is what these children find hard).
func add_bubble() -> void:
	if bubble != null:
		return
	bubble = Node3D.new()
	bubble.name = "bubble"
	add_child(bubble)
	bubble.position = MIDDLE
	var inside := ShaderMaterial.new()
	inside.shader = INSIDE
	inside.set_shader_parameter(&"colour", FROST if item == null else BEHIND_PET if item.kind == ItemDef.Kind.PET else BEHIND_PRESENT)
	inside.set_shader_parameter(&"radius", BUBBLE_RADIUS)
	var disc := _disc(BUBBLE_RADIUS, inside)
	disc.position.z = -0.045
	bubble.add_child(disc)
	var rim := MeshInstance3D.new()
	rim.name = "rim"
	var torus := TorusMesh.new()
	torus.inner_radius = BUBBLE_RADIUS * 0.88
	torus.outer_radius = BUBBLE_RADIUS * 1.04
	torus.rings = 48
	torus.ring_segments = 12
	rim.mesh = torus
	_rim_light = ShaderMaterial.new()
	_rim_light.shader = RIM
	_rim_light.set_shader_parameter(&"colour", INK)
	rim.material_override = _rim_light
	rim.rotation.x = PI * 0.5   # round the disc's edge
	rim.position.z = -0.045
	bubble.add_child(rim)
	_outer_glow = _make_outer_glow()
	bubble.add_child(_outer_glow)
	(target.get_child(0) as CollisionShape3D).shape.set(&"radius", BUBBLE_RADIUS)   # the whole bubble answers
	if level != null and level.ladder():
		_refresh_difficulty_bar()
		Events.reported.connect(_on_difficulty_changed)


func _on_difficulty_changed(what: StringName, _data: Dictionary) -> void:
	if what == &"step" or what == &"step_set":
		_refresh_difficulty_bar()


## A gold arc under the picture shows how far up this level's ladder the child is.
func _refresh_difficulty_bar() -> void:
	if Ladders.rounds(level.ladder()) == 0:
		return
	if _difficulty_bar == null:
		_difficulty_bar = MeshInstance3D.new()
		_difficulty_bar.name = "DifficultyBar"
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * BUBBLE_RADIUS * 2.0
		_difficulty_bar.mesh = quad
		var paint := ShaderMaterial.new()
		paint.shader = DIFFICULTY_ARC
		paint.set_shader_parameter(&"track_colour", INK)
		paint.set_shader_parameter(&"fill_colour", HOVER_BRASS)
		_difficulty_bar.material_override = paint
		_difficulty_bar.position.z = 0.025
		_difficulty_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bubble.add_child(_difficulty_bar)
	var paint := _difficulty_bar.material_override as ShaderMaterial
	paint.set_shader_parameter(&"progress", Ladders.climbed(level.ladder()))


## The hover glow: a soft warm ring just outside the bubble's rim, fading out over ~6 cm (at scale 1).
func _make_outer_glow() -> MeshInstance3D:
	var glow := MeshInstance3D.new()
	glow.name = "hover_glow"
	var quad := QuadMesh.new()
	var reach := BUBBLE_RADIUS * 1.5
	quad.size = Vector2.ONE * reach * 2.0
	glow.mesh = quad
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 colour : source_color = vec4(1.0, 0.78, 0.44, 1.0);
uniform float strength = 0.0;
uniform float inner = 0.66;   // the rim, as a share of the quad's half-width
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float ring = smoothstep(inner - 0.03, inner + 0.01, d) * (1.0 - smoothstep(inner, 1.0, d));
	ALBEDO = colour.rgb;
	ALPHA = colour.a * strength * 0.85 * ring;
}
"""
	_outer_glow_light = ShaderMaterial.new()
	_outer_glow_light.shader = shader
	_outer_glow_light.set_shader_parameter(&"inner", BUBBLE_RADIUS * 0.99 / reach)
	glow.material_override = _outer_glow_light
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position.z = -0.05
	glow.visible = false
	return glow


## The chosen bubble pops (Megan, Nov 18): it swells a little and bursts into a ring of small droplets
## that fly out a few centimetres and vanish (~0.3 s), with a bright pop. The piece stays still in place.
func pop() -> void:
	if bubble == null:
		return
	if _sounds == null:
		_sounds = Sounds.new()
		add_child(_sounds)
	_sounds.play(&"bubble_pop", global_position)
	var drops := Node3D.new()
	drops.name = "pop_drops"
	add_child(drops)
	drops.position = MIDDLE
	var drop_light := _lit(FROST)
	for i in POP_DROPS:
		var drop := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.009
		ball.height = 0.018
		drop.mesh = ball
		drop.material_override = drop_light
		var angle := TAU * i / POP_DROPS + 0.3
		drop.position = Vector3(cos(angle), sin(angle), 0.0) * BUBBLE_RADIUS * 0.95
		drops.add_child(drop)
	var burst := create_tween()
	burst.tween_method(func(k: float) -> void:
		for i in drops.get_child_count():
			var angle := TAU * i / POP_DROPS + 0.3
			var drop := drops.get_child(i) as Node3D
			drop.position = Vector3(cos(angle), sin(angle), 0.0) * BUBBLE_RADIUS * lerpf(0.95, 1.45, k)
			drop.scale = Vector3.ONE * (1.0 - k), 0.0, 1.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	burst.tween_callback(drops.queue_free)
	var tween := create_tween()
	tween.tween_property(bubble, "scale", Vector3.ONE * 1.12, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		bubble.visible = false
		bubble.scale = Vector3.ONE)


## The bubble back (after a pop), for the next time the menu opens.
func reset_bubble() -> void:
	if bubble != null:
		bubble.visible = true


func _disc(radius: float, light: Material) -> MeshInstance3D:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.001
	mesh.radial_segments = 48
	disc.mesh = mesh
	disc.material_override = light
	disc.rotation.x = PI * 0.5   # faces +Z, the child
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return disc


static func _flat(colour: Color) -> StandardMaterial3D:
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = colour
	return light


# --- Looks ---------------------------------------------------------------------------------------

## The shelf has [param count] rows (1..4), over [param seconds] (0 = at once), from its middle.
func set_rows(count: int, seconds := 0.0) -> void:
	if kind != &"shelf":
		return
	rows = clampi(count, 1, 4)
	for i in 4:
		_piece.get_node("Rows%d" % (i + 1)).visible = i + 1 == rows
	if seconds > 0.0:
		_piece.scale.y = 0.8
		create_tween().tween_property(_piece, "scale:y", 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## The piece the hand is near comes alive: the butterfly's wings beat, the others sway.
func _process(delta: float) -> void:
	if _piece == null:
		return
	_alive += delta * _near
	if kind == &"butterflies":
		var beat := 0.55 * (1.0 - cos(_alive * 9.0)) * 0.5
		(_piece.get_node(^"Left") as Node3D).rotation.y = beat
		(_piece.get_node(^"Right") as Node3D).rotation.y = -beat
	else:
		_piece.rotation.y = 0.22 * sin(_alive * 3.0)


## How faded the piece and its bubble are (the help tour dims what it isn't showing: 0 = full, 0.5 = half).
func set_dim(amount: float) -> void:
	for mesh: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if mesh != _halo:
			mesh.transparency = clampf(amount, 0.0, 1.0)


func _make_halo() -> void:
	_halo = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.3
	_halo_light = StandardMaterial3D.new()
	_halo_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_light.albedo_color = Color(GLOW, 0.0)
	_halo_light.albedo_texture = Onion.soft_dot()
	quad.material = _halo_light
	_halo.mesh = quad
	_halo.position = Vector3(0.0, 0.075, -0.06)   # behind its middle: it glows round the edges
	_halo.visible = false
	add_child(_halo)


# --- Helpers -------------------------------------------------------------------------------------

## A plain lit colour with a dark outline drawn behind it (an inverted hull, 5 mm).
static func _lit(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.6
	var outline := _flat(OUTLINE)
	outline.cull_mode = BaseMaterial3D.CULL_FRONT
	outline.grow = true
	outline.grow_amount = 0.005
	material.next_pass = outline
	return material
