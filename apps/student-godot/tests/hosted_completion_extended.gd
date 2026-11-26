extends SceneTree
## Explicit continuation on the fictional class from the completed native journey.
## Uses a separate exclusive journal; never replays the earlier operations.
var backend
var ws
var checks := 0
var failures: Array[String] = []
var folder := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)

func result() -> void:
	var report := {"checks":checks,"failures":failures,"hosted_native_http":true,"two_teacher_isolation":false,"otp_delivery":false,"physical_android":false}
	FileAccess.open(ProjectSettings.globalize_path("res://../../output/native-completion-hosted-extended.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func account(action: String, extra: Dictionary = {}) -> Dictionary:
	var payload := {"action":action,"class_id":ws.selected_class.id,"operation_id":ws._uuid()}
	payload.merge(extra, true)
	return await ws.request(payload, true)

func learning(action: String, extra: Dictionary) -> Dictionary:
	var payload := {"action":action,"class_id":ws.selected_class.id}
	payload.merge(extra, true)
	return await ws.write(payload)

func failed(response: Dictionary, message: String) -> bool:
	check(not response.has("error"), message)
	if response.has("error"):
		result()
		return true
	return false

func run() -> void:
	backend = root.get_node("Backend")
	if not "--hosted-reviewed" in OS.get_cmdline_user_args() or backend.fixture_mode or backend.base_url != "https://wsyzvaukhyclkjtyjezr.supabase.co":
		quit(1)
		return
	var previous: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../output/native-completion-hosted.json")))
	if previous.get("checks", 0) != 27 or not previous.get("failures", ["missing"]).is_empty():
		quit(1)
		return
	var cid := ""
	var sid := ""
	var old_journal := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../.local/native-completion-hosted/requests.jsonl"))
	for line in old_journal.split("\n", false):
		var entry: Dictionary = JSON.parse_string(line)
		if entry.get("state", "") == "confirmed":
			if entry.get("action", "") == "create_class":
				cid = entry.operation_id
			if entry.get("action", "") == "reset_password":
				sid = entry.student_id
	if cid.is_empty() or sid.is_empty():
		quit(1)
		return
	folder = ProjectSettings.globalize_path("res://../../.local/native-completion-extended")
	if DirAccess.make_dir_absolute(folder) != OK:
		print("Extended hosted run exists; inspect its journal. No requests replayed.")
		quit(1)
		return
	var journal := folder.path_join("requests.jsonl")
	FileAccess.open(journal, FileAccess.WRITE).store_line("{\"event\":\"started\"}")
	var teacher: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../.local/teacher-verification.json")))
	var response: Dictionary = await backend.login_teacher(teacher.email, teacher.password)
	if failed(response, "confirmed teacher login"):
		return
	ws = load("res://tests/NativeCompletionWorkspace.gd").new()
	ws.journal = journal
	root.add_child(ws)
	await ws.open(true)
	var owned: Array = ws.classes.filter(func(c): return c.id == cid and c.name.begins_with("QA Native completion"))
	if owned.size() != 1:
		check(false, "continuation restricted to prior fictional class")
		result()
		return
	ws.selected_class = owned[0]
	await ws.refresh()
	var original_name: String = ws.selected_class.name
	var students: Array = ws.data.students.filter(func(s): return s.id == sid and s.username.begins_with("native.") and s.first_name == "Fictional")
	if students.size() != 1:
		check(false, "continuation restricted to prior fictional student")
		result()
		return
	var username: String = students[0].username
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../output/grade6/native-test-content.json")))
	var publications: Array = []
	var linked_id: String = ws._uuid()
	response = await learning("save_draft", {"lesson_id":linked_id,"version":0,"content":content})
	if failed(response, "hosted linked eight-mode draft"):
		return
	response = await learning("publish", {"lesson_id":linked_id,"version":1})
	if failed(response, "hosted linked eight-mode publication"):
		return
	publications.append({"id":linked_id,"content":content})
	for activity in content.activities:
		var game: Dictionary = {"kind":"game","schema_version":2,"title":"QA standalone · " + str(activity.title),"description":"Fictional acceptance content","pages":[],"glossary":[],"questions":[],"activities":[activity]}
		var gid: String = ws._uuid()
		response = await learning("save_draft", {"lesson_id":gid,"version":0,"content":game})
		if failed(response, "standalone draft " + str(activity.mode)):
			return
		response = await learning("publish", {"lesson_id":gid,"version":1})
		if failed(response, "standalone publication " + str(activity.mode)):
			return
		publications.append({"id":gid,"content":game})
	response = await account("reset_password", {"student_id":sid})
	if failed(response, "controlled fictional student reset"):
		return
	var temporary: String = response.credentials[0].temporary_password
	var replacement: String = "Fictional!" + ws._uuid()
	response = await backend.login_student(username, temporary)
	if failed(response, "reset student login"):
		return
	response = await backend.change_password(temporary, replacement)
	temporary = ""
	if failed(response, "reset first-password replacement"):
		return
	ws.teacher = false
	await ws.refresh()
	response = await learning("reading", {"lesson_id":linked_id,"page":content.pages.size()-1,"complete":true})
	if failed(response, "hosted linked reading completion"):
		return
	for publication in publications:
		for activity in publication.content.activities:
			response = await learning("start_activity", {"lesson_id":publication.id,"activity_id":activity.id})
			if failed(response, "hosted activity start " + str(activity.mode)):
				return
			var attempt_id: String = response.activity_attempt.id
			var item: Dictionary = activity.items[0]
			var answer: Variant = "review" if activity.mode == "flashcard" else (item.accepted[0] if activity.mode == "typed_answer" else item.solution)
			if activity.mode == "multiple_choice":
				answer = (int(item.solution) + 1) % 3
			response = await learning("submit_activity", {"lesson_id":publication.id,"activity_id":activity.id,"attempt_id":attempt_id,"index":0,"response":answer})
			if failed(response, "hosted activity answer " + str(activity.mode)):
				return
			check(response.activity_attempt.complete, "hosted completion " + str(activity.mode))
			if activity.mode == "multiple_choice":
				check(response.activity_attempt.score == 0, "genuine zero preserved")
	await ws.refresh()
	check(ws.data.reading.filter(func(r): return publications.any(func(p): return p.id == r.lesson_id and p.content.get("kind", "lesson") == "game")).is_empty(), "no standalone reading records")
	check(ws.data.achievement_counts.activity == 1, "only linked Pili-salita advances lesson badges")
	var student_token: String = backend.token
	response = await backend.login_teacher(teacher.email, teacher.password)
	if failed(response, "teacher report login"):
		return
	ws.teacher = true
	await ws.refresh()
	for publication in publications:
		response = await ws.request({"action":"report","class_id":cid,"lesson_id":publication.id,"completion":"complete"})
		if failed(response, "hosted completed report"):
			return
		check(response.students.size() == 1, "report includes completed student")
		if publication.content.get("kind", "lesson") == "game":
			check(response.students[0].reading == null, "standalone report has no reading record")
	response = await account("rename_class", {"name":original_name + " · renamed"})
	if failed(response, "hosted class rename"):
		return
	response = await account("deactivate_student", {"student_id":sid})
	if failed(response, "hosted student deactivation"):
		return
	response = await backend._request("/functions/v1/account-api", {"action":"me"}, true, student_token)
	check(response.has("error"), "deactivation rejects earlier student token")
	response = await account("reactivate_student", {"student_id":sid})
	if failed(response, "hosted student reactivation"):
		return
	response = await backend._request("/functions/v1/account-api", {"action":"me"}, true, student_token)
	check(response.has("error"), "reactivation does not restore revoked binding")
	response = await backend.login_student(username, replacement)
	if failed(response, "fresh student login after reactivation"):
		return
	student_token = backend.token
	response = await backend.login_teacher(teacher.email, teacher.password)
	if failed(response, "teacher archive login"):
		return
	response = await account("archive_class")
	if failed(response, "hosted class archive"):
		return
	response = await backend._request("/functions/v1/account-api", {"action":"me"}, true, student_token)
	check(response.has("error"), "archive rejects live student session")
	response = await ws.request({"action":"report","class_id":cid,"lesson_id":linked_id})
	if failed(response, "archived teacher report retained"):
		return
	response = await account("reactivate_class")
	if failed(response, "hosted class restore"):
		return
	response = await account("rename_class", {"name":original_name})
	if failed(response, "restore fictional class name"):
		return
	await backend.logout()
	ws.queue_free()
	result()
