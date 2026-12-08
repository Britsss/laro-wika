extends SceneTree
## Source-only screenshot harness. App controls and request handling come from Main.

class GalleryVault:
	extends RefCounted
	var stored := ""
	func loadSession() -> String:
		return stored
	func saveSession(value: String) -> bool:
		stored = value
		return true
	func clearSession() -> bool:
		stored = ""
		return true

var app
var backend
var notices
var keyboard_layout
var scene: Dictionary
var view: Dictionary
var failures: Array[String] = []
var captures: Array[Dictionary] = []
var output := OS.get_environment("LW_GALLERY_OUTPUT")
var origin := OS.get_environment("LW_GALLERY_ORIGIN")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		var failure := "%s/%s: %s" % [scene.get("id", ""), view.get("id", ""), message]
		failures.append(failure)
		push_error(failure)

func frames(count := 3) -> void:
	for index in count:
		await process_frame

func ready_scenario() -> void:
	if is_instance_valid(app):
		app.free()
		await frames()
	notices.reset()
	keyboard_layout._set_test_height(0)
	backend._vault = null
	backend.fixture_mode = false
	backend.clear_session()
	root.get_node("Motion").seen.clear()
	var request := HTTPRequest.new()
	request.timeout = 5
	root.add_child(request)
	request.request(origin + "/gallery-scenario", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"id": scene.id}))
	var reply: Array = await request.request_completed
	request.queue_free()
	check(reply[0] == HTTPRequest.RESULT_SUCCESS and reply[1] == 200, "fixture reset")
	app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await frames()

func open_screen(key: String) -> void:
	match key:
		"student", "teacher":
			app.show_login(key == "student")
		"signup", "recovery":
			app._start_teacher(key)
		"signup-code", "recovery-code":
			app.teacher_flow = "signup" if key == "signup-code" else "recovery"
			app.draft.name = "Ana Demo"
			app.draft.email = "ana.demo@example.test"
			app.show_teacher_verify()
		"password", "class-code":
			backend.role = "student"
			backend.token = "gallery-access"
			if key == "password":
				app.show_password_change()
			else:
				app.show_class_code()
		_:
			check(false, "unknown starting screen " + key)

func restore() -> void:
	var vault := GalleryVault.new()
	backend._vault = vault
	vault.stored = JSON.stringify({
		"version": 1, "url": origin, "user_id": "gallery-user",
		"access_token": "gallery-access", "refresh_token": "gallery-refresh",
		"expires_at": int(Time.get_unix_time_from_system()) + 3600,
	})
	await app._restore_account()

func press_notice(which: String) -> void:
	check(notices.has_modal(), "expected an open notice")
	if notices.has_modal():
		var target: Button = notices.current.get_cancel_button() if which == "secondary" else notices.current.get_ok_button()
		check(target.visible and not target.disabled, "notice action available")
		target.pressed.emit()

func action(step: Array, leave_pending: bool) -> void:
	match str(step[0]):
		"open":
			open_screen(step[1])
		"fill":
			for id in step[1]:
				check(app.fields.has(id), "field exists: " + id)
				if app.fields.has(id):
					app.fields[id].text = step[1][id]
		"call":
			if leave_pending:
				app.call(step[1])
			else:
				await app.call(step[1])
		"restore":
			if leave_pending:
				restore()
			else:
				await restore()
		"retry-restore":
			press_notice("primary")
		"notice-action":
			press_notice(step[1])
		"dismiss":
			press_notice("primary")
		"expire":
			backend.expired.emit()
		"eye":
			var field: LineEdit = app.fields[step[1]]
			for candidate in field.find_children("*", "Button", true, false):
				if candidate.toggle_mode:
					candidate.button_pressed = true
					break
			check(not field.secret, "password is visible")
		"toggle-help":
			var toggle: Button = app.buttons[int(step[1])]
			toggle.button_pressed = not toggle.button_pressed
		"reveal":
			var control := app.find_child(step[1], true, false) as Control
			check(is_instance_valid(control) and control.visible, "visible control: " + str(step[1]))
			if control:
				app._reveal_entry_control(control)
		"button":
			for button in app.buttons:
				if button.text.strip_edges().begins_with(step[1]):
					button.pressed.emit()
					return
			check(false, "button exists: " + str(step[1]))
		_:
			check(false, "unknown action " + str(step[0]))

