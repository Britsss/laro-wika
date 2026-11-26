extends SceneTree
## Actual DPAPI storage and HTTP restart checks; all files/accounts are fictional.
var checks := 0
var failures: Array[String] = []
var directory := ""
var phase := ""
var vault: Object
var backend: Node

class OfflineTransport extends "res://scripts/Backend.gd":
	func _transport(_path: String, _body: Dictionary, _authenticated := true, _credential := "") -> Dictionary:
		await get_tree().process_frame
		return {"error": {"code": "unconfirmed"}}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func run() -> void:
	root.get_node("GameAudio").music_enabled = false
	root.get_node("GameAudio").effects_enabled = false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--vault-phase="):
			phase = argument.trim_prefix("--vault-phase=")
		elif argument.begins_with("--vault-directory="):
			directory = argument.trim_prefix("--vault-directory=").replace("\\", "/").simplify_path()
	var allowed := ProjectSettings.globalize_path("res://../../tmp/windows-session/").replace("\\", "/").simplify_path().trim_suffix("/") + "/"
	if not OS.has_feature("windows") or not directory.begins_with(allowed) or not ClassDB.class_exists("WindowsSessionVault"):
		push_error("Windows vault checks require the extension and an isolated prototype/tmp/windows-session directory.")
		quit(1)
		return
	backend = root.get_node("Backend")
	backend.set_process(false)
	check(backend._vault == null, "source script cannot access the normal saved account")
	DirAccess.make_dir_recursive_absolute(directory)
	vault = ClassDB.instantiate("WindowsSessionVault")
	check(vault.open(directory), "isolated Windows vault opens")
	backend.base_url = "http://127.0.0.1:4181"
	backend.publishable_key = "local-fixture"
	backend.fixture_mode = false
	backend._vault = vault
	var marker := "FICTIONAL-SESSION-SECRET-DO-NOT-LOG"
	var path := directory.path_join("lw-session-windows-v1.bin")
	match phase:
		"primitive-save":
			check(vault.saveSession(marker + " Filipino: guro at mag-aaral — 🏫"), "DPAPI saves Unicode session text")
			check(not vault.saveSession("x".repeat(32769)), "oversize plaintext is rejected")
		"primitive-read":
			check(vault.loadSession() == marker + " Filipino: guro at mag-aaral — 🏫", "a fresh process decrypts the previous write")
			var bytes := FileAccess.get_file_as_bytes(path)
			check(not bytes.get_string_from_ascii().contains(marker), "stored bytes do not contain the plaintext marker")
			bytes[bytes.size() - 1] = bytes[bytes.size() - 1] ^ 1
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(bytes)
			file.close()
			check(vault.loadSession().is_empty(), "DPAPI rejects modified ciphertext")
			check(not FileAccess.file_exists(path), "corrupt ciphertext is removed")
		"empty":
			check(vault.loadSession().is_empty(), "a fresh process sees no saved account")
			check(vault.clearSession(), "clearing absent credentials is idempotent")
		"teacher-login", "student-login":
			var result: Dictionary
			if phase == "teacher-login":
				result = await backend.login_teacher("teacher@example.test", "FictionalTeacher!2026")
			else:
				result = await backend.login_student("sample.learner", "FictionalStudent!2026")
			check(not result.has("error"), "fictional account signs in through real HTTP")
			backend.expires_at = 0
			backend._persist()
			var stored: Dictionary = JSON.parse_string(vault.loadSession())
			check(stored.get("expires_at", -1) == 0 and not stored.get("refresh_token", "").is_empty(), "expired access token and refresh token saved together")
			check(not stored.has("password") and not stored.has("profile"), "vault excludes password and profile")
		"teacher-restore", "student-restore", "student-enrollment", "student-ready", "invalidated":
			var before: Dictionary = JSON.parse_string(vault.loadSession())
			var app: Control = load("res://scenes/Main.tscn").instantiate()
			root.add_child(app)
			await process_frame
			var deadline := Time.get_ticks_msec() + 20000
			while app.screen in ["landing", "restoring"] and Time.get_ticks_msec() < deadline:
				# Invalidated sessions finish at landing; their token is synchronously cleared.
				if phase == "invalidated" and app.screen == "landing" and backend.refresh_token.is_empty():
					break
				await process_frame
			var expected := {"teacher-restore":"teacher_home", "student-restore":"password_change", "student-enrollment":"class_code", "student-ready":"student_home", "invalidated":"student_login"}
			check(app.screen == expected[phase], "startup routes to the server-validated account destination")
			if phase == "invalidated":
				check(vault.loadSession().is_empty() and backend.token.is_empty(), "revoked session is removed from disk and memory")
			else:
				check(not backend.token.is_empty() and backend.token != before.get("access_token"), "startup refreshes the saved token")
				var rotated: Dictionary = JSON.parse_string(vault.loadSession())
				check(rotated.get("access_token") == backend.token and rotated.get("refresh_token") == backend.refresh_token, "rotation durably replaces the complete token pair")
			app.queue_free()
			await process_frame
		"network":
			var original: String = vault.loadSession()
			var offline := OfflineTransport.new()
			root.add_child(offline)
			offline.set_process(false)
			offline.base_url = backend.base_url
			offline.publishable_key = backend.publishable_key
			offline.fixture_mode = false
			offline._vault = vault
			var result := await offline.restore_session()
			check(result.get("error", {}).get("code") == "unconfirmed", "temporary network failure is recoverable")
			check(vault.loadSession() == original and not offline.refresh_token.is_empty(), "network failure preserves encrypted credentials for retry")
			offline.queue_free()
		"fixture":
			var original: String = vault.loadSession()
			backend.fixture_mode = true
			check(not backend.session_storage_available(), "fixture has no persistent session capability")
			check(not (await backend.restore_session()).get("restored", false), "fixture cannot restore a real saved account")
			backend.token = "fictional-fixture-access"
			backend._persist()
			backend.clear_session()
			check(vault.loadSession() == original, "fixture persist and clear leave saved credentials unchanged")
		"student-change":
			var restored: Dictionary = await backend.restore_session()
			check(restored.get("restored", false), "student restored before password change")
			var result: Dictionary = await backend.change_password("FictionalStudent!2026", "FictionalWindows!2026")
			check(not result.has("error"), "student password change replaces persisted session")
		"student-enroll":
			var restored: Dictionary = await backend.restore_session()
			check(restored.get("restored", false), "student restored before enrollment")
			var result: Dictionary = await backend.account({"action":"join_class", "code":"BUKAS6"})
			check(not result.has("error"), "student enrollment confirmed")
		"revoke":
			var stored: Dictionary = JSON.parse_string(vault.loadSession())
			# Keep the on-disk session to simulate revocation from another device.
			backend._vault = null
			backend.token = stored.access_token
			backend.role = "student"
			await backend._transport("/functions/v1/student-session", {"action":"logout"})
			check(not vault.loadSession().is_empty(), "remote logout leaves stale local ciphertext for invalidation test")
		"logout":
			var result: Dictionary = await backend.restore_session()
			check(result.get("restored", false), "account restored before explicit sign-out")
			await backend.logout()
			check(vault.loadSession().is_empty() and not FileAccess.file_exists(path), "sign-out synchronously deletes saved session")
		_:
			check(false, "known test phase")
	backend._vault = null
	print("WINDOWS_SESSION_CHECKS=", checks, " FAILURES=", failures.size())
	quit(0 if failures.is_empty() else 1)
