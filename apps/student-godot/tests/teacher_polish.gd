extends SceneTree
## Native teacher design matrix and interaction checks; no backend required.
var app: Control
var checks := 0
var failures: Array[String] = []
var output := ""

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

func capture(name: String) -> void:
	await settle()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, "capture " + name)

func surface(name: String) -> void:
	await settle()
	# Presentation revisits text every 120 ms; catch delayed wrapping regressions.
	await create_timer(0.4).timeout
	await settle()
	var frame: Control = app.get_node("EntryFrame")
	var pixels := frame.size * frame.get_global_transform_with_canvas().get_scale() * root.get_stretch_transform().get_scale()
	var window := Vector2(DisplayServer.window_get_size())
	check(pixels.distance_to(window) < 1, "fills viewport " + name)
	var position := frame.get_global_transform_with_canvas().origin * root.get_stretch_transform().get_scale()
	check(position.length() < 1, "frame at viewport origin " + name)
	var header: Control = frame.get_child(0)
	check(absf(header.size.y - 220) < 0.1, "220px header " + name)
	var scroll: ScrollContainer = app.find_child("PageScroll",true,false)
	check(scroll.get_h_scroll_bar().max_value <= scroll.size.x + 1, "no horizontal overflow " + name)
	for target in get_nodes_in_group("entry_targets"):
		if target.is_inside_tree():
			var dimensions: Vector2 = target.size * target.get_global_transform_with_canvas().get_scale() * root.get_stretch_transform().get_scale()
			check(dimensions.y >= 43.9, "44px target " + name)
			if target.get_parent() is LineEdit:
				check(dimensions.x >= 43.9, "44px eye width " + name)
	if name.begins_with("registered-email"):
		check(root.get_node("Notifications").has_modal(), "duplicate signup opens an actionable modal " + name)
	else:
		check(scroll.scroll_vertical == 0, "navigation starts at top " + name)
	await capture(name)
	var header_y := header.global_position.y
	scroll.scroll_vertical = 100000
	await settle()
	check(is_equal_approx(header_y,header.global_position.y), "stationary header " + name)
	var action: Button = app.buttons.back()
	check(action.get_global_rect().end.y <= scroll.get_global_rect().end.y + 1, "last action reachable " + name)
	if scroll.scroll_vertical > 0:
		await capture(name + "-scrolled")
	scroll.scroll_vertical = 0

