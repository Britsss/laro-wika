extends SceneTree
## Source-only native regression/capture harness. Never exported.
var failures: Array[String] = []
var checks := 0
var app: Control
var backend: Node
var output := ""

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func capture(name: String) -> void:
	await process_frame
	await process_frame
	if not output.is_empty():
		await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	if not output.is_empty():
		var image := root.get_texture().get_image()
		check(image.save_png(output.path_join(name + ".png")) == OK, "saved capture: " + name)

func key_input(code: Key, unicode := 0) -> void:
	dismiss_notices()
	var event := InputEventKey.new()
	event.keycode = code
	event.unicode = unicode
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	await process_frame

func _run() -> void:
	backend = root.get_node("Backend")
	if "--student-visuals" in OS.get_cmdline_user_args():
		output = OS.get_environment("LW_QA_OUTPUT")
		if not output.is_empty():
			DirAccess.make_dir_recursive_absolute(output)
		app = load("res://scenes/Main.tscn").instantiate()
		root.add_child(app)
		await student_behaviors()
		await entry_matrix()
		var visual_report := JSON.stringify({"checks": checks, "failures": failures, "visual_only": true})
		print(visual_report)
		if not output.is_empty():
			var report := FileAccess.open(output.path_join("visual-report.json"), FileAccess.WRITE)
			report.store_string(visual_report)
		quit(0 if failures.is_empty() else 1)
		return
	check(backend.fixture_mode, "fixture flag is explicit")
	if not backend.fixture_mode:
		quit(1)
		return
	output = OS.get_environment("LW_QA_OUTPUT")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
	app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	for dimensions in [Vector2i(720,1280),Vector2i(480,854)]:
		DisplayServer.window_set_size(dimensions)
		await process_frame
		app.show_landing()
		await capture("landing-" + str(dimensions.x))
		app.show_login(true)
		await capture("student-login-" + str(dimensions.x))
		check(focus_after_notice("identity"), "username initially has native keyboard focus")
		check(app.fields.password.secret, "password is masked")
		await key_input(KEY_TAB)
		check(focus_after_notice("password"), "Tab reaches the native password field")
		await key_input(KEY_TAB)
		await key_input(KEY_SPACE)
		check(not app.fields.password.secret, "keyboard activation toggles password visibility")
		app.fields.identity.clear()
		var pointer := InputEventMouseButton.new()
		pointer.position = app.fields.identity.global_position + app.fields.identity.size / 2
		pointer.button_index = MOUSE_BUTTON_LEFT
		pointer.pressed = true
		root.push_input(pointer, true)
		await process_frame
		pointer = pointer.duplicate()
		pointer.pressed = false
		root.push_input(pointer, true)
		await key_input(KEY_S, 115)
		check(app.fields.identity.text == "s", "pointer focus accepts a native text-input event")
		# Restore masking before the credential journey.
		app.fields.password.secret = true
		app.fields.identity.text = "sample.learner"
		app.fields.password.text = "wrong"
		await app._submit_login()
		check(root.get_node("Notifications").has_modal() and not backend.token, "invalid login is shown without private state")
		await capture("login-error-" + str(dimensions.x))
		var narrowest := 9999.0
		for button in app.buttons:
			narrowest = minf(narrowest, button.size.y * float(dimensions.x) / 720.0)
		check(narrowest >= 44, "button targets remain at least 44px after scaling")
	DisplayServer.window_set_size(Vector2i(480,854))
	app.show_login(true)
	app.fields.identity.text = " SAMPLE.LEARNER "
	app.fields.password.text = "FictionalStudent!2026"
	await app._submit_login()
	check(app.screen == "password_change", "first login requires password change")
	await capture("first-password-480")
	app.fields.current.text = "FictionalStudent!2026"
	app.fields.replacement.text = "FictionalNew!2026"
	app.fields.confirmation.text = "different"
	await app._submit_password()
	check(app.screen == "password_change" and has_field_error("confirmation"), "mismatched passwords are rejected with modal validation")
	app.fields.confirmation.text = "FictionalNew!2026"
	await app._submit_password()
	check(app.screen == "class_code", "changed password opens class-code setup for unassigned student")
	dismiss_notices()
	await process_frame
	var code: LineEdit = app.fields.code
	code.grab_focus()
	await key_input(KEY_B, 98)
	check(code.text == "B" and code.caret_column == 1, "class code becomes uppercase as the student types")
	code.text = "BKAS6"
	code.caret_column = 1
	await key_input(KEY_U, 117)
	check(code.text == "BUKAS6" and code.caret_column == 2, "class code keeps the caret after a middle edit")
	code.text = "buk as6"
	code.caret_column = code.text.length()
	code.text_changed.emit(code.text)
	check(code.text == "BUK AS6", "a batch edit uppercases the entire class code before submission")
	await key_input(KEY_ENTER)
	while app.busy:
		await process_frame
	check(app.screen == "class_confirm", "Enter submits the normalized class code")
	app.show_class_code()
	app.fields.code.text = "WRONG0"
	await app._lookup_class()
	check(app.screen == "class_code" and root.get_node("Notifications").has_modal(), "wrong class code preserves entry screen")
	dismiss_notices()
	var find_class: Button
	for button in app.buttons:
		if button.has_meta("student_submit"):
			find_class = button
			break
	app.fields.code.text = "ABC"
	find_class.pressed.emit()
	check(app.screen == "class_code" and has_field_error("code"), "Find class rejects a code with the wrong length")
	dismiss_notices()
	app.fields.code.text = "buk as6"
	find_class.pressed.emit()
	while app.busy:
		await process_frame
	check(app.screen == "class_confirm", "Find class shows explicit confirmation for a valid code")
	await capture("class-confirm-480")
	await app._join_class()
	check(app.screen == "student_home", "confirmed enrollment opens student Home")
	check(not backend.profile.must_change_password, "backend confirms the password change")
	await capture("student-home-480")
	backend.profile.first_name = "Marikit na Napakahabang Pangalan ng Mag-aaral"
	app.show_student_home()
	await capture("long-name-480")
	app.show_profile()
	await capture("private-profile-480")
	app._sign_out()
	check(backend.token.is_empty() and backend.profile.is_empty(), "sign-out clears credentials and private profile immediately")
	check(app.screen == "landing", "sign-out returns to role selection")
	app.show_login(false)
	app.fields.identity.text = "teacher@example.test"
	app.fields.password.text = "FictionalTeacher!2026"
	await app._submit_login()
	check(app.screen == "teacher_home", "teacher uses authenticated account in native app")
	await capture("teacher-home-480")
	DisplayServer.window_set_size(Vector2i(1200,800))
	await process_frame
	await app.show_teacher_home()
	await capture("teacher-tablet-1200")
	DisplayServer.window_set_size(Vector2i(480,854))
	app._sign_out()
	app.show_login(true)
	app.fields.identity.text = "sample.learner"
	app.fields.password.text = "FictionalNew!2026"
	await app._submit_login()
	check(app.screen == "student_home", "new password works on a new session without first-login loop")
	backend.clear_session()
	app._set_busy(true)
	app._on_expired()
	check(app.screen == "student_login" and backend.profile.is_empty(), "session expiry clears private surface")
	check(not app.busy, "session expiry during an in-flight action allows a new sign-in")
	await capture("session-expired-480")
	await existing_teacher_signup()
	await teacher_journey()
	await student_behaviors()
	await form_guidance()
	await entry_matrix()
	var report := JSON.stringify({"checks":checks,"failures":failures,"engine":Engine.get_version_info().string,"source_fixture_only":true})
	print(report)
	if not output.is_empty():
		var report_file := FileAccess.open(output.path_join("report.json"), FileAccess.WRITE)
		if report_file:
			report_file.store_string(report)
	quit(0 if failures.is_empty() else 1)

