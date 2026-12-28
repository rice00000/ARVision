extends Node3D
## A paw on the front edge of the pet's mat. In its menu the cauldron offers the presents put away.
## The real present stays where it was until a tracked release, so an interrupted carry costs nothing.

signal toggled(open: bool)
signal named(title: String)

const BUTTONS := preload("res://modules/companion/mat_buttons.svg")
const PAGE := 3
const POT := -1
const AWAY := -2
const GRACE := 0.12
const REACH := 0.085
const GOLD := Color("#ffce78")
const CREAM := Color("#fff5da")

var editing := false
var paw := Target.sphere(&"pet_paw", 0.05)
var more := Target.sphere(&"pet_more", 0.05)
var spots: Array[Target] = []
var stock: ImpressionRing
var _companion: Companion
var _mouth: Vector3
var _page := 0
var _paw_icon: Sprite3D
var _more_icon: Sprite3D
var _marks: Array[MeshInstance3D] = []
var _hover: Target
var _hand := &""
var _held: Node3D
var _id: StringName
var _source: int
var _dest := AWAY
var _direct: bool
var _lost := 0.0
var _released := -1.0
var _sounds := Sounds.new()
var _demo := DemoHand.new()
var _example: Node3D
var _hint_in := INF


func build(companion: Companion, frame: Transform3D, mouth: Vector3) -> void:
	name = "MatMenu"
	_companion = companion
	_companion.leaving.connect(close)
	_mouth = mouth
	global_transform = frame
	add_child(_sounds)
	add_child(_demo)
	_paw_icon = _button(paw, 0)
	paw.position = Vector3(0, 0.034, 0.097)
	paw.rotation.x = -0.92
	_more_icon = _button(more, 2)
	more.hide()
	for i in Companion.SPOTS.size():
		var spot := Target.sphere(StringName("pet_spot_%d" % i), 0.055)
		add_child(spot)
		spot.position = Companion.SPOTS[i] + Vector3.UP * 0.04
		spots.append(spot)
		var mark := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.rings = 32
		ring.ring_segments = 8
		ring.inner_radius = 0.047
		ring.outer_radius = 0.056
		mark.mesh = ring
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var light := StandardMaterial3D.new()
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mark.material_override = light
		mark.position.y = -0.029
		spot.add_child(mark)
		_marks.append(mark)
	set_available(false)


func _button(target: Target, frame: int) -> Sprite3D:
	add_child(target)
	var icon := Sprite3D.new()
	icon.texture = BUTTONS
	icon.hframes = 3
	icon.frame = frame
	icon.pixel_size = 0.094 / 256
	icon.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	target.add_child(icon)
	return icon


func set_available(available: bool) -> void:
	if not available and editing:
		close()
	visible = available
	paw.collision_layer = Pointer.TARGET_LAYER if available else 0
	for i in spots.size():
		spots[i].collision_layer = Pointer.TARGET_LAYER if available and (editing or _companion.stands[i] != null) else 0
		_marks[i].visible = editing
	more.collision_layer = Pointer.TARGET_LAYER if editing and more.visible else 0


func _open() -> void:
	editing = true
	_companion.arrange(true)
	toggled.emit(true)
	_paw_icon.frame = 1
	_page = 0
	var eye := App.head().global_position
	stock = ImpressionRing.make(self, [] as Array[Impression], ImpressionRing.spot(_mouth, eye), eye, _mouth)
	stock.hovered.connect(func(piece: Impression) -> void: named.emit(piece.label()))
	_refresh()
	if stock.impressions.is_empty():
		Events.play(&"menu_open", _mouth)
		PlaceSignal.play(self, _mouth)
		_hint_in = 4.0   # no bubbles yet: show how the first one gets into the brew


func close() -> void:
	if not editing:
		return
	_stop_demo()
	_cancel()
	editing = false
	_companion.arrange(false)
	_paw_icon.frame = 0
	stock.hide()
	stock.queue_free()
	stock = null
	more.hide()
	toggled.emit(false)


