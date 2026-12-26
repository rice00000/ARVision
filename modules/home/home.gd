extends Module
## The player menu: close it, stop the game, pick the other game, staff tools.

const GAMES := [&"find_object", &"global_motion"]
## Above the work surface so a ray toward a table object misses the menu.
const ENTRY_OFFSET := Vector3(0.30, 0.09, -0.49)
## Megan, Nov 10: the Menu button stays at the TOP LEFT of the view (head-relative, about 24 deg left and
## 15 deg up, 0.5 m away), following the head gently instead of being left in the room and re-placed.
## It is still well above the work surface, so a ray at a table object misses it.
const ENTRY_VIEW_OFFSET := Vector3(-0.22, 0.13, -0.5)
## Polish (Nov 16): the same spot as ENTRY_VIEW_OFFSET (24 deg left, 13 deg over the gaze, 0.56 m), but never
## below the horizon: looking down at the shelf no longer pulls the Menu over its cubbies.
const ENTRY_LEFT_DEG := 30.0   # Megan, Nov 16: a bit more to the side (was 24)
## Megan, Nov 16: smaller, so it takes less of the view (its panel-header spot keeps full size).
const ENTRY_SCALE := 0.75
const ENTRY_ABOVE_GAZE_DEG := 13.0
const ENTRY_MIN_ELEVATION_DEG := 0.0
const ENTRY_DISTANCE := 0.56
## How quickly it catches up with the head (1/s); a big jump (a recentre) snaps.
const ENTRY_FOLLOW := 6.0
## How far in front of the eyes the menu panel opens, metres (was 0.48; the panel scales to look the same size).
const MENU_DISTANCE := 0.34

var is_open := false
var page := &"menu"
var _entry: UITarget
var _entry_face: StandardMaterial3D
var _panel := Node3D.new()
var _pending: StringName
var _cooldown := 0.0
var _entry_frame := Transform3D.IDENTITY
var _offscreen := 0.0


## The workshop hides the floating ☰ from the child (Megan, Nov 17: the table gear is the child's menu; the
## grown-up uses the staff page).
var hide_entry := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_entry = HomeUI.button(App.rig, &"menu_open", "Menu", "Point and pinch to open the game menu.", Vector3.ZERO, "≡")
	_entry.show_ray = false
	_entry.collision_layer = Pointer.UI_LAYER
	_entry_face = (_entry.get_node(^"Face") as MeshInstance3D).material_override as StandardMaterial3D
	_entry_face.render_priority = 5
	for text: Label3D in _entry.find_children("*", "Label3D", false, false):
		text.render_priority = 6
		text.outline_render_priority = 5
	_panel.visible = false
	add_child(_panel)
	Events.selected.connect(_select)
	Events.scene_changing.connect(close)
	_anchor_entry.call_deferred()


func _anchor_entry() -> void:
	var eye := App.head().global_transform
	var forward := Vector3(-eye.basis.z.x, 0, -eye.basis.z.z).normalized()
	_entry_frame = Transform3D(Basis.looking_at(forward), eye.origin)
	_offscreen = -1.0   # the next frame places it at the top left of the view at once


func open() -> void:
	if is_open or App.main.switching: return
	is_open = true
	App.hold_pause(&"player_menu", true)
	_update_entry()
	Events.player_menu_toggled.emit(true)
	_anchor_panel(clampf(-App.head().global_basis.z.y * 0.48, -0.16, 0.16) - 0.035)
	_panel.visible = true
	_show(&"menu")
	Events.say("Point and pinch to keep playing, or choose a game.")


func _anchor_panel(height: float) -> void:
	var eye := App.head().global_transform
	var forward := Vector3(-eye.basis.z.x, 0, -eye.basis.z.z).normalized()
	_panel.global_transform = Transform3D(Basis.looking_at(forward).scaled(Vector3.ONE * 0.8),
		eye.origin + forward * 0.48 + Vector3.UP * height)


func close() -> void:
	_pending = &""
	if is_open:
		is_open = false
		Events.player_menu_toggled.emit(false)
		_panel.visible = false
		_clear_panel()
		_anchor_entry()
	App.hold_pause(&"player_menu", false)
	_update_entry()


func _select(_hand: StringName, target: Target, _origin: Vector3, _direction: Vector3) -> void:
	if target == null or _pending != &"" or _cooldown > 0 or App.main.switching: return
	if target == _entry:
		if App.menu_active(): return
		# Keep the opening pinch out of the active trial.
		App.hold_pause(&"player_menu", true)
	elif not is_open or not _panel.is_ancestor_of(target): return
	_pending = target.id
	_activate.call_deferred()


func _activate() -> void:
	var id := _pending
	_pending = &""
	if id == &"": return
	_cooldown = 0.3
	Events.report(&"player_menu", {button = id, page = page})
	match id:
		&"menu_open": open()
		&"menu_resume": close()
		&"menu_end_practice":
			close()
			App.session.skip_block()
		&"menu_stop":
			close()
			App.session.stop()
		&"menu_back": _show(&"menu")
		&"menu_staff_tools":
			close()
			Events.staff_tools_requested.emit()
		&"menu_games":
			_show(&"games")
			Events.say("Choose a game.")
		&"menu_game_find_object", &"menu_game_global_motion":
			App.main.change_scene(StringName(String(id).trim_prefix("menu_game_")))


func _show(next: StringName) -> void:
	page = next
	_build()