func existing_teacher_signup() -> void:
	app._sign_out()
	app._start_teacher("signup")
	app.fields.name.text = "Replacement name"
	app.fields.email.text = "teacher@example.test"
	await app._teacher_details_next()
	app.fields.replacement.text = "DifferentSignup!2026"
	app.fields.confirmation.text = "DifferentSignup!2026"
	await app._teacher_password_next()
	check(app.screen == "teacher_verify" and backend.token.is_empty(), "registered signup shows the neutral verification screen")
	await capture("registered-email-neutral")
	dismiss_notices()
	app.fields.verification.text = "12345678"
	await app._teacher_verify()
	check(app.screen == "teacher_verify" and backend.token.is_empty(), "registered signup cannot establish a verified session")
	dismiss_notices()
	app.find_child("VerificationHelpToggle", true, false).pressed.emit()
	app.find_child("VerificationRecovery", true, false).pressed.emit()
	check(app.screen == "teacher_details" and app.teacher_flow == "recovery" and app.fields.email.text == "teacher@example.test", "recovery shortcut preserves email without sending automatically")
	check(app._pending_signup_password.is_empty(), "leaving verification discards the signup password")
	app.show_login(false)
	check(app.fields.identity.text == "teacher@example.test" and app.fields.password.text.is_empty(), "sign-in preserves email and clears password")
	app.fields.password.text = "FictionalTeacher!2026"
	await app._submit_login()
	check(app.screen == "teacher_home", "original password still signs in after duplicate signup")

