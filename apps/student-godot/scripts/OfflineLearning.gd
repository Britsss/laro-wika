extends RefCounted
signal progress
## Durable student state. Storage is injected; production uses Android Keystore only.
const GameWording := preload("res://scripts/GameWording.gd")
const TRANSIENT := ["network", "unconfirmed", "response", "service_unavailable", "provider"]
const WRITES := ["reading", "start_attempt", "answer", "start_activity", "submit_activity", "advance_activity", "pause_activity", "resume_activity"]
const ACTIVITY_STATES := {"submit_activity":"active", "advance_activity":"feedback", "pause_activity":"active", "resume_activity":"paused"}
const CONTROL_STATES := {"advance_activity":"active", "pause_activity":"paused", "resume_activity":"active"}
const CLASS_CHANGED := "Nagbago ang klase. Hindi ipapadala sa bagong klase ang dating gawain."
const SYNC_CONFLICT := "May gawaing hindi ma-sync. Mananatili ang kumpirmadong sagot sa server."
const LESSON_ARCHIVED := "May nakabinbing gawain sa naka-archive na aralin. Magsi-sync ito kapag ibinalik ang aralin."
const WAITING := "Naka-save sa device · makukuha ang resulta pagkatapos mag-sync."
var vault: Object
var partition := ""
var state: Dictionary = {}
var offline := false
var syncing := false
var storage_error := ""
var download_error := ""
var online_data: Dictionary = {}
var _synced_achievements: Dictionary = {}
var active := true
var workspace_checked_at := -1

