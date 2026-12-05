extends SceneTree
## Walk the teacher Profile recovery flow against local Auth responses.

const EMAIL := "teacher@example.test"
const PASSWORD := "FictionalNewPassword42"
const CREDENTIAL := "fixture-recovery-credential"

class MemoryVault extends RefCounted:
	var saved := ""

	func loadSession() -> String:
		return saved

	func saveSession(value: String) -> bool:
		saved = value
		return true

	func clearSession() -> bool:
		saved = ""
		return true

var _server := TCPServer.new()
var _vault := MemoryVault.new()
var _failures := 0
var _app
var _backend
var _notices
var _capture := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _run() -> void:
	if _server.listen(0, "127.0.0.1") != OK:
		quit(1)
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture="):
			_capture = argument.trim_prefix("--capture=")
	_backend = root.get_node("Backend")
	_notices = root.get_node("Notifications")
	_backend.base_url = "http://127.0.0.1:%d" % _server.get_local_port()
	_backend.publishable_key = "sb_publishable_local_fixture"
	_backend._vault = _vault
	_app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await _open_profile()
	var workspace = _app.workspace
	await _capture_view("profile")
	if not _capture.is_empty():
		var bounds: Rect2 = workspace.shell.scroll.get_global_rect()
		_check(bounds.encloses(_button("TeacherProfilePassword").get_global_rect()), "The password action fits on the first screen.")
		_check(bounds.encloses(_button("ReducedMotion").get_global_rect()), "The motion switch fits on the first screen.")
	_press("TeacherProfilePassword")
	await _capture_view("send")
	_check(not _server.is_connection_available(), "Opening the subpage waits for an explicit send.")
	await _send_code()
	await _capture_view("verify")
	if not _capture.is_empty():
		var bounds: Rect2 = workspace.shell.scroll.get_global_rect()
		_check(bounds.encloses(_button("TeacherVerifyResetCode").get_global_rect()), "The code confirmation fits on the first screen.")
	_press("TeacherResendResetCode")
	await _settle()
	_check(not workspace.busy and not _server.is_connection_available(), "Resend respects the cooldown.")
	_notices.reset()
	workspace.teacher_password._resend_at = 0
	_press("TeacherResendResetCode")
	await _reply("POST /auth/v1/recover", {"email": EMAIL}, "{}")
	await _settle()
	workspace.edit_fields.teacher_reset_code.text = "123"
	_press("TeacherVerifyResetCode")
	await _settle()
	_check(not workspace.busy and not _server.is_connection_available(), "Short codes are handled before the request.")
	_notices.reset()
	await _verify_code(403, '{"error_code":"otp_expired"}')
	_check(workspace.edit_fields.has("teacher_reset_code") and workspace.edit_fields.teacher_reset_code.text.is_empty(), "An expired code leaves an empty verification field.")
	_notices.reset()
	await _verify_code()
	_check(_backend.recovery_token.is_empty() and _backend.token == "fixture-active", "Verification preserves the signed-in session.")
	await _capture_view("password")
	workspace.edit_fields.teacher_reset_password.text = PASSWORD
	workspace.edit_fields.teacher_reset_confirmation.text = PASSWORD + "mismatch"
	_press("TeacherSaveResetPassword")
	await _settle()
	_check(not workspace.busy and not _server.is_connection_available(), "Mismatched passwords are handled before the request.")
	_notices.reset()
	workspace.edit_fields.teacher_reset_password.text = PASSWORD
	workspace.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(workspace.edit_fields.teacher_reset_password.text.is_empty(), "Pausing clears the password text.")
	_press("TeacherDeskBack")
	await _settle()
	_check(workspace.route == "profile" and _button("TeacherProfilePassword").has_focus() and workspace.teacher_password._credential.is_empty(), "Cancel returns focus to Profile and clears verification.")
	_check(_backend.token == "fixture-active" and _vault.saved == "fixture-active", "Cancel keeps the teacher signed in.")

	_press("TeacherProfilePassword")
	workspace.teacher_password._resend_at = 0
	await _send_code()
	await _verify_code()
	await _save_password()
	_check(_app.screen == "teacher_login" and _backend.token.is_empty() and _vault.saved.is_empty(), "A completed reset clears the local and saved session and opens teacher sign-in.")
	_check(_app.fields.identity.text == EMAIL, "The teacher's email is carried into sign-in.")
	_app.fields.password.text = PASSWORD
	_app._submit_login()
	await _reply("POST /auth/v1/token?grant_type=password", {"email":EMAIL, "password":PASSWORD}, JSON.stringify({
		"access_token":"fixture-new-session", "refresh_token":"fixture-refresh", "user":{"id":"fixture-teacher"}
	}))
	await _reply("POST /functions/v1/account-api", {"action":"onboard_teacher"}, "{}")
	await _reply("POST /functions/v1/account-api", {"action":"me"}, JSON.stringify({"role":"teacher","profile":_profile()}))
	await _reply("POST /functions/v1/account-api", {"action":"classes"}, '{"classes":[]}')
	await _settle()
	_check(_app.screen == "teacher_home" and _backend.token == "fixture-new-session" and "fixture-new-session" in _vault.saved, "The teacher can re-enter with the new password.")

	await _open_profile()
	_press("TeacherProfilePassword")
	await _send_code()
	await _verify_code()
	await _save_password(true)
	_check(_app.screen == "teacher_login" and _backend.token.is_empty() and _vault.saved.is_empty(), "An uncertain reset also returns to sign-in without retrying the write.")
	await _check_entry_recovery()
	await _check_missing_profile_email()
	if not _capture.is_empty():
		await _open_profile()
		_backend.profile.email = "teacher.with.an.extraordinarily.long.email.address@sampaguita.example.test"
		_app.workspace.render()
		await _capture_view("long-email")
		var email := _app.workspace.find_child("TeacherProfileEmail", true, false) as Label
		_check(email.get_global_rect().end.x <= _app.workspace.shell.scroll.get_global_rect().end.x, "A long email stays inside the Profile layout.")
	_app.queue_free()
	_server.stop()
	await process_frame
	print("Teacher Profile recovery checks: %d failures" % _failures)
	quit(1 if _failures else 0)