func teacher_journey() -> void:
	app._sign_out()
	app.show_login(false)
	app._start_teacher("signup")
	app.fields.name.text = "Teacher Demo"
	app.fields.email.text = "native.%s@example.test" % Time.get_ticks_msec()
	await app._teacher_details_next()
	check(app.screen == "signup_password", "teacher details advance to password")
	app.fields.replacement.text = "FictionalSignup!2026"
	app.fields.confirmation.text = "FictionalSignup!2026"
	await capture("teacher-signup-password")
	await app._teacher_password_next()
	check(app.screen == "teacher_verify", "signup requests email verification")
	app.fields.verification.text = "00000000"
	await app._teacher_verify()
	check(app.screen == "teacher_verify" and root.get_node("Notifications").has_modal(), "wrong email code is recoverable")
	app.fields.verification.text = "1234-5678"
	await app._teacher_verify()
	check(app.screen == "teacher_home", "verified teacher is onboarded into private Home")
	var email: String = app.draft.email
	app._sign_out()
	app.show_login(false)
	app.fields.identity.text = email
	app._start_teacher("recovery")
	app.resend_at = 0
	await app._teacher_details_next()
	check(app.screen == "teacher_verify", "recovery requests reset code")
	app.fields.verification.text = "12345678"
	await app._teacher_verify()
	check(app.screen == "teacher_new_password" and backend.token.is_empty(), "recovery session remains outside application session")
	app.fields.replacement.text = "FictionalRecovered!2026"
	app.fields.confirmation.text = "FictionalRecovered!2026"
	await app._teacher_password_next()
	check(app.screen == "teacher_login" and backend.recovery_token.is_empty(), "password reset returns to sign-in and clears recovery token")
	app.fields.identity.text = email
	app.fields.password.text = "FictionalRecovered!2026"
	await app._submit_login()
	check(app.screen == "teacher_home", "recovered password signs into teacher Home")
	app._sign_out()
	app.show_login(false)
	app.fields.identity.text = "teacher@example.test"
	app.fields.password.text = "FictionalTeacher!2026"
	app.call("_submit_login")
	dismiss_notices()
	app._entry_back()
	await create_timer(0.2).timeout
	check(app.screen == "landing" and backend.token.is_empty(), "leaving pending login cancels stale session assignment")

