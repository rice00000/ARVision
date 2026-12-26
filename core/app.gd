extends Node
## App lifecycle (autoload "App"): XR start, the pieces of main.tscn, module
## lookup and pause.
##
## Without an OpenXR runtime the app still runs: main.tscn then simulates the
## room and the desktop driver moves the hands (see SimReality, DesktopDriver).

const PLAYER_MENU_SLOT := &"player_menu_slot"
## Where a subtitle goes while a panel is open (a Marker3D just above the panel; see Voice._place).
const SUBTITLE_SLOT := &"subtitle_slot"

## The OpenXR interface, or null when there is no runtime.
var xr: OpenXRInterface
## Set by main.tscn's pieces as they become ready.
var main: Main
var rig: Rig
var reality: Reality
var stage: Node3D
var session: Session
var world: World
## The workshop's hub while the child is in it, else null.
var hub: WorkshopController
## Synthetic hands when there is no headset (desktop and tests). Null in XR.
var sim_input: SimInput

## Who holds the world paused (&"facilitator": staff, from their page; &"headset": its menu is open; &"off_head":
## nobody wears it, so no round runs on alone while the headset stays awake). Paused while anyone does.
var _pause_holds: Dictionary[StringName, bool] = {}


func _ready() -> void:
	Events.headset_off.connect(_worn.bind(false))
	Events.headset_worn.connect(_worn.bind(true))
	var openxr := XRServer.find_interface("OpenXR") as OpenXRInterface
	if openxr == null or not openxr.is_initialized():
		return
	xr = openxr
	get_viewport().use_xr = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED) # the headset paces frames
	xr.session_begun.connect(func() -> void:
		Engine.physics_ticks_per_second = roundi(xr.display_refresh_rate))
	xr.session_visible.connect(hold_pause.bind(&"headset", true)) # system menu on top
	xr.session_focussed.connect(hold_pause.bind(&"headset", false))


func _worn(on: bool) -> void:
	hold_pause(&"off_head", not on)
	Events.report(&"headset", {worn = on})


## True when the headset can show the real world behind the app.
func has_passthrough() -> bool:
	return xr != null and xr.get_supported_environment_blend_modes().has(XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND)


## The plugged-in module named [param module_name] (its node name under
## Main/Modules), or null when it was unplugged.
func module(module_name: StringName) -> Node:
	for node in get_tree().get_nodes_in_group(Module.GROUP):
		if node.name == module_name:
			return node
	return null


func head() -> XRCamera3D:
	return rig.head


## The pose of the player Menu button, when a panel reserves space for it.
func player_menu_slot() -> Marker3D:
	return get_tree().get_first_node_in_group(PLAYER_MENU_SLOT) as Marker3D


## The open panel's subtitle spot, or null when no panel reserves one.
func subtitle_slot() -> Marker3D:
	for slot: Marker3D in get_tree().get_nodes_in_group(SUBTITLE_SLOT):
		if slot.is_visible_in_tree():
			return slot
	return null


func menu_active() -> bool:
	return menu_layer() != 0


func menu_layer() -> int:
	if _pause_holds.has(&"player_menu") or _pause_holds.has(&"facilitator") or _pause_holds.has(&"handover"):
		return Pointer.MENU_LAYER
	return Pointer.SIDE_MENU_LAYER if _pause_holds.has(&"cauldron") else 0


## Pauses the world for [param who] ([param on]) or lets go of that pause.
func hold_pause(who: StringName, on: bool) -> void:
	if _pause_holds.has(who) == on:
		return
	if on:
		_pause_holds[who] = true
	else:
		_pause_holds.erase(who)
	get_tree().paused = not _pause_holds.is_empty()
	Events.pause_changed.emit(who, on, get_tree().paused)


func pause_reasons() -> Array:
	return _pause_holds.keys()
