class_name ResultsView
extends SubViewport
## Draws one [ResultsGraph] at a time as a picture for the staff page. Reads the logs of the save playing now
## (one file per visit); rounds of different groups (Play, Pinned level, Dev, Older logs) are never pooled.

var _rounds: Array = []
var _visit := ""
var _graph := ResultsGraph.new()
var _generation := 0


func _init() -> void:
	size = Vector2i(ResultsGraph.SIZE)
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_graph)


func _ready() -> void:
	Events.profile_closing.connect(_clear_results)


func _clear_results() -> void:
	_generation += 1
	_rounds.clear()
	_visit = ""
	_graph.show_rounds(&"outcomes", [], "")


## Reads the logs again and says what there is to draw: the groups, which one to open on, and for each its tasks
## and whether it has the two coherence levels the third graph needs.
func about(folder := Profile.path("logs/"), current := Log.file_path) -> Dictionary:
	_rounds = MotionResults.load_rounds(MotionResults.visit_paths(folder))
	_visit = current.get_file().get_basename()
	var groups := MotionResults.groups_in(_rounds).map(func(group: String) -> Dictionary:
		var inside := MotionResults.in_group(_rounds, group)
		return {id = group, title = MotionResults.group_title(group), rounds = inside.size(),
			coherence = MotionResults.coherence_levels(inside) >= 2,
			tasks = MotionResults.coherence_series(inside).keys().map(MotionResults.task_title)})
	return {groups = groups, open = _rounds.back().group if not _rounds.is_empty() else "play"}


## A PNG of the graph [param asked] names: {kind, group, scope = "visit" or "all", task = index}.
func picture(asked: Dictionary) -> PackedByteArray:
	var generation := _generation
	show_graph(asked)
	render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if generation != _generation:   # this frame was requested for the previous child
		return PackedByteArray()
	return get_texture().get_image().save_png_to_buffer()


func show_graph(asked: Dictionary) -> void:
	var group: String = asked.group
	var every: bool = asked.scope == "all"
	var shown := MotionResults.in_group(_rounds, group)
	if not every:
		shown = shown.filter(func(r: Dictionary) -> bool: return r.visit == _visit)
	_graph.show_rounds(StringName(asked.kind), shown,
		"%s · %s" % [MotionResults.group_title(group), "all visits" if every else "this visit"], int(asked.get("task", 0)))


func graph() -> ResultsGraph:
	return _graph