func student_behaviors() -> void:
	DisplayServer.window_set_size(Vector2i(390,844))
	await process_frame
	app.draft.identity = ""
	app.show_login(true)
	await process_frame
	await key_input(KEY_ENTER)
	check(has_field_error("identity") and has_field_error("password"), "Enter on username validates both required login fields")
	check(focus_after_notice("identity") and not app.busy, "invalid login focuses first field without a request")
	await capture("behavior-login-required")
	app.fields.identity.text = "  Maya.Santos  "
	app.fields.identity.text_changed.emit(app.fields.identity.text)
	app.fields.password.grab_focus()
	await process_frame
	check(app.fields.identity.text == "Maya.Santos", "username blur trims only outer whitespace and preserves case")
	check(not has_field_error("identity") and has_field_error("password"), "editing clears only the corrected field error")
	app._set_busy(true)
	app._set_busy(true)
	check(app.buttons[2].text == "Pumasok" and app.buttons[0].disabled and not app.get_node("LoginProgress").visible, "quick login keeps its label and locks the eye immediately")
	app._set_busy(false)
	check(app.buttons[2].text.begins_with("Pumasok") and app.fields.password.editable, "retry restores original action and editing")
	app._show_help()
	await process_frame
	var topic: Button = app.buttons[1]
	topic.grab_focus()
	await key_input(KEY_SPACE)
	check(topic.button_pressed and topic.get_parent().get_child(1).visible, "keyboard expands help guidance")
	await key_input(KEY_SPACE)
	check(not topic.button_pressed and not topic.get_parent().get_child(1).visible, "keyboard collapses help guidance")
	app._entry_back()
	check(app.screen == "student_login" and app.fields.identity.text == "Maya.Santos", "header Back returns from help to the originating form")
	app.show_password_change()
	await app._submit_password()
	check(has_field_error("current") and has_field_error("replacement") and has_field_error("confirmation"), "password setup marks every invalid field")
	check(focus_after_notice("current"), "password setup focuses first invalid field")
	check(app.find_child("StudentBack", true, false).text == "Lumabas", "setup exit label describes sign-out")
	app.show_class_code()
	app.fields.code.text = "ab?"
	await app._lookup_class()
	check(has_field_error("code") and not app.busy and app.screen == "class_code", "malformed class code stays local")
	check(app._normalize_class_code(" bU\tk a\ns6 ") == "BUKAS6", "class code normalizes whitespace and case")
	app.preview_class = {"name": "Previous class"}
	app.fields.code.text = "BUKAS6"
	app.fields.code.text_changed.emit(app.fields.code.text)
	check(app.preview_class.is_empty(), "editing code invalidates previous class preview")
	var action: Button = app.buttons[0]
	var idle: StyleBoxFlat = action.get_theme_stylebox("normal")
	var pressed: StyleBoxFlat = action.get_theme_stylebox("pressed")
	var rim: float = action.get_node("ButtonBase").offset_bottom
	check(pressed.expand_margin_bottom > 0 and pressed.expand_margin_bottom < rim, "face travel leaves a visible lower rim")
	var motion := root.get_node("Motion")
	var previous_reduced: bool = motion.reduced()
	motion.set_reduced(true, false)
	action.button_down.emit()
	check(pressed.expand_margin_top == 0 and pressed.bg_color != idle.bg_color, "reduced motion signals press without shifting")
	motion.set_reduced(previous_reduced, false)
	action.button_down.emit()
	var back: Button = app.find_child("StudentBack", true, false)
	check(back.get_theme_stylebox("normal") == back.get_theme_stylebox("hover"), "Back hover stays stationary")
	check(back.get_theme_stylebox("pressed").expand_margin_bottom < back.get_node("ButtonBase").offset_bottom, "exit press stays within its shallow rim")
	app.fields.code.text = "bad"
	dismiss_notices()
	action.grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	root.push_input(key, true)
	await process_frame
	check(action.is_pressed(), "keyboard hold displays action press state")
	await capture("behavior-action-pressed")
	key = key.duplicate()
	key.pressed = false
	root.push_input(key, true)
	await process_frame
	check(not action.is_pressed() and has_field_error("code"), "release activates once and returns to idle feedback")
	app._sign_out()

	# Reserve the space occupied by a phone keyboard, then use the native focus reveal.
	DisplayServer.window_set_size(Vector2i(390,844))
	await process_frame
	app.show_password_change()
	await process_frame
	var keyboard := root.get_node("KeyboardLayout")
	app.fields.confirmation.grab_focus()
	keyboard._set_test_height(300)
	await process_frame
	await process_frame
	await process_frame
	var scroll: ScrollContainer = app.find_child("PageScroll", true, false)
	check(scroll.get_global_rect().encloses(app.fields.confirmation.get_global_rect()), "confirmation stays visible above simulated keyboard")
	await capture("student-password-keyboard-inset")
	keyboard._set_test_height(-1)

