extends SceneTree
var checks := 0
var failures: Array[String] = []
var ws
var backend
var content: Dictionary
var output := ""
var lesson_id := ""
var credentials: Dictionary

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func settle() -> void:
	await process_frame
	await process_frame
	while ws.busy:
		await process_frame
	await process_frame

func capture(name: String) -> void:
	await settle()
	while ws.body.modulate.a < 0.99:
		await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name+".png")) == OK, "capture " + name)

func press(suffix: String, occurrence := 0) -> void:
	var found := 0
	for target in ws.target_buttons:
		if target.text.ends_with(suffix):
			if found == occurrence:
				target.pressed.emit()
				return
			found += 1
	check(false, "button exists: " + suffix)

func drop_on(source_key: String, target_key: String, position := Vector2.ZERO) -> void:
	var source := board_control(source_key)
	var target := board_control(target_key)
	var callbacks: Array = target.get_meta("board_drop")
	var id := source_key.get_slice(":", 1)
	var kind := "statement" if source_key.begins_with("source:") else "word"
	check(source.has_meta("board_drag"), "source registers a drag callback")
	var foreign := {"kind": kind, "id": id, "board": -1}
	check(not callbacks[0].call(position, foreign), "drop rejects a payload from another board")
	var payload := {"kind": kind, "id": id, "board": ws.activity_ui.board_revision}
	check(callbacks[0].call(position, payload), "target accepts the current board payload")
	callbacks[1].call(position, payload)
	await process_frame

func board_control(key: String) -> Button:
	for target in ws.target_buttons:
		if target.get_meta("activity_focus", "") == key:
			return target
	return null

func tap_board(key: String) -> void:
	var target := board_control(key)
	check(is_instance_valid(target) and not target.disabled, "board control is enabled: " + key)
	if is_instance_valid(target) and not target.disabled:
		target.pressed.emit()

func dismiss_badge() -> void:
	await settle()
	var notices := root.get_node("Notifications")
	while notices.active.get("kind", "") == "achievement":
		notices.current.primary.pressed.emit()
		await settle()

