extends SceneTree
## Drives the workspace against a local, explicitly delayed HTTP fixture.

const CLASSROOM := {"id":"local-class", "name":"Local class", "active":true}
const PROFILE := {"id":"local-student", "display_name":"Old alias", "first_name":"Local", "last_name":"Student", "must_change_password":false, "enrollment_confirmed":true}
const LESSON := {"id":"local-lesson", "content":{"title":"Local lesson", "description":"Reading fixture", "pages":["Una", "Pangalawa"], "questions":[], "activities":[]}}
const SNAPSHOT := {"lessons":[LESSON], "reading":[], "attempts":[], "activity_attempts":[]}
const ME := {"role":"student", "profile":PROFILE, "class":CLASSROOM}

class Vault extends RefCounted:
	var saved := ""

	func loadLearning(_partition: String) -> String:
		return saved

	func saveLearning(_partition: String, content: String) -> bool:
		saved = content
		return true

var server := TCPServer.new()
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	var port := 0
	for candidate in range(34720, 34740):
		if server.listen(candidate, "127.0.0.1") == OK:
			port = candidate
			break
	if port == 0:
		push_error("Could not start background sync fixture.")
		quit(1)
		return
	var backend = root.get_node("Backend")
	backend.base_url = "http://127.0.0.1:%d" % port
	backend.publishable_key = "local-fixture"
	backend.role = "student"
	backend.profile = PROFILE.duplicate(true)
	backend.classroom = CLASSROOM.duplicate(true)
	var vault := Vault.new()
	var store = load("res://scripts/OfflineLearning.gd").new()
	store.open(vault, backend.base_url, PROFILE.id)
	store.enroll(PROFILE, CLASSROOM)
	store.state.workspace = SNAPSHOT.duplicate(true)
	var lesson_json := JSON.stringify(LESSON)
	var cached := {"status":"ready", "payload":lesson_json, "checksum":lesson_json.sha256_text(), "size_bytes":lesson_json.to_utf8_buffer().size()}
	store.state.downloads[LESSON.id] = cached
	store.workspace_checked_at = Time.get_ticks_msec()
	store.progress.connect(func(): backend.offline_progress.emit())
	backend.offline_store = store
	backend.confirm_student_nickname("Mia")
	var reopened = load("res://scripts/OfflineLearning.gd").new()
	reopened.open(vault, backend.base_url, PROFILE.id)
	backend.offline_store = reopened
	_check(backend._restore_offline() and backend.student_greeting_name() == "Mia" and backend.student_enrolled_name() == "Local Student", "Offline reopening restores the nickname and enrolled name separately.")
	backend.offline_store = store

	root.get_node("GameAudio").set_preference("music", false, false)
	var workspace = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(workspace)
	workspace.loading = false
	workspace.data = store.view()
	workspace.selected_class = CLASSROOM.duplicate(true)
	workspace.render()
	workspace.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await create_timer(0.35).timeout
	_check(not server.is_connection_available(), "Healthy cached data stays idle after resume.")

	store.workspace_checked_at = -1
	workspace.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	var profile_request := await _take_request('"action":"me"')
	await create_timer(0.25).timeout
	_check(not workspace.workspace_progress.visible and not workspace._navigation_locked(), "Slow automatic sync leaves Home usable.")
	await workspace._navigate_now(2)
	_check(workspace.route == "games" and not workspace.busy, "Navigation still works during sync.")
	_reply(profile_request, ME)
	var workspace_request := await _take_request('"action":"workspace"')
	var reading: Dictionary = await workspace.write({"action":"reading", "lesson_id":LESSON.id, "page":1, "complete":false})
	_check(reading.get("pending_sync", false) and store.waiting_count() == 1, "A write during the workspace fetch is queued.")
	_check(JSON.parse_string(vault.saved).queue.size() == 1, "The queue is durable before the write returns.")
	workspace.dirty = true
	_reply(workspace_request, SNAPSHOT.merged({"voice_answers":true}))
	var manifest_request := await _take_request('"action":"content_manifest"')
	_reply(manifest_request, {"publications":[{"publication_id":LESSON.id, "checksum":cached.checksum}]})
	await create_timer(0.25).timeout
	var current_reading: Dictionary = store.find_record(store.view(), "reading", LESSON.id)
	_check(store.waiting_count() == 1 and current_reading.get("page") == 1, "A fresh server snapshot preserves the concurrent write.")
	_check(not workspace.data.get("voice_answers", false), "A background result waits while the view has active edits.")
	_check(not workspace.workspace_progress.visible and not workspace.busy, "No automatic loading appears during the download check.")

	workspace.dirty = false
	await create_timer(0.15).timeout
	_check(workspace.data.get("voice_answers", false), "The background result appears when the view is safe to update.")
	workspace._student_sync_after = 0
	workspace.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_reply(await _take_request('"action":"me"'), ME)
	_reply(await _take_request('"action":"operation_status"'), {"confirmed":false})
	_reply(await _take_request('"action":"reading"'), {"reading":{"lesson_id":LESSON.id, "page":1, "complete":false}})
	await create_timer(0.3).timeout
	current_reading = store.find_record(store.view(), "reading", LESSON.id)
	_check(store.waiting_count() == 0 and current_reading.get("page") == 1 and not current_reading.get("pending_sync", false), "The next sync confirms the queued read.")
	_check(not server.is_connection_available(), "Syncing the queue with a fresh cache skips the workspace and manifest reads.")

	store.state.downloads[LESSON.id] = {"status":"downloading"}
	workspace._student_sync_after = 0
	workspace.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	var publication := {"publication_id":LESSON.id, "checksum":cached.checksum, "size_bytes":cached.size_bytes, "schema_version":1}
	_reply(await _take_request('"action":"me"'), ME)
	_reply(await _take_request('"action":"content_manifest"'), {"publications":[publication]})
	var download_request := await _take_request('"action":"download_content"')
	var download := publication.merged({"payload":lesson_json})
	_reply(download_request, download)
	await create_timer(0.25).timeout
	_check(not store.needs_download() and store.valid_download(store.state.downloads[LESSON.id]), "An interrupted download resumes without reloading the workspace.")

	var completion := {"lesson_id":LESSON.id, "page":1, "complete":true}
	store.queue_write({"action":"reading", "lesson_id":LESSON.id, "page":1, "complete":true, "operation_id":"completed-reading"})
	workspace._student_sync_after = 0
	workspace.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_reply(await _take_request('"action":"me"'), ME)
	var award := {"student_id":PROFILE.id,"achievement_id":"reading_1","awarded_at":"2026-12-03T02:00:00Z","backfilled":false}
	_check(workspace.achievement_notices.is_empty(), "Queued work has no award before confirmation.")
	_reply(await _take_request('"action":"operation_status"'), {"confirmed":true, "result":{"reading":completion,"new_achievements":[award]}})
	var completed_snapshot := SNAPSHOT.merged({"reading":[completion], "achievement_counts":{"reading":1},
		"achievement_catalog":[{"id":"reading_1","category":"reading","name":"Unang Pagbasa","description":"Tapusin ang pagbasa.","threshold":1}],
		"achievements":[award]}, true)
	var updated_workspace := await _take_request('"action":"workspace"')
	_check(store.view().get("achievements", []) == [award], "The confirmed award is cached before the workspace reload.")
	_reply(updated_workspace, completed_snapshot)
	await create_timer(0.25).timeout
	_check(workspace.data.get("achievement_counts", {}).get("reading") == 1, "A newly confirmed completion also updates the workspace summary.")
	_check(not server.is_connection_available(), "Updating the summary reuses current downloads.")
	_check(workspace.achievement_notices.size() == 1 and workspace.data.get("achievements", []) == [award], "Recovered completion saves and announces the new award.")
	var dismissed_ids: Array[String] = ["reading_1"]
	workspace._acknowledge_achievements(dismissed_ids)
	root.get_node("Notifications").reset()
	workspace.accept_achievements({"new_achievements":[award]})
	_check(workspace.achievement_notices.is_empty(), "Retrying the same award does not replay the notice.")

	store.workspace_checked_at = -1
	workspace._student_sync_after = 0
	workspace.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_reply(await _take_request('"action":"me"'), {"message":"Local connection failure"}, 503)
	await create_timer(0.25).timeout
	_check(workspace._student_sync_after > Time.get_ticks_msec() + 25000, "A failed refresh delays the next attempt.")
	_check(not workspace.data.is_empty() and not workspace.workspace_progress.visible, "A failed automatic refresh keeps cached content on screen.")
	workspace.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await create_timer(0.25).timeout
	_check(not server.is_connection_available(), "Resuming does not bypass the failure backoff.")

	workspace.retry_sync()
	var retry_request := await _take_request('"action":"me"')
	await create_timer(0.25).timeout
	_check(workspace.busy and workspace.workspace_progress.visible, "An explicit retry shows foreground progress.")
	_reply(retry_request, ME)
	_reply(await _take_request('"action":"workspace"'), SNAPSHOT)
	_reply(await _take_request('"action":"content_manifest"'), {"publications":[{"publication_id":LESSON.id, "checksum":cached.checksum}]})
	await create_timer(0.3).timeout
	_check(not workspace.busy and workspace._student_sync_failures == 0, "A successful explicit retry resets backoff.")

	root.get_node("GameAudio").end_session()
	workspace.queue_free()
	backend.offline_store = null
	store = null
	server.stop()
	await process_frame
	await process_frame
	await create_timer(0.15).timeout
	if failures == 0:
		print("Student background sync checks passed")
	quit(int(failures > 0))

func _take_request(expected: String) -> StreamPeerTCP:
	var deadline := Time.get_ticks_msec() + 2000
	while not server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not server.is_connection_available():
		_check(false, "Missing fixture request for " + expected)
		return null
	var peer := server.take_connection()
	var request := ""
	while not expected in request and Time.get_ticks_msec() < deadline:
		peer.poll()
		request += peer.get_utf8_string(peer.get_available_bytes())
		await process_frame
	_check(expected in request, "Unexpected fixture request. Expected " + expected)
	return peer

func _reply(peer: StreamPeerTCP, payload: Dictionary, code := 200) -> void:
	if peer == null:
		return
	var body := JSON.stringify(payload).to_utf8_buffer()
	var headers := "HTTP/1.1 %d Fixture\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [code, body.size()]
	peer.put_data(headers.to_utf8_buffer() + body)
	peer.disconnect_from_host()