func run() -> void:
	output = ProjectSettings.globalize_path("res://").path_join("../../output/teacher-polish").simplify_path()
	DirAccess.make_dir_recursive_absolute(output)
	app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await teacher_behaviors()
	for dimensions in [Vector2i(320,854),Vector2i(390,844),Vector2i(480,854),Vector2i(720,1280),Vector2i(320,500),Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		await settle()
		var suffix := "-%s-%s" % [dimensions.x,dimensions.y]
		app.show_login(false)
		await surface("login" + suffix)
		check(app.buttons[1].text == "Nakalimutan ang password?" and app.buttons[2].text == "Mag-sign in", "recovery precedes login " + suffix)
		app.fields.password.text = "Fictional selection!2026"
		app.fields.password.select(2,8)
		app.buttons[0].button_pressed = true
		check(not app.fields.password.secret and app.fields.password.get_selected_text() == "ctiona", "visibility preserves selection " + suffix)
		app._set_busy(true)
		check(not app.fields.identity.editable and app.buttons[2].disabled and app.buttons[2].text == "Mag-sign in", "pending locks edits and preserves action label " + suffix)
		check(not app.find_child("TeacherBack",true,false).disabled, "back remains available while pending " + suffix)
		app.fields.identity.text_submitted.emit(app.fields.identity.text)
		app.buttons[2].pressed.emit()
		check(app.busy and not root.get_node("Notifications").has_modal() and app.buttons[2].icon != null, "repeat submit stays pending with the original arrow " + suffix)
		await create_timer(0.3).timeout
		check(app.get_node("LoginProgress").visible and app.find_child("StatusContainer", true, false) == null, "delayed login shows viewport progress " + suffix)
		app._set_busy(false)
		var submit: Button = app.buttons[2]
		check(submit.icon != null and submit.icon_alignment == HORIZONTAL_ALIGNMENT_RIGHT, "idle forward arrow restored at trailing edge " + suffix)
		submit.text = "Kumpirmahin ang iyong email upang makapagpatuloy sa susunod na hakbang"
		await settle()
		var label_room := submit.size.x - submit.get_theme_stylebox("normal").get_minimum_size().x - submit.get_theme_constant("icon_max_width") - submit.get_theme_constant("h_separation")
		var text_height := submit.get_theme_font("font").get_multiline_string_size(submit.text, HORIZONTAL_ALIGNMENT_CENTER, label_room, submit.get_theme_font_size("font_size")).y
		check(text_height <= submit.size.y and submit.size.x <= app.content.size.x, "long action wraps inside the form beside arrow " + suffix)
		app._start_teacher("signup")
		await surface("details" + suffix)
		app.fields.name.text = "Mika Santos"
		app.fields.email.text = "guro.demo@example.test"
		await app._teacher_details_next()
		await surface("password" + suffix)
		app.fields.replacement.text = "FictionalSignup!2026"
		app.buttons[0].button_pressed = true
		check(not app.fields.replacement.secret and app.fields.confirmation.secret, "signup eyes independent " + suffix)
		dismiss_notices()
		app._entry_back()
		check(app.screen == "teacher_details" and app.fields.name.text == "Mika Santos" and app.fields.email.text == "guro.demo@example.test", "back preserves details " + suffix)
		await app._teacher_details_next()
		check(app.fields.replacement.text.is_empty(), "back clears password per existing contract " + suffix)
		app.show_teacher_verify()
		await surface("verify" + suffix)
		await verification_layout(suffix)
		app.draft.email = "napakahabang.email.address.para.sa.guro.at.paaralan@example.test"
		app.show_teacher_verify()
		await surface("verify-long" + suffix)
		await verification_layout("long" + suffix)
		app.resend_at = Time.get_ticks_msec() + 60000
		await settle()
		check(app.resend_button.disabled and "60 segundo" in app.resend_button.text, "60 second resend cooldown " + suffix)
		app.fields.verification.text = "wrong"
		await app._teacher_verify()
		await settle()
		check(has_field_error("verification") and focus_after_notice("verification"), "invalid code uses a modal and restores field focus " + suffix)
		await capture("verify-error" + suffix)
		app.find_child("ChangeVerificationEmail",true,false).pressed.emit()
		check(app.screen == "teacher_details" and app.fields.email.text == app.draft.email, "change email preserves address " + suffix)
		app.show_teacher_registered_email()
		await surface("registered-email" + suffix)
		check(has_field_error("email") and not app.fields.has("verification"), "registered email error has no OTP field " + suffix)
		var notices := root.get_node("Notifications")
		notices.current.get_ok_button().pressed.emit()
		check(app.screen == "teacher_login", "duplicate-email sign-in opens login " + suffix)
		app.show_teacher_registered_email()
		await settle()
		notices.current.get_cancel_button().pressed.emit()
		check(app.screen == "teacher_details" and app.teacher_flow == "recovery", "duplicate-email alternate opens recovery " + suffix)
		await surface("recovery" + suffix)
		app.show_teacher_password(true)
		await surface("reset" + suffix)
		app.teacher_flow = "signup"
		app.draft.name = "Napakahabang pangalan ng guro na patuloy na gagabay sa buong klase"
		app.draft.email = "napakahabang.email.address.para.sa.guro.at.paaralan@example.test"
		app.show_teacher_password(false)
		await surface("password-long" + suffix)
		app.resend_at = 0
	# Exercise the real layout calculation with a representative keyboard inset.
	DisplayServer.window_set_size(Vector2i(390,844))
	await settle()
	app.show_teacher_password(false)
	await settle()
	app.fields.confirmation.grab_focus()
	root.get_node("KeyboardLayout")._set_test_height(300)
	await settle()
	var teacher_scale: float = app.get_node("EntryFrame").scale.y * root.get_stretch_transform().get_scale().y
	check(absf(app.get_node("EntryFrame").size.y * teacher_scale - 544) < 1, "keyboard shortens the form frame")
	var scroll: ScrollContainer = app.find_child("PageScroll",true,false)
	check(app.fields.confirmation.get_global_rect().end.y <= scroll.get_global_rect().end.y + 1, "keyboard reveals focused confirmation")
	await capture("password-keyboard-inset")
	app._set_busy(true)
	await capture("password-pending")
	app._set_busy(false)
	root.get_node("KeyboardLayout")._set_test_height(0)
	await settle()
	check(absf(app.get_node("EntryFrame").size.y * teacher_scale - 844) < 1, "keyboard dismissal restores full viewport")
	app.show_teacher_verify()
	await settle()
	app.fields.verification.grab_focus()
	root.get_node("KeyboardLayout")._set_test_height(300)
	await create_timer(0.4).timeout
	await settle()
	scroll = app.find_child("PageScroll",true,false)
	check(app.fields.verification.get_global_rect().end.y <= scroll.get_global_rect().end.y + 1, "keyboard reveals verification field")
	await capture("verify-keyboard-inset")
	root.get_node("KeyboardLayout")._set_test_height(-1)
	app.show_login(false)
	await settle()
	app.fields.identity.text = "teacher@example.test"
	app._status("Hindi makakonekta. Suriin ang internet at subukan muli. Nananatili rito ang iyong inilagay.")
	await settle()
	check(root.get_node("Notifications").has_modal() and app.fields.identity.text == "teacher@example.test", "service error preserves entered identity")
	await capture("login-service-error")
	var report := JSON.stringify({"checks":checks,"failures":failures,"backend_required":false})
	var file := FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	file.store_string(report)
	print(report)
	quit(0 if failures.is_empty() else 1)

func verification_layout(suffix: String) -> void:
	var row: Control = app.find_child("VerificationEmailActions",true,false)
	var edit: Button = app.find_child("ChangeVerificationEmail",true,false)
	var width := edit.get_theme_font("font").get_string_size(edit.text, HORIZONTAL_ALIGNMENT_LEFT, -1, edit.get_theme_font_size("font_size")).x
	check(edit.size.x >= width and edit.size.y >= 44, "email link readable target " + suffix)
	check(row.size.y <= 90, "email action row stays compact " + suffix)
	check(edit.get_global_rect().end.x <= app.content.get_global_rect().end.x + 1, "email link contained " + suffix)
	var before := row.size
	await create_timer(0.4).timeout
	await settle()
	check(row.size.is_equal_approx(before), "email action row stable after readability updates " + suffix)
	var pane: Transform2D = app.content.get_global_transform().affine_inverse()
	var field_rect: Rect2 = pane * app.fields.verification.get_global_rect()
	var row_rect: Rect2 = pane * row.get_global_rect()
	check(field_rect.position.y - row_rect.end.y < 60, "code stays grouped with email actions " + suffix)

func key_event(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	root.push_input(event, true)
	await process_frame

func pointer_event(target: Control, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = target.get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	root.push_input(event, true)
	await process_frame

func teacher_behaviors() -> void:
	DisplayServer.window_set_size(Vector2i(390,844))
	await settle()
	app.draft.email = ""
	app.show_login(false)
	await settle()
	app.fields.identity.grab_focus()
	await key_event(KEY_ENTER,true)
	await key_event(KEY_ENTER,false)
	check(has_field_error("identity") and has_field_error("password") and focus_after_notice("identity"), "Enter on login email marks both errors and focuses email")
	app.fields.identity.text = "  Teacher@example.test  "
	app.fields.identity.text_changed.emit(app.fields.identity.text)
	app.fields.password.grab_focus()
	check(app.fields.identity.text == "Teacher@example.test" and not has_field_error("identity") and has_field_error("password"), "email blur trims and editing clears only corrected error")
	app.fields.password.text = "FictionalSelection!2026"
	app.fields.password.select(2,8)
	var eye: Button = app.buttons[0]
	await pointer_event(eye,true)
	await pointer_event(eye,false)
	check(not app.fields.password.secret and app.fields.password.text == "FictionalSelection!2026" and app.fields.password.get_selected_text() == "ctiona", "actual eye click preserves value and selection")
	check(focus_after_notice("password"), "pointer eye returns focus to editing password")
	check(eye.get_theme_stylebox("normal") == eye.get_theme_stylebox("hover"), "eye hover stays stationary")
	var signup: Button = app.buttons.back()
	await key_event(KEY_TAB,true)
	await key_event(KEY_TAB,false)
	signup.grab_focus()
	check(signup.get_theme_stylebox("normal").expand_margin_top == 2, "keyboard focus lifts signup by two pixels")
	await key_event(KEY_SPACE,true)
	check(signup.is_pressed() and signup.get_theme_stylebox("pressed").expand_margin_top == -2, "keyboard hold depresses signup")
	await capture("behavior-signup-held")
	await key_event(KEY_SPACE,false)
	check(app.screen == "teacher_details", "keyboard release activates signup once")
	app.fields.email.text = ""
	app.fields.name.grab_focus()
	await key_event(KEY_ENTER,true)
	await key_event(KEY_ENTER,false)
	check(has_field_error("name") and has_field_error("email") and focus_after_notice("name"), "Enter on name validates both details in form order")
	app.fields.name.text = "  Mika Santos  "
	app.fields.email.text = "  mika@example.test  "
	await key_event(KEY_ENTER,true)
	await key_event(KEY_ENTER,false)
	check(app.screen == "signup_password" and app.draft.name == "Mika Santos" and app.draft.email == "mika@example.test", "Enter advances details once with trimmed values")
	app.fields.replacement.grab_focus()
	await key_event(KEY_ENTER,true)
	await key_event(KEY_ENTER,false)
	check(has_field_error("replacement") and has_field_error("confirmation") and focus_after_notice("replacement"), "Enter on password marks both errors and focuses password")
	app.fields.replacement.text = "  FictionalPassword!2026  "
	app.fields.confirmation.text = "different"
	await app._teacher_password_next()
	check(not has_field_error("replacement") and has_field_error("confirmation") and focus_after_notice("confirmation"), "mismatch focuses confirmation without trimming password")
	check(app.fields.replacement.text.begins_with("  "), "password whitespace is preserved")
	var back: Button = app.find_child("TeacherBack",true,false)
	check(back.get_theme_stylebox("normal") == back.get_theme_stylebox("hover") and back.get_theme_stylebox("pressed").expand_margin_top == -2, "back has stationary hover and downward press feedback")
	ProjectSettings.set_setting("accessibility/reduced_motion",true)
	back.grab_focus()
	await key_event(KEY_TAB,true)
	await key_event(KEY_TAB,false)
	back.grab_focus()
	check(back.get_theme_stylebox("normal").expand_margin_top == 0 and back.get_theme_stylebox("pressed").expand_margin_top == 0, "reduced motion removes movement but retains press shadow feedback")
	ProjectSettings.set_setting("accessibility/reduced_motion",false)
	app.show_teacher_verify()
	await settle()
	app.fields.verification.text = "12 34-56 78"
	app.fields.verification.text_changed.emit(app.fields.verification.text)
	check(app.fields.verification.text == "12345678", "pasted verification separators normalize immediately")
	check(app._teacher_normalize_code("12\t34-56\n78") == "12345678", "verification whitespace normalization is consistent")
	check(not app._teacher_email_valid("two@@example.test") and not app._teacher_email_valid("name @example.test"), "malformed email stays local")
	app.resend_at = Time.get_ticks_msec() - 1
	await settle()
	check(not app.resend_button.disabled and app.resend_button.text == "Humiling ng bagong code", "resend re-enables when timer expires")
	var backend := root.get_node("Backend")
	for duplicate in [{"identities": []}, {"user": {"identities": []}, "session": null}]:
		check(backend._teacher_signup_result(duplicate).get("error", {}).get("code") == "user_already_exists", "raw and wrapped obfuscated duplicate signup are rejected")
	var new_user := {"identities": [{"provider": "email"}]}
	check(backend._teacher_signup_result(new_user) == new_user, "new unconfirmed email identity is allowed to continue")
	check(not backend._teacher_signup_result({}).has("error"), "missing identity information is not misclassified as a registered account")
	var provider_error := {"error": {"code": "user_already_exists", "message": "User already registered"}}
	check(backend._teacher_signup_result(provider_error) == provider_error, "explicit duplicate provider error is preserved")
	var previous_url: String = backend.base_url
	backend.base_url = ""
	app.fields.verification.text = "12345678"
	var previous_cooldown: int = app.resend_at
	await app._teacher_send()
	check(app.screen == "teacher_verify" and app.fields.verification.text == "12345678" and app.resend_at == previous_cooldown, "failed resend preserves code, screen and cooldown")
	check(root.get_node("Notifications").has_modal() and not app.busy, "failed resend shows an error and allows retry")
	app.teacher_flow = "recovery"
	app.show_teacher_details()
	app.draft.email = "mika@example.test"
	await app._teacher_send()
	check(app.screen == "teacher_details" and root.get_node("Notifications").has_modal(), "failed recovery send does not advance")
	app.teacher_flow = "signup"
	app.show_teacher_password(false)
	app.fields.replacement.text = "FictionalSignup!2026"
	app.fields.confirmation.text = "FictionalSignup!2026"
	await app._teacher_password_next()
	check(app.screen == "signup_password" and root.get_node("Notifications").has_modal(), "failed signup does not imply email sent")
	backend.base_url = previous_url
	app.show_teacher_verify()
	for error_code in ["email_address_not_authorized", "over_email_send_rate_limit", "email_send_failed", "unexpected_failure", "network", "unconfirmed", "otp_expired"]:
		var response := {"error": {"code": error_code, "message": "Raw service error"}}
		check(app._error(response) and localized_notice() and response.error.code == error_code, "localized auth error preserves code: " + error_code)
	var help: Control = app.find_child("VerificationHelp",true,false)
	check(not help.visible, "verification help starts collapsed")
	app.find_child("VerificationHelpToggle",true,false).pressed.emit()
	check(help.visible and app.find_child("VerificationSignIn",true,false).is_visible_in_tree(), "verification help reveals existing-account alternatives")
	app.resend_at = Time.get_ticks_msec() + 60000
	await settle()
	check(app.resend_button.text.begins_with("Humiling muli sa"), "countdown describes retry availability rather than delivery")
	dismiss_notices()
	app.find_child("VerificationSignIn",true,false).pressed.emit()
	check(app.screen == "teacher_login" and app.fields.password.text.is_empty(), "leaving verification returns safely with cleared password")
	check(app.fields.identity.text == "mika@example.test", "verification sign-in shortcut preserves email")
	app.teacher_flow = "signup"
	app.show_teacher_verify()
	app.fields.verification.text = "12345678"
	app.find_child("VerificationRecovery",true,false).pressed.emit()
	check(app.screen == "teacher_details" and app.teacher_flow == "recovery" and app.fields.email.text == "mika@example.test", "recovery shortcut preserves email without sending automatically")
	check(not app.fields.has("verification") and app.resend_at == 0 and backend.token.is_empty(), "recovery clears entered code and does not authenticate or inherit signup cooldown")
	app.teacher_flow = "signup"
	app.show_login(false)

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
