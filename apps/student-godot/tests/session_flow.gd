extends SceneTree
## Memory-only fake vault/transport: never simulates platform encryption acceptance.
var checks := 0
var failures: Array[String] = []

class Vault extends RefCounted:
	var value := ""
	var fail_save := false
	func saveSession(next: String) -> bool:
		if fail_save:
			return false
		value = next
		return true
	func loadSession() -> String:
		return value
	func clearSession() -> bool:
		value = ""
		return true

class Transport extends "res://scripts/Backend.gd":
	var replies: Array[Dictionary] = []
	var calls: Array[Dictionary] = []
	func _transport(path: String, body: Dictionary, authenticated := true, credential := "") -> Dictionary:
		var generation := _generation
		calls.append({"path": path, "body": body.duplicate(true), "authenticated": authenticated, "credential": credential})
		var result: Dictionary = replies.pop_front() if not replies.is_empty() else {}
		await get_tree().process_frame
		if generation != _generation:
			return {"error": {"code": "cancelled"}}
		return result

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func pair(suffix := "one", identity := "fictional-id") -> Dictionary:
	return {"access_token": "access-" + suffix, "refresh_token": "refresh-" + suffix,
		"expires_at": int(Time.get_unix_time_from_system()) + 3600, "user": {"id": identity}}

func run() -> void:
	var b := Transport.new()
	root.add_child(b)
	b.set_process(false)
	b.fixture_mode = false
	b.base_url = "https://fictional.supabase.co"
	b.publishable_key = "sb_publishable_fictional"
	var vault := Vault.new()
	b._vault = vault
	check(not b._accept_session(pair()).has("error"), "complete session accepted")
	check(b._accept_session({}).has("error"), "malformed session is rejected")
	var saved: Dictionary = JSON.parse_string(vault.value)
	check(saved.refresh_token == "refresh-one" and saved.access_token == "access-one", "token pair saved atomically")
	check(not saved.has("profile") and not saved.has("password"), "vault contains no profile or password")
	check(b._accept_session(pair("other", "other-id")).has("error"), "rotation cannot switch account identity")
	b.replies.assign([pair("two")])
	b.expires_at = 0
	var concurrent: Array[Dictionary] = []
	refresh_into(b, concurrent)
	refresh_into(b, concurrent)
	while concurrent.size() < 2:
		await process_frame
	check(b.calls.size() == 1, "concurrent refresh uses one HTTP request")
	check(b.refresh_token == "refresh-two" and b.token == "access-two", "rotated pair replaces both tokens")
	check(concurrent.all(func(value: Dictionary): return not value.has("error")), "both refresh callers receive success")
	var saved_rotated := vault.value
	b.replies.assign([{"error": {"code": "unconfirmed"}}])
	var offline := await b.refresh_session(true)
	check(offline.has("error") and vault.value == saved_rotated, "lost refresh response preserves stored token for recovery")
	b.replies.assign([pair("three")])
	await b.refresh_session(true)
	check(b.token == "access-three", "retry recovers rotated session")
	b.replies.assign([{"error": {"code": "session_invalid"}}])
	await b.refresh_session(true)
	check(b.token.is_empty() and vault.value.is_empty(), "revocation clears memory and vault")
	b._accept_session(pair())
	b.replies.assign([{"error": {"code": "unconfirmed"}}])
	var restore := await b.restore_session()
	check(restore.has("error") and not vault.value.is_empty(), "offline startup retains encrypted credentials")
	b.replies.assign([pair("restore"), {"role": "student", "profile": {"must_change_password": true, "enrollment_confirmed": false}}])
	restore = await b.restore_session()
	check(restore.get("restored", false) and b.profile.must_change_password, "restore fetches authoritative password/enrollment state")
	b.clear_session()
	vault.value = "{bad json"
	restore = await b.restore_session()
	check(not restore.get("restored", false) and vault.value.is_empty(), "corrupt storage requires login")
	b._accept_session(pair())
	var malformed: Dictionary = JSON.parse_string(vault.value)
	malformed.expires_at = {"invalid": true}
	vault.value = JSON.stringify(malformed)
	restore = await b.restore_session()
	check(not restore.get("restored", false) and vault.value.is_empty(), "invalid stored expiry requires login without a crash")
	b._accept_session(pair())
	vault.value = vault.value.replace(b.base_url, "https://other.supabase.co")
	restore = await b.restore_session()
	check(not restore.get("restored", false) and vault.value.is_empty(), "stored session cannot cross project boundaries")
	vault.fail_save = true
	b._accept_session(pair())
	check(vault.value.is_empty() and b.token == "access-one", "failed secure save has memory-only fallback")
	vault.fail_save = false
	b.clear_session()
	b._accept_session(pair())
	b.calls.clear()
	b.replies.assign([{"error": {"code": "session_expired"}},pair("retry"),{"confirmed": true}])
	var body := {"action": "reading", "operation_id": "original-operation", "page": 1}
	var response := await b.learning(body)
	check(response.get("confirmed", false) and b.calls.size() == 3, "expired request refreshes and retries once")
	check(b.calls[0].body == b.calls[2].body, "retry preserves original write operation ID and payload")
	b.replies.assign([{"error": {"code": "unconfirmed"}}])
	b.calls.clear()
	await b.learning(body)
	check(b.calls.size() == 1, "uncertain writes are not automatically replayed")
	b.replies.assign([{"error": {"code": "current_password"}}])
	await b.account({"action": "example"})
	check(not b.token.is_empty(), "wrong current password does not erase session")
	b.replies.assign([{"error": {"code": "not_allowed"}}])
	await b.load_profile()
	check(b.token.is_empty() and vault.value.is_empty(), "disabled account clears private session instead of offering network retries")
	b._accept_session(pair())
	b.replies.assign([pair("stale")])
	concurrent.clear()
	refresh_into(b, concurrent)
	b.clear_session()
	while concurrent.is_empty():
		await process_frame
	check(b.token.is_empty() and vault.value.is_empty(), "late refresh cannot resurrect signed-out account")
	b._accept_session(pair())
	b.replies.assign([pair("recovery", "recovery-id")])
	await b.teacher_verify("fictional@example.test", "12345678", true, "")
	check(b.user_id == "fictional-id" and b.recovery_token == "access-recovery", "recovery session stays separate from ordinary account")
	check(not vault.value.contains("access-recovery"), "recovery credentials never persist")
	b.clear_session()
	check(vault.value.is_empty(), "sign-out clears stored credentials synchronously")
	b.queue_free()
	print("SESSION_CHECKS=", checks, " FAILURES=", failures.size())
	quit(0 if failures.is_empty() else 1)

func refresh_into(backend: Node, results: Array[Dictionary]) -> void:
	results.append(await backend.refresh_session(true))