## Raising a hand shows one carry without touching the saved places or earning a present.
func demonstrate() -> void:
	if _held != null or stock.turning or _example != null:
		return
	_hint_in = INF
	var item := stock.leader()
	var spot := maxi(0, _companion.layout.slots.find(&""))
	var from: Vector3
	var to: Vector3
	var id: StringName
	if item != null:
		from = item.target.global_position
		to = spots[spot].global_position
		id = item.kind
	else:
		spot = _companion.stands.find_custom(func(stand: Node3D) -> bool: return stand != null)
		if spot < 0:
			return
		from = spots[spot].global_position
		to = _mouth
		id = _companion.layout.slots[spot]
	_example = Node3D.new()
	add_child(_example)
	_example.global_position = from
	var model := Companion.stand_model(ItemDef.find(id), Companion.PRESENT_SIZE, _example, true)
	_demo.carry(model, _example.global_transform, Transform3D(global_basis, to))
	named.emit(ItemDef.find(id).title)


func _stop_demo() -> void:
	_hint_in = INF
	if _example != null:
		_demo.stop()
		_example.free()
		_example = null


func _refresh(with_sound := true) -> void:
	var items := _companion.layout.stored(_companion.presents)
	if _page >= items.size():
		_page = 0
	var pieces: Array[Impression] = []
	for id in items.slice(_page, _page + PAGE):
		pieces.append(Impression.make_item(ItemDef.find(id)))
	stock.show_games(pieces, (pieces.size() - 1) / 2)
	more.visible = items.size() > PAGE
	if not pieces.is_empty():
		stock.rise(_mouth, 0.42, with_sound)


## Fingertips near the mat take precedence over a ray pointing at something beyond it.
func _target(pointer: Pointer) -> Target:
	if not pointer.tracked() or not pointer.ui_available or pointer.aimed is UITarget:
		return null
	var at := pointer.grip().origin
	var best: Target
	var reach := REACH
	for target: Target in spots + [paw, more]:
		if target.collision_layer == 0:
			continue
		var gap := at.distance_to(target.global_position)
		if gap < reach:
			best = target
			reach = gap
	if best != null:
		return best
	if is_instance_valid(pointer.aimed) and pointer.aimed.collision_layer != 0 and (pointer.aimed == paw or pointer.aimed == more or pointer.aimed in spots):
		return pointer.aimed
	if editing:
		var piece: Impression = ImpressionRing.focus_of(stock.impressions, [pointer]).piece
		if piece != null:
			return piece.target
	return null


## Returns true if this pinch belongs to the mat (including an empty pinch while arranging).
func pinch(side: StringName, pressed: bool, target: Target = null) -> bool:
	if not visible:
		return false
	var pointer := App.rig.pointer(side)
	if _held != null:
		if side == _hand:
			_released = -1.0 if pressed else 0.0
			if not pressed and pointer.tracked():
				_follow(pointer)
		return true
	if not pressed:
		return false
	if target == null:
		target = _target(pointer)
	if target == paw:
		if editing:
			close()
			Events.play(&"menu_close", _mouth)
		else:
			_open()
		return true
	var spot := spots.find(target)
	if not editing:
		if spot >= 0:
			_companion.use_present(spot)
		return spot >= 0
	if stock.turning:
		return true
	_stop_demo()
	if target == more and more.visible:
		_page += PAGE
		_refresh()
	elif spot >= 0 and _companion.stands[spot] != null:
		_take(pointer, target, _companion.layout.slots[spot], spot)
	else:
		var piece := stock.impression_for(target)
		if piece != null:
			_take(pointer, target, piece.kind, POT)
	return true


func _take(pointer: Pointer, target: Target, id: StringName, source: int) -> void:
	_companion.watch(target.global_position)
	_hand = pointer.side
	_source = source
	_id = id
	_direct = pointer.grip().origin.distance_to(target.global_position) < 0.13
	_held = Node3D.new()
	add_child(_held)
	Companion.stand_model(ItemDef.find(id), Companion.PRESENT_SIZE, _held, true)
	if source >= 0:
		_companion.stands[source].hide()
	stock.hide()
	more.hide()
	_lost = 0.0
	_released = -1.0
	Events.play(&"grab", target.global_position)
	_follow(pointer)


