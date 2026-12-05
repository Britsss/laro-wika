extends SceneTree
## Fictional, local presenter/flow checks; no hosted requests or credentials captured.
var checks := 0
var failures: Array[String] = []
var notices: Node
var app: Control
var ws: Control
var called := 0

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
	await process_frame

func close_modal(accepted := true) -> void:
	notices._close(accepted)
	await settle()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(390,844)
	notices = root.get_node("Notifications")
	app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.show_login(true)
	app._student_validate({"identity":"Ilagay ang username.", "password":"Ilagay ang password."})
	await settle()
	check(notices.active.kind == "error", "validation is an error modal")
	check(notices.current.variant == "notice" and notices.current.cue == "issue", "validation uses a compact issue notice")
	var typography := preload("res://scripts/Typography.gd")
	check(notices.current.heading.get_theme_font("font") == typography.font("heading", 2.0), "dialog title uses the oversampled heading font")
	check(notices.current.description.get_theme_font("font") == typography.font("body", 2.0), "dialog message uses the oversampled body font")
	check(notices.current.get_ok_button().get_theme_font("font") == typography.font("button", 2.0), "dialog action uses the oversampled button font")
	check("username" in notices.active.message and "password" in notices.active.message, "validation is grouped")
	check(not app.field_errors.identity.visible and not app.field_errors.password.visible, "no duplicate inline messages")
	await close_modal()
	check(root.gui_get_focus_owner() == app.fields.identity, "validation returns focus to first invalid field")
	app._error({"error":{"code":"credentials", "message":"Hindi tugma ang username o password."}})
	await settle()
	check(notices.active.kind == "error" and not app.has_node("LoginProgress"), "credential error is modal only")
	check(notices._scroll.get_v_scroll_bar().max_value <= notices._scroll.size.y + 1, "compact credential message fits without clipping")
	await capture("student-password-error")
	await close_modal()
	app.show_login(false)
	app.draft.email = ""
	await settle()
	await app._submit_login()
	await settle()
	check(notices.active.title == "Suriin ang iyong inilagay", "blank teacher sign-in opens the validation dialog")
	check_icon("error")
	await capture("teacher-sign-in-validation-390")
	await close_modal()
	check(root.gui_get_focus_owner() == app.fields.identity, "teacher validation returns focus to the email field")
	app.draft.email = "fictional@example.test"
	app.teacher_flow = "signup"
	app.show_teacher_verify()
	await settle()
	app.find_child("VerificationHelpToggle", true, false).pressed.emit()
	check(app.find_child("VerificationSignIn", true, false).is_visible_in_tree(), "neutral signup offers sign-in")
	app.find_child("VerificationSignIn", true, false).pressed.emit()
	check(app.screen == "teacher_login", "verification shortcut opens teacher login")
	for teacher in [false, true]:
		app.show_login(not teacher)
		await settle()
		for dimensions in [Vector2i(320,854), Vector2i(390,844), Vector2i(720,1280), Vector2i(1200,800)]:
			DisplayServer.window_set_size(dimensions)
			if DisplayServer.get_name() == "headless":
				root.size = dimensions
			await settle()
			for kind in ["error", "warning", "success", "information", "confirmation", "answer_feedback", "achievement"]:
				notices.show_message(app, kind, "Suriin ang iyong inilagay", "Mahabang mensahe para sa guro at mag-aaral.\n\n".repeat(8), {"action_text":"Isara"})
				await settle()
				check(notices.current.visible, "visible " + kind + " " + str(dimensions))
				var bounds := root.get_visible_rect()
				check(notices.current.position.x >= 0 and notices.current.position.y >= 0 and Vector2(notices.current.position + notices.current.size).x <= bounds.end.x + 2 and Vector2(notices.current.position + notices.current.size).y <= bounds.end.y + 2, "modal fits viewport " + kind + " " + str(dimensions))
				check(notices._scroll.get_v_scroll_bar().max_value > notices._scroll.size.y, "long message scrolls")
				if kind == "error":
					await capture(("teacher" if teacher else "student") + "-modal-" + str(dimensions.x))
				await close_modal()
	notices.show_message(app, "information", "Una", "Una")
	notices.show_message(app, "information", "Una", "Una")
	notices.show_message(app, "success", "Ikalawa", "Ikalawa")
	await settle()
	check(notices.active.title == "Una" and notices.queue.size() == 1, "deduplicates repeated events and queues next")
	await close_modal()
	check(notices.active.title == "Ikalawa", "queued modal follows close")
	await close_modal()
	notices.show_message(app, "warning", "Required", "Check status", {"required":true})
	await settle()
	check(notices.back() and not notices.active.is_empty(), "Back cannot bypass required recovery")
	await close_modal()
	notices.show_message(app, "confirmation", "Reset", "Reset", {"cancel_text":"Cancel", "cancel":func(): called += 1})
	await settle()
	notices.reset()
	await settle()
	check(called == 0, "reset never invokes abandoned callbacks")
	notices.show_message(app, "information", "Stale", "Stale", {"cancel":func(): called += 1})
	await settle()
	app.show_landing()
	await settle()
	check(notices.active.is_empty() and called == 0, "screen change discards stale modal safely")
	notices.show_message(app, "success", "Saved", "Saved", {"persistent":true})
	app.show_login(true)
	await settle()
	check(notices.active.title == "Saved", "intentional success survives destination navigation")
	await close_modal()
	await interaction_checks()
	ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	ws.loading = false
	ws.data = {}
	ws.render()
	ws.native_accounts.credentials = [{"username":"fictional", "temporary_password":"never-captured"}]
	ws.guard(func(): called += 1)
	await settle()
	check("handoff" in notices.active.title and called == 0, "private handoff guards navigation")
	await close_modal(false)
	check(not ws.native_accounts.credentials.is_empty(), "cancel preserves private handoff")
	ws.native_accounts.credentials = []
	ws.route = "account_password"
	ws.render()
	await ws.native_accounts.change_password()
	await settle()
	check(notices.active.kind == "error" and "kasalukuyang" in notices.active.message and "15 karakter" in notices.active.message, "profile password validation grouped")
	await close_modal()
	ws.pending = {"action":"reading", "operation_id":"fictional-pending"}
	ws.render()
	await settle()
	check(notices.active.get("required", false) and notices.current.ok_button_text == "Suriin ang katayuan", "uncertain writes offer mandatory status recovery")
	check(notices.current.cue == "pending" and notices.current.variant == "notice", "pending operations show a clock in a recovery notice")
	await close_modal(false)
	check(notices.active.kind == "confirmation", "pending recovery sign-out explains consequences")
	await close_modal(false)
	check(notices.active.get("required", false), "cancelling sign-out restores pending recovery")
	notices.reset()
	ws.pending = {}
	await game_checks()
	await contextual_checks()
	await icon_checks()
	await entry_button_checks()
	notices.reset()
	print(JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func interaction_checks() -> void:
	var input: Control = app.fields.identity
	input.grab_focus()
	notices.show_message(app, "confirmation", "Mag-sign out?", "May hindi pa naipapasang gawain.", {"action_text":"Mag-sign out", "cancel_text":"Manatili rito", "action":func(): called += 1})
	await settle()
	check(root.gui_get_focus_owner() == notices.current.get_cancel_button(), "confirmation initially focuses safe cancellation")
	input.grab_focus()
	await settle()
	check(notices.current.is_ancestor_of(root.gui_get_focus_owner()), "underlying fields cannot keep keyboard focus")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab, true)
	await settle()
	check(notices.current.is_ancestor_of(root.gui_get_focus_owner()), "Tab remains inside modal")
	var pointer := InputEventMouseButton.new()
	pointer.position = Vector2(2,2)
	pointer.button_index = MOUSE_BUTTON_LEFT
	pointer.pressed = true
	root.push_input(pointer, true)
	await settle()
	check(notices.has_modal(), "backdrop click does not dismiss")
	check(notices.back(), "Back consumes modal before navigation")
	await settle()
	check(called == 0 and not notices.has_modal(), "Back safely cancels a confirmation")
	check(root.gui_get_focus_owner() == input, "closing restores invoking focus")
	notices.show_message(app, "confirmation", "Kumpirmahin", "Isang aksiyon lamang.", {"action":func(): called += 1})
	await settle()
	var button: Button = notices.current.get_ok_button()
	button.pressed.emit()
	button.pressed.emit()
	await settle()
	check(called == 1, "rapid repeated confirmation executes only once")
	called = 0
	for dimensions in [Vector2i(320,500), Vector2i(1200,800), Vector2i(390,844)]:
		DisplayServer.window_set_size(dimensions)
		if DisplayServer.get_name() == "headless":
			root.size = dimensions
		await settle()
		notices.show_message(app, "confirmation", "Tapos na ang pribadong handoff?", "Mawawala ang temporary password kapag umalis ka.", {"action_text":"Tapos na, mag-sign out", "cancel_text":"Manatili rito"})
		await settle()
		var bounds := root.get_visible_rect()
		check(bounds.encloses(notices.current.get_global_rect()), "two-action modal fits " + str(dimensions))
		check(notices.current.actions.vertical == (dimensions.x < 400), "confirmation actions reflow for " + str(dimensions))
		check(notices._scroll.get_v_scroll_bar().max_value <= notices._scroll.size.y + 1, "short handoff text fits without clipping " + str(dimensions))
		for target in [notices.current.get_ok_button(), notices.current.get_cancel_button()]:
			check(target.size.y * root.get_stretch_transform().get_scale().y >= 47.9, "modal action has 48px touch height")
		await capture("confirmation-" + str(dimensions.x) + "x" + str(dimensions.y))
		await close_modal(false)
	var keyboard := root.get_node("KeyboardLayout")
	keyboard._set_test_height(694)
	notices.show_message(app, "warning", "Suriin ang katayuan", "Mahabang mensahe para sa guro at mag-aaral.\n\n".repeat(8), {"action_text":"Suriin", "cancel_text":"Manatili rito"})
	await settle()
	await settle()
	var safe: Rect2 = keyboard.area_in(root)
	check(safe.grow(1).encloses(notices.current.get_global_rect()), "long warning fits above the keyboard")
	check(notices.current.actions.get_parent() == notices.current.scroll_content, "both actions join the scroll area when space is short")
	for action: Button in [notices.current.get_ok_button(), notices.current.get_cancel_button()]:
		keyboard.reveal_control(notices.current.scroll, action)
		await settle()
		var scroll_bounds: Rect2 = notices.current.scroll.get_global_rect()
		var action_bounds := action.get_global_rect()
		check(scroll_bounds.grow(1).encloses(action_bounds), "%s is reachable by scrolling the warning (%s in %s)" % [action.text, action_bounds, scroll_bounds])
	keyboard._set_test_height(0)
	await close_modal(false)

