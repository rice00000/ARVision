extends Module
## Logs how smoothly the headset runs, a line a minute (`frame_rate`, docs/testing.md): a stuttering picture makes a
## child sick and a moving stimulus wrong, and nobody beside them can see it. Only on the headset.

const EVERY := 60.0

var _frames := 0
var _late := 0
var _slowest := 0.0
var _slowest_script := 0.0
var _since := 0.0


func _ready() -> void:
	set_process(App.xr != null)
	Events.profile_closing.connect(_start_again)   # a minute belongs to one child


func _process(_delta: float) -> void:
	count(Performance.get_monitor(Performance.TIME_PROCESS), get_process_delta_time() / Engine.time_scale, App.xr.display_refresh_rate)


## One frame that took [param seconds], its scripts [param script_seconds] of it, on a display of [param rate] Hz.
func count(script_seconds: float, seconds: float, rate: float) -> void:
	_frames += 1
	_since += seconds
	_slowest = maxf(_slowest, seconds)
	_slowest_script = maxf(_slowest_script, script_seconds)
	if seconds > 1.5 / rate:
		_late += 1
	if _since < EVERY:
		return
	var data := {fps = snappedf(_frames / _since, 0.1), refresh = rate, late = snappedf(float(_late) / _frames, 0.0001),
		slowest_ms = snappedf(_slowest * 1000.0, 0.1), slowest_script_ms = snappedf(_slowest_script * 1000.0, 0.1),
		draws = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		triangles = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		where = App.session.trial.condition.trial if App.session.trial != null else App.main.current_scene}
	Events.report(&"frame_rate", data)
	print("FRAMES ", data)
	_start_again()


func _start_again() -> void:
	_frames = 0
	_late = 0
	_slowest = 0.0
	_slowest_script = 0.0
	_since = 0.0