func capture() -> void:
	var dimensions := Vector2i(view.width, view.height)
	DisplayServer.window_set_size(dimensions)
	await frames()
	await ready_scenario()
	for index in scene.steps.size():
		var pending: bool = scene.fixture.get("delay", false) and index == scene.steps.size() - 1
		await action(scene.steps[index], pending)
		await frames()
	var pending_capture: bool = scene.fixture.get("delay", false)
	if not pending_capture:
		for index in 150:
			if not app.busy and (not is_instance_valid(app.workspace) or not app.workspace.busy):
				break
			await create_timer(0.02).timeout
	if view.has("inline"):
		if scene.id == "signup-duplicate":
			notices.back()
		else:
			press_notice("primary")
		await frames()
		app.fields[view.inline].grab_focus()
		app._reveal_entry_control(app.fields[view.inline])
	if view.has("keyboard"):
		app.fields[view.keyboard].grab_focus()
		keyboard_layout._set_test_height(360)
	if view.get("scroll", false):
		var scroller := app.find_child("PageScroll", true, false) as ScrollContainer
		check(scroller != null, "scroll container exists")
		if scroller:
			scroller.scroll_vertical = roundi(scroller.get_v_scroll_bar().max_value)
			await frames()
			check(scroller.scroll_vertical > 0, "scroll reaches lower form")
	var pointer := InputEventMouseMotion.new()
	pointer.position = Vector2(-10, -10)
	root.push_input(pointer, true)
	for field in app.find_children("*", "LineEdit", true, false):
		field.caret_blink = false
	await create_timer(0.44).timeout
	await frames()
	check(app.screen == scene.screen, "expected %s, reached %s" % [scene.screen, app.screen])
	if pending_capture:
		check(app.busy, "request still pending")
		if scene.screen != "restoring":
			var progress: Node = app.get_node_or_null("LoginProgress" if scene.screen.ends_with("_login") else "EntryProgress")
			check(is_instance_valid(progress) and progress.visible, "loading overlay is visible")
	if scene.get("notice") != null and not view.has("inline"):
		check(notices.has_modal(), "notice is visible")
		if notices.has_modal() and scene.notice is String:
			check(notices.active.get("title") == scene.notice, "expected notice title " + str(scene.notice))
	if view.has("inline"):
		check(not notices.has_modal(), "notice was dismissed")
		check(app.field_errors.has(view.inline) and not app.field_errors[view.inline].text.is_empty(), "field is marked invalid")
	if view.has("keyboard"):
		check(keyboard_layout.height == 360, "simulated keyboard inset applied")
	var page_scroll := app.find_child("PageScroll", true, false) as ScrollContainer
	if page_scroll:
		check(page_scroll.size.y > 0, "entry scroll pane has usable height")
		check(page_scroll.get_h_scroll_bar().max_value <= page_scroll.size.x + 1, "entry content has no horizontal overflow")
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == dimensions, "native viewport is %s, expected %s" % [image.get_size(), dimensions])
	var path := "images/%s-%s.webp" % [scene.id, view.id]
	var file := output.path_join(path)
	check(image.save_webp(file, false) == OK, "saved native screenshot")
	var saved := Image.new()
	check(saved.load_webp_from_buffer(FileAccess.get_file_as_bytes(file)) == OK, "saved screenshot decodes as WebP")
	check(saved.get_size() == dimensions, "saved WebP matches viewport dimensions")
	captures.append({"id": scene.id, "view": view.id, "path": path, "screen": app.screen,
		"width": saved.get_width(), "height": saved.get_height()})
	if pending_capture:
		# Let the original coroutine finish before replacing its scene or fixture.
		await create_timer(1.35).timeout
		await frames()

func run() -> void:
	if not origin.begins_with("http://127.0.0.1:") or output.is_empty():
		push_error("Launch this harness through pnpm gallery:account-entry.")
		quit(1)
		return
	backend = root.get_node("Backend")
	notices = root.get_node("Notifications")
	keyboard_layout = root.get_node("KeyboardLayout")
	backend.base_url = origin
	backend.publishable_key = "local-gallery"
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(output.path_join("capture-cases.json")))
	for item in cases:
		scene = item
		for size in scene.views:
			view = size
			await capture()
		print("Captured ", scene.id)
	notices.reset()
	app.free()
	backend._vault = null
	backend.clear_session()
	await frames()
	var report := FileAccess.open(output.path_join("capture-report.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"failures": failures, "captures": captures}, "\t"))
	report.close()
	quit(0 if failures.is_empty() else 1)
