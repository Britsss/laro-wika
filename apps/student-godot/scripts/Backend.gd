extends Node
## Account transport. Sessions persist only through an OS-protected vault.
signal expired
signal refresh_finished(result: Dictionary)
signal offline_progress
signal student_sync_finished

var base_url := ""
var publishable_key := ""
var portal_url := "http://127.0.0.1:4180"
var token := ""
var role := ""
var profile: Dictionary = {}
var classroom: Dictionary = {}
var fixture_mode := false
var _generation := 0
const NEW_PASSWORD_MIN_CHARACTERS := 8
const NEW_PASSWORD_MAX_BYTES := 72
const NEW_PASSWORD_HINT := "Gumamit ng hindi bababa sa 8 karakter. Gumamit ng malaking titik (A–Z), maliit na titik (a–z), numero (0–9), at simbolo gaya ng ! o #. Hanggang 72 byte ang puwede."
const LOGIN_CONNECT_TIMEOUT := 5.0
const CONNECTION_DEADLINE_EXPIRED := -2
var recovery_token := ""
var refresh_token := ""
var expires_at := 0
var user_id := ""
var _refreshing := false
var _vault: Object
var _refresh_clock := 0.0
var offline_store: RefCounted
var _offline_busy := false
var _student_sync_running := false

func offline_enabled() -> bool:
	return offline_store != null

func _open_offline_store() -> void:
	if _vault == null or user_id.is_empty():
		return
	# Android plugin methods are callable through JNI but are not reflected by has_method().
	if not OS.has_feature("android") and not _vault.has_method("saveLearning"):
		return
	var expected := (base_url + "\n" + user_id).sha256_text()
	if offline_store == null or offline_store.partition != expected:
		offline_store = preload("res://scripts/OfflineLearning.gd").new()
		offline_store.open(_vault, base_url, user_id)
		offline_store.progress.connect(func(): offline_progress.emit())

func _lock_offline() -> void:
	if offline_store != null:
		offline_store.lock()

func _restore_offline() -> bool:
	_open_offline_store()
	if offline_store == null or not offline_store.can_restore():
		return false
	role = "student"
	profile = offline_store.state.profile.duplicate(true)
	classroom = offline_store.state["class"].duplicate(true)
	offline_store.offline = true
	return true

