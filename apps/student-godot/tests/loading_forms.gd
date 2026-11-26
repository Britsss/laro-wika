extends SceneTree
## Offline coverage of the shared request locks, including theme restoration.
var failures: Array[String] = []
var checks := 0
var capture_enabled := false
var capture_suffix := ""

class RequestBackend extends "res://scripts/Backend.gd":
	var failure := false
	var reads := 0
	func learning(payload: Dictionary) -> Dictionary:
		if payload.action == "workspace":
			reads += 1
			await get_tree().create_timer(0.3).timeout
			return {"lessons":[], "reading":[], "attempts":[]}
		await get_tree().create_timer(0.35).timeout
		return {"error":{"code":"network", "message":"Subukan muli."}} if failure else {"saved":true}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func inspect_input(input: Control, context: String) -> void:
	check(not input.editable, context + " locks edits")
	check(input.get_theme_stylebox("read_only") == input.get_theme_stylebox("normal"), context + " retains authored surface")
	var key := "font_uneditable_color" if input is LineEdit else "font_readonly_color"
	check(input.get_theme_color(key) == input.get_theme_color("font_color"), context + " retains readable ink")

func capture(name: String) -> void:
	if not capture_enabled:
		return
	for i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var output := OS.get_environment("LW_QA_OUTPUT")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../../output/loading-forms")
	DirAccess.make_dir_recursive_absolute(output)
	check(root.get_texture().get_image().save_png(output.path_join(name + capture_suffix + ".png")) == OK, "capture " + name)