func game_checks() -> void:
	for mode in ws.activity_ui.NAMES:
		ws.activity_ui.activity = {"id":"fictional", "mode":mode, "items":[{"prompt":"Tanong", "choices":["Isa", "Dalawa"]}]}
		ws.activity_ui.record = {"id":"fictional-" + mode, "answers":[{"explanation":"Paliwanag", "correct":false}], "complete":true}
		ws.activity_ui.feedback_index = 0
		ws.activity_ui.timer_until = Time.get_ticks_msec() + 15000
		var timer: int = ws.activity_ui.timer_until
		ws.route = "activity_play"
		ws.activity_ui.present_feedback()
		await settle()
		check(notices.active.kind == "answer_feedback" and notices.current.ok_button_text == "Tingnan ang resulta", mode + " has answer modal")
		check(notices.current.variant == "feedback" and notices.current.cue == "review", mode + " gives review its own feedback cue")
		check(ws.activity_ui.timer_until == timer, mode + " notification never changes server timer")
		await close_modal()
		check(ws.route == "activity_result", mode + " modal opens results")

func entry_button_checks() -> void:
	ws.hide()
	for teacher in [true, false]:
		app.show_login(not teacher)
		notices.show_message(app, "confirmation", "Suriin ang kahilingan", "May dalawang pagpipilian.", {
			"action_text": "Subukan muli", "cancel_text": "Manatili sa kasalukuyang screen at balikan ang inilagay na detalye"
		})
		await settle()
		var primary: Button = notices.current.get_ok_button()
		var secondary: Button = notices.current.get_cancel_button()
		var primary_face := primary.get_theme_stylebox("normal") as StyleBoxFlat
		var secondary_face := secondary.get_theme_stylebox("normal") as StyleBoxFlat
		check(primary_face.bg_color == Color("2b7047" if teacher else "7644c6"), "entry primary uses the role's form color")
		check(secondary_face.bg_color == Color("eaf6cc" if teacher else "f1e8fc"), "entry secondary uses the role's pale form color")
		check(primary_face.shadow_offset.y > 0 if teacher else primary.has_node("ButtonBase"), "entry primary has the role's raised base")
		check(primary.icon == null and secondary.icon == null, "retry and stay actions use text labels")
		check(secondary.has_focus() and secondary.get_theme_stylebox("focus").get_border_width_min() > 0, "safe entry action retains visible focus")
		DisplayServer.window_set_size(Vector2i(320,500))
		if DisplayServer.get_name() == "headless":
			root.size = Vector2i(320,500)
		await settle()
		check(notices.current.actions.vertical and root.get_visible_rect().grow(1).encloses(notices.current.get_global_rect()), "long entry actions stack inside the narrow viewport")
		check(secondary.size.y * root.get_stretch_transform().get_scale().y >= 47.9, "long entry action remains a 48px target")
		check(teacher or primary.get_child_count() == 1, "resizing does not add another raised base")
		await close_modal(false)
		notices.show_message(app, "confirmation", "Mag-sign out?", "Kumpirmahin ang paglabas.", {"destructive":true, "cancel_text":"Manatili rito"})
		await settle()
		primary = notices.current.get_ok_button()
		check(primary.get_theme_stylebox("normal").bg_color == Color("a0333d"), "destructive entry action uses caution red")
		var setting := "accessibility/reduced_motion"
		var before: bool = ProjectSettings.get_setting(setting, false)
		ProjectSettings.set_setting(setting, true)
		primary.button_down.emit()
		primary.focus_entered.emit()
		check(is_zero_approx(primary.get_theme_stylebox("pressed").expand_margin_top), "reduced motion removes the entry press travel")
		ProjectSettings.set_setting(setting, before)
		await close_modal(false)
	app.show_landing()
	app.screen = "restoring"
	app.student_role = false
	notices.show_message(app, "warning", "Hindi makakonekta", "Kailangan ng internet.", {"action_text":"Subukan muli", "cancel_text":"Mag-sign out"})
	await settle()
	check(notices.current.get_ok_button().get_theme_stylebox("normal").bg_color == Color("7644c6"), "shared restore uses the purple raised action")
	check(notices.current.get_cancel_button().has_focus(), "shared restore focuses the secondary action")
	await close_modal(false)