func _ready() -> void:
	var configuration := ConfigFile.new()
	if configuration.load("res://config/public.cfg") == OK:
		base_url = str(configuration.get_value("backend", "url", "")).trim_suffix("/")
		publishable_key = str(configuration.get_value("backend", "publishable_key", ""))
		portal_url = str(configuration.get_value("backend", "teacher_portal_url", portal_url))
	if not OS.has_feature("template") and not OS.get_environment("LW_SUPABASE_URL").is_empty():
		base_url = OS.get_environment("LW_SUPABASE_URL").trim_suffix("/")
		publishable_key = OS.get_environment("LW_SUPABASE_PUBLISHABLE_KEY")
	# Fixtures can only be opted into when running source with the editor binary.
	fixture_mode = not OS.has_feature("template") and "--fixture" in OS.get_cmdline_user_args()
	if fixture_mode:
		base_url = "http://127.0.0.1:4181"
		publishable_key = "local-fixture"
		portal_url = "http://127.0.0.1:4180"
	# Fixtures must never read, overwrite or delete a real saved account.
	if fixture_mode:
		return
	# Source-only --script harnesses inject their own fake or isolated real vault.
	# They must never gain access to the normal user's persisted account.
	if not OS.has_feature("template") and ("--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args()):
		return
	if OS.has_feature("android") and Engine.has_singleton("SecureSession"):
		_vault = Engine.get_singleton("SecureSession")
	elif OS.has_feature("windows") and ClassDB.class_exists("WindowsSessionVault"):
		var directory := ProjectSettings.globalize_path("user://")
		if DirAccess.make_dir_recursive_absolute(directory) == OK:
			var vault: Object = ClassDB.instantiate("WindowsSessionVault")
			if vault.open(directory):
				_vault = vault
	if _vault == null and (OS.has_feature("windows") or OS.has_feature("android")):
		push_warning("Secure session storage unavailable; sign-in will last only for this run.")

func session_storage_available() -> bool:
	return _vault != null and not fixture_mode

func _process(delta: float) -> void:
	_refresh_clock += delta
	if _refresh_clock >= 30.0:
		_refresh_clock = 0.0
		if not token.is_empty() and expires_at <= int(Time.get_unix_time_from_system()) + 60:
			await refresh_session()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and not token.is_empty():
		_resume_session.call_deferred()

func _resume_session() -> void:
	var result := await refresh_session()
	var workspace_checks_profile := role == "student" and offline_enabled() and not classroom.is_empty()
	if not result.has("error") and not token.is_empty() and not workspace_checks_profile:
		await load_profile()

func _persist() -> void:
	if not session_storage_available():
		return
	var saved: bool = _vault.saveSession(JSON.stringify({"version": 1, "url": base_url, "access_token": token,
		"refresh_token": refresh_token, "expires_at": expires_at, "user_id": user_id}))
	if not saved:
		# No plaintext fallback. The current session can only live in memory.
		_vault.clearSession()
		push_warning("Secure session save failed; sign-in will last only for this run.")

func _accept_session(session: Dictionary) -> Dictionary:
	if not session.get("user") is Dictionary:
		return {"error": {"code": "session_invalid", "message": "Pumasok muli para magpatuloy."}}
	var access := str(session.get("access_token", ""))
	var refresh := str(session.get("refresh_token", ""))
	var identity := str(session.get("user", {}).get("id", ""))
	if access.is_empty() or refresh.is_empty() or identity.is_empty() or (not user_id.is_empty() and identity != user_id):
		return {"error": {"code": "session_invalid", "message": "Pumasok muli para magpatuloy."}}
	token = access
	refresh_token = refresh
	user_id = identity
	expires_at = int(session.get("expires_at", int(Time.get_unix_time_from_system()) + int(session.get("expires_in", 3600))))
	_persist()
	return {}

func restore_session() -> Dictionary:
	if not session_storage_available() or not configured():
		return {"restored": false}
	var stored := str(_vault.loadSession())
	if stored.is_empty():
		return {"restored": false}
	var decoder := JSON.new()
	var parsed := decoder.parse(stored)
	var data: Variant = decoder.data if parsed == OK else null
	if not data is Dictionary or data.get("version") != 1 or data.get("url") != base_url or not data.get("refresh_token") is String or not data.get("user_id") is String or not data.get("access_token") is String or not data.get("expires_at") is float and not data.get("expires_at") is int:
		clear_session()
		return {"restored": false}
	refresh_token = data.refresh_token
	user_id = data.user_id
	token = str(data.get("access_token", ""))
	expires_at = int(data.get("expires_at", 0))
	var refreshed := await refresh_session(true)
	if refreshed.has("error"):
		if refreshed.error.get("code") in preload("res://scripts/OfflineLearning.gd").TRANSIENT:
			if _restore_offline():
				return {"restored":true,"offline":true}
		return refreshed
	var me := await load_profile()
	if me.has("error"):
		if me.error.get("code") in preload("res://scripts/OfflineLearning.gd").TRANSIENT and _restore_offline():
			return {"restored":true,"offline":true}
		return me
	return {"restored": true}

func refresh_session(force := false) -> Dictionary:
	if _refreshing:
		return await refresh_finished
	if not force and expires_at > int(Time.get_unix_time_from_system()) + 60:
		return {}
	if refresh_token.is_empty():
		return {"error": {"code": "session_invalid", "message": "Pumasok muli para magpatuloy."}}
	_refreshing = true
	var response := await _transport("/auth/v1/token?grant_type=refresh_token", {"refresh_token": refresh_token}, false)
	if not response.has("error"):
		response = _accept_session(response)
	var failure: String = response.get("error", {}).get("code", "")
	if failure in ["session_invalid", "refresh_token_not_found", "refresh_token_already_used", "invalid_grant", "session_not_found", "user_not_found", "user_banned"]:
		_lock_offline()
		clear_session()
		expired.emit()
	_refreshing = false
	refresh_finished.emit(response)
	return response

static func new_password_error(password: String) -> String:
	if password.to_utf8_buffer().size() > NEW_PASSWORD_MAX_BYTES:
		return "Hanggang 72 byte lang ang password."
	if password.length() < NEW_PASSWORD_MIN_CHARACTERS:
		return "Gumamit ng hindi bababa sa 8 karakter."
	for rule in [
		["[A-Z]", "Magdagdag ng malaking titik (A–Z)."],
		["[a-z]", "Magdagdag ng maliit na titik (a–z)."],
		["[0-9]", "Magdagdag ng numero (0–9)."],
		["[\\x21-\\x2f\\x3a-\\x40\\x5b-\\x60\\x7b-\\x7e]", "Magdagdag ng simbolo gaya ng ! o #."],
	]:
		if RegEx.create_from_string(rule[0]).search(password) == null:
			return rule[1]
	return ""

static func normalize_teacher_code(value: String) -> String:
	return value.replace(" ", "").replace("-", "").replace("\t", "").replace("\r", "").replace("\n", "")

static func teacher_code_valid(code: String) -> bool:
	if code.length() != 8:
		return false
	for character in code:
		if character not in "0123456789":
			return false
	return true

func configured() -> bool:
	if base_url.begins_with("http://127.0.0.1:"):
		return not publishable_key.is_empty()
	if not base_url.begins_with("https://"):
		return false
	if publishable_key.begins_with("sb_publishable_"):
		return not publishable_key.trim_prefix("sb_publishable_").is_empty()
	var parts := publishable_key.split(".")
	if parts.size() != 3 or not publishable_key.begins_with("eyJ"):
		return false
	var payload := parts[1].replace("-", "+").replace("_", "/")
	while payload.length() % 4 != 0:
		payload += "="
	var claims: Variant = JSON.parse_string(Marshalls.base64_to_utf8(payload))
	return claims is Dictionary and claims.get("role") == "anon"

func clear_session() -> void:
	_generation += 1
	if offline_store != null:
		offline_store.active = false
	offline_store = null
	_offline_busy = false
	if _student_sync_running:
		_student_sync_running = false
		student_sync_finished.emit()
	token = ""
	role = ""
	profile = {}
	classroom = {}
	recovery_token = ""
	refresh_token = ""
	expires_at = 0
	user_id = ""
	if session_storage_available() and not _vault.clearSession():
		push_warning("Secure session removal failed.")

func _request(path: String, body: Dictionary, authenticated := true, credential := "", during_login := false) -> Dictionary:
	if authenticated and credential.is_empty() and not refresh_token.is_empty():
		var refreshed := await refresh_session()
		if refreshed.has("error"):
			return refreshed
	var result := await _transport(path, body, authenticated, credential, during_login)
	var code: String = result.get("error", {}).get("code", "")
	# Only retry a request rejected before execution; keep its original operation ID.
	if code == "session_expired" and authenticated and credential.is_empty() and not refresh_token.is_empty():
		var refreshed := await refresh_session(true)
		if refreshed.has("error"):
			return refreshed
		result = await _transport(path, body, authenticated, credential, during_login)
		code = result.get("error", {}).get("code", "")
	if code in ["session_invalid", "session_expired"] and authenticated and credential.is_empty():
		_lock_offline()
		clear_session()
		expired.emit()
	return result

func _transport(path: String, body: Dictionary, authenticated := true, credential := "", during_login := false) -> Dictionary:
	if not configured():
		return {"error": {"code": "configuration", "message": "Hindi makakonekta ang app sa serbisyo ng account. Ipasuri ang configuration sa tagapangasiwa."}}
	var generation := _generation
	var headers := PackedStringArray(["Content-Type: application/json", "apikey: " + publishable_key])
	if authenticated:
		headers.append("Authorization: Bearer " + (credential if not credential.is_empty() else token))
	var method := HTTPClient.METHOD_POST
	if path == "/auth/v1/user":
		method = HTTPClient.METHOD_GET if body.is_empty() else HTTPClient.METHOD_PUT
	var url := base_url + path
	var payload := "" if method == HTTPClient.METHOD_GET else JSON.stringify(body)
	var watch_connection := during_login and not OS.has_feature("web")
	var response := await _send_http(url, headers, method, payload, watch_connection)
	if response.is_empty() and watch_connection and generation == _generation:
		response = await _send_http(url, headers, method, payload, watch_connection)
	if generation != _generation:
		return {"error": {"code": "cancelled", "message": "Kinansela ang kahilingan."}}
	if response.is_empty() or response[0] == -1:
		return {"error": {"code": "network", "message": "Hindi makakonekta. Subukan muli kapag may koneksiyon."}}
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": {"code": "unconfirmed", "message": "Walang kumpirmasyon mula sa server. Suriin ang koneksiyon bago subukan muli."}}
	if response[1] == 204:
		return {}
	var parsed: Variant = JSON.parse_string(response[3].get_string_from_utf8())
	if not parsed is Dictionary:
		return {"error": {"code": "response", "message": "Hindi mabasa ang tugon. Subukan muli."}}
	if response[1] >= 400:
		return _http_error(path, response[1], parsed)
	return parsed

func _send_http(url: String, headers: PackedStringArray, method: HTTPClient.Method, payload: String, watch_connection: bool) -> Array:
	var request := HTTPRequest.new()
	request.timeout = 30.0
	if watch_connection:
		# A redirected request may already have reached the original server.
		request.max_redirects = 0
	add_child(request)
	var started := request.request(url, headers, method, payload)
	if started != OK:
		request.queue_free()
		return [-1]
	if watch_connection:
		var deadline := Timer.new()
		deadline.one_shot = true
		deadline.ignore_time_scale = true
		request.add_child(deadline)
		deadline.timeout.connect(func():
			var status := request.get_http_client_status()
			if status in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
				request.cancel_request()
				request.request_completed.emit(CONNECTION_DEADLINE_EXPIRED, 0, PackedStringArray(), PackedByteArray())
		)
		deadline.start(LOGIN_CONNECT_TIMEOUT)
	var response: Array = await request.request_completed
	request.queue_free()
	# HTTPRequest's own deadline also covers waiting for a response, which cannot be retried safely.
	if watch_connection and response[0] in [CONNECTION_DEADLINE_EXPIRED, HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR]:
		return []
	return response

func _http_error(path: String, status: int, parsed: Dictionary) -> Dictionary:
	var detail: Dictionary = parsed.error if parsed.get("error") is Dictionary else parsed
	var fallback_code := str(parsed.error) if parsed.get("error") is String else "request_failed"
	var code := str(detail.get("error_code", detail.get("code", fallback_code)))
	var message := str(detail.get("msg", detail.get("message", "")))
	if message.to_lower().contains("api key") or code.to_lower() in ["invalid_api_key", "invalidapikey"]:
		message = "Hindi makakonekta ang app sa serbisyo ng account. Ipasuri ang configuration sa tagapangasiwa."
	elif status == 429:
		if code == "request_failed":
			code = "rate_limited"
		message = "Napakaraming kahilingan. Maghintay bago subukan muli."
	elif path.contains("grant_type=refresh_token") and status in [400, 401, 403]:
		code = "session_invalid"
	elif code == "weak_password":
		message = "Pumili ng ibang password. Masyadong madaling hulaan ang password na ito."
	elif path == "/auth/v1/recover":
		message = "Hindi makumpirma ang pagpapadala ng reset code. Subukan muli mamaya."
	elif message.is_empty():
		message = "Hindi makumpleto ng serbisyo ng account ang kahilingan. Subukan muli mamaya."
	return {"error": {"code": code, "message": message, "path": path}}

func login_student(username: String, password: String) -> Dictionary:
	clear_session()
	var response := await _request("/functions/v1/student-session", {"action": "login", "username": username.strip_edges(), "password": password}, false, "", true)
	if response.has("error"):
		return response
	var accepted := _accept_session(response.get("session", {}))
	if accepted.has("error"):
		return accepted
	return await load_profile(true)

func login_teacher(email: String, password: String) -> Dictionary:
	clear_session()
	var generation := _generation
	var response := await _request("/auth/v1/token?grant_type=password", {"email": email.strip_edges(), "password": password}, false, "", true)
	if response.has("error"):
		return response
	var accepted := _accept_session(response)
	if accepted.has("error"):
		return accepted
	var user: Dictionary = response.get("user", {})
	var display_name := str(user.get("user_metadata", {}).get("display_name", email.get_slice("@", 0)))
	var onboarding := await account({"action": "onboard_teacher", "display_name": display_name}, true)
	if onboarding.get("error", {}).get("code") == "cancelled":
		return onboarding
	if generation != _generation:
		return {"error": {"code": "cancelled"}}
	if onboarding.has("error"):
		clear_session()
		onboarding.error.message = "Hindi mabuksan ang profile ng guro. Subukan muli mamaya."
		return onboarding
	var me := await load_profile(true)
	if generation != _generation:
		return {"error": {"code": "cancelled"}}
	if me.has("error"):
		clear_session()
		me.error.message = "Hindi mabuksan ang profile ng guro. Subukan muli mamaya."
		return me
	if role != "teacher":
		clear_session()
		return {"error": {"message": "Gamitin ang teacher account para sa bahaging ito."}}
	return me

func load_profile(during_login := false) -> Dictionary:
	var response := await account({"action": "me"}, during_login)
	if response.has("error"):
		if response.error.get("code") == "not_allowed":
			_lock_offline()
			clear_session()
			expired.emit()
			return {"error": {"code": "session_invalid", "message": "Hindi na available ang account. Pumasok muli o lumapit sa guro."}}
		return response
	role = str(response.get("role", ""))
	profile = response.get("profile", {})
	classroom = response.get("class") if response.get("class") is Dictionary else {}
	if role == "student" and not profile.get("must_change_password", true) and profile.get("enrollment_confirmed", false):
		_open_offline_store()
		if offline_store != null:
			offline_store.enroll(profile, classroom)
	return response

func account(body: Dictionary, during_login := false) -> Dictionary:
	var result := await _request("/functions/v1/account-api", body, true, "", during_login)
	if body.get("action") == "update_student_avatar" and result.has("error"):
		var code := str(result.error.get("code", ""))
		result.error.message = {
			"not_allowed": "Hindi mapalitan ang avatar gamit ang account na ito. Humingi ng tulong sa guro.",
			"avatar_id": "Pumili ng avatar mula sa listahan.",
			"operation_conflict": "Hindi tugma ang kahilingan. Subukang i-save muli ang avatar.",
			"unknown_action": "Hindi pa handa ang serbisyo sa pagpapalit ng avatar. Subukan muli mamaya.",
		}.get(code, "Hindi ma-save ang avatar. Subukan muli mamaya.")
	return result

func student_enrolled_name() -> String:
	return ("%s %s" % [profile.get("first_name", ""), profile.get("last_name", "")]).strip_edges()

func student_greeting_name() -> String:
	var nickname := str(profile.get("nickname", "")).strip_edges()
	return student_enrolled_name() if nickname.is_empty() else nickname

func confirm_student_nickname(nickname: String) -> void:
	profile.nickname = nickname
	if offline_store != null:
		offline_store.enroll(profile, classroom)

func confirm_student_avatar(avatar: String) -> void:
	profile.avatar_id = avatar
	if offline_store != null:
		offline_store.enroll(profile, classroom)

func learning(body: Dictionary) -> Dictionary:
	if offline_store == null or role != "student":
		return await _learning_raw(body)
	var store := offline_store
	if _student_sync_running:
		if body.action in store.WRITES and not _student_write_needs_confirmation(store, body):
			# The sync owns server writes. Local appends can continue while it awaits I/O.
			return store.queue_write(body)
		if body.action == "workspace" or body.action in store.WRITES:
			await student_sync_finished
			if store != offline_store:
				return store.failure("cancelled", "Kinansela ang kahilingan.")
		else:
			return await _learning_raw(body)
	if _offline_busy:
		return {"error":{"code":"offline_busy","message":"Sandali lang, nagsi-sync pa."}}
	if body.action == "workspace":
		_offline_busy = true
		var result := await _refresh_student_store(store, body.get("retry_conflicts", false), true)
		if store == offline_store:
			_offline_busy = false
		return result
	if body.action not in store.WRITES:
		return await _learning_raw(body)
	# A disconnected device never extends an authoritative Time Attack deadline.
	if store.offline and body.action in ["submit_activity", "advance_activity", "resume_activity"]:
		var timed: Dictionary = store.find_attempt(store.view(), "activity_attempts", body)
		if timed.get("mode") == "time_attack" and timed.get("kind") == "assessment":
			return {"error":{"code":"timed_online_required","message":"Kailangan ng internet para sa may-markang Oras-salita. Pumili ng offline na pagsasanay."}}
	_offline_busy = true
	var local: Dictionary = store.queue_write(body)
	if not local.has("error") and not store.offline:
		var synced: Dictionary = await store.synchronize(_student_learning_raw.bind(store))
		if synced.has("error"):
			if synced.error.get("code") in store.TRANSIENT:
				store.offline = true
			elif synced.error.get("code") in ["session_invalid", "session_expired", "cancelled"]:
				local = synced
			else:
				local = synced
		else:
			local = synced.results.get(body.operation_id, local)
	if not local.has("error") and store.offline and local.get("activity_attempt", {}).get("mode") == "time_attack" and local.activity_attempt.get("kind") == "assessment":
		local = {"error":{"code":"timed_online_required","message":"Kailangan ng internet para sa may-markang Oras-salita. Pumili ng offline na pagsasanay."}}
	if store == offline_store:
		_offline_busy = false
	return local

func student_sync_available() -> bool:
	return role == "student" and offline_enabled() and not _offline_busy

func sync_student_in_background(reload_workspace: bool) -> Dictionary:
	if not student_sync_available():
		return {"error":{"code":"offline_busy"}}
	var store := offline_store
	var generation := _generation
	_offline_busy = true
	_student_sync_running = true
	var result := await _refresh_student_store(store, false, reload_workspace)
	if generation == _generation:
		_offline_busy = false
		_student_sync_running = false
		student_sync_finished.emit()
	return result

func _refresh_student_store(store: RefCounted, retry_conflicts: bool, reload_workspace: bool) -> Dictionary:
	var previous_class := str(classroom.get("id", ""))
	var me := await load_profile()
	if store != offline_store:
		return store.failure("cancelled", "Kinansela ang kahilingan.")
	if me.has("error"):
		if me.error.get("code") in store.TRANSIENT and store.can_restore():
			store.offline = true
			return store.view()
		return me
	if classroom.is_empty():
		return {}
	if store.state["class"].get("id") != classroom.id:
		return store.failure("offline_storage", "Hindi ma-save ang pagbabago ng klase sa device.")
	reload_workspace = reload_workspace or previous_class != str(classroom.id) or store.offline
	store.offline = false
	var result: Dictionary = await store.refresh(_student_learning_raw.bind(store), retry_conflicts, reload_workspace)
	if store == offline_store and result.get("error", {}).get("code") == "not_allowed":
		store.lock()
		clear_session()
		expired.emit()
	return result

func _student_learning_raw(body: Dictionary, store: RefCounted) -> Dictionary:
	if store != offline_store:
		return store.failure("cancelled", "Kinansela ang kahilingan.")
	return await _learning_raw(body)

func _student_write_needs_confirmation(store: RefCounted, body: Dictionary) -> bool:
	if body.get("input_method") == "voice":
		return true
	if not body.has("activity_id"):
		return false
	var snapshot: Dictionary = store.view()
	if body.action == "start_activity":
		for item in snapshot.get("lessons", []):
			if item.id == body.lesson_id:
				for activity in item.content.get("activities", []):
					if activity.id == body.activity_id:
						return activity.mode == "time_attack" and not body.get("practice", false)
		return false
	var record: Dictionary = store.find_attempt(snapshot, "activity_attempts", body)
	return record.get("mode") == "time_attack" and record.get("kind") == "assessment"

func _learning_raw(body: Dictionary) -> Dictionary:
	if role == "student" and body.action in ["workspace", "content_manifest", "download_content"]:
		body = body.duplicate()
		body.supports_lesson_revisions = true
	elif role == "teacher" and body.action == "workspace":
		body = body.duplicate()
		body.supports_lesson_archive = true
	return await _request("/functions/v1/learning-api", body)

func change_password(current: String, replacement: String) -> Dictionary:
	var response := await _request("/functions/v1/student-session", {"action": "change_password", "current_password": current, "new_password": replacement})
	if response.has("error"):
		return response
	var accepted := _accept_session(response.get("session", {}))
	if accepted.has("error"):
		clear_session()
		accepted.password_changed = true
		return accepted
	var updated := await load_profile()
	if updated.has("error"):
		updated.password_changed = true
	return updated

func teacher_signup(name: String, email: String, password: String) -> Dictionary:
	var response := await _request("/auth/v1/signup", {"email": email, "password": password, "data": {"display_name": name}}, false)
	if response.get("error", {}).get("code") in ["user_already_exists", "email_exists"]:
		return {}
	return response

func teacher_sign_in_email() -> String:
	var value = profile.get("email")
	return value.strip_edges() if value is String else ""

func load_teacher_sign_in_email() -> Dictionary:
	var missing := {"error": {"message": "Hindi makita ang email sa pag-sign in. Mag-sign in muli at subukan ulit."}}
	if role != "teacher" or token.is_empty() or user_id.is_empty():
		return missing
	var identity := user_id
	var result := await _request("/auth/v1/user", {})
	if result.has("error"):
		return result
	if role != "teacher" or user_id != identity or result.get("id") != identity:
		return missing
	var email = result.get("email")
	if not email is String or email.strip_edges().is_empty():
		return missing
	profile.email = email.strip_edges()
	return {"email": profile.email}

func teacher_send_code(email: String, recovery: bool) -> Dictionary:
	var body := {"email": email} if recovery else {"email": email, "type": "signup"}
	var response := await _request("/auth/v1/recover" if recovery else "/auth/v1/resend", body, false)
	if response.get("error", {}).get("code") in ["user_not_found", "user_already_exists", "email_exists"]:
		return {}
	return response

func teacher_verify(email: String, code: String, recovery: bool) -> Dictionary:
	var result := await verify_teacher_code(email, code, recovery)
	if result.has("error"):
		return result
	if recovery:
		recovery_token = result.credential
	else:
		await _request("/auth/v1/logout?scope=local", {}, true, result.credential)
	return {"verified": true}

func verify_teacher_code(email: String, code: String, recovery: bool) -> Dictionary:
	var response := await _request("/auth/v1/verify", {"email": email, "token": code, "type": "recovery" if recovery else "signup"}, false)
	if response.has("error"):
		return response
	var access := str(response.get("access_token", ""))
	if access.is_empty():
		return {"error": {"message": "Walang verification session. Magpadala muli ng code."}}
	return {"credential": access}

func teacher_reset(password: String) -> Dictionary:
	var result := await reset_teacher_password(password, recovery_token)
	if not result.has("error") or result.error.get("code") == "reset_unconfirmed":
		recovery_token = ""
	return result

func reset_teacher_password(password: String, credential: String) -> Dictionary:
	if credential.is_empty():
		return {"error": {"message": "Patunayan muli ang reset code."}}
	var response := await _request("/auth/v1/user", {"password": password}, true, credential)
	var code := str(response.get("error", {}).get("code", ""))
	if code in ["unconfirmed", "response"]:
		return {"error": {"code": "reset_unconfirmed"}}
	if response.has("error"):
		return response
	await _request("/auth/v1/logout?scope=global", {}, true, credential)
	return response

func logout() -> void:
	# Clear the private interface immediately; a failed network logout never retains it.
	if offline_store != null:
		offline_store.clear()
	var old_token := token
	var old_role := role
	clear_session()
	if old_token.is_empty():
		return
	var request := HTTPRequest.new()
	request.timeout = 10
	add_child(request)
	var path := "/auth/v1/logout?scope=local" if old_role == "teacher" else "/functions/v1/student-session"
	request.request_completed.connect(func(_result, _code, _headers, _body): request.queue_free(), CONNECT_ONE_SHOT)
	var started := request.request(base_url + path, PackedStringArray(["Content-Type: application/json", "apikey: " + publishable_key, "Authorization: Bearer " + old_token]), HTTPClient.METHOD_POST, JSON.stringify({"action": "logout"}))
	if started != OK:
		request.queue_free()