func _profile() -> Dictionary:
	return {"id":"fixture-teacher", "display_name":"Teacher Sam", "email":EMAIL}

func _open_profile() -> void:
	_notices.reset()
	_backend.clear_session()
	_backend.role = "teacher"
	_backend.token = "fixture-active"
	_backend.user_id = "fixture-teacher"
	_backend.profile = _profile()
	_vault.saved = "fixture-active"
	await _app._open_workspace(true, 4)
	_app.workspace.large_text = DisplayServer.window_get_size().x == 320
	_app.workspace.render()
	await _settle()

func _button(name: String) -> BaseButton:
	return _app.workspace.find_child(name, true, false) as BaseButton

func _press(name: String) -> void:
	var button := _button(name)
	if button == null or button.disabled:
		_check(false, "Expected an enabled " + name)
	else:
		button.pressed.emit()

func _send_code() -> void:
	_press("TeacherSendResetCode")
	await _reply("POST /auth/v1/recover", {"email": EMAIL}, "{}")
	await _settle()

func _verify_code(status := 200, body := '{"access_token":"fixture-recovery-credential"}') -> void:
	_app.workspace.edit_fields.teacher_reset_code.text = "1234-5678"
	_press("TeacherVerifyResetCode")
	await _reply("POST /auth/v1/verify", {"email":EMAIL, "token":"12345678", "type":"recovery"}, body, status)
	await _settle()

func _save_password(uncertain := false) -> void:
	var fields: Dictionary = _app.workspace.edit_fields
	fields.teacher_reset_password.text = PASSWORD
	fields.teacher_reset_confirmation.text = PASSWORD
	_press("TeacherSaveResetPassword")
	await _reply("PUT /auth/v1/user", {"password": PASSWORD}, "[]" if uncertain else "{}", 200, CREDENTIAL)
	if not uncertain:
		await _reply("POST /auth/v1/logout?scope=global", {}, "{}", 200, CREDENTIAL)
	await _settle()

