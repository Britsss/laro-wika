extends SceneTree
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)

func run() -> void:
	await process_frame
	var backend = root.get_node("Backend")
	if backend.fixture_mode or backend.base_url != "https://wsyzvaukhyclkjtyjezr.supabase.co" or not backend.publishable_key.begins_with("sb_publishable_"):
		var configuration := ConfigFile.new()
		var load_error := configuration.load("res://config/public.cfg")
		print(JSON.stringify({"refused":true,"fixture":backend.fixture_mode,"designated_url":backend.base_url == "https://wsyzvaukhyclkjtyjezr.supabase.co","modern_public_key":backend.publishable_key.begins_with("sb_publishable_"),"file_exists":FileAccess.file_exists("res://config/public.cfg"),"load_error":load_error,"section":configuration.has_section("backend"),"config_url_valid":configuration.get_value("backend","url","") == "https://wsyzvaukhyclkjtyjezr.supabase.co","node_ready":backend.is_node_ready(),"environment_override":not OS.get_environment("LW_SUPABASE_URL").is_empty()}))
		quit(1)
		return
	check(backend.configured(), "verified hosted public connection configured")
	var login: Dictionary = await backend.login_student("qa.native.absent", "FictionalNativeBoundary!2026")
	check(login.get("error", {}).get("code") == "invalid_credentials", "native HTTPS reaches student Auth boundary")
	check(backend.token.is_empty(), "failed login retains no session")
	var account: Dictionary = await backend.account({"action":"me"})
	check(account.get("error", {}).get("code") == "session_expired", "native HTTPS reaches account authorization boundary")
	var learning: Dictionary = await backend.learning({"action":"workspace"})
	check(learning.get("error", {}).get("code") == "session_expired", "native HTTPS reaches learning authorization boundary")
	var result := {"checks":checks,"failures":failures,"hosted_http":true,"full_account_journey":false,"physical_android":false}
	var output := ProjectSettings.globalize_path("res://../../output/grade6/native-hosted-boundary.json")
	FileAccess.open(output, FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