## A near grab follows the pinch. For a distant grab, project the ray onto the table or the pot.
func _follow(pointer: Pointer) -> void:
	var at := pointer.grip().origin
	# DesktopDriver holds a fixed depth after a click. Its ray starts at the eye and can
	# reach a back place even when the bubble was much nearer than the table.
	var ray := -pointer.global_basis.z
	var eye := App.head().global_position
	var mouse := App.xr == null and (pointer.global_position - eye).cross(ray).length() < 0.001
	if not _direct or mouse:
		var origin := eye if mouse else pointer.global_position
		var rim := origin + ray * maxf(0.0, ray.dot(_mouth - origin))
		var hit: Variant = Plane(Vector3.UP, global_position.y + 0.04).intersects_ray(origin, ray)
		at = hit if hit != null and origin.distance_to(hit) < 1.4 else origin + ray * 0.45
		if rim.distance_to(_mouth) < 0.10:
			at = rim
	if not at.is_finite():
		_dest = AWAY
		return
	var nearest := 0.095
	_dest = AWAY
	if absf(at.y - global_position.y) < 0.20:
		for i in spots.size():
			var gap := (spots[i].global_position - at).slide(Vector3.UP).length()
			if gap < nearest:
				nearest = gap
				_dest = i
	if _source >= 0 and at.distance_to(_mouth) < 0.15 and _dest == AWAY:
		_dest = POT
	_held.global_position = at
	if _dest >= 0:
		_held.global_position = spots[_dest].global_position + Vector3.UP * 0.075
	elif _dest == POT:
		_held.global_position = _mouth + Vector3.UP * 0.075
	_companion.watch(_held.global_position)


func _cancel() -> void:
	if _held == null:
		return
	if _source >= 0 and _source < _companion.stands.size() and is_instance_valid(_companion.stands[_source]):
		_companion.stands[_source].show()
	_held.free()
	_held = null
	_dest = AWAY
	stock.show()
	more.visible = _companion.layout.stored(_companion.presents).size() > PAGE
	if _companion.is_here():
		_companion.done_asking()


func _drop() -> void:
	var dest := _dest
	var from := _held.global_position
	_cancel()
	if dest == AWAY or not _companion.put(_id, _source, dest):
		Events.play(&"drop", from)
		return
	if dest == POT:
		_sink(from)
	else:
		PlaceSignal.play(self, _companion.stands[dest].global_position, Vector3.UP, 0.06, false)
		_companion.use_present(dest)
	if dest == POT or _source == POT:
		_refresh(false)   # hear the gift land or sink, without the menu opening sound on top


func _sink(from: Vector3) -> void:
	var gift := Node3D.new()
	add_child(gift)
	Companion.stand_model(ItemDef.find(_id), Companion.PRESENT_SIZE, gift, true)
	gift.global_position = from
	_sounds.play(&"brew_sink", _mouth)
	var flight := gift.create_tween().set_parallel()
	flight.tween_property(gift, "global_position", _mouth, Sounds.BREW_LAND).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	flight.tween_property(gift, "scale", Vector3.ONE * 0.05, Sounds.BREW_LAND)
	flight.chain().tween_callback(gift.queue_free)
	PlaceSignal.play(self, _mouth, Vector3.UP, 0.08, false)


func glow() -> float:
	return 1.0 if _dest == POT else 0.45 if _held != null and _source >= 0 else 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	if editing and _hint_in < INF:
		_hint_in -= delta
		if _hint_in <= 0.0:
			demonstrate()
	if _held != null:
		var pointer := App.rig.pointer(_hand)
		if not pointer.tracked() or not pointer.grip().is_finite():
			_lost += delta
			if _lost > GRACE or _released >= 0.0:
				_cancel()
		elif _released >= 0.0:
			_released += delta
			if _released >= GRACE:
				_drop()
		else:
			_lost = 0.0
			_follow(pointer)
	if editing and more.visible:
		more.global_position = stock.global_position - Vector3.UP * 0.16
		more.look_at(App.head().global_position, Vector3.UP, true)
	var focus: Target
	if _held == null:
		for side in PalmOffer.SIDES:
			focus = _target(App.rig.pointer(side))
			if focus != null:
				break
	if focus != _hover:
		_hover = focus
		if focus != null and (focus == paw or focus == more or focus in spots):
			Events.play(&"ui_hover", focus.global_position)
			if focus in spots and _companion.stands[spots.find(focus)] != null:
				named.emit(ItemDef.find(_companion.layout.slots[spots.find(focus)]).title)
	_paw_icon.scale = Vector3.ONE * (1.16 if focus == paw else 1.0)
	_more_icon.scale = Vector3.ONE * (1.16 if focus == more else 1.0)
	for i in spots.size():
		var hot := _dest == i or focus == spots[i]
		_marks[i].visible = editing or hot
		_marks[i].scale = Vector3.ONE * (1.18 if hot else 1.0)
		(_marks[i].material_override as StandardMaterial3D).albedo_color = GOLD if hot else CREAM
