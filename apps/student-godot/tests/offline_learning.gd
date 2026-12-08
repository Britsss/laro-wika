extends SceneTree
## Fictional fixture + memory-only vault. Does not establish Android encryption/device acceptance.
var checks := 0
var failures: Array[String] = []
var backend
var teacher_token := ""
var disconnected := false
var lose_action := ""
var calls: Array[Dictionary] = []
var broken_download := false
var vault := Vault.new()
var lesson_id := ""
var content: Dictionary

class Vault extends RefCounted:
	var files := {}
	var session := ""
	var fail_save := false
	func saveLearning(partition: String, value: String) -> bool:
		if fail_save:
			return false
		files[partition] = value
		return true
	func loadLearning(partition: String) -> String:
		return files.get(partition, "")
	func hasLearning(partition: String) -> bool:
		return files.has(partition)
	func clearLearning(partition: String) -> bool:
		files.erase(partition)
		return true
	func saveSession(value: String) -> bool:
		session = value
		return true
	func loadSession() -> String:
		return session
	func clearSession() -> bool:
		session = ""
		return true

class DisconnectedBackend extends "res://scripts/Backend.gd":
	func _transport(_path: String, _body: Dictionary, _authenticated := true, _credential := "") -> Dictionary:
		return {"error":{"code":"network"}}

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var h := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [h.substr(0,8),h.substr(8,4),h.substr(12,4),h.substr(16,4),h.substr(20)]

func send(body: Dictionary) -> Dictionary:
	calls.append(body.duplicate(true))
	if disconnected:
		return {"error":{"code":"network"}}
	var result: Dictionary = await backend._learning_raw(body)
	if broken_download and body.action == "content_manifest" and not result.has("error"):
		for entry in result.publications:
			if entry.publication_id == lesson_id:
				entry.checksum = "0".repeat(64)
	if broken_download and body.action == "download_content":
		return {"error":{"code":"network"}}
	if body.action == lose_action and not result.has("error"):
		lose_action = ""
		return {"error":{"code":"unconfirmed"}}
	return result

func queue(store, action: String, extra := {}) -> Dictionary:
	var body := {"action":action,"lesson_id":lesson_id,"operation_id":uuid()}
	body.merge(extra)
	var result: Dictionary = store.queue_write(body)
	check(not result.has("error"), "local " + action + " committed")
	return result

func capture(ws, name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var directory := OS.get_environment("LW_QA_OUTPUT")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("res://../../output/offline-native")
	DirAccess.make_dir_recursive_absolute(directory)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(directory.path_join(name + ".png")) == OK, "capture " + name)