func check_held_button(button: Button, name: String) -> void:
	await create_timer(0.3).timeout
	var position := button.get_global_transform_with_canvas() * (button.size / 2)
	var bounds := button.get_global_rect()
	var base: Panel = button.get_node("ButtonBase")
	var base_rect := base.get_global_rect()
	var face := button.get_theme_stylebox("pressed") as StyleBoxFlat
	var idle := button.get_theme_stylebox("normal") as StyleBoxFlat
	await capture(name + "-rest")
	var mouse := InputEventMouseButton.new()
	mouse.position = position
	mouse.global_position = position
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	root.push_input(mouse, true)
	await capture(name + "-held")
	check(button.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED], "pointer hold " + name)
	check(base.get_global_rect() == base_rect and button.get_global_rect() == bounds, "base and hit area stay anchored " + name)
	check(face.expand_margin_bottom == face.content_margin_top - idle.content_margin_top and face.expand_margin_bottom < base.offset_bottom, "face and contents travel together within rim " + name)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(1, position.y)
	drag.global_position = drag.position
	drag.relative = drag.position - position
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	await RenderingServer.frame_post_draw
	check(button.get_draw_mode() not in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED], "dragging outside restores face " + name)
	mouse = mouse.duplicate()
	mouse.position = drag.position
	mouse.global_position = drag.position
	mouse.pressed = false
	root.push_input(mouse, true)
	await process_frame

func form_guidance() -> void:
	app._sign_out()
	app.show_login(true)
	check(app.fields.identity.text.is_empty() and app.fields.identity.placeholder_text.is_empty(), "student username starts blank")
	check(app.fields.identity.accessibility_name == "Username" and not app.fields.identity.accessibility_description.is_empty(), "student username keeps its label and teacher-supplied username guidance")
	app.fields.identity.text = "maya.santos"
	app._show_help()
	app._entry_back()
	check(app.fields.identity.text == "maya.santos", "student sign-in keeps the username when returning from help")
	app.show_login(false)
	check(app.fields.identity.text.is_empty() and app.fields.identity.placeholder_text.is_empty(), "teacher sign-in starts with an empty labelled email")
	app._start_teacher("signup")
	for field in [app.fields.name, app.fields.email]:
		check(field.text.is_empty() and field.placeholder_text.is_empty() and not field.accessibility_description.is_empty(), "signup identifies the field and the purpose beside it")
	app.fields.name.text = "Guro Demo"
	app.fields.email.text = "guro.demo@example.test"
	await app._teacher_details_next()
	check(app.fields.replacement.secret and app.fields.replacement.text.is_empty() and "15 karakter" in app.fields.replacement.accessibility_description, "teacher signup has a blank masked password with the minimum")
	var wide := String.chr(128512).repeat(19)
	app.fields.replacement.text = wide
	app.fields.confirmation.text = wide
	await app._teacher_password_next()
	check("72 byte" in app.field_errors.replacement.text, "teacher password overflow explains the byte limit")
	dismiss_notices()
	app._entry_back()
	check(app.fields.email.text == "guro.demo@example.test" and app.fields.name.text == "Guro Demo", "returning to signup details keeps the supplied name and email")
	app.show_teacher_verify()
	check(app.fields.verification.text.is_empty() and app.fields.verification.placeholder_text.is_empty() and "inbox" in app.fields.verification.accessibility_description, "signup code field starts blank with inbox guidance")
	app._teacher_verify_recovery()
	check(app.fields.email.text == "guro.demo@example.test" and not app.fields.email.accessibility_description.is_empty(), "recovery preserves the supplied email and its purpose")
	app.show_teacher_verify()
	check(app.fields.verification.text.is_empty() and "8-digit" in app.fields.verification.accessibility_name, "reset code has a visible format label")
	app.show_teacher_password(true)
	check(app.fields.replacement.secret and app.fields.replacement.text.is_empty() and "15 karakter" in app.fields.replacement.accessibility_description, "reset password uses the same blank field guidance")
	app.show_password_change()
	check(app.fields.current.secret and app.fields.current.text.is_empty() and "15 karakter" in app.fields.replacement.accessibility_description, "student password setup keeps the new password hint and masks secrets")
	app.fields.current.text = "Temporary!123456"
	app.fields.replacement.text = wide
	app.fields.confirmation.text = wide
	await app._submit_password()
	check("72 byte" in app.field_errors.replacement.text, "student password overflow explains the byte limit")
	dismiss_notices()
	app.show_class_code()
	check(app.fields.code.text.is_empty() and app.fields.code.placeholder_text.is_empty() and "6 na letra o numero" in app.fields.code.accessibility_description, "class code starts blank with persistent format guidance")
	app._sign_out()