func run() -> void:
	root.get_node("GameAudio").music_enabled = false
	root.get_node("GameAudio").effects_enabled = false
	capture_enabled = "--capture" in OS.get_cmdline_user_args()
	if "--tablet" in OS.get_cmdline_user_args():
		DisplayServer.window_set_size(Vector2i(720, 1280))
		capture_suffix = "-tablet"
	elif capture_enabled:
		DisplayServer.window_set_size(Vector2i(390, 844))
	root.get_node("Motion").set_reduced(true, false)
	var backend := root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	backend.profile = {"display_name":"Guro Demo"}
	var app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	for student in [true, false]:
		app.show_login(student)
		app.fields.identity.text = "demo"
		var original: StyleBox = app.fields.identity.get_theme_stylebox("read_only")
		for cycle in range(2):
			app._set_busy(true)
			app._set_busy(true)
			for input in app.fields.values():
				inspect_input(input, "entry")
			for button in app.buttons:
				check(button.disabled, "entry blocks duplicate actions")
			if capture_enabled:
				await create_timer(0.24).timeout
			await capture("student-login" if student else "teacher-login")
			app._set_busy(false)
			check(app.fields.identity.editable and app.fields.identity.text == "demo", "entry restores edits and preserves draft")
			check(app.fields.identity.get_theme_stylebox("read_only") == original, "entry restores original theme")
	app.free()
	var ws = load("res://tests/teacher_home_workspace.gd").new()
	root.add_child(ws)
	ws.loading = false
	for teacher in [true, false]:
		ws.teacher = teacher
		for route in (["classes", "class_create", "lessons", "reports", "profile", "account_create", "editor"] if teacher else ["home", "lessons", "games", "progress", "profile", "question"]):
			root.get_node("Notifications").reset()
			ws.route = route
			ws.tab = 0
			ws.selected_class = {"id":"demo", "name":"Sampaguita", "active":true}
			ws.classes = [ws.selected_class]
			ws.data = {"students":[], "drafts":[], "lessons":[], "reading":[], "attempts":[]}
			ws.editor = {"content":{"title":"Demo", "description":"", "pages":[{"text":"Kuwento"}], "glossary":[], "questions":[]}}
			if not teacher and route == "home":
				backend.profile = {"first_name":"Maya"}
				ws.data.lessons = [{"id":"demo-lesson", "content":ws.editor.content.duplicate(true)}]
				ws.loading = true
				ws.render()
				check(ws.body.has_node("WorkspaceLoading"), "first student load has a loading panel")
				await capture("student-first-load")
				ws.loading = false
			elif route == "question":
				ws.lesson = {"id":"demo-lesson", "content":{"title":"Hanapin ang Payong", "questions":[{"prompt":"Bakit bumalik si Nena sa silid-aralan?", "choices":["Para kunin ang payong", "Para magbasa", "Para maglaro"]}]}}
				ws.selected_choice = 0
			ws.render()
			var test_field: Control = ws.field("loading_probe", "Draft", "Hindi mawawala", true)
			var blocked: Button = ws.button("Unavailable", func(): pass, true)
			blocked.set_meta("blocked", true)
			# Let the controls' deferred motion styles settle before comparing them.
			await process_frame
			var readonly_style: StyleBox = test_field.get_theme_stylebox("read_only")
			var disabled_style: StyleBox = blocked.get_theme_stylebox("disabled")
			ws._set_busy(true)
			ws._set_busy(true)
			var has_progress: bool = route in ["editor", "question"]
			if has_progress:
				var progress: Control = ws.workspace_progress
				var scroll: ScrollContainer = ws.shell.scroll
				ws.begin_request("Sine-save ang draft." if teacher else "Ipinapasa ang iyong sagot.")
				check(not progress.visible, route + " withholds feedback on fast requests")
				await create_timer(0.25).timeout
				check(progress.visible and progress._blocking and not progress.accessibility_name.is_empty(), route + " presents an accessible, centered indicator")
				var words: Label = progress.find_child("ProgressMessage", true, false)
				check(words != null and words.is_visible_in_tree() and words.text == progress.accessibility_name, route + " shows the current operation")
				check(progress.size.is_equal_approx(ws.shell.size) and ws.shell.scroll == scroll, route + " overlays the shell without rebuilding content")
				await capture("teacher-saving" if teacher else "student-submitting")
			for input in ws.edit_fields.values():
				if input is LineEdit or input is TextEdit:
					inspect_input(input, route)
			for button in ws.target_buttons:
				check(button.disabled, route + " locks actions")
				check(button.get_theme_stylebox("disabled") == button.get_theme_stylebox("normal"), route + " preserves button surface")
			if has_progress:
				ws.end_request()
				check(not ws.workspace_progress.visible, route + " clears progress on completion")
			else:
				ws._set_busy(false)
			check(test_field.editable and test_field.text == "Hindi mawawala", route + " restores draft")
			check(test_field.get_theme_stylebox("read_only") == readonly_style, route + " restores read-only style")
			check(blocked.disabled and blocked.get_theme_stylebox("disabled") == disabled_style, route + " retains unavailable action semantics")
	ws.free()
	var fetching = load("res://tests/LoadingRequestWorkspace.gd").new()
	root.add_child(fetching)
	fetching.teacher = true
	fetching.refresh()
	check(fetching.loading and not fetching.busy, "first teacher load leaves navigation available")
	check(fetching.body.has_node("WorkspaceLoading"), "first load has a loading panel")
	await capture("teacher-first-load")
	await create_timer(0.4).timeout
	for route in ["classes", "lessons", "reports"]:
		fetching.route = route
		fetching.loading = false
		fetching.teacher_data.clear()
		if route == "classes":
			fetching.refresh()
			check(fetching.loading and fetching.body.has_node("WorkspaceLoading"), route + " shows loading before an empty response")
			check(fetching.edit_fields.is_empty(), route + " does not show premature class creation")
			await create_timer(0.4).timeout
		else:
			await fetching.refresh()
		check(not fetching.loading and not fetching.busy, route + " finishes loading after empty response")
		check(not fetching.edit_fields.is_empty() if route != "classes" else fetching.edit_fields.has("teacher_search"), route + " shows confirmed empty state")
	fetching.free()
	var cached = load("res://tests/TeacherPerformanceWorkspace.gd").new()
	backend.profile = {"display_name":"Guro Demo"}
	root.add_child(cached)
	await cached.open(true)
	cached.delay = 0.4
	cached._teacher_manual_refresh()
	check(not cached.workspace_progress.visible, "fast refresh does not flash")
	await create_timer(0.27).timeout
	check(cached.workspace_progress.visible and not cached.workspace_progress._blocking, "cached refresh uses the top edge")
	check(not cached.shell.tabs.get_child(2).disabled and cached._teacher_read_status.text.is_empty(), "cached refresh leaves tabs usable and toolbar copy stable")
	await capture("teacher-cached-refresh")
	cached.navigate(4)
	check(not cached.workspace_progress.visible, "leaving the refreshed view clears its indicator")
	await create_timer(0.55).timeout
	cached.selected_class = cached.fake_classes[0]
	cached.load_report({"id":"lesson-c1"})
	check(cached.body.has_node("WorkspaceLoading") and not cached.busy, "an uncached report gets a loading panel with navigation available")
	await capture("teacher-report-loading")
	await create_timer(0.45).timeout
	check(not cached.body.has_node("WorkspaceLoading") and not cached.report.is_empty(), "report replaces the loading panel after it arrives")
	cached.route = "starter_library"
	cached.render()
	var library_status: Label = cached.body.get_node("WorkspaceLoading").find_child("ProgressMessage", true, false)
	check(library_status.text.contains("panimulang aralin") and not cached.busy, "the starter library uses the shared loading panel")
	await process_frame
	await process_frame
	check(not cached.body.has_node("WorkspaceLoading") and not cached.activity_editor.starters.is_empty(), "the loaded library replaces its loading panel")
	cached.free()

	backend.set_script(RequestBackend)
	backend.classroom = {"id":"fictional-class"}
	var student = load("res://tests/LoadingRequestWorkspace.gd").new()
	root.add_child(student)
	student.open(false)
	check(student.loading and not student.shell.tabs.get_child(1).disabled, "first student load leaves tabs available")
	student.navigate(1)
	check(student.route == "lessons" and student.body.has_node("WorkspaceLoading"), "the selected student tab shows its loading state")
	await create_timer(0.4).timeout
	check(backend.reads == 1 and student.route == "lessons" and not student.body.has_node("WorkspaceLoading"), "the single read completes on the selected student tab")
	student.free()

	var saving = load("res://tests/LoadingRequestWorkspace.gd").new()
	root.add_child(saving)
	saving.teacher = true
	saving.loading = false
	saving.route = "editor"
	saving.render()
	for failure in [false, true]:
		backend.failure = failure
		await check_save_request(saving, failure)
	saving.free()
	print(JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)


func check_save_request(workspace: Control, failure: bool) -> void:
	var result := {}
	record_save(workspace, result)
	check(workspace.busy and not workspace.workspace_progress.visible, "save locks immediately and waits before showing progress")
	await create_timer(0.27).timeout
	check(workspace.workspace_progress.visible, "a slow save presents progress")
	await create_timer(0.17).timeout
	check(not workspace.busy and not workspace.workspace_progress.visible, "save clears progress after a response")
	check(result.has("error") == failure and result.has("saved") != failure, "save returns the actual result")
	var notices := root.get_node("Notifications")
	check(notices.has_modal() == failure, "a failed save replaces progress with recovery feedback")
	notices.reset()


func record_save(workspace: Control, result: Dictionary) -> void:
	result.merge(await workspace.request({"action":"save_draft"}))