func run() -> void:
	backend = root.get_node("Backend")
	var fixture_url: String = backend.base_url
	backend.set_script(load("res://tests/OfflineBackend.gd"))
	backend._ready()
	backend.base_url = fixture_url
	backend.set_process(false)
	if not backend.fixture_mode:
		check(false, "requires source-only fictional fixture")
		quit(1)
		return
	content = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../output/grade6/native-test-content.json")))
	check(not content.is_empty(), "eight-mode fictional content available")
	var extra_item: Dictionary = content.activities[0].items[0].duplicate(true)
	extra_item.id = "item-2"
	content.activities[0].items.append(extra_item)
	check(not (await backend.login_teacher("teacher@example.test", "FictionalTeacher!2026")).has("error"), "teacher login")
	teacher_token = backend.token
	lesson_id = uuid()
	var cid: String = (await backend.account({"action":"classes"})).classes[0].id
	check(not (await backend.learning({"action":"save_draft","class_id":cid,"lesson_id":lesson_id,"operation_id":uuid(),"version":0,"content":content})).has("error"), "teacher authors all modes")
	check(not (await backend.learning({"action":"publish","class_id":cid,"lesson_id":lesson_id,"operation_id":uuid(),"version":1})).has("error"), "teacher publishes")
	backend._vault = vault
	backend.fixture_mode = false # Injected test vault only; enable normal session envelopes.
	check(not (await backend.login_student("sample.learner", "FictionalStudent!2026")).has("error"), "student login")
	if backend.profile.must_change_password:
		check(not (await backend.change_password("FictionalStudent!2026", "OfflineFictional!2026")).has("error"), "password setup")
	check(not (await backend.account({"action":"join_class","code":"BUKAS6"})).has("error"), "class confirmation")
	await backend.load_profile()
	var store = backend.offline_store
	check(store != null, "ready student gets offline store")
	var data: Dictionary = await backend.learning({"action":"workspace"})
	check(not data.has("error") and store.status(lesson_id).begins_with("Available offline"), "automatic verified downloads")
	check(store.can_restore(), "validated ready account can reopen offline")
	check(not JSON.stringify(store.state.downloads).contains('\\"solution\\"'), "cached content excludes solutions")
	var other = load("res://scripts/OfflineLearning.gd").new()
	other.open(vault, backend.base_url, "another-student")
	check(not other.can_restore(), "other student cannot read this partition")
	other.open(vault, "https://another-project.example", backend.user_id)
	check(not other.can_restore(), "other project cannot read this partition")
	var confirmed_rewards: Dictionary = store.view()._confirmed_rewards
	store.offline = true
	disconnected = true
	backend.disconnected = true
	var ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	ws.teacher = false
	ws.loading = false
	ws.selected_class = backend.classroom
	ws.data = store.view()
	ws.route = "home"
	ws.render()
	check(ws.error_message.is_empty(), "offline Home renders")
	DisplayServer.window_set_size(Vector2i(390,844))
	await capture(ws, "offline-home-390")
	var legacy: Dictionary
	for l in ws.data.lessons:
		if not l.content.questions.is_empty():
			legacy = l
	ws.open_lesson(legacy)
	ws.page = legacy.content.pages.size()-1
	await ws.complete_reading()
	check(store.find_record(store.view(), "reading", legacy.id).complete, "reader UI persists offline completion")
	await ws.start_game(legacy)
	for index in range(legacy.content.questions.size()):
		ws.question_index = index
		ws.selected_choice = 0
		await ws.submit_answer()
		check(ws.attempt.answers[index].get("pending_sync", false), "legacy UI withholds correctness")
	check(ws.attempt.complete, "legacy offline UI completes")
	ws.show_review()
	await capture(ws, "offline-pending-result-390")
	ws.sign_out()
	check(store.pending_count() > 0 and backend.role == "student", "logout warns and retains work until explicit discard")
	root.get_node("Notifications").reset()
	ws.queue_free()
	var page: int = content.pages.size()-1
	var skipped: Dictionary = store.queue_write({"action":"reading","lesson_id":lesson_id,"operation_id":uuid(),"page":page,"complete":true})
	check(skipped.get("error",{}).get("code") == "lesson_locked","offline rejects skipping the preceding lesson")
	var predecessor: Dictionary = store.view().lessons[1]
	check(not store.queue_write({"action":"reading","lesson_id":predecessor.id,"operation_id":uuid(),"page":predecessor.content.pages.size()-1,"complete":true}).has("error"),"preceding downloaded lesson opens after local completion")
	check(store.view()._confirmed_rewards == confirmed_rewards,"offline completions do not change confirmed reward totals")
	queue(store, "reading", {"page":page,"complete":true})
	check(store.view().reading.any(func(r): return r.lesson_id == lesson_id and r.complete), "local reading unlocks linked games")
	var games = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(games)
	games.teacher = false
	games.loading = false
	games.selected_class = backend.classroom
	for a in content.activities:
		if a.mode == "time_attack":
			var blocked: Dictionary = store.queue_write({"action":"start_activity","lesson_id":lesson_id,"activity_id":a.id,"operation_id":uuid()})
			check(blocked.get("error", {}).get("code") == "timed_online_required", "first timed assessment requires a connection")
			var early: Dictionary = store.queue_write({"action":"start_activity","lesson_id":lesson_id,"activity_id":a.id,"practice":true,"operation_id":uuid()})
			check(early.get("error", {}).get("code") == "not_ready", "timed replay requires a recorded result")
			continue
		var started := queue(store, "start_activity", {"activity_id":a.id,"practice":false})
		var attempt_id: String = started.activity_attempt.id
		var queued_count: int = store.pending_count()
		var resumed: Dictionary = store.queue_write({"action":"start_activity","lesson_id":lesson_id,"activity_id":a.id,"practice":false,"operation_id":uuid()})
		check(not resumed.has("error") and resumed.activity_attempt.id == attempt_id and store.pending_count() == queued_count, "offline " + a.mode + " resumes one durable start")
		games.data = store.view()
		var public_lesson: Dictionary = games.data.lessons.filter(func(l): return l.id == lesson_id)[0]
		games.activity_ui.open(public_lesson, public_lesson.content.activities.filter(func(item): return item.id == a.id)[0])
		games.activity_ui.accept(started)
		games.route = "activity_play"
		games.render()
		check(not games.activity_ui.record.is_empty(), "offline " + a.mode + " play screen renders")
		for index in range(a.items.size()):
			var item: Dictionary = a.items[index]
			var response: Variant = item.solution[0] if a.mode == "typing" else item.get("solution", item.get("accepted", [""])[0])
			var answered := queue(store, "submit_activity", {"activity_id":a.id,"attempt_id":attempt_id,"index":index,"response":response})
			check(answered.activity_attempt.score == null and not answered.activity_attempt.answers[index].has("correct"), "offline " + a.mode + " does not invent a score")
			var duplicate: Dictionary = store.queue_write({"action":"submit_activity","lesson_id":lesson_id,"activity_id":a.id,"attempt_id":attempt_id,"index":index,"response":response,"operation_id":uuid()})
			check(duplicate.has("error"), "offline " + a.mode + " answer locked")
			if not answered.activity_attempt.complete:
				queue(store, "advance_activity", {"activity_id":a.id,"attempt_id":attempt_id})
		games.activity_ui.accept({"activity_attempt":store.find_record(store.view(), "activity_attempts", lesson_id, a.id),"server_time":""})
		games.route = "activity_result"
		games.render()
		var early: Dictionary = store.queue_write({"action":"start_activity","lesson_id":lesson_id,"activity_id":a.id,"practice":true,"operation_id":uuid()})
		check(early.get("error", {}).get("code") == "not_ready", "pending result does not unlock practice " + a.mode)
	games.data = store.view()
	games.route = "progress"
	games.render()
	check(games.data.attempts.any(func(a): return a.get("pending_sync", false)), "pending progress screen renders without a score")
	var timed_record: Dictionary = store.find_record(store.view(), "activity_attempts", lesson_id, content.activities[5].id).duplicate(true)
	timed_record.merge({"kind":"assessment","state":"active","complete":false,"deadline":"2026-11-13T00:00:00Z"}, true)
	games.activity_ui.activity = content.activities[5]
	games.activity_ui.timer_until = Time.get_ticks_msec() + 5000
	var original_timer: int = games.activity_ui.timer_until
	games.activity_ui.accept({"activity_attempt":timed_record,"server_time":""})
	check(games.activity_ui.timer_until == original_timer, "workspace refresh cannot erase an active authoritative countdown")
	games.queue_free()
	# Failed local writes must never be presented as saved.
	var count: int = store.pending_count()
	vault.fail_save = true
	var failed: Dictionary = store.queue_write({"action":"reading","lesson_id":lesson_id,"operation_id":uuid(),"page":0,"complete":false})
	check(failed.has("error") and store.pending_count() == count, "storage failure preserves prior durable queue")
	vault.fail_save = false
	var reopened = load("res://scripts/OfflineLearning.gd").new()
	reopened.open(vault, backend.base_url, backend.user_id)
	reopened.offline = true
	check(reopened.pending_count() == count and reopened.view().activity_attempts.size() == 7, "force-close restores all work")
	var fresh := DisconnectedBackend.new()
	root.add_child(fresh)
	fresh.set_process(false)
	fresh.fixture_mode = false
	fresh.base_url = backend.base_url
	fresh._vault = vault
	check((await fresh.restore_session()).get("offline", false), "cold Android-style startup restores offline workspace without refreshing credentials")
	fresh.queue_free()
	# Losing a committed response must retain the same request and recover its receipt.
	disconnected = false
	backend.disconnected = false
	lose_action = "start_activity"
	var lost: Dictionary = await reopened.synchronize(send)
	check(lost.has("error") and reopened.pending_count() > 0, "lost reply retains queue")
	var frozen: Dictionary = reopened.state.queue[0].wire.duplicate(true)
	var recovered: Dictionary = await reopened.synchronize(send)
	if reopened.pending_count() > 0:
		print("OFFLINE_PENDING=", reopened.state.queue.map(func(e): return {"action":e.body.action,"activity_id":e.body.get("activity_id", ""),"conflict":e.get("conflict",false)}), " CONFLICTS=", reopened.state.conflicts)
	check(not recovered.has("error") and reopened.pending_count() == 0, "receipt recovery uploads all offline assessments")
	check(calls.filter(func(c): return c.action == "start_activity" and c.operation_id == frozen.operation_id).size() == 1, "lost start is not created twice")
	data = await reopened.refresh(send)
	check(data.activity_attempts.filter(func(r): return r.lesson_id == lesson_id and r.complete).size() == 7, "all offline assessments completed on server")
	check(data._confirmed_rewards.xp == 110 and data._confirmed_rewards.stars >= 6, "sync grants distinct reading and assessment rewards")
	check(reopened.view()._confirmed_rewards == data._confirmed_rewards, "reopening the result cannot duplicate rewards")
	for record in data.activity_attempts:
		if record.lesson_id == lesson_id:
			check(record.score == null if record.kind == "practice" else record.score != null, "server confirms " + record.mode + " grading policy")
	var report: Dictionary = await backend._request("/functions/v1/learning-api", {"action":"report","class_id":cid,"lesson_id":lesson_id}, true, teacher_token)
	check(report.students.any(func(s): return s.activity_attempts.size() == 7), "teacher receives synced records")
	check(not (await reopened.synchronize(send)).has("error") and reopened.pending_count() == 0, "repeat sync is a no-op")
	reopened.offline = true
	var practice := queue(reopened, "start_activity", {"activity_id":content.activities[1].id,"practice":true})
	queue(reopened, "submit_activity", {"activity_id":content.activities[1].id,"attempt_id":practice.activity_attempt.id,"index":0,"response":content.activities[1].items[0].solution})
	await reopened.synchronize(send)
	var separate: Dictionary = await reopened.refresh(send)
	check(separate.activity_attempts.filter(func(a): return a.lesson_id == lesson_id and a.activity_id == content.activities[1].id).size() == 2, "practice receipt preserves the original assessment record")
	# Reproduce a saved queue from the older client after another session advanced the game.
	var activity: Dictionary = content.activities[0]
	var started: Dictionary = await backend._learning_raw({"action":"start_activity", "lesson_id":lesson_id, "activity_id":activity.id, "practice":true, "operation_id":uuid()})
	var base := {"lesson_id":lesson_id, "activity_id":activity.id, "attempt_id":started.activity_attempt.id}
	var first := base.merged({"action":"submit_activity", "operation_id":uuid(), "index":0, "response":activity.items[0].solution})
	check(not (await backend._learning_raw(first)).has("error"), "server confirms first practice answer")
	var advance := base.merged({"action":"advance_activity", "operation_id":uuid()})
	check(not (await backend._learning_raw(advance)).has("error"), "server advances to the second item")
	await reopened.refresh(send)
	first.operation_id = uuid()
	advance.operation_id = uuid()
	var second := base.merged({"action":"submit_activity", "operation_id":uuid(), "index":1, "response":activity.items[1].solution})
	check(reopened.queue_write(advance).has("error") and reopened.pending_count() == 0, "an already-active game cannot queue another advance")
	var parked: Dictionary = reopened.state.duplicate(true)
	parked.queue = [{"body":first, "wire":first, "conflict":true}, {"body":advance, "conflict":true}, {"body":second, "conflict":true}]
	parked.conflicts = ["May gawaing hindi ma-sync. Mananatili ang kumpirmadong sagot sa server. This request ID belongs to different details."]
	check(reopened.commit(parked), "older queue with three conflicts saved")
	await reopened.refresh(send)
	check(reopened.pending_count() == 3 and reopened.waiting_count() == 0, "automatic refresh leaves old conflicts available for explicit retry")
	backend.offline_store = reopened
	var retry_workspace = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(retry_workspace)
	retry_workspace.loading = false
	retry_workspace.selected_class = backend.classroom
	retry_workspace.data = reopened.view()
	for screen in ["progress", "profile"]:
		retry_workspace.route = screen
		retry_workspace.render()
		var buttons: Array = retry_workspace.body.find_children("*", "Button", true, false)
		var retry_buttons := buttons.filter(func(button): return button.text.contains("Mag-sync muli") or button.name == "ProgressSync")
		check(retry_buttons.size() == 1, screen + " shows a retry button for parked work")
		if retry_buttons.size() == 1:
			retry_buttons[0].pressed.emit()
			var wait_until := Time.get_ticks_msec() + 5000
			while retry_workspace.busy and Time.get_ticks_msec() < wait_until:
				await process_frame
		var recovered_practice: Dictionary = reopened.find_attempt(reopened.view(), "activity_attempts", second)
		check(reopened.pending_count() == 0 and reopened.state.conflicts.is_empty() and recovered_practice.complete and recovered_practice.answers.size() == 2, screen + " retries parked work and preserves the two confirmed answers")
		if screen == "progress":
			# Profile retries the same queue after the second answer already has a receipt.
			check(reopened.commit(parked), "older queue restored to exercise the Profile retry")
	retry_workspace.queue_free()
	broken_download = true
	await reopened.refresh(send)
	check(reopened.valid_download(reopened.state.downloads[lesson_id]) and not reopened.download_error.is_empty(), "interrupted replacement preserves last verified download")
	broken_download = false
	# Another device's locked answer wins; rejected local work stays visible for review.
	var conflict: Dictionary = reopened.state.duplicate(true)
	var confirmed: Dictionary = data.activity_attempts.filter(func(a): return a.lesson_id == lesson_id and a.activity_id == activity.id)[0]
	conflict.queue.append({"body":{"action":"submit_activity","lesson_id":lesson_id,"activity_id":activity.id,"attempt_id":confirmed.id,"index":0,"response":(int(confirmed.answers[0].response) + 1) % 3,"operation_id":uuid()}})
	reopened.commit(conflict)
	await reopened.synchronize(send)
	check(reopened.pending_count() == 1 and reopened.state.queue[0].conflict and not reopened.state.conflicts.is_empty(), "confirmed server answer retained and local conflict surfaced")
	check(not (await reopened.synchronize(send)).has("error"), "conflicted operations are retained without retry loops")
	# Corruption cannot turn into an offline-ready item.
	var damaged: Dictionary = reopened.state.downloads[lesson_id].duplicate(true)
	damaged.payload += "x"
	check(not reopened.valid_download(damaged), "corrupted payload rejected")
	backend.offline_store = reopened
	var deactivated: Dictionary = await backend._request("/functions/v1/account-api", {"action":"deactivate_student","class_id":cid,"student_id":backend.profile.id,"operation_id":uuid()}, true, teacher_token)
	check(not deactivated.has("error"), "teacher deactivates the fictional learner")
	var denied: Dictionary = await backend.load_profile()
	check(denied.has("error") and backend.offline_store == null, "authoritative rejection clears online access")
	check(not reopened.can_restore(), "confirmed rejection locks cached workspace")
	var locked = load("res://scripts/OfflineLearning.gd").new()
	locked.open(vault, reopened.state.url, reopened.state.user_id)
	check(not locked.can_restore() and locked.pending_count() > 0, "revocation lock and isolated pending work survive restart")
	reopened.clear()
	check(not vault.hasLearning(reopened.partition), "explicit logout removes encrypted partition")
	var unreadable = load("res://scripts/OfflineLearning.gd").new()
	vault.files[reopened.partition] = "truncated-json"
	unreadable.open(vault, reopened.state.url, reopened.state.user_id)
	check(not unreadable.can_restore() and not unreadable.storage_error.is_empty(), "corrupt envelope cannot restore or be silently overwritten")
	unreadable.clear()
	reopened.active = false
	check(not reopened.commit(reopened.state.duplicate(true)), "late callbacks cannot resurrect a signed-out partition")
	backend.logout()
	print("OFFLINE_CHECKS=%s FAILURES=%s" % [checks, failures.size()])
	var directory := OS.get_environment("LW_QA_OUTPUT")
	if not directory.is_empty():
		DirAccess.make_dir_recursive_absolute(directory)
		var report_file := FileAccess.open(directory.path_join("report.json"), FileAccess.WRITE)
		if report_file:
			report_file.store_string(JSON.stringify({"checks":checks,"failures":failures,"physical_android":false,"hosted":false,"vault":"memory-only fictional test adapter"}))
	quit(0 if failures.is_empty() else 1)