func entry_matrix() -> void:
	for dimensions in [Vector2i(320,854), Vector2i(390,844), Vector2i(480,854), Vector2i(720,1280), Vector2i(320,500), Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		await process_frame
		var suffix := "-%s-%s" % [dimensions.x, dimensions.y]
		app.show_landing()
		await capture("entry-landing" + suffix)
		app.show_login(true)
		await capture("entry-student-login" + suffix)
		if dimensions.x in [390, 720]:
			await check_held_button(app.buttons[2], "sign-in" + suffix)
		await check_student_surface(suffix)
		check(app.buttons[1].text == "Kailangan ng tulong?" and app.buttons[2].text.begins_with("Pumasok"), "help precedes login action " + suffix)
		app.fields.identity.text = "maya.santos"
		app.fields.password.text = "fictional edit"
		app._set_busy(true)
		check(not app.fields.identity.editable and app.buttons[2].disabled, "pending request locks fields and actions " + suffix)
		check(not app.find_child("StudentBack", true, false).disabled, "pending request leaves exit available " + suffix)
		app.fields.identity.text_submitted.emit(app.fields.identity.text)
		check(app.busy and app.buttons[2].icon != null and not root.get_node("Notifications").has_modal(), "pending login ignores another submission " + suffix)
		await create_timer(0.3).timeout
		check(app.get_node("LoginProgress").visible and app.find_child("StatusContainer", true, false) == null and not app.buttons[2].has_node("MotionLoading"), "only viewport progress is visible " + suffix)
		await capture("entry-student-loading" + suffix)
		app._set_busy(false)
		check(app.buttons[2].text == "Pumasok" and app.buttons[2].icon == preload("res://assets/entry/role-arrow-v1.webp"), "restore student forward action " + suffix)
		app._show_help()
		var return_button: Button = app.buttons.back()
		check(return_button.icon == preload("res://assets/entry/back-arrow-v1.webp") and not return_button.has_meta("student_submit"), "help return has back direction and navigation semantics " + suffix)
		await capture("entry-student-help" + suffix)
		await check_student_surface(suffix)
		app._entry_back()
		check(app.screen == "student_login" and app.fields.identity.text == "maya.santos" and app.fields.password.text.is_empty(), "help returns username and clears password " + suffix)
		app.show_password_change()
		await capture("entry-student-password" + suffix)
		await check_student_surface(suffix)
		app.buttons[0].button_pressed = true
		check(not app.fields.current.secret and app.fields.replacement.secret and app.fields.confirmation.secret, "password eyes are independent " + suffix)
		app._invalid("confirmation", "Hindi magkatugma ang bagong password. Suriin muli.")
		await capture("entry-student-password-error" + suffix)
		check(focus_after_notice("confirmation") and has_field_error("confirmation") and not root.get_node("Notifications").has_modal(), "closing validation focuses the field without a duplicate banner " + suffix)
		app._show_help()
		app._entry_back()
		check(app.screen == "password_change" and app.fields.current.text.is_empty(), "password help returns to setup with cleared secrets " + suffix)
		app.show_class_code()
		app.fields.code.text = "BUKAS6"
		await capture("entry-student-code" + suffix)
		await check_student_surface(suffix)
		app._show_help()
		app._entry_back()
		check(app.screen == "class_code" and app.fields.code.text == "BUKAS6", "code help preserves draft " + suffix)
		app.show_class_confirmation({"id": "fixture", "name": "Baitang 6 · Napakahabang Pangalan ng Klase sa Paaralan"})
		await capture("entry-student-class-confirm" + suffix)
		if dimensions.x in [390, 720]:
			await check_held_button(app.buttons[1], "change-code" + suffix)
			await check_held_button(app.find_child("StudentBack",true,false), "exit" + suffix)
		await check_student_surface(suffix)
		app.show_login(false)
		await capture("entry-teacher-login" + suffix)
		app.teacher_flow = "signup"
		app.show_teacher_details()
		await capture("entry-teacher-details" + suffix)
		app.show_teacher_password(false)
		await capture("entry-teacher-password" + suffix)
		app.show_teacher_verify()
		await capture("entry-teacher-verify" + suffix)
		app.teacher_flow = "recovery"
		app.show_teacher_details()
		await capture("entry-teacher-recovery" + suffix)
		app.show_teacher_password(true)
		await capture("entry-teacher-reset" + suffix)
		for control in get_nodes_in_group("entry_targets"):
			if is_instance_valid(control) and control.is_inside_tree():
				check(control.size.y * control.get_global_transform_with_canvas().get_scale().y * root.get_stretch_transform().get_scale().y >= 43.9, "44px touch target " + suffix)
		check(app.content.size.x <= root.get_visible_rect().size.x, "form remains horizontally contained " + suffix)
		var scroller: ScrollContainer = app.find_child("PageScroll", true, false)
		var header: Control = app.get_node("EntryFrame").get_child(0)
		var header_y := header.global_position.y
		scroller.scroll_vertical = 100000
		await process_frame
		check(is_equal_approx(header_y, header.global_position.y), "illustrated header stays fixed while form scrolls " + suffix)
		var submit: Button = app.buttons[app.buttons.size() - 1]
		check(submit.get_global_rect().end.y <= scroller.get_global_rect().end.y + 1, "final form action is reachable by scrolling " + suffix)
		await capture("entry-scrolled-form" + suffix)

func check_student_surface(suffix: String) -> void:
	await process_frame
	var scale := root.get_stretch_transform().get_scale()
	for control in get_nodes_in_group("entry_targets"):
		if control.is_inside_tree():
			check(control.size.y * scale.y >= 43.9, "student 44px target " + app.screen + suffix)
	var scroller: ScrollContainer = app.find_child("PageScroll", true, false)
	check(scroller.get_h_scroll_bar().max_value <= scroller.size.x + 1, "student has no horizontal overflow " + app.screen + suffix)
	var header: Control = app.get_node("EntryFrame").get_child(0)
	var header_y := header.global_position.y
	scroller.scroll_vertical = 100000
	await process_frame
	check(is_equal_approx(header_y, header.global_position.y), "student header stays fixed " + app.screen + suffix)
	var final_action: Button = app.buttons.back()
	check(final_action.get_global_rect().end.y <= scroller.get_global_rect().end.y + 1, "student final action reachable " + app.screen + suffix)
	await capture("polish-" + app.screen + "-scrolled" + suffix)
	scroller.scroll_vertical = 0



# Notifications replaced the old inline/banner presentation. These helpers
# explicitly acknowledge notices before testing the next form interaction.
func dismiss_notices() -> void:
	var notices := root.get_node("Notifications")
	notices._present()
	notices.queue.clear()
	if not notices.active.is_empty():
		notices._close(true, notices.active.title == "Suriin ang iyong inilagay")

func has_field_error(id: String) -> bool:
	return not app.field_errors[id].text.is_empty()

func focus_after_notice(id: String) -> bool:
	dismiss_notices()
	return app.fields[id].has_focus()

func localized_notice() -> bool:
	var notices := root.get_node("Notifications")
	var spec: Dictionary = notices.queue.back() if not notices.queue.is_empty() else notices.active
	return not spec.is_empty() and spec.message != "Raw service error"
