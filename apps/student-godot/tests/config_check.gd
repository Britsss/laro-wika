extends SceneTree

func _initialize() -> void:
	var config := ConfigFile.new()
	var valid := config.load("res://config/public.cfg") == OK and config.has_section("backend")
	valid = valid and config.get_value("backend", "url", "") == "https://wsyzvaukhyclkjtyjezr.supabase.co"
	valid = valid and config.get_value("backend", "teacher_portal_url", "") == "https://larotwika.freedev.app/"
	if not "--allow-unconfigured" in OS.get_cmdline_user_args():
		var key: String = config.get_value("backend", "publishable_key", "")
		valid = valid and (key.begins_with("sb_publishable_") or key.begins_with("eyJ"))
	print("GODOT_PUBLIC_CONFIG_PARSED=" + str(valid))
	quit(0 if valid else 1)
