extends SceneTree

class FixtureVault extends RefCounted:
	func clearSession() -> bool:
		return true

class LoginBackend extends "res://scripts/Backend.gd":
	var requests := 0
	var delay := 0.0
	var result := {}
	var restore_result := {}
	var restores := 0

	func restore_session() -> Dictionary:
		restores += 1
		if delay > 0:
			refresh_token = "fictional-restore"
			await get_tree().create_timer(delay).timeout
		return restore_result

	func login_student(_username: String, _password: String) -> Dictionary:
		role = "student"
		return await respond()

	func login_teacher(_email: String, _password: String) -> Dictionary:
		role = "teacher"
		return await respond()

	func respond() -> Dictionary:
		requests += 1
		if delay > 0:
			await get_tree().create_timer(delay).timeout
		return result

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.get_node("GameAudio").music_enabled = false
	root.get_node("GameAudio").effects_enabled = false
	var backend := root.get_node("Backend")
	backend.set_script(LoginBackend)
	var app: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	for student in [true, false]:
		for height in [844, 500]:
			DisplayServer.window_set_size(Vector2i(390, height))
			root.get_node("Motion").set_reduced(height == 500, false)
			app.show_login(student)
			if height == 500:
				backend.expired.emit()
				check(root.get_node("Notifications").has_modal(), "expired session asks the same role to sign in")
				root.get_node("Notifications").reset()
			await process_frame
			await process_frame
			var scroll: ScrollContainer = app.find_child("PageScroll", true, false)
			if height == 500:
				scroll.scroll_vertical = 500
			var offset := scroll.scroll_vertical
			app.fields.identity.text = "learner" if student else "teacher@example.test"
			app.fields.password.text = "fixture"
			backend.delay = 0.65
			backend.result = {"error": {"code":"network", "message":"Subukan muli."}}
			var before: int = backend.requests
			app.fields.password.text_submitted.emit("fixture")
			app.buttons[2].pressed.emit()
			var progress: Control = app.get_node("LoginProgress")
			check(not progress.visible and app.busy and backend.requests == before + 1, "lock immediately and submit once")
			await create_timer(0.32).timeout
			check(progress.visible and progress.get_global_rect() == app.get_global_rect(), "progress fills the viewport")
			var words: Label = progress.find_child("ProgressMessage", true, false)
			check(words != null and words.is_visible_in_tree() and words.text == "Kumokonekta", "connecting has visible status text")
			var canvas := root.get_stretch_transform()
			var panel: Control = progress._status
			check(words != null and absf(words.get_theme_font_size("font_size") * canvas.get_scale().y - 16.0) <= 1, "connecting label matches the desktop gallery size")
			check(absf((canvas * panel.get_global_rect()).size.x - 320.0) <= 1, "connecting panel matches the desktop gallery width")
			check(progress.accessibility_name == "Kumokonekta" and progress.find_child("ProgressMark", true, false).is_processing() == (height == 844), "accessible progress respects motion preference")
			check(app.find_child("StatusContainer", true, false) == null and scroll.scroll_vertical == offset, "pending preserves form position")
			var output := OS.get_environment("LW_QA_OUTPUT")
			if not output.is_empty() and not "--tablet" in OS.get_cmdline_user_args():
				await RenderingServer.frame_post_draw
				var file := "%s-%s.png" % [app.screen, height]
				check(root.get_texture().get_image().save_png(output.path_join(file)) == OK, "capture " + file)
			while app.busy:
				await process_frame
			check(not app.has_node("LoginProgress") and root.get_node("Notifications").has_modal(), "network error replaces progress")
			root.get_node("Notifications").reset()
			app.fields.password.text = "fixture"
			backend.delay = 0.0
			backend.result = {} if student else {"error":{"code":"email_not_confirmed"}}
			await app._submit_login()
			check(not app.has_node("LoginProgress") and app.screen == ("password_change" if student else "teacher_verify"), "fast retry reaches the role's next screen")
			root.get_node("Notifications").reset()
		app.show_login(student)
		app.fields.identity.clear()
		var request_count: int = backend.requests
		await app._submit_login()
		check(not app.has_node("LoginProgress") and backend.requests == request_count, "invalid fields never start login")
		root.get_node("Notifications").reset()
		app.fields.identity.text = "learner" if student else "teacher@example.test"
		app.fields.password.text = "wrong"
		backend.result = {"error":{"code":"invalid_credentials", "message":"Suriin ang iyong account."}}
		await app._submit_login()
		check(not app.busy and not app.has_node("LoginProgress") and root.get_node("Notifications").has_modal(), "incorrect credentials leave the form ready for retry")
		root.get_node("Notifications").reset()
		backend.delay = 0.35
		app.fields.password.text = "fixture"
		app.call("_submit_login")
		app._entry_back()
		await create_timer(0.45).timeout
		check(app.screen == "landing" and not app.has_node("LoginProgress") and not root.get_node("Notifications").has_modal(), "leaving cancels delayed progress and ignores the old response")
	app.free()
	await check_restore(backend)
	print("Login progress failures: ", failures)
	quit(1 if failures else 0)


func check_restore(backend: Node) -> void:
	backend._vault = FixtureVault.new()
	backend.role = "student"
	backend.profile.clear()
	backend.delay = 0.0
	backend.restore_result = {"restored":false}
	var app: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	check(backend.restores == 1 and app.screen == "landing", "an empty vault opens the role chooser")
	check(app.find_child("ProgressMessage", true, false) == null, "an empty vault never shows restore progress")
	app.free()

	var tablet := "--tablet" in OS.get_cmdline_user_args()
	DisplayServer.window_set_size(Vector2i(720, 1280) if tablet else Vector2i(390, 844))
	root.get_node("Motion").set_reduced(true, false)
	backend.delay = 0.65
	backend.restore_result = {"error":{"code":"network"}}
	app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	var progress: Label = app.find_child("ProgressMessage", true, false)
	check(app.screen == "restoring" and app.find_child("WelcomeCast", true, false) != null, "slow restore uses the landing artwork")
	check(app.busy and app.buttons.is_empty() and progress != null and progress.text.begins_with("Sinusuri"), "restore shows status while awaiting the account")
	await capture_restore("restore-loading", tablet)
	while app.busy:
		await process_frame
	check(app.screen == "restoring" and app.buttons.size() == 2, "offline restore offers retry and sign-out")
	check(root.get_node("Notifications").has_modal() and not backend.refresh_token.is_empty(), "offline restore preserves the saved account for retry")
	await capture_restore("restore-retry", tablet)
	root.get_node("Notifications").reset()
	backend.delay = 0.0
	backend.restore_result = {"restored":true}
	app.buttons[0].pressed.emit()
	check(app.screen == "password_change" and app.find_child("ProgressMessage", true, false) == null, "retry reaches the restored account destination and clears progress")
	app.free()
	backend._vault = null


func capture_restore(state: String, tablet: bool) -> void:
	var output := OS.get_environment("LW_QA_OUTPUT")
	if output.is_empty():
		return
	for frame in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	var filename := state + ("-tablet.png" if tablet else "-phone.png")
	check(root.get_texture().get_image().save_png(output.path_join(filename)) == OK, "capture " + filename)
