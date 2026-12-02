extends SceneTree
var ws
var backend
var checks := 0
var failures: Array[String] = []
var hosted := false
var journal := ""
var teacher_email := "teacher@example.test"
var teacher_password := "FictionalTeacher!2026"

func workspace():
	var instance = load("res://tests/NativeCompletionWorkspace.gd").new()
	instance.journal = journal
	root.add_child(instance)
	return instance

func capture(name: String) -> void:
	if hosted or DisplayServer.get_name() == "headless":
		return
	await settle()
	await create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var output := OS.get_environment("LW_QA_OUTPUT")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../../output/native-completion")
	DirAccess.make_dir_recursive_absolute(output)
	root.get_texture().get_image().save_png(output.path_join(name + ".png"))

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	await process_frame
	await process_frame
	while ws.busy:
		await process_frame

func run() -> void:
	backend = root.get_node("Backend")
	hosted = "--hosted-reviewed" in OS.get_cmdline_user_args()
	if hosted:
		if backend.fixture_mode or backend.base_url != "https://wsyzvaukhyclkjtyjezr.supabase.co":
			quit(1)
			return
		var folder := ProjectSettings.globalize_path("res://../../.local/native-completion-hosted")
		if DirAccess.make_dir_absolute(folder) != OK:
			print("Hosted run already exists. Inspect its journal; no requests replayed.")
			quit(1)
			return
		journal = folder.path_join("requests.jsonl")
		FileAccess.open(journal, FileAccess.WRITE).store_line("{\"event\":\"started\"}")
		var teacher: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../.local/teacher-verification.json")))
		teacher_email = teacher.email
		teacher_password = teacher.password
	elif not backend.fixture_mode:
		quit(1)
		return
	var result: Dictionary = await backend.login_teacher(teacher_email, teacher_password)
	check(not result.has("error"), "teacher signs in")
	ws = workspace()
	await ws.open(true)
	await settle()
	if hosted:
		var created: Dictionary = await ws.request({"action":"create_class", "name":"QA Native completion · " + ws._uuid().substr(0,8), "operation_id":ws._uuid()}, true)
		if created.has("error"):
			check(false, "hosted fictional class creation")
			quit(1)
			return
		ws.selected_class = created.class
		await ws.refresh()
	ws.native_accounts.start()
	for size in [Vector2i(320,854), Vector2i(390,844), Vector2i(1200,800)]:
		DisplayServer.window_set_size(size)
		await settle()
		for control in ws.edit_fields.values():
			check(control.get_global_rect().end.x <= root.get_visible_rect().end.x + 2, "account input fits viewport " + str(size))
		await capture("student-create-" + str(size.x))
	DisplayServer.window_set_size(Vector2i(390,844))
	ws.edit_fields.username.text = "native." + ws._uuid().substr(0, 8)
	var username: String = ws.edit_fields.username.text
	ws.edit_fields.first_name.text = "Fictional"
	ws.edit_fields.last_name.text = "Native Learner"
	await ws.native_accounts.review()
	check(ws.route == "account_review", "native student review")
	await capture("student-review-390")
	if not hosted:
		ws.drop_reply_action = "prepare_roster"
	await ws.native_accounts.create()
	if not hosted:
		check(ws.route == "account_pending", "lost provisioning reply stays recoverable")
		var original: String = ws.native_accounts.operation.operation_id
		await ws.native_accounts.resume()
		check(ws.native_accounts.operation.is_empty(), "same provisioning operation reconciles")
		check(not original.is_empty(), "provisioning retains operation identity")
	check(ws.route == "account_credentials", "native provisioning and private handoff")
	check(ws.native_accounts.operation.is_empty(), "provisioning operation confirmed")
	var temporary: String = ws.native_accounts.credentials[0].temporary_password
	check(temporary.length() == 12, "native temporary password has exactly 12 characters")
	var notices := root.get_node("Notifications")
	notices.reset()
	await ws.navigate(1)
	await settle()
	check(not ws.native_accounts.credentials.is_empty() and notices.active.kind == "confirmation", "private handoff requires a departure decision")
	notices._close(true)
	await settle()
	check(ws.native_accounts.credentials.is_empty(), "confirmed navigation clears private credentials")
	var code: String = ws.selected_class.code
	var sid := ""
	for student in ws.data.students:
		if student.username == username:
			sid = student.id
	check(not sid.is_empty(), "student appears in native class roster")
	if not hosted:
		for student in ws.data.students:
			if student.id == sid:
				student.status = "resetting"
		ws.teacher_ui.chosen_student = ws.data.students.filter(func(student): return student.id == sid)[0]
		ws.route = "student_account"
		ws.render()
		check(ws.target_buttons.any(func(b): return b.text == "I-reset ang password · " + username), "interrupted password operation remains recoverable from roster")
	# Standalone authoring uses the existing mode editors and publication path.
	ws.new_game("multiple_choice")
	check(ws.route == "activity_editor", "native standalone mode editor opens")
	ws.edit_fields.activity_prompt.text = "Alin ang tama?"
	ws.edit_fields.activity_choice_0.text = "Tama"
	ws.edit_fields.activity_choice_1.text = "Mali"
	ws.edit_fields.activity_choice_2.text = "Iba"
	ws.edit_fields.activity_explanation.text = "Ito ang tamang sagot."
	ws.activity_editor.keep()
	await capture("game-editor-390")
	check(ws.editor.content.pages.is_empty(), "standalone editor contains no reading page")
	check(ws.editor.content.activities.size() == 1, "standalone editor keeps one activity")
	await ws.save_draft(true)
	check(ws.route == "publish", "standalone native draft saves for publication: " + ws.error_message)
	if ws.route != "publish":
		quit(1)
		return
	var game_id: String = ws.editor.id
	ws.find_child("PublicationApproval", true, false).button_pressed = true
	await ws.publish_lesson()
	check(not ws.data.lessons.filter(func(l): return l.id == game_id).is_empty(), "native standalone publication confirmed")
	ws.queue_free()
	await process_frame
	await backend.logout()
	result = await backend.login_student(username, temporary)
	check(not result.has("error"), "created student signs in")
	check(backend.profile.get("must_change_password", false), "new student must replace the temporary password")
	result = await backend.change_password(temporary, "FictionalNative!2026")
	temporary = ""
	check(not result.has("error"), "student replaces temporary password")
	result = await backend.account({"action":"join_class", "code":code})
	check(not result.has("error"), "student confirms class code")
	await backend.load_profile()
	ws = workspace()
	await ws.open(false, 4)
	ws.edit_fields.display_name.text = "Kaibigang Native"
	if not hosted:
		ws.drop_reply_action = "update_student_profile"
	await ws.native_accounts.save_profile()
	if not hosted:
		check(not ws.native_accounts.operation.is_empty(), "lost profile reply keeps same operation")
		await ws.native_accounts.save_profile()
		check(ws.native_accounts.operation.is_empty(), "profile receipt reconciles retry")
	check(backend.profile.display_name == "Kaibigang Native", "native profile display name persists")
	check(backend.profile.first_name == "Fictional", "profile preserves roster name")
	await capture("student-profile-390")
	ws.route = "account_password"
	ws.render()
	check(ws.edit_fields.current_password.secret and ws.edit_fields.new_password.secret, "password fields are masked")
	ws.edit_fields.current_password.text = "FictionalNative!2026"
	ws.edit_fields.new_password.text = "FictionalNative!2027"
	ws.edit_fields.confirm_password.text = "FictionalNative!2027"
	await ws.native_accounts.change_password()
	check(ws.route == "workspace_settings", "native voluntary password change returns to settings")
	check(not ws.edit_fields.has("current_password"), "password controls cleared")
	var game: Dictionary = ws.data.lessons.filter(func(l): return l.id == game_id)[0]
	ws.activity_ui.open(game, game.content.activities[0])
	await ws.activity_ui.start(false)
	check(not ws.activity_ui.record.is_empty(), "student starts standalone without reading")
	ws.activity_ui.response = 0
	await ws.activity_ui.submit()
	check(ws.activity_ui.record.get("complete", false), "native standalone answer completes")
	await ws.refresh()
	check(ws.reading_for(game_id).complete == false, "standalone creates no reading completion")
	check(ws.data.achievement_counts.activity == 0, "standalone does not award lesson badge progress")
	ws.queue_free()
	await process_frame
	await backend.logout()
	result = await backend.login_teacher(teacher_email, teacher_password)
	check(not result.has("error"), "teacher signs back in")
	ws = workspace()
	await ws.open(true)
	ws.native_accounts.operation = {"action":"reset_password", "student_id":sid, "operation_id":ws._uuid()}
	if not hosted:
		ws.drop_reply_action = "reset_password"
	await ws.native_accounts.resume()
	if not hosted:
		check(not ws.native_accounts.operation.is_empty(), "lost reset reply retains operation")
		await ws.native_accounts.resume()
		check(ws.native_accounts.credentials.is_empty() and ws.native_accounts.operation.is_empty(), "consumed handoff cannot reveal credentials again")
		ws.native_accounts.operation = {"action":"reset_password", "student_id":sid, "operation_id":ws._uuid()}
		await ws.native_accounts.resume()
	check(ws.route == "account_credentials", "native teacher reset delivers private credentials")
	check(ws.native_accounts.credentials.size() == 1, "reset handoff contains one student")
	var reset_password: String = ws.native_accounts.credentials[0].temporary_password
	check(reset_password.length() == 12, "native reset password has exactly 12 characters")
	ws.native_accounts.clear()
	check(ws.native_accounts.credentials.is_empty(), "private state cleanup")
	ws.queue_free()
	await process_frame
	await backend.logout()
	result = await backend.login_student(username, reset_password)
	reset_password = ""
	check(not result.has("error"), "student signs in with the reset handoff")
	check(backend.profile.get("must_change_password", false), "reset student must replace the temporary password")
	await backend.logout()
	var report := {"suite":"native_completion","checks":checks,"failures":failures,"hosted_native_ui_harness":hosted,"manual_native_ui":false,"otp_delivery":false,"physical_android":false}
	var report_path := ProjectSettings.globalize_path("res://../../output/native-completion-hosted.json" if hosted else "res://../../output/native-completion-local.json")
	if not hosted and not OS.get_environment("LW_QA_OUTPUT").is_empty():
		report_path = OS.get_environment("LW_QA_OUTPUT").path_join("report.json")
	FileAccess.open(report_path, FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