func contextual_checks() -> void:
	ws.hide()
	for student in [true, false]:
		app.show_login(student)
		notices.show_message(app, "information", "Lumang mensahe", "Papaltan kapag napaso ang session.")
		await settle()
		app._on_expired()
		await settle()
		check(notices.active.event == "session_expired" and notices.queue.is_empty(), "session expiry takes priority")
		check(notices.current.cue == "session" and notices.current.ok_button_text == "Bumalik sa pag-sign in", "session cue has a sign-in action")
		check(notices.current.accent == (Color("693ab1") if student else Color("286346")), "session expiry uses the correct role accent")
		await capture("session-expired-" + ("student" if student else "teacher"))
		notices.current.get_ok_button().pressed.emit()
		await settle()
		check(root.gui_get_focus_owner() == app.fields.identity, "session expiry action focuses the sign-in identity field")
	ws.show()
	ws.teacher = true
	ws.selected_class = {"id":"fictional", "name":"Pangkat Sampaguita"}
	ws.route = "class_settings"
	ws.render()
	ws.popup("I-archive ang klase?", "Hindi muna makakagamit ang mga mag-aaral ng pangkat na ito. Mananatili ang mga ulat.", func(): called += 1)
	await settle()
	check(notices.current.variant == "decision" and notices.current.cue == "caution" and notices.current.divider.visible, "destructive confirmation separates the consequence from the actions")
	check(notices.current.get_ok_button().get_theme_stylebox("normal").bg_color == Color("a0333d"), "archiving has a destructive action")
	check(root.gui_get_focus_owner() == notices.current.get_cancel_button(), "archiving starts on the safer action")
	await capture("teacher-archive-confirmation")
	var keyboard := root.get_node("KeyboardLayout")
	keyboard._set_test_height(int(keyboard.area_pixels(false).size.y) - 165)
	await settle()
	var available: Rect2 = keyboard.area_in(root)
	check(available.grow(1).encloses(notices.current.get_global_rect()), "keyboard leaves the dialog inside its usable viewport")
	check(notices.current.actions.get_parent() == notices.current.scroll_content, "actions remain reachable inside the scroll area when the keyboard crowds the dialog")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab, true)
	await settle()
	check(root.gui_get_focus_owner() == notices.current.get_ok_button() and notices._scroll.scroll_vertical > 0, "Tab reveals the action under the keyboard")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settle()
	check(notices.has_modal() and keyboard.height == 0, "Android Back dismisses the keyboard before the dialog")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settle()
	check(not notices.has_modal() and called == 0, "Android Back safely cancels the confirmation")
	keyboard._set_test_height(-1)
	ws.teacher = false
	ws.activity_ui.activity = {"id":"fictional", "mode":"multiple_choice", "items":[{"prompt":"Ano ang ibig sabihin ng masinop?", "choices":["Maingat", "Magulo"]}]}
	var feedback := [
		[{"correct": true, "explanation": "Ginamit mo ang pahiwatig sa pangungusap."}, "check"],
		[{"correct": false, "timeout": true, "explanation": "Basahin ang paliwanag bago magpatuloy."}, "timeout"],
		[{"explanation": "Subukan ang salita nang malakas."}, "practice"]
	]
	for example in feedback:
		var answer: Dictionary = example[0]
		ws.activity_ui.record = {"id":"fictional-" + example[1], "lesson_id":"fictional-lesson", "activity_id":ws.activity_ui.activity.id, "state":"complete", "answers":[answer], "complete":true}
		ws.activity_ui.feedback_index = 0
		ws.route = "activity_play"
		ws.render()
		await settle()
		check(notices.current.cue == example[1], "feedback renders the " + example[1] + " cue")
		check(notices.current.heading.text == root.get_node("Presentation").feedback_title(answer, false), "feedback heading communicates the outcome in text")
		await capture("student-feedback-" + example[1])
		await close_modal()
	var motion := root.get_node("Motion")
	var was_reduced: bool = motion.reduced()
	motion.set_reduced(true, false)
	var award := {"achievement_id":"reading_1", "awarded_at":"2026-11-25"}
	ws.data["achievement_catalog"] = [{"id":"reading_1", "name":"Unang pagbasa", "category":"reading", "threshold":1, "description":"Natapos ang unang pagbasa."}]
	ws.data["achievements"] = [award]
	ws.achievement_notices = [award]
	ws.route = "progress"
	ws.render()
	await settle()
	check(notices.current.variant == "milestone" and notices.current.artwork.texture != null and notices.current.artwork.visible, "earned achievement shows its original badge")
	var medal_texture: Texture2D = notices.current.artwork.texture
	check(medal_texture is AtlasTexture and medal_texture.atlas.resource_path == "res://assets/workspace/badges/milestone-medals.png"
		and medal_texture.region == Rect2(0, 0, 512, 512), "the first reading award notice uses its redesigned medal")
	check(notices.current.artwork.modulate.a == 1 and notices.current.description.text == "Unang pagbasa", "reduced motion shows badge and caption immediately")
	await capture("student-earned-badge")
	await close_modal()
	check(ws.achievement_notices.is_empty(), "closing a milestone acknowledges it")
	motion.set_reduced(was_reduced, false)