func decode(raw: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(raw) == OK else null

func open(storage: Object, url: String, identity: String) -> void:
	vault = storage
	partition = (url + "\n" + identity).sha256_text()
	state = {"version":1, "url":url, "user_id":identity, "profile":{}, "class":{}, "workspace":{}, "downloads":{}, "queue":[], "bindings":{}, "blocked":false, "conflicts":[]}
	var raw: String = vault.loadLearning(partition)
	if raw.is_empty():
		if (OS.has_feature("android") or vault.has_method("hasLearning")) and vault.hasLearning(partition):
			storage_error = "Hindi mabasa ang naka-save na gawain. Huwag i-clear ang app storage; lumapit sa guro."
		return
	var saved: Variant = decode(raw)
	if not saved is Dictionary or saved.get("version") != 1 or saved.get("url") != url or saved.get("user_id") != identity or not saved.get("queue") is Array or not saved.get("downloads") is Dictionary or not saved.get("workspace") is Dictionary:
		storage_error = "Hindi mabasa ang naka-save na gawain. Lumapit sa guro."
		return
	state = saved

func take_synced_achievements() -> Array:
	var awards := _synced_achievements.values()
	_synced_achievements.clear()
	return awards

func failure(code: String, message: String) -> Dictionary:
	return {"error":{"code":code, "message":message}}

func commit(next: Dictionary) -> bool:
	if not active or not storage_error.is_empty():
		return false
	if not vault.saveLearning(partition, JSON.stringify(next)):
		download_error = "Hindi ma-save sa device. Magbakante ng storage at subukan muli; nananatili ang dating naka-save."
		return false
	state = next
	return true

func enroll(profile: Dictionary, classroom: Dictionary) -> bool:
	var next := state.duplicate(true)
	if not next["class"].is_empty() and next["class"].get("id") != classroom.get("id"):
		workspace_checked_at = -1
		online_data = {}
		next.workspace = {}
		_synced_achievements.clear()
		next.downloads = {}
		for entry in next.queue:
			entry.conflict = true
			entry.class_changed = true
			entry.erase("archived")
		next.conflicts.erase(LESSON_ARCHIVED)
		next.conflicts.append(CLASS_CHANGED)
	# Never persist credentials or a teacher/roster profile.
	next.profile = {}
	for key in ["id", "username", "first_name", "last_name", "display_name", "nickname", "avatar_id", "class_id", "must_change_password", "enrollment_confirmed"]:
		if profile.has(key):
			next.profile[key] = profile[key]
	next["class"] = {"id":classroom.get("id", ""), "name":classroom.get("name", ""), "active":classroom.get("active", true)}
	if classroom.has("code"):
		next["class"]["code"] = classroom.code
	next.blocked = false
	return commit(next)

func can_restore() -> bool:
	return storage_error.is_empty() and not state.get("blocked", false) and not state.profile.is_empty() and not state.profile.get("must_change_password", true) and state.profile.get("enrollment_confirmed", false) and not state.workspace.is_empty()

func pending_count() -> int:
	return state.get("queue", []).size()

func waiting_count() -> int:
	return state.queue.filter(func(entry): return not entry.get("conflict", false) and not entry.get("archived", false)).size()

func needs_download() -> bool:
	if not download_error.is_empty():
		return true
	for item in state.workspace.get("lessons", []):
		var cached: Dictionary = state.downloads.get(item.id, {})
		if cached.get("status") != "ready" or not matches_revision(cached, item):
			return true
	return false

func has_pending_voice(attempt_id: String) -> bool:
	var confirmed_id: String = state.bindings.get(attempt_id, attempt_id)
	for entry in state.queue:
		var body: Dictionary = entry.body
		var queued_id: String = str(body.get("attempt_id", ""))
		if not entry.get("conflict", false) and body.get("input_method") == "voice" and state.bindings.get(queued_id, queued_id) == confirmed_id:
			return true
	return false

func lock() -> void:
	var next := state.duplicate(true)
	next.blocked = true
	commit(next)

func clear() -> bool:
	return vault.clearLearning(partition)

const Progression = preload("res://scripts/StudentProgression.gd")

func view() -> Dictionary:
	var data: Dictionary = state.workspace.duplicate(true)
	# Queued rereading can mark a confirmed row pending. Keep its earned XP.
	data._confirmed_rewards = Progression.totals(state.workspace)
	var confirmed_reading := {}
	for record in state.workspace.get("reading", []):
		if record.get("complete", false) and not record.get("pending_sync", false):
			confirmed_reading[record.lesson_id] = true
	data._confirmed_reading = confirmed_reading
	var lessons: Array = []
	for header in data.get("lessons", []):
		var cached: Dictionary = state.downloads.get(header.id, {})
		var downloaded: Dictionary = decode(cached.payload) if valid_download(cached) else {}
		if not downloaded.is_empty() and matches_revision(cached, header):
			lessons.append(downloaded)
		else:
			var unavailable: Dictionary = header.duplicate(true)
			unavailable._unavailable = true
			if not offline:
				for live in online_data.get("lessons", []):
					if live.id == header.id:
						unavailable = live.duplicate(true)
			lessons.append(unavailable)
	data.lessons = lessons
	for entry in state.queue:
		if not entry.get("conflict", false) and not entry.get("archived", false):
			reduce(data, entry.body)
	return data

func valid_download(entry: Dictionary) -> bool:
	var payload: String = entry.get("payload", "")
	return entry.get("status") == "ready" and not payload.is_empty() and payload.to_utf8_buffer().size() == int(entry.get("size_bytes", -1)) and payload.sha256_text() == entry.get("checksum") and decode(payload) is Dictionary

func matches_revision(download: Dictionary, lesson: Dictionary) -> bool:
	return int(download.get("lesson_revision", 1)) == int(lesson.get("lesson_revision", 1))

func status(id: String) -> String:
	var entry: Dictionary = state.downloads.get(id, {})
	for header in state.workspace.get("lessons", []):
		if header.id == id and valid_download(entry) and matches_revision(entry, header):
			return "Available offline · Magagamit kahit walang internet"
	return "" if entry.get("status") == "downloading" else "Download failed · Kailangan ng internet; subukan muli"

func find_record(data: Dictionary, collection: String, lesson_id: String, activity_id := "", kind := "") -> Dictionary:
	var found: Dictionary = {}
	for row in data.get(collection, []):
		if row.lesson_id == lesson_id and (activity_id.is_empty() or row.get("activity_id") == activity_id) and (kind.is_empty() or row.get("kind") == kind):
			if not kind.is_empty() or found.get("kind") != "assessment":
				found = row
	return found

func find_attempt(data: Dictionary, collection: String, body: Dictionary) -> Dictionary:
	var id: String = state.bindings.get(body.attempt_id, body.attempt_id)
	for row in data.get(collection, []):
		if row.id == id and row.lesson_id == body.lesson_id and row.get("activity_id", "") == body.get("activity_id", ""):
			return row
	return {}

func reduce(data: Dictionary, body: Dictionary) -> Dictionary:
	var lesson: Dictionary = {}
	for item in data.get("lessons", []):
		if item.id == body.lesson_id:
			lesson = item
	var prerequisite := Progression.locked_prerequisite(data, body.lesson_id)
	if not prerequisite.is_empty():
		return failure("lesson_locked", Progression.lock_text(prerequisite))
	if lesson.is_empty() or lesson.get("_unavailable", false):
		return failure("offline_unavailable", "Kailangan munang ma-download ang aralin habang online.")
	var revision := int(body.get("lesson_revision", 1))
	if revision != int(lesson.get("lesson_revision", 1)):
		return failure("operation_conflict", "Nagbago ang bersiyon. Buksan muli ang aralin.")
	var action: String = body.action
	if action == "reading":
		var row := find_record(data, "reading", body.lesson_id)
		if row.is_empty():
			row = {"lesson_id":body.lesson_id,"page":0,"complete":false,"lesson_revision":revision}
			data.get_or_add("reading", []).append(row)
		row.page = body.page
		row.complete = row.complete or body.complete
		row.pending_sync = true
		return {"reading":row,"pending_sync":true}
	var activity: Dictionary = {}
	if action.contains("activity"):
		for item in lesson.content.get("activities", []):
			if item.id == body.get("activity_id"):
				activity = item
		if activity.is_empty():
			return failure("offline_unavailable", "Hindi available ang larong ito offline.")
	var collection := "activity_attempts" if not activity.is_empty() else "attempts"
	var row := find_record(data, collection, body.lesson_id, body.get("activity_id", ""))
	if action == "start_activity":
		var practice: bool = body.get("practice", false) or activity.mode in ["flashcard", "typing"]
		row = find_record(data, collection, body.lesson_id, body.activity_id, "assessment")
		if practice:
			row = {}
			for candidate in data.get(collection, []):
				if candidate.lesson_id == body.lesson_id and candidate.activity_id == body.activity_id and candidate.kind == "practice" and not candidate.complete:
					row = candidate
					break
	if body.has("attempt_id"):
		row = find_attempt(data, collection, body)
	if action in ["start_attempt", "start_activity"]:
		if lesson.content.get("kind", "lesson") != "game" and not find_record(data, "reading", body.lesson_id).get("complete", false):
			return failure("not_ready", "Tapusin muna ang pagbasa.")
		if row.is_empty():
			row = {"id":body.get("local_id", body.operation_id),"lesson_id":body.lesson_id,"answers":[],"complete":false,"score":null,"total":lesson.content.get("questions", []).size(),"state":"active"}
			if not activity.is_empty():
				row.merge({"activity_id":activity.id,"mode":activity.mode,"kind":"practice" if body.get("practice", false) or activity.mode in ["flashcard", "typing"] else "assessment","total":activity.items.size(),"deadline":null,"remaining_ms":0}, true)
			data.get_or_add(collection, []).append(row)
		# Do not mark an already confirmed complete record pending merely by opening it.
		if not row.complete:
			row.pending_sync = true
	elif row.is_empty():
		return failure("not_ready", "Buksan muna ang parehong gawain.")
	elif ACTIVITY_STATES.has(action) and (row.complete or row.state != ACTIVITY_STATES[action]):
		return failure("operation_conflict", "Nagbago ang katayuan ng laro. Suriin at ituloy ang parehong gawain.")
	elif action in ["answer", "submit_activity"]:
		if int(body.index) != row.answers.size() or row.complete:
			return failure("operation_conflict", "Naka-lock na ang sagot na ito.")
		if body.get("input_method") == "voice":
			# Play stays on the same item until the server records an answer or a retry.
			return {"voice_pending":true}
		if action == "answer":
			row.answers.append({"choice":body.choice,"pending_sync":true})
		else:
			var answer := {"response":body.response,"pending_sync":true}
			if activity.mode == "flashcard":
				answer.rating = body.response
				answer.meaning = activity.items[int(body.index)].meaning
			row.answers.append(answer)
		row.complete = row.answers.size() == int(row.total)
		row.state = "complete" if row.complete else "feedback"
		row.score = null
		row.pending_sync = true
	else:
		row.state = CONTROL_STATES[action]
		row.pending_sync = true
	return {"activity_attempt" if not activity.is_empty() else "attempt":row, "pending_sync":row.get("pending_sync", false), "server_time":""}

func queue_write(body: Dictionary) -> Dictionary:
	if state.get("blocked", false):
		return failure("session_invalid", "Pumasok muli habang online.")
	if body.has("attempt_id") and has_pending_voice(str(body.attempt_id)):
		return failure("voice_pending", "Kumpirmahin muna ang sagot na ipinadala.")
	if body.get("input_method") == "voice" and offline:
		return failure("voice_online_required", "Kailangan ng internet para suriin ang binigkas na sagot. Maaari mo itong isulat.")
	var data := view()
	var copy := body.duplicate(true)
	if copy.action in ["start_activity", "start_attempt"]:
		copy.local_id = copy.operation_id
	if copy.action == "start_activity":
		for lesson in data.lessons:
			if lesson.id == copy.lesson_id:
				for a in lesson.content.get("activities", []):
					if a.id == copy.activity_id and a.mode == "time_attack" and offline:
						copy.practice = true
	var result := reduce(data, copy)
	if result.has("error"):
		return result
	if offline and copy.action in ["start_attempt", "start_activity"]:
		var record: Dictionary = result.get("activity_attempt", result.get("attempt", {}))
		if record.id != copy.local_id and record.get("pending_sync", false):
			return result # Resume the durable local start instead of queuing another one.
	var next := state.duplicate(true)
	next.queue.append({"body":copy})
	if not commit(next):
		return failure("offline_storage", storage_error if not storage_error.is_empty() else download_error)
	return result

func synchronize(send: Callable) -> Dictionary:
	if syncing:
		return failure("offline_busy", "Sandali lang, nagsi-sync pa.")
	syncing = true
	var result := await _synchronize(send)
	syncing = false
	return result

func retry_conflicts() -> bool:
	var next := state.duplicate(true)
	var changed := false
	var class_changed: bool = CLASS_CHANGED in next.conflicts
	for entry in next.queue:
		if entry.get("conflict", false) and not entry.get("class_changed", class_changed):
			entry.erase("conflict")
			changed = true
	if not changed:
		return true
	next.conflicts = [CLASS_CHANGED] if class_changed else []
	if LESSON_ARCHIVED in state.conflicts:
		next.conflicts.append(LESSON_ARCHIVED)
	return commit(next)

func reconcile_conflict(send: Callable, wire: Dictionary, rejected: Dictionary) -> Dictionary:
	if not wire.action in ["answer", "submit_activity"] and not CONTROL_STATES.has(wire.action):
		return rejected
	var remote: Dictionary = await send.call({"action":"workspace"})
	if remote.has("error"):
		return remote
	var legacy: bool = wire.action == "answer"
	var row := find_attempt(remote, "attempts" if legacy else "activity_attempts", wire)
	if row.is_empty():
		return rejected
	if CONTROL_STATES.has(wire.action):
		# A retry can encounter a transition that is already reflected on the server.
		if not row.complete and (row.state != CONTROL_STATES[wire.action] or row.get("deadline") != null):
			return rejected
	else:
		var index := int(wire.index)
		if index < 0 or index >= row.answers.size():
			return rejected
		var answer: Dictionary = row.answers[index]
		var key := "choice" if legacy else "response"
		if not answer.has(key) or answer[key] != wire.get(key) or answer.get("input_method") != wire.get("input_method"):
			return rejected
	return {"attempt" if legacy else "activity_attempt":row}

func _synchronize(send: Callable) -> Dictionary:
	var results := {}
	while not state.queue.is_empty():
		var queue_index := -1
		for i in range(state.queue.size()):
			if not state.queue[i].get("conflict", false) and not state.queue[i].get("archived", false):
				queue_index = i
				break
		if queue_index < 0:
			break
		var entry: Dictionary = state.queue[queue_index]
		if not entry.has("wire"):
			var wire: Dictionary = entry.body.duplicate(true)
			wire.erase("local_id")
			if wire.has("attempt_id"):
				wire.attempt_id = state.bindings.get(wire.attempt_id, wire.attempt_id)
			var frozen := state.duplicate(true)
			frozen.queue[queue_index].wire = wire
			if not commit(frozen):
				return failure("offline_storage", download_error)
			entry = state.queue[queue_index]
		var status_result: Dictionary = await send.call({"action":"operation_status","operation_id":entry.wire.operation_id})
		if status_result.has("error"):
			return status_result
		var result: Dictionary = status_result.result if status_result.get("confirmed", false) else await send.call(entry.wire)
		if result.get("error", {}).get("code") == "operation_conflict":
			result = await reconcile_conflict(send, entry.wire, result)
		if result.get("error", {}).get("code") == "lesson_archived":
			var parked := state.duplicate(true)
			for i in range(queue_index, parked.queue.size()):
				var item: Dictionary = parked.queue[i]
				if item.body.lesson_id == entry.body.lesson_id and not item.get("conflict", false):
					item.archived = true
					results[item.body.operation_id] = result
			if LESSON_ARCHIVED not in parked.conflicts:
				parked.conflicts.append(LESSON_ARCHIVED)
			if not commit(parked):
				return failure("offline_storage", download_error)
			workspace_checked_at = -1
			continue
		if result.has("error"):
			if result.error.get("code") not in TRANSIENT + ["cancelled", "session_invalid", "session_expired"]:
				var blocked := state.duplicate(true)
				var attempt_id: String = entry.wire.get("attempt_id", entry.body.get("local_id", ""))
				for i in range(queue_index, blocked.queue.size()):
					var dependent: Dictionary = blocked.queue[i]
					if dependent.get("conflict", false) or dependent.body.lesson_id != entry.body.lesson_id:
						continue
					var local_id: String = dependent.body.get("attempt_id", "")
					var same_attempt: bool = not attempt_id.is_empty() and state.bindings.get(local_id, local_id) == attempt_id
					if i == queue_index or entry.body.action == "reading" or same_attempt:
						dependent.conflict = true
						dependent.class_changed = false
				if SYNC_CONFLICT not in blocked.conflicts:
					blocked.conflicts.append(SYNC_CONFLICT)
				if not commit(blocked):
					return failure("offline_storage", download_error)
				results[entry.body.operation_id] = result
				continue
			return result
		var next := state.duplicate(true)
		var local_id: String = entry.body.get("local_id", "")
		if not local_id.is_empty():
			var record: Dictionary = result.get("activity_attempt", result.get("attempt", {}))
			if not record.is_empty():
				next.bindings[local_id] = record.id
		# Keep the last confirmed snapshot current even when a later queued write fails.
		var summary_changed := _workspace_summary_changed(result)
		var known_awards: Array = state.workspace.get("achievements", [])
		var new_awards: Array = result.get("new_achievements", []).filter(
			func(award): return not known_awards.any(func(known): return known.achievement_id == award.achievement_id))
		Progression.merge_confirmed_records(next.workspace, result)
		results[entry.body.operation_id] = result
		next.queue.remove_at(queue_index)
		if not commit(next):
			return failure("offline_storage", download_error)
		for award in new_awards:
			_synced_achievements[award.achievement_id] = award.duplicate(true)
		if summary_changed:
			workspace_checked_at = -1
	return {"results":results}

func _workspace_summary_changed(result: Dictionary) -> bool:
	if not result.get("new_achievements", []).is_empty():
		return true
	var collections := {"reading":"reading", "attempt":"attempts", "activity_attempt":"activity_attempts"}
	for key in collections:
		var record: Dictionary = result.get(key, {})
		if not record.get("complete", false):
			continue
		var identity := "id" if key == "activity_attempt" else "lesson_id"
		var previous: Array = state.workspace.get(collections[key], [])
		if not previous.any(func(row): return row.get(identity) == record.get(identity) and row.get("complete", false)):
			return true
	return false

func refresh(send: Callable, retry_parked := false, reload_workspace := true) -> Dictionary:
	# Account validation happens in Backend before this method, including on reconnect.
	if retry_parked and not retry_conflicts():
		return failure("offline_storage", download_error)
	var synced := await synchronize(send)
	if synced.has("error") and synced.error.get("code") in TRANSIENT:
		offline = true
		return view()
	if synced.has("error"):
		return synced
	if not reload_workspace and workspace_checked_at >= 0:
		if needs_download():
			await _download_lessons(send)
		return view()
	var remote: Dictionary = await send.call({"action":"workspace"})
	if remote.has("error"):
		if remote.error.get("code") in TRANSIENT and can_restore():
			offline = true
			return view()
		return remote
	offline = false
	online_data = remote.duplicate(true)
	var next := state.duplicate(true)
	next.workspace = remote.duplicate(true)
	for lesson in next.workspace.lessons:
		lesson._has_games = not lesson.content.get("questions", []).is_empty() or not lesson.content.get("activities", []).is_empty()
		lesson.content = {"title":GameWording.publication_title(lesson.content),"description":lesson.content.description,"kind":lesson.content.get("kind", "lesson"),"pages":[],"questions":[],"glossary":[],"activities":[]}
	var allowed := {}
	for item in remote.lessons:
		allowed[item.id] = true
	for id in next.downloads.keys():
		if not allowed.has(id):
			next.downloads.erase(id)
	var resumed := false
	for entry in next.queue:
		if entry.get("archived", false) and allowed.has(entry.body.lesson_id):
			entry.erase("archived")
			resumed = true
	if not next.queue.any(func(entry): return entry.get("archived", false)):
		next.conflicts.erase(LESSON_ARCHIVED)
	if not commit(next):
		return remote
	workspace_checked_at = Time.get_ticks_msec()
	progress.emit()
	if reload_workspace or needs_download():
		await _download_lessons(send)
	if resumed:
		var retried := await synchronize(send)
		if retried.has("error"):
			if retried.error.get("code") not in TRANSIENT:
				return retried
			offline = true
	return view()

func _download_lessons(send: Callable) -> void:
	download_error = ""
	var manifest: Dictionary = await send.call({"action":"content_manifest"})
	if manifest.has("error"):
		download_error = "Hindi ma-download ang mga aralin. Subukan muli habang online."
		return
	for item in manifest.publications:
		var cached: Dictionary = state.downloads.get(item.publication_id, {})
		if valid_download(cached) and cached.checksum == item.checksum:
			continue
		var loading := state.duplicate(true)
		if not valid_download(cached):
			loading.downloads[item.publication_id] = {"status":"downloading"}
		if not commit(loading):
			break
		progress.emit()
		var request := {"action":"download_content","lesson_id":item.publication_id}
		if item.has("lesson_revision"):
			request.lesson_revision = int(item.lesson_revision)
		var download: Dictionary = await send.call(request)
		var activated := state.duplicate(true)
		if not download.has("error"):
			download.status = "ready"
			var parsed: Variant = decode(download.get("payload", ""))
			if not valid_download(download) or download.get("checksum") != item.checksum or download.get("publication_id") != item.publication_id or int(download.get("size_bytes", -1)) != int(item.size_bytes) or int(download.get("schema_version", 0)) != int(item.schema_version) or not parsed is Dictionary or parsed.get("id") != item.publication_id or not matches_revision(download, item) or not matches_revision(download, parsed) or int(download.get("schema_version", 0)) not in [1, 2]:
				download = failure("download_integrity", "Hindi kumpleto ang download. Subukan muli.")
		if download.has("error"):
			activated.downloads[item.publication_id] = cached if valid_download(cached) else {"status":"failed"}
			download_error = "May hindi na-download na aralin. Subukan muli habang online."
		else:
			activated.downloads[item.publication_id] = download
		if not commit(activated):
			break
		progress.emit()
