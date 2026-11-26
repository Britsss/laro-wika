@tool
extends EditorPlugin
var exporter: EditorExportPlugin

class SessionExport extends EditorExportPlugin:
	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid
	func _get_name() -> String:
		return "SecureSession"
	func _get_android_libraries(_platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		return PackedStringArray(["res://addons/secure_session/bin/secure-session-%s.aar" % ("debug" if debug else "release")])
	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["org.jetbrains.kotlin:kotlin-stdlib:2.1.21"])

func _enter_tree() -> void:
	exporter = SessionExport.new()
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)
	exporter = null
