extends RefCounted
## Password recovery for the signed-in teacher. The recovery credential is scoped to this flow.

const ROUTE := "teacher_password"
const UiIcon := preload("res://scripts/UiIcon.gd")
const RESEND_DELAY_MS := 60_000
enum Step { SEND, CODE, PASSWORD }

var w
var _step := Step.SEND
var _email := ""
var _credential := ""
var _resend_at := 0

func _init(workspace) -> void:
	w = workspace

func start() -> void:
	if w.busy or Backend.role != "teacher":
		return
	var email := Backend.teacher_sign_in_email()
	if email.is_empty():
		w.begin_request("Kinukuha ang email ng account…")
		var result := await Backend.load_teacher_sign_in_email()
		if not is_instance_valid(w) or not w.is_inside_tree():
			return
		w.end_request()
		if result.has("error"):
			w.notify(result.error.message, "error", "Hindi makuha ang email")
			return
		email = result.email
	clear()
	_email = email
	w.teacher_ui.open_route(ROUTE)

func clear() -> void:
	_step = Step.SEND
	_credential = ""
	_email = ""
	_scrub_inputs()

func _scrub_inputs() -> void:
	for id in ["teacher_reset_code", "teacher_reset_password", "teacher_reset_confirmation"]:
		var field: LineEdit = w.edit_fields.get(id)
		if is_instance_valid(field):
			field.clear()

func pause() -> void:
	if _step == Step.PASSWORD:
		_scrub_inputs()

func render() -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	w.body.add_child(page)
	if _email.is_empty():
		return
	match _step:
		Step.SEND:
			page.add_child(_copy("Magpapadala kami ng code sa email na ito."))
			_email_panel(page)
			_primary(page, "Magpadala ng code", _send_code, "TeacherSendResetCode")
		Step.CODE:
			page.add_child(w.shell.home_text("Kumpirmahin ang code", 22 if w.large_text else 20, Color("294936"), 600))
			page.add_child(_copy("Suriin ang email na ito."))
			_email_panel(page)
			var code := _field(page, "teacher_reset_code", "8-digit na code", LineEdit.KEYBOARD_TYPE_NUMBER)
			code.placeholder_text = "Ilagay ang code"
			code.max_length = 32
			code.text_submitted.connect(func(_value): _verify_code())
			_primary(page, "Kumpirmahin ang code", _verify_code, "TeacherVerifyResetCode")
			var resend: Button = w.button("Humiling ng bagong code", _send_code, true, page)
			resend.name = "TeacherResendResetCode"
			resend.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			w._style_teacher_home_utility(resend)
		Step.PASSWORD:
			var password := _field(page, "teacher_reset_password", "Bagong password", LineEdit.KEYBOARD_TYPE_PASSWORD)
			password.accessibility_description = Backend.NEW_PASSWORD_HINT
			page.add_child(_copy(Backend.NEW_PASSWORD_HINT))
			var confirmation := _field(page, "teacher_reset_confirmation", "Ulitin ang bagong password", LineEdit.KEYBOARD_TYPE_PASSWORD)
			confirmation.text_submitted.connect(func(_value): _save_password())
			_primary(page, "I-save ang password", _save_password, "TeacherSaveResetPassword")
	page.add_child(_copy("Mag-sign in muli pagkatapos palitan ang password."))

func _copy(value: String) -> Label:
	return w.shell.home_text(value, 17 if w.large_text else 15, Color("625842"))

func _email_panel(parent: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", w.shell.home_box(Color("e7efdc"), Color("aec797"), 12, 0, 10))
	parent.add_child(panel)
	panel.add_child(w.shell.home_text(_email, 18 if w.large_text else 16, Color("345637")))

func _field(parent: VBoxContainer, id: String, title: String, keyboard: LineEdit.VirtualKeyboardType) -> LineEdit:
	var control: LineEdit = w.field(id, title, "", false, parent, false)
	control.virtual_keyboard_type = keyboard
	control.secret = keyboard == LineEdit.KEYBOARD_TYPE_PASSWORD
	return control

func _primary(parent: VBoxContainer, title: String, action: Callable, name: String) -> void:
	var target: Button = w.button(title, action, false, parent)
	target.name = name
	w._style_teacher_home_primary(target)

func _active() -> bool:
	return is_instance_valid(w) and w.is_inside_tree() and w.route == ROUTE and not _email.is_empty()

func _show_step(step: Step) -> void:
	_step = step
	w._teacher_scroll.erase(w._teacher_view_key)
	w.render()

func _send_code() -> void:
	if not _active() or w.busy:
		return
	var remaining := _resend_at - Time.get_ticks_msec()
	if remaining > 0:
		w.notify("Maghintay ng %d segundo bago magpadala muli." % ceili(remaining / 1000.0))
		return
	w.begin_request("Ipinapadala ang code…")
	var result := await Backend.teacher_send_code(_email, true)
	if not _active():
		return
	w.end_request()
	if result.has("error"):
		w.notify(result.error.message, "error")
		return
	_resend_at = Time.get_ticks_msec() + RESEND_DELAY_MS
	_show_step(Step.CODE)

func _verify_code() -> void:
	if not _active() or w.busy:
		return
	var field: LineEdit = w.edit_fields.teacher_reset_code
	var code := Backend.normalize_teacher_code(field.text)
	if not Backend.teacher_code_valid(code):
		w.validation({"teacher_reset_code": "Ilagay ang 8-digit na code mula sa email."})
		return
	field.clear()
	w.begin_request("Sinusuri ang code…")
	var result := await Backend.verify_teacher_code(_email, code, true)
	if not _active():
		return
	w.end_request()
	if result.has("error"):
		var reason := str(result.error.get("code", ""))
		if reason in ["otp_expired", "otp_disabled", "validation_failed"]:
			w.validation({"teacher_reset_code": "Hindi wasto o paso na ang code. Humiling ng bagong code kung kailangan."})
		else:
			w.notify(result.error.message, "error")
		return
	_credential = result.credential
	_show_step(Step.PASSWORD)

func _save_password() -> void:
	if not _active() or w.busy:
		return
	var password: String = w.edit_fields.teacher_reset_password.text
	var errors := {}
	var password_error := Backend.new_password_error(password)
	if not password_error.is_empty():
		errors.teacher_reset_password = password_error
	if password.is_empty() or password != w.edit_fields.teacher_reset_confirmation.text:
		errors.teacher_reset_confirmation = "Hindi magkapareho ang dalawang password."
	if not errors.is_empty():
		w.validation(errors)
		return
	_scrub_inputs()
	w.begin_request("Sine-save ang bagong password…")
	var result := await Backend.reset_teacher_password(password, _credential)
	password = ""
	if not _active():
		return
	w.end_request()
	var reason := str(result.get("error", {}).get("code", ""))
	if not result.has("error") or reason == "reset_unconfirmed":
		clear()
		w.teacher_password_reset.emit(reason == "reset_unconfirmed")
	elif reason in ["bad_jwt", "session_expired", "session_invalid", "session_not_found"]:
		_credential = ""
		_show_step(Step.CODE)
		w.notify("Paso na ang pagpapatunay. Humiling ng bagong code.", "warning")
	else:
		w.notify(result.error.message, "error")
