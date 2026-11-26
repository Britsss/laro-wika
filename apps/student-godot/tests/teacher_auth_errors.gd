extends SceneTree

var failures: Array[String] = []

func check(ok: bool, description: String) -> void:
	if not ok:
		failures.append(description)
		push_error(description)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var backend := root.get_node("Backend")
	var port := OS.get_environment("LW_FIXTURE_PORT")
	if not backend.fixture_mode or not port.is_valid_int():
		push_error("Run with --fixture and LW_FIXTURE_PORT pointing to a fresh Scene Studio fixture.")
		quit(1)
		return
	var app: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	var notices := root.get_node("Notifications")
	var email := "teacher@example.test"
	app.show_login(false)
	backend.base_url = "https://example.invalid"
	backend.publishable_key = "REMOVED_TRANSFER_KEY"
	app.fields.identity.text = email
	app.fields.password.text = "FictionalTeacher!2026"
	await app._submit_login()
	await process_frame
	check(str(notices.active.get("message")).contains("configuration"), "Placeholder is diagnosed before login")
	notices.reset()
	app._start_teacher("recovery")
	await app._teacher_details_next()
	await process_frame
	check(str(notices.active.get("message")).contains("configuration") and app.fields.email.text == email, "Configuration failure preserves reset email")
	notices.reset()
	var rejected: Dictionary = backend._http_error("/auth/v1/recover", 401, {"message":"Invalid API key"})
	check(rejected.error.code == "request_failed" and rejected.error.message.contains("configuration"), "Rejected public key is a configuration error")
	var limited: Dictionary = backend._http_error("/auth/v1/recover", 429, {"error_code":"over_email_send_rate_limit"})
	check(limited.error.code == "over_email_send_rate_limit" and limited.error.message.contains("Maghintay"), "Reset rate limit retains its code and retry advice")
	backend.base_url = "http://127.0.0.1:" + port
	backend.publishable_key = "local-fixture"
	for address in [email, "unknown@example.test"]:
		app.show_login(false)
		app.fields.identity.text = address
		app._start_teacher("recovery")
		app.resend_at = 0
		await app._teacher_details_next()
		check(app.screen == "teacher_verify", "Accepted reset advances to verification for " + address)
		notices.reset()
	app.show_login(false)
	app.fields.identity.text = email
	app.fields.password.text = "incorrect"
	await app._submit_login()
	await process_frame
	check(str(notices.active.get("message")).contains("Hindi tugma"), "Explicit bad password shows mismatch")
	notices.reset()
	app._error(backend._http_error("/functions/v1/account-api", 403, {"error":{"code":"credentials","message":"Profile unavailable"}}))
	await process_frame
	check(notices.active.get("message") == "Profile unavailable", "Profile failure is not labeled a password mismatch")
	notices.reset()
	app.fields.password.text = "FictionalTeacher!2026"
	await app._submit_login()
	check(app.screen == "teacher_home", "Valid teacher opens the workspace")
	print("Teacher authentication failures: ", failures)
	quit(0 if failures.is_empty() else 1)