func _check_entry_recovery() -> void:
	_app._start_teacher("recovery")
	_app.draft.email = EMAIL
	_app._teacher_send()
	await _reply("POST /auth/v1/recover", {"email":EMAIL}, "{}")
	await _settle()
	_app.fields.verification.text = "12345678"
	_app._teacher_verify()
	await _reply("POST /auth/v1/verify", {"email":EMAIL, "token":"12345678", "type":"recovery"}, JSON.stringify({"access_token":CREDENTIAL}))
	await _settle()
	_check(_app.screen == "teacher_new_password" and _backend.recovery_token == CREDENTIAL, "Signed-out teacher recovery still verifies a code.")
	_app.fields.replacement.text = PASSWORD
	_app.fields.confirmation.text = PASSWORD
	_app._teacher_password_next()
	await _reply("PUT /auth/v1/user", {"password":PASSWORD}, "{}", 200, CREDENTIAL)
	await _reply("POST /auth/v1/logout?scope=global", {}, "{}", 200, CREDENTIAL)
	await _settle()
	_check(_app.screen == "teacher_login" and _backend.recovery_token.is_empty(), "Signed-out teacher recovery still returns to sign-in.")

func _check_missing_profile_email() -> void:
	await _open_profile()
	_backend.profile.erase("email")
	_app.workspace.render()
	_press("TeacherProfilePassword")
	await _reply("GET /auth/v1/user", {}, '{"id":"another-account","email":"other@example.test"}', 200, "fixture-active")
	await _settle()
	_check(_app.workspace.route == "profile" and not _backend.profile.has("email"), "An Auth response for a different account leaves Profile unchanged.")
	_notices.reset()
	_press("TeacherProfilePassword")
	await _reply("GET /auth/v1/user", {}, JSON.stringify({"id":"fixture-teacher","email":EMAIL}), 200, "fixture-active")
	await _settle()
	_check(_backend.profile.get("email") == EMAIL and _button("TeacherSendResetCode") != null, "A missing Profile email is recovered from the signed-in Auth account.")
	_check(not _server.is_connection_available(), "Looking up the email does not send a code.")

func _settle() -> void:
	await create_timer(0.15).timeout

func _capture_view(name: String) -> void:
	if _capture.is_empty():
		return
	await _settle()
	await RenderingServer.frame_post_draw
	var size := DisplayServer.window_get_size()
	var file := _capture.path_join("%dx%d-%s.png" % [size.x, size.y, name])
	_check(root.get_texture().get_image().save_png(file) == OK, "Save " + name + " capture.")

func _reply(path: String, expected: Dictionary, body: String, status := 200, credential := "") -> void:
	var deadline := Time.get_ticks_msec() + 2000
	while not _server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _server.is_connection_available():
		_check(false, "Missing request: " + path)
		return
	var peer := _server.take_connection()
	var raw := ""
	var payload: Variant
	while Time.get_ticks_msec() < deadline:
		peer.poll()
		raw += peer.get_utf8_string(peer.get_available_bytes())
		if "\r\n\r\n" in raw:
			if path.begins_with("GET "):
				break
			payload = JSON.parse_string(raw.get_slice("\r\n\r\n", 1))
			if payload is Dictionary:
				break
		await process_frame
	_check(raw.begins_with(path + " HTTP"), "The request reaches " + path)
	for key in expected:
		_check(payload is Dictionary and payload.get(key) == expected[key], "The request includes the expected " + key)
	if not credential.is_empty():
		_check("authorization: bearer " + credential in raw.to_lower(), "Password operations use the verified recovery credential.")
	var bytes := body.to_utf8_buffer()
	var headers := "HTTP/1.1 %d Fixture\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [status, bytes.size()]
	peer.put_data(headers.to_utf8_buffer() + bytes)
	peer.disconnect_from_host()