func run() -> void:
	backend = root.get_node("Backend")
	if not backend.fixture_mode:
		quit(1)
		return
	output = OS.get_environment("LW_QA_OUTPUT")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../../output/grade6/native")
	DirAccess.make_dir_recursive_absolute(output)
	content = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../output/grade6/native-test-content.json")))
	var result: Dictionary = await backend.login_teacher("teacher@example.test", "FictionalTeacher!2026")
	check(not result.has("error"), "fixture teacher login")
	ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	DisplayServer.window_set_size(Vector2i(390,844))
	await ws.open(true)
	lesson_id = ws._uuid()
	ws.editor = {"id":lesson_id,"version":0,"published":false,"content":content.duplicate(true)}
	ws.route = "editor"
	ws.render()
	await capture("teacher-editor")
	for a in content.activities:
		ws.activity_editor.activity = a.duplicate(true)
		ws.activity_editor.item_index = 0
		ws.route = "activity_editor"
		ws.render()
		await capture("editor-"+a.mode)
		ws.activity_editor.keep()
	ws.route = "editor"
	ws.render()
	await ws.save_draft()
	check(ws.editor.version == 1, "native eight-mode draft saved")
	ws.route = "publish"
	ws.render()
	ws.find_child("PublicationApproval", true, false).button_pressed = true
	await ws.publish_lesson()
	check(ws.data.lessons.any(func(x): return x.id == lesson_id), "native eight-mode publication")
	var cid: String = ws.selected_class.id
	var batch: String = ws._uuid()
	var username := "eight."+batch.substr(0,8)
	result = await backend.account({"action":"prepare_roster","class_id":cid,"operation_id":batch,"rows":[{"username":username,"first_name":"Fictional","last_name":"Eight Games"}]})
	check(not result.has("error"),"native fictional roster")
	await backend.account({"action":"process_roster","operation_id":batch})
	credentials = await backend.account({"action":"take_credentials","operation_id":batch})
	var temporary: String = credentials.credentials[0].temporary_password
	await backend.logout()
	result = await backend.login_student(username,temporary)
	check(not result.has("error"),"new fictional student sign-in")
	await backend.change_password(temporary,"FictionalEight!2026")
	await backend.account({"action":"join_class","code":"BUKAS6"})
	await backend.load_profile()
	await ws.open(false)
	var lesson: Dictionary = ws.data.lessons.filter(func(x): return x.id == lesson_id)[0]
	for predecessor in ws.data.lessons:
		if predecessor.id == lesson_id:
			break
		check((await ws.write({"action":"reading","lesson_id":predecessor.id,"page":predecessor.content.pages.size()-1,"complete":true})).get("reading",{}).get("complete",false),"finish preceding reading")
	result = await ws.write({"action":"reading","lesson_id":lesson_id,"page":0,"complete":true})
	check(result.get("reading",{}).get("complete",false),"reading prerequisite completed")
	await ws.refresh()
	await dismiss_badge()
	ws.route = "games"
	ws.render()
	await capture("student-gallery")
	for authored in content.activities:
		var a: Dictionary = lesson.content.activities.filter(func(x): return x.id == authored.id)[0]
		ws.activity_ui.open(lesson,a)
		await capture("ready-"+a.mode)
		await ws.activity_ui.start(false)
		check(not ws.activity_ui.record.is_empty(),"starts "+a.mode)
		await dismiss_badge()
		await capture("play-"+a.mode)
		var item: Dictionary = authored.items[0]
		for size in [Vector2i(320,500), Vector2i(720,1280)]:
			ws.large_text = size.x == 320
			DisplayServer.window_set_size(size)
			ws.render()
			await capture("play-%s-%sx%s" % [a.mode, size.x, size.y])
			check(ws.body.get_combined_minimum_size().x <= ws.shell.scroll.size.x, "play board fits " + a.mode + str(size))
			var nav: Rect2 = ws.shell.tabs.get_global_rect()
			check(root.get_visible_rect().encloses(nav), "game keeps StudentSpace tabs on screen " + a.mode + str(size))
		ws.large_text = false
		DisplayServer.window_set_size(Vector2i(390,844))
		ws.render()
		await settle()
		match a.mode:
			"flashcard":
				var motion := root.get_node("Motion")
				var original: bool = motion.reduced()
				motion.set_reduced(true, false)
				press("Buksan ang kahulugan")
				check(ws.activity_ui.reveal, "flashcard reveals before rating")
				await capture("flashcard-revealed")
				check(board_control("review").is_visible_in_tree(), "revealed card can be marked for review with reduced motion")
				motion.set_reduced(original, false)
				ws.activity_ui.response = "review"
			"typed_answer":
				var session: Node = ws.read_aloud
				session.adapter.queue_free()
				var speech := preload("res://tests/fake_speech.gd").new()
				session.adapter = speech
				session.add_child(speech)
				speech.state_changed.connect(session._on_state)
				speech.final_transcript.connect(session._on_result)
				speech.error.connect(session._on_error)
				ws.render()
				var input: LineEdit = ws.edit_fields.written_response
				root.get_node("Notifications").reset()
				press("Sabihin ang sagot")
				check(speech.started == -1, "dictation waits for disclosure")
				ws.confirm.confirmed.emit()
				ws.confirm.hide()
				check(session.state == "permission" and speech.started >= 0, "accepted disclosure starts dictation")
				var old_id: int = speech.started
				input.text = "burador"
				input.text_changed.emit(input.text)
				speech.final_transcript.emit(old_id, "lumang sagot")
				check(speech.cancelled == old_id and input.text == "burador", "typing cancels dictation and ignores stale results")
				for code in ["silence", "permission"]:
					press("Sabihin ang sagot")
					speech.error.emit(speech.started, code)
					check(input.text == "burador" and ws.activity_ui.record.answers.is_empty(), "dictation error preserves draft: " + code)
					root.get_node("Notifications").reset()
				press("Sabihin ang sagot")
				press("Kanselahin")
				speech.final_transcript.emit(speech.started, "kinansela")
				check(input.text == "burador", "cancel preserves draft")
				press("Sabihin ang sagot")
				old_id = speech.started
				ws.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
				speech.final_transcript.emit(old_id, "lumang sagot")
				check(input.text == "burador" and speech.cancellations.has(old_id), "backgrounding cancels dictation")
				await settle()
				await ws.activity_ui.control("resume_activity")
				await settle()
				input = ws.edit_fields.written_response
				press("Sabihin ang sagot")
				old_id = speech.started
				ws.route = "activity_ready"
				ws.render()
				ws.route = "activity_play"
				ws.render()
				input = ws.edit_fields.written_response
				speech.final_transcript.emit(old_id, "lumang sagot")
				check(input.text == "burador" and speech.cancellations.has(old_id), "returning to activity ignores a previous capture")
				press("Sabihin ang sagot")
				speech.state_changed.emit(speech.started, "listening")
				press("Itigil")
				speech.final_transcript.emit(speech.started, "maling hinuha")
				check(input.text == "maling hinuha" and ws.activity_ui.response == input.text, "dictation fills editable answer")
				check(ws.activity_ui.record.answers.is_empty(), "dictation waits for explicit submission")
				input.text = " HINUHA "
				input.text_changed.emit(input.text)
				check(ws.activity_ui.response == input.text, "written input updates response")
				var keyboard := root.get_node("KeyboardLayout")
				input.grab_focus()
				keyboard._set_test_height(285)
				await capture("written-answer-keyboard")
				var pane: Rect2 = ws.shell.scroll.get_global_rect()
				check(pane.encloses(input.get_global_rect()) and pane.encloses(board_control("submit").get_global_rect()), "typed answer and submit stay visible above the keyboard")
				keyboard._set_test_height(-1)
			"matching", "drag_match":
				var first: String = item.left[0].id
				var second: String = item.left[1].id
				var reused: String = item.solution[second]
				check(board_control("destination:" + reused).disabled and board_control("submit").disabled, "board waits for a source and all assignments")
				await drop_on("source:" + first, "destination:" + reused)
				check(ws.activity_ui.board.get(first) == reused, "drop places a statement without preselection")
				tap_board("source:" + second)
				tap_board("destination:" + reused)
				check(ws.activity_ui.board.has(first) == (a.mode == "drag_match"), "only matching moves a previously assigned destination")
				for entry in item.left:
					tap_board("source:" + str(entry.id))
					tap_board("destination:" + str(item.solution[entry.id]))
				check(ws.activity_ui.board.size() == item.left.size(), "tap board fills all assignments " + a.mode)
				check(ws.activity_ui.response == item.solution and not board_control("submit").disabled, "board preserves submitted ID map " + a.mode)
				await capture("arranged-" + a.mode)
				check(ws.shell.scroll.get_global_rect().encloses(board_control("submit").get_global_rect()), "board reveals the focused submit control")
			"typing":
				var first: String = item.solution[0]
				tap_board("word:" + first)
				tap_board("placed:" + first)
				check(ws.activity_ui.tiles.is_empty() and board_control("submit").disabled, "placed tile can return to the word bank")
				tap_board("word:" + first)
				tap_board("reset")
				check(ws.activity_ui.response == null and not ws.dirty, "reset removes the sentence draft")
				for token_id in item.solution:
					tap_board("word:" + str(token_id))
				check(ws.activity_ui.response == item.solution and not board_control("submit").disabled, "sentence tiles preserve order by ID")
				var second: String = item.solution[1]
				await drop_on("placed:" + second, "placed:" + first)
				check(ws.activity_ui.tiles.slice(0, 2) == [second, first], "drop inserts before a placed word")
				await drop_on("placed:" + first, "placed:" + second)
				check(ws.activity_ui.response == item.solution, "reordering restores the original IDs")
				await drop_on("placed:" + first, "placed:" + first)
				check(ws.activity_ui.response == item.solution, "dropping on the same tile preserves order")
				await capture("arranged-typing")
				check(ws.shell.scroll.get_global_rect().encloses(board_control("submit").get_global_rect()), "sentence board reveals the focused submit control")
			_:
				press(str(item.choices[2]))
				check(ws.activity_ui.response == 2, "choice can be selected " + a.mode)
				if a.mode == "story":
					press("Balikan ang teksto")
					check(not ws.activity_ui.passage_open and ws.activity_ui.response == 2, "folding story keeps the choice")
					press("Balikan ang teksto")
					check(ws.activity_ui.passage_open and ws.activity_ui.response == 2, "reopening story keeps the choice")
				press(str(item.choices[int(item.solution)]))
				check(ws.activity_ui.response == item.solution, "choice can change before commitment " + a.mode)
				if a.mode == "time_attack":
					check(is_instance_valid(ws.activity_ui.timer_bar) and ws.activity_ui.timer_bar.value > 0, "timed assessment displays countdown")
					var before_pause: Variant = ws.activity_ui.response
					await ws.activity_ui.control("pause_activity")
					check(ws.activity_ui.timer_bar == null, "pause hides countdown")
					await ws.activity_ui.control("resume_activity")
					check(ws.activity_ui.response == before_pause, "pause retains unsubmitted choice")
					check(is_instance_valid(ws.activity_ui.timer_bar) and ws.activity_ui.timer_bar.value > 0, "resume restores countdown")
		await ws.activity_ui.submit()
		if a.mode == "typed_answer":
			check(ws.activity_ui.record.score == 1, "edited dictation uses normal accepted-answer grading")
		check(ws.activity_ui.record.complete,"completes "+a.mode)
		check(ws.pending.is_empty(),"receipt confirmed "+a.mode)
		check(not ws.dirty,"confirmed submission clears unsaved warning "+a.mode)
		await capture("feedback-"+a.mode)
		ws.activity_ui.next_item()
		await settle()
		await dismiss_badge()
		await capture("result-"+a.mode)
		if a.mode in ["flashcard","typing"]:
			check(ws.activity_ui.record.score == null,"practice is ungraded "+a.mode)
		else:
			check(ws.activity_ui.record.kind == "assessment","first assessment retained "+a.mode)
		for size in [Vector2i(320,500),Vector2i(480,854),Vector2i(720,1280),Vector2i(1200,800)]:
			DisplayServer.window_set_size(size)
			ws.render()
			await capture("result-%s-%sx%s" % [a.mode,size.x,size.y])
			check(ws.shell.size.x <= root.get_visible_rect().size.x+1,"width fits "+a.mode+str(size))
		DisplayServer.window_set_size(Vector2i(390,844))
		if a.mode == "time_attack":
			await ws.activity_ui.start(true)
			check(ws.activity_ui.record.kind == "practice" and ws.activity_ui.timer_bar == null, "untimed replay omits countdown")
	await ws.refresh()
	var legacy: Dictionary = ws.data.lessons.filter(func(x): return x.id == "55555555-5555-4555-8555-555555555555")[0]
	await ws.write({"action":"reading","lesson_id":legacy.id,"page":1,"complete":true})
	await ws.start_game(legacy)
	for i in range(legacy.content.questions.size()):
		ws.question_index = i
		ws.selected_choice = 2
		await ws.submit_answer()
	var first_score: int = ws.attempt.score
	ws.route = "review"
	ws.render()
	press("Magsanay muli · walang bagong marka")
	check(ws.route == "activity_ready", "legacy result links to separate practice")
	await ws.activity_ui.start(true)
	for i in range(legacy.content.questions.size()):
		ws.activity_ui.response = 0
		await ws.activity_ui.submit()
		await ws.activity_ui.next_item()
	check(ws.activity_ui.record.kind == "practice" and ws.activity_ui.record.score == null, "legacy replay is ungraded practice")
	check(ws.attempt.score == first_score,"legacy first result unchanged")
	await capture("legacy-practice-result")
	await ws.refresh()
	ws.route = "progress"
	ws.render()
	await capture("student-progress")
	await backend.logout()
	await backend.login_teacher("teacher@example.test","FictionalTeacher!2026")
	await ws.open(true)
	await ws.load_report(lesson)
	ws.route = "reports"
	ws.render()
	await capture("teacher-report")
	var row: Dictionary = ws.report.students.filter(func(x): return x.username == username)[0]
	check(row.activity_attempts.filter(func(attempt): return attempt.complete).size() == 8, "teacher sees all eight confirmed activities")
	var detail_buttons: Array = ws.target_buttons.filter(func(b): return b.text == "Tingnan ang tala")
	var student_index: int = ws.report.students.find(row)
	check(student_index >= 0 and student_index < detail_buttons.size(), "teacher report exposes student detail action")
	if student_index >= 0 and student_index < detail_buttons.size():
		detail_buttons[student_index].pressed.emit()
		await capture("teacher-report-detail")
		check(ws.route == "report_detail", "student detail action opens the native report")
		var labels: Array = ws.body.find_children("*", "Label", true, false)
		check(labels.any(func(l): return l.text.contains(username)), "rendered report identifies the fictional student")
		var back_buttons: Array = ws.target_buttons.filter(func(b): return b.text == "Bumalik sa ulat")
		check(not back_buttons.is_empty(), "student report exposes a return action")
		if not back_buttons.is_empty():
			ws.shell.scroll.ensure_control_visible(back_buttons[0])
			await capture("teacher-report-detail-scrolled")
			check(root.get_visible_rect().encloses(back_buttons[0].get_global_rect()), "report return action is reachable after scrolling")
	ws.route = "starter_library"
	ws.render()
	await capture("lesson-presets")
	var report := {"checks":checks,"failures":failures,"source_fixture_only":true,"hosted":false,"physical_device":false}
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