## Polish V2: the subtitle shows just above the panel's top edge ([param top], panel units), not on its title.
func _subtitle_slot(top: float) -> void:
	var slot := Marker3D.new()
	slot.name = "SubtitleSlot"
	slot.position = Vector3(0, top + 0.07, 0)
	slot.add_to_group(App.SUBTITLE_SLOT)
	_panel.add_child(slot)


func _clear_panel() -> void:
	for child in _panel.get_children(): child.free()


func _build() -> void:
	if not is_open: return
	_clear_panel()
	HomeUI.box(_panel, Vector3(0.68, 0.53, 0.025), Vector3(0, 0, -0.05), HomeUI.INK)
	_subtitle_slot(0.265)
	if page == &"menu":
		HomeUI.label(_panel, "MENU", Vector3(0, 0.10, 0), 44)
		HomeUI.button(_panel, &"menu_resume", "Close", "Return to your game.", Vector3(0.265, 0.17, 0), "cross")
		HomeUI.button(_panel, &"menu_games", "Games", "Choose a game.", Vector3(0, 0, 0.02), "◎")
		# Any game in play can be left: a tired child is never stuck until its last round.
		var playing := App.session.block != null
		if playing and App.session.block.rounds < 0:
			HomeUI.button(_panel, &"menu_end_practice", "End practice", "End practice and return to the levels.", Vector3(-0.14, -0.17, 0.02))
		elif playing:
			HomeUI.button(_panel, &"menu_stop", "Stop this game", "Stop this game and go back to the levels.", Vector3(-0.14, -0.17, 0.02))
		if App.module(&"Facilitator"):
			HomeUI.button(_panel, &"menu_staff_tools", "Staff tools", "Open the staff tools.", Vector3(0.14 if playing else 0.0, -0.17, 0.02))
	else:
		HomeUI.label(_panel, "GAMES", Vector3(0, 0.10, 0), 44)
		HomeUI.button(_panel, &"menu_back", "Menu", "Back to the game menu.", Vector3(-0.265, 0.17, 0), "back")
		for i in GAMES.size():
			var scene: StringName = GAMES[i]
			var title: String = Main.SCENES[scene].title
			var at := Vector3(-0.17 + i * 0.34, -0.02, 0.02)
			if scene == App.main.current_scene:
				HomeUI.label(_panel, title + "\nPlaying now", at, 29)
			else:
				HomeUI.button(_panel, StringName("menu_game_" + scene), title, title, at, "chair" if i == 0 else "◎")


func _process(delta: float) -> void:
	_cooldown = maxf(0, _cooldown - delta)
	_update_entry()
	if _entry.visible:
		var eye := App.head().global_transform
		var goal := _entry_goal(eye)
		var facing := Basis.looking_at(goal - eye.origin, Vector3.UP)   # its face (+z) toward the eye, kept level
		if _offscreen < 0.0 or _entry_frame.origin.distance_to(goal) > 0.4:
			_entry_frame = Transform3D(facing, goal)   # first frame, or a recentre: straight there
		else:
			var k := 1.0 - exp(-ENTRY_FOLLOW * delta)
			_entry_frame = Transform3D(_entry_frame.basis.orthonormalized().slerp(facing, k), _entry_frame.origin.lerp(goal, k))
		_offscreen = 0.0
		var slot := App.player_menu_slot()
		var in_header := slot != null
		# Draw above the panel backing only while the button is in its header.
		if _entry_face.no_depth_test != in_header:
			_entry_face.no_depth_test = in_header
			for text: Label3D in _entry.find_children("*", "Label3D", false, false):
				text.no_depth_test = in_header
		_entry.global_transform = slot.global_transform if slot else Transform3D(_entry_frame.basis.scaled(Vector3.ONE * ENTRY_SCALE), _entry_frame.origin)


## Where the Menu button wants to be: left of the gaze and a little above it, never below the horizon.
func _entry_goal(eye: Transform3D) -> Vector3:
	var gaze := -eye.basis.z
	var ahead := Vector3(gaze.x, 0.0, gaze.z)
	if ahead.length_squared() < 0.0001:   # looking straight up or down: the head's up points ahead
		ahead = Vector3(eye.basis.y.x, 0.0, eye.basis.y.z) * (1.0 if gaze.y < 0.0 else -1.0)
	ahead = ahead.normalized().rotated(Vector3.UP, deg_to_rad(ENTRY_LEFT_DEG))
	var lift := maxf(asin(clampf(gaze.y, -1.0, 1.0)) + deg_to_rad(ENTRY_ABOVE_GAZE_DEG), deg_to_rad(ENTRY_MIN_ELEVATION_DEG))
	return eye.origin + (ahead * cos(lift) + Vector3.UP * sin(lift)) * ENTRY_DISTANCE


func _update_entry() -> void:
	# Polish V1: hidden only while the grown-up's setup panel shows. In the story opening it stays, in
	# play mode too (Megan, Nov 16: the Menu must be reachable in play). The left-palm pinch (M on the
	# laptop) shows the staff page's address too.
	var available := not App.menu_active() and not App.main.switching and not hide_entry
	if available:   # (never asks the scene mid-switch, when it may be gone)
		var entry := App.main.intro()
		available = entry == null or not entry.setting_up()
	if _entry.visible == available: return
	_entry.visible = available
	_entry.collision_layer = Pointer.UI_LAYER if available else 0


func _exit_tree() -> void:
	App.hold_pause(&"player_menu", false)
	if is_instance_valid(_entry): _entry.queue_free()
