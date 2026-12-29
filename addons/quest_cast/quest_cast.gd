@tool
extends EditorPlugin

var _export := CastExport.new()


func _enter_tree() -> void:
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)


class CastExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "QuestCast"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["quest_cast/quest_cast.aar"])