func check_icon(filename: String) -> void:
	var texture: Texture2D = notices.current.artwork.texture
	var path := "res://assets/workspace/notification-icons/%s.png" % filename
	check(notices.current.artwork.is_visible_in_tree() and texture != null and texture.resource_path == path, "dialog shows the generated %s icon" % filename)

func icon_checks() -> void:
	var cases := [
		["error", {}, "error"],
		["warning", {}, "warning"],
		["success", {}, "success"],
		["information", {}, "information"],
		["information", {"cue":"unknown"}, "information"],
		["warning", {"cue":"session"}, "session"],
		["warning", {"cue":"pending"}, "pending"],
		["warning", {"cue":"connection"}, "connection"],
		["confirmation", {}, "confirmation"],
		["confirmation", {"destructive":true}, "destructive"],
		["answer_feedback", {"feedback_kind":"correct"}, "success"],
		["answer_feedback", {"feedback_kind":"review"}, "review"],
		["answer_feedback", {}, "practice"],
		["answer_feedback", {"timeout":true, "feedback_kind":"correct"}, "timeout"],
		["achievement", {"achievement_id":"unknown"}, "achievement"],
	]
	for example in cases:
		notices.show_message(ws, example[0], "Pabatid", "Pansubok na mensahe.", example[1])
		await settle()
		check_icon(example[2])
		await close_modal()

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var folder := OS.get_environment("LW_QA_OUTPUT")
	if folder.is_empty():
		folder = ProjectSettings.globalize_path("res://../../output/notifications")
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
