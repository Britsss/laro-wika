extends Control
const UiIcon := preload("res://scripts/UiIcon.gd")
const Progress := preload("res://scripts/WorkspaceProgress.gd")
const StudentEntryButton := preload("res://scripts/StudentEntryButton.gd")
## Native account entry. Ready accounts enter the separate learning workspace.
const PURPLE := Color("6741a5")
const GREEN := Color("39734b")
const INK := Color("3f3547")
const MUTED := Color("746b79")
const PAPER := Color("fffaf0")
const PASSWORD_MIN_HINT := "Gumamit ng %d karakter o higit pa." % Backend.NEW_PASSWORD_MIN_CHARACTERS

var screen := "landing"
var fields: Dictionary = {}
var content: VBoxContainer
var busy := false
var buttons: Array[Button] = []
var student_role := true
var _layout_generation := 0
var teacher_flow := "signup"
var _pending_signup_password := ""
var _pending_student_password := ""
var draft := {"name": "", "email": "", "identity": "", "code": ""}
var preview_class: Dictionary = {}
var resend_at := 0
var help_from := "student_login"
var field_errors: Dictionary = {}
var resend_button: Button
var teacher_typeface: FontFile
var workspace: Control
var _motion_screen := ""

func _teacher_entry() -> bool:
	return not student_role and screen not in ["landing", "restoring"]

func _student_entry() -> bool:
	return student_role and screen in ["student_login", "help", "password_change", "class_code", "class_confirm"]

func _ready() -> void:
	Backend.expired.connect(_on_expired)
	KeyboardLayout.changed.connect(_keyboard_layout)
	if Backend.session_storage_available():
		_restore_on_start.call_deferred(_layout_generation)
	else:
		show_landing()

func _restore_on_start(generation: int) -> void:
	if generation == _layout_generation:
		_restore_account()

func _restore_account() -> void:
	if busy or not Backend.session_storage_available():
		return
	screen = "restoring"
	_base("", "")
	content.add_child(Progress.status_panel("Sinusuri ang iyong session…", PURPLE, 1.8))
	busy = true
	var generation := _layout_generation
	var response := await Backend.restore_session()
	if generation != _layout_generation:
		return
	if response.has("error"):
		if Backend.refresh_token.is_empty():
			show_landing()
			return
		screen = "restoring"
		_base("Buksan ang iyong account", "Piliin kung paano magpapatuloy.")
		_landing_gap(26)
		UiIcon.button(_button("Subukan muli", _restore_account), UiIcon.RETRY)
		_landing_gap(18)
		_button("Mag-sign out", _sign_out, true)
		Notifications.show_message(self, "warning", "Hindi makakonekta", "Kailangan ng internet para buksan ang iyong account.", {"cue":"connection", "action_text":"Subukan muli", "action":_restore_account, "cancel_text":"Mag-sign out", "cancel":_sign_out})
	elif response.get("restored", false):
		student_role = Backend.role != "teacher"
		if student_role:
			_student_destination()
		else:
			await show_teacher_home()
	else:
		show_landing()

func _process(_delta: float) -> void:
	if screen == "teacher_verify" and is_instance_valid(resend_button):
		var seconds := maxi(0, ceili((resend_at - Time.get_ticks_msec()) / 1000.0))
		resend_button.text = "Humiling muli sa %s segundo" % seconds if seconds > 0 else "Humiling ng bagong code"
		resend_button.disabled = busy or seconds > 0

func _box(color: Color, radius := 24, border := Color("e2d6c5")) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(2)
	style.shadow_color = border.darkened(0.12)
	style.shadow_size = 1
	style.shadow_offset = Vector2(0, 4)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	return style

func _base(title: String, subtitle: String, keyboard_title := "", keep_keyboard_subtitle := false) -> void:
	GameAudio.set_context("entry", self)
	_layout_generation += 1
	busy = false
	fields.clear()
	field_errors.clear()
	buttons.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	theme = preload("res://assets/EntryTheme.tres")
	if _teacher_entry():
		if teacher_typeface == null:
			teacher_typeface = preload("res://assets/Fredoka.ttf").duplicate()
			teacher_typeface.oversampling = 2.0
		theme = theme.duplicate()
		theme.default_font = _font(500)
	var background := ColorRect.new()
	var welcome := screen in ["landing", "restoring"]
	background.color = Progress.PAPER if welcome else Color("fff9eb")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var frame = preload("res://scenes/EntryFrame.tscn").instantiate()
	add_child(frame)
	var student_exit := _student_entry() and screen in ["password_change", "class_code", "class_confirm"]
	frame.build(not student_role, welcome, _entry_back, screen == "help", student_exit, screen == "restoring")
	content = frame.content
	if _motion_screen != screen:
		_motion_screen = screen
		Motion.deferred_reveal.call_deferred(content.get_instance_id())
	if _teacher_entry() and screen != "teacher_login":
		frame.find_child("TeacherBack", true, false).text = "Bumalik"
	var heading := _label(title, 46, INK)
	var description := _label(subtitle, 26, MUTED)
	if _student_entry():
		heading.add_theme_color_override("font_color", Color("443255"))
		heading.add_theme_font_size_override("font_size", 50)
		description.add_theme_color_override("font_color", Color("75624f"))
		description.add_theme_font_override("font", _font(400))
		description.add_theme_constant_override("line_spacing", 5)
		if screen in ["password_change", "class_code"]:
			content.add_child(_label("IHANDA ANG IYONG ACCOUNT" if screen == "password_change" else "ISANG HAKBANG PA", 21, Color("694094")))
			_landing_gap(17)
	if welcome:
		heading.add_theme_color_override("font_color", Color("452962"))
		heading.add_theme_font_size_override("font_size", 42)
		heading.set_meta("landing_font", Vector2(42, 20))
		description.add_theme_color_override("font_color", Color("796749"))
		description.add_theme_font_override("font", _font(400))
		description.add_theme_font_size_override("font_size", 26)
		description.set_meta("landing_font", Vector2(26, 13))
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _teacher_entry():
		heading.add_theme_font_size_override("font_size", 27 if DisplayServer.window_get_size().x <= 390 else 29)
		heading.add_theme_color_override("font_color", Color("443255"))
		description.add_theme_font_size_override("font_size", 15)
		description.add_theme_color_override("font_color", Color("70664f"))
		description.add_theme_font_override("font", _font(400))
		description.add_theme_constant_override("line_spacing", 3)
	if not title.is_empty():
		content.add_child(heading)
		frame.title_label = heading
	else:
		heading.free()
	if _teacher_entry():
		_landing_gap(8)
	if _student_entry():
		_landing_gap(14)
	if not subtitle.is_empty():
		if welcome:
			_landing_gap(12)
		content.add_child(description)
	else:
		description.free()
	if _student_entry():
		_landing_gap(38)
	if _teacher_entry():
		_landing_gap(23)
	if not keyboard_title.is_empty():
		var intro := content.get_children()
		intro.erase(heading)
		if keep_keyboard_subtitle:
			intro.erase(description)
		frame.hide_while_typing(intro)
	if Backend.fixture_mode and screen != "landing":
		content.add_child(_label("LOCAL FIXTURE · FICTIONAL ACCOUNTS", 10 if _teacher_entry() else 18, PURPLE))
		if _student_entry():
			_landing_gap(14)
	frame.configure_keyboard_header(title if keyboard_title.is_empty() else keyboard_title, _entry_back, _teacher_entry(), not keyboard_title.is_empty())
	_keyboard_layout()
	call_deferred("_fit_content")

func _fit_content() -> void:
	if _teacher_entry():
		return
	if is_instance_valid(content):
		if screen in ["landing", "restoring"]:
			var pixel_scale := maxf(get_viewport().get_stretch_transform().get_scale().x, 0.01)
			for label in content.find_children("*", "Label", true, false):
				if label.has_meta("landing_font"):
					var sizing: Vector2 = label.get_meta("landing_font")
					label.add_theme_font_size_override("font_size", maxi(roundi(sizing.x), ceili(sizing.y / pixel_scale)))
		if not _student_entry():
			content.custom_minimum_size.x = minf(648, get_viewport_rect().size.x - 72)
		var target := maxf(0 if _student_entry() else 100, 44.0 * get_viewport_rect().size.x / maxf(DisplayServer.window_get_size().x, 1))
		for control in get_tree().get_nodes_in_group("entry_targets"):
			control.custom_minimum_size.y = maxf(control.custom_minimum_size.y, target)
			if _student_entry() and control is LineEdit and control.get_child_count() > 0:
				control.custom_minimum_size.y = maxf(94, target + 16)
			if _student_entry() and control is Button and control.get_parent() is LineEdit:
				control.custom_minimum_size.x = maxf(77, target)
				# Keep the password eye inset consistent across student entry screens.
				var pixel_scale := maxf(get_viewport().get_stretch_transform().get_scale().x, 0.01)
				var inset := 4.0 * maxf(720.0 / 414.0, 1.0 / pixel_scale)
				control.offset_left = -control.custom_minimum_size.x - inset
				control.offset_right = -inset

func _keyboard_layout() -> void:
	_fit_content()
	var progress := get_node_or_null("LoginProgress")
	if progress == null:
		progress = get_node_or_null("EntryProgress")
	if progress:
		progress.refresh_layout()
	var frame := get_node_or_null("EntryFrame") as Control
	if not frame:
		return
	if _teacher_entry():
		preload("res://scripts/TeacherLayout.gd").apply(frame)
	else:
		var area := KeyboardLayout.area_in(get_viewport(), _student_entry())
		var viewport := get_viewport_rect()
		frame.offset_left = area.position.x - viewport.position.x
		frame.offset_top = area.position.y - viewport.position.y
		frame.offset_right = area.end.x - viewport.end.x
		frame.offset_bottom = area.end.y - viewport.end.y
	frame.layout_keyboard(_teacher_entry())

func _reveal_entry_control(control: Control) -> void:
	var scroll := find_child("PageScroll", true, false) as ScrollContainer
	KeyboardLayout.reveal_control(scroll, control)

func _label(text: String, font_size := 24, color := INK) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", _font(500 if font_size < 30 else 600))
	return label

func _font(weight: int) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = teacher_typeface if _teacher_entry() and teacher_typeface != null else preload("res://assets/Fredoka.ttf")
	font.variation_opentype = {"wght": weight}
	font.variation_embolden = (0.5 if weight < 550 else 1.0) if _teacher_entry() else (0.5 if weight < 550 else 1.2)
	return font

func _button(text: String, action: Callable, secondary := false) -> Button:
	if _teacher_entry():
		return _teacher_button(text, action, secondary)
	var button := Button.new()
	button.text = text
	if not secondary:
		button.add_to_group("keyboard_primary")
	button.custom_minimum_size.y = 100
	button.add_to_group("entry_targets")
	button.add_theme_font_override("font", _font(550))
	button.add_theme_font_size_override("font_size", 27)
	var color := PURPLE if student_role else GREEN
	button.add_theme_stylebox_override("normal", _box(PAPER if secondary else color, 20, Color("cdbfdb") if secondary else color.darkened(0.13)))
	button.add_theme_stylebox_override("hover", button.get_theme_stylebox("normal"))
	button.add_theme_stylebox_override("pressed", _box(Color("eee5d4") if secondary else color.darkened(0.1), 20, color))
	button.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), 20, Color("d49e36")))
	button.add_theme_color_override("font_color", color if secondary else PAPER)
	button.add_theme_color_override("font_hover_color", color if secondary else PAPER)
	button.add_theme_color_override("font_pressed_color", color if secondary else PAPER)
	GameAudio.tag_button(button)
	button.pressed.connect(action)
	buttons.append(button)
	content.add_child(button)
	return button

func _student_action(text: String, action: Callable, icon: Texture2D = null) -> Button:
	var submit := icon == StudentEntryButton.FORWARD
	_landing_gap(18)
	var button := _button(text, action, not submit)
	button.custom_minimum_size.y = 94
	button.add_theme_font_override("font", _font(600))
	button.add_theme_font_size_override("font_size", 30)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	StudentEntryButton.style(button, submit)
	button.icon = icon
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 42)
	button.add_theme_constant_override("h_separation", 16)
	if submit:
		button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		button.set_meta("student_submit", true)
	return button

func _student_input_style(border := Color("c9bda9"), transparent := false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT if transparent else Color("fffef9")
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(23)
	style.content_margin_left = 23
	style.content_margin_right = 23
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	return style

func _student_link(text: String, action: Callable) -> Button:
	_landing_gap(18)
	var link := _button(text, action, true)
	link.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	link.add_theme_font_size_override("font_size", 24)
	link.custom_minimum_size.y = 77
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		link.add_theme_color_override(state, Color("673899"))
	link.add_theme_stylebox_override("focus", _student_input_style(Color("7441b8"), true))
	for state in ["normal", "hover", "pressed", "disabled"]:
		link.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	link.draw.connect(func():
		var width := link.get_theme_font("font").get_string_size(link.text, HORIZONTAL_ALIGNMENT_LEFT, -1, link.get_theme_font_size("font_size")).x
		var y := link.size.y / 2 + 16
		link.draw_line(Vector2(link.size.x - width, y), Vector2(link.size.x, y), Color("b8a0c9"), 1.5, true))
	return link

func _field(id: String, title: String, secret := false) -> LineEdit:
	if _teacher_entry():
		return _teacher_field(id, title, secret)
	var label := _label(title, 24)
	content.add_child(label)
	if _student_entry():
		_landing_gap(12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var input := LineEdit.new()
	input.set_meta("keyboard_label", label)
	Presentation.style_caret(input, not student_role)
	input.name = id
	input.accessibility_name = title
	input.secret = secret
	input.max_length = 128 if secret else 254
	input.custom_minimum_size = Vector2(0, 100)
	input.add_to_group("entry_targets")
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 26)
	input.add_theme_stylebox_override("normal", _box(Color("fffdf8"), 18))
	input.add_theme_stylebox_override("focus", _box(Color("fffdf8"), 18, PURPLE if student_role else GREEN))
	input.add_theme_color_override("font_color", INK)
	input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD if secret else LineEdit.KEYBOARD_TYPE_DEFAULT
	row.add_child(input)
	if _student_entry():
		input.add_theme_font_override("font", _font(400))
		input.custom_minimum_size.y = 94
		input.add_theme_font_size_override("font_size", 28)
		input.add_theme_stylebox_override("normal", _student_input_style())
		input.add_theme_stylebox_override("focus", _student_input_style(Color("7441b8")))
		input.add_theme_stylebox_override("read_only", _student_input_style(Color("d8cedf")))
	if secret:
		var toggle := Button.new()
		toggle.icon = load("res://assets/entry/eye-show-v1.webp" if student_role else "res://assets/entry/password-eye-show-v1.webp")
		toggle.expand_icon = true
		toggle.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toggle.add_theme_constant_override("icon_max_width", 42)
		toggle.custom_minimum_size = Vector2(100, 100)
		toggle.add_to_group("entry_targets")
		toggle.add_theme_font_size_override("font_size", 22)
		var eye_style := _box(PAPER, 18, Color("cdbfdb"))
		eye_style.set_content_margin_all(8)
		toggle.add_theme_stylebox_override("normal", eye_style)
		toggle.add_theme_stylebox_override("hover", eye_style)
		toggle.add_theme_stylebox_override("pressed", eye_style)
		toggle.add_theme_color_override("font_color", INK)
		toggle.add_theme_color_override("font_hover_color", INK)
		toggle.add_theme_color_override("font_pressed_color", INK)
		_bind_password_eye(toggle, input, title, preload("res://assets/entry/eye-show-v1.webp"), preload("res://assets/entry/eye-hide-v1.webp"))
		input.add_child(toggle)
		toggle.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		toggle.offset_left = -100
		var input_style := _box(Color("fffdf8"), 18)
		input_style.content_margin_right = 108
		input.add_theme_stylebox_override("normal", input_style)
		var input_focus := input_style.duplicate() as StyleBoxFlat
		input_focus.border_color = PURPLE if student_role else GREEN
		input.add_theme_stylebox_override("focus", input_focus)
		if _student_entry():
			toggle.custom_minimum_size = Vector2(77,77)
			toggle.offset_top = 8
			toggle.offset_bottom = -8
			for state in ["normal", "hover", "disabled"]:
				var eye_idle := StyleBoxEmpty.new()
				eye_idle.set_content_margin_all(8)
				toggle.add_theme_stylebox_override(state, eye_idle)
			# Keep identical icon space when the button is toggled or hovered.
			for state in ["pressed", "hover_pressed"]:
				var eye_hover := _student_input_style(Color.TRANSPARENT)
				eye_hover.bg_color = Color("f1e9fa")
				eye_hover.set_content_margin_all(8)
				toggle.add_theme_stylebox_override(state, eye_hover)
			var eye_focus := _student_input_style(Color("7441b8"), true)
			eye_focus.set_content_margin_all(8)
			toggle.add_theme_stylebox_override("focus", eye_focus)
			toggle.add_theme_constant_override("icon_max_width", 49)
			var normal := _student_input_style()
			normal.content_margin_right = 112
			input.add_theme_stylebox_override("normal", normal)
			var focused := normal.duplicate() as StyleBoxFlat
			focused.border_color = Color("7441b8")
			input.add_theme_stylebox_override("focus", focused)
		buttons.append(toggle)
	content.add_child(row)
	var error_label := _label("", 23, Color("a13736"))
	error_label.visible = false
	content.add_child(error_label)
	field_errors[id] = error_label
	input.text_changed.connect(func(_value):
		error_label.visible = false
		error_label.text = "")
	if _student_entry():
		input.text_changed.connect(func(_value):
			for state in ["normal", "focus"]:
				var clean := input.get_theme_stylebox(state).duplicate() as StyleBoxFlat
				clean.border_color = Color("7441b8") if state == "focus" else Color("c9bda9")
				clean.bg_color = Color("fffef9")
				input.add_theme_stylebox_override(state, clean))
		_landing_gap(31 if not secret or screen != "student_login" else 0)
	fields[id] = input
	return input

func _invalid(id: String, message: String, notify := true) -> void:
	if field_errors.has(id):
		field_errors[id].text = message
		field_errors[id].visible = false
	if fields.has(id):
		for state in ["normal", "focus"]:
			var invalid_style := fields[id].get_theme_stylebox(state).duplicate() as StyleBoxFlat
			invalid_style.border_color = Color("b44035")
			invalid_style.bg_color = Color("fff8f3")
			fields[id].add_theme_stylebox_override(state, invalid_style)
	if notify:
		_validation_modal({id: message})

func _validation_modal(errors: Dictionary) -> void:
	var messages: Array[String] = []
	for id in errors:
		messages.append(str(errors[id]))
	var first: String = str(errors.keys()[0])
	var generation := _layout_generation
	var restore_focus := func():
		if generation == _layout_generation and fields.has(first):
			fields[first].grab_focus()
			_reveal_entry_control(fields[first])
	Notifications.show_message(self, "error", "Suriin ang iyong inilagay", "\n\n".join(messages), {"action_text":"Ayusin ang detalye", "action":restore_focus, "dismiss":restore_focus})

func _reveal_field_error(id: String) -> void:
	if fields.has(id) and field_errors.has(id) and field_errors[id].visible:
		var scroll := find_child("PageScroll", true, false) as ScrollContainer
		if scroll:
			_reveal_entry_control(field_errors[id])

func _student_validate(errors: Dictionary) -> bool:
	for id in field_errors:
		field_errors[id].visible = false
		field_errors[id].text = ""
	if errors.is_empty():
		return true
	# Mark every invalid field, then focus the first one in form order.
	for id in errors:
		_invalid(id, errors[id], false)
	_validation_modal(errors)
	return false

func _notice(text: String) -> void:
	Notifications.show_message(self, "information", "Paalala", text)

func _status(message: String, kind := "information") -> void:
	if not message.is_empty() and not busy:
		Notifications.show_message(self, kind, {"error":"Hindi makumpleto", "warning":"Paalala", "success":"Tagumpay"}.get(kind, "Paalala"), message)

func _error(response: Dictionary) -> bool:
	if not response.has("error"):
		return false
	var message := str(response.error.get("message", "Hindi makumpleto ang kahilingan."))
	var code := str(response.error.get("code", ""))
	var path := str(response.error.get("path", ""))
	var password_login := (screen == "teacher_login" and path == "/auth/v1/token?grant_type=password") or (screen == "student_login" and path == "/functions/v1/student-session")
	if password_login and code in ["credentials", "invalid_credentials", "invalid_login_credentials"]:
		message = "Hindi tugma ang username o password. Suriin at subukan muli." if student_role else "Hindi tugma ang email o password. Suriin at subukan muli."
	if _teacher_entry() and screen in ["teacher_verify", "signup_password", "teacher_details"]:
		match str(response.error.get("code", "")):
			"email_address_not_authorized":
				message = "Hindi pinapayagan ng email service ang address na ito. Ipaayos sa tagapangasiwa ang pagpapadala ng email."
			"over_email_send_rate_limit", "over_request_rate_limit":
				message = "Naabot ang limitasyon sa pagpapadala ng code. Maghintay bago subukan muli."
			"email_send_failed":
				message = "Hindi makumpleto ng email service ang kahilingan. Subukan muli mamaya; kung magpatuloy, ipaalam sa tagapangasiwa."
			"unexpected_failure":
				message = "Hindi makumpleto ng server ang kahilingan. Subukan muli mamaya; kung magpatuloy, ipaalam sa tagapangasiwa."
			"network", "unconfirmed":
				message = "Hindi nakumpirma ang pagpapadala. Suriin ang internet at ang inbox bago subukan muli."
			"otp_expired":
				message = "Hindi wasto o paso na ang code. Suriin ang pinakabagong email o magpadala muli."
	var field: String = {"class_code":"code", "current_password":"current", "otp_expired":"verification", "invalid_password":"replacement", "weak_password":"replacement"}.get(code, "")
	if fields.has(field):
		_invalid(field, message)
	else:
		_status(message, "warning" if code in ["network", "unconfirmed", "rate_limited", "over_email_send_rate_limit", "over_request_rate_limit"] else "error")
	return true

func _set_busy(value: bool, message := "") -> void:
	var login := screen in ["student_login", "teacher_login"]
	var progress_name := "LoginProgress" if login else "EntryProgress"
	var progress := get_node_or_null(progress_name)
	if value and progress == null:
		progress = Progress.new()
		progress.name = progress_name
		progress.accent = PURPLE if student_role else GREEN
		add_child(progress)
		progress.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var status := message if not message.is_empty() else ("Kumokonekta" if login else "Pinoproseso ang iyong kahilingan…")
		progress.present(status, true)
	elif not value and progress:
		progress.free()
	busy = value
	for button in buttons:
		if is_instance_valid(button):
			button.disabled = value
			Presentation.busy_appearance(button, value)
	for input in fields.values():
		if is_instance_valid(input):
			input.editable = not value
			Presentation.busy_appearance(input, value)

func show_landing() -> void:
	_pending_signup_password = ""
	_pending_student_password = ""
	screen = "landing"
	student_role = true
	_base("Tara, matuto at maglaro!", "Tuklasin ang Filipino, kasama kami.")
	_landing_gap(34)
	_role_card(true)
	_landing_gap(28)
	student_role = false
	_role_card(false)
	student_role = true
	_landing_gap(38)
	var footer := _label("F I L I P I N O  ·  B A I T A N G  6", 20, Color("77603e"))
	footer.set_meta("landing_font", Vector2(20, 10))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(footer)

func _landing_gap(height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(gap)

func show_login(is_student: bool) -> void:
	_pending_signup_password = ""
	_pending_student_password = ""
	screen = "student_login" if is_student else "teacher_login"
	student_role = is_student
	_base("Tuloy ka, kaibigan!" if is_student else "Maligayang pagbabalik!", "Gamitin ang username at password mula sa iyong guro." if is_student else "Ipagpatuloy ang paggabay sa iyong klase.", "Pagpasok ng mag-aaral" if is_student else "Pag-sign in ng guro")
	var identity := _field("identity", "Username" if is_student else "Email")
	identity.text = draft.identity if is_student else draft.email
	identity.max_length = 32 if is_student else 254
	if is_student:
		identity.accessibility_description = "Gamitin ang username mula sa iyong guro."
		identity.focus_exited.connect(func(): identity.text = identity.text.strip_edges())
		identity.text_submitted.connect(func(_text): _submit_login())
	if not is_student:
		identity.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
		identity.text_submitted.connect(func(_value): _submit_login())
		identity.focus_exited.connect(func(): identity.text = identity.text.strip_edges())
	var password := _field("password", "Password", true) if is_student else _teacher_field("password", "Password", true, 0)
	password.text_submitted.connect(func(_text): _submit_login())
	if is_student:
		_student_link("Kailangan ng tulong?", _show_help)
		_student_action("Pumasok", _submit_login, StudentEntryButton.FORWARD)
	else:
		_teacher_link("Nakalimutan ang password?", func(): _start_teacher("recovery"), HORIZONTAL_ALIGNMENT_RIGHT)
		_button("Mag-sign in", _submit_login)
		var secondary_start := content.get_child_count()
		_landing_gap(24)
		var divider := HBoxContainer.new()
		divider.add_theme_constant_override("separation", 10)
		for index in range(3):
			if index == 1:
				var caption := _teacher_label("Bago sa Laro’t Wika?", 13, Color("70664f"))
				caption.autowrap_mode = TextServer.AUTOWRAP_OFF
				divider.add_child(caption)
			else:
				var line := ColorRect.new()
				line.color = Color("e0d9c0")
				line.custom_minimum_size.y = 1
				line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				divider.add_child(line)
		content.add_child(divider)
		_landing_gap(14)
		_button("Gumawa ng account", func(): _start_teacher("signup"), true)
		get_node("EntryFrame").hide_while_typing(content.get_children().slice(secondary_start))
		_teacher_footer("Filipino · Baitang 6 · Kasama ang bawat guro")
	if is_student:
		identity.grab_focus()

func _show_help() -> void:
	help_from = screen
	if fields.has("identity"):
		draft.identity = fields.identity.text.strip_edges()
	if fields.has("code"):
		draft.code = fields.code.text
	screen = "help"
	_base("Kasama mo ang guro", "Piliin kung ano ang kailangan mo ng tulong.")
	_help_topic("Walang username o account", "Hingin sa iyong guro ang username at pansamantalang password. Ang guro ang gumagawa ng account mo.", help_from == "student_login")
	_help_topic("Nakalimutan ang password", "Hilingin sa guro na i-reset ang password. Pagkatapos, gamitin ang bagong pansamantalang password sa pagpasok. Gagawa ka ulit ng sarili mong password.", help_from == "password_change")
	_help_topic("Walang code o hindi makasali", "Hingin ang code para sa klaseng nakatalaga sa iyo. Kung hindi aktibo ang account o klase, ipasuri ito sa guro.", help_from in ["class_code", "class_confirm"])
	_student_hint("Huwag ibahagi ang sarili mong password.")
	_student_action("Bumalik sa class code" if help_from in ["class_code", "class_confirm"] else ("Bumalik sa bagong password" if help_from == "password_change" else "Bumalik sa pagpasok"), _help_back, StudentEntryButton.BACK)
	if help_from != "student_login":
		_student_link("May pansamantalang password na ako", func():
			Backend.logout()
			show_login(true))

func _help_back() -> void:
	if help_from in ["class_code", "class_confirm"]:
		show_class_code()
	elif help_from == "password_change":
		show_password_change()
	else:
		show_login(true)

func _student_hint(text: String, input: LineEdit = null) -> void:
	if input != null:
		input.accessibility_description = text
	var hint := _label(text, 22, Color("75624f"))
	hint.add_theme_font_override("font", _font(400))
	content.add_child(hint)
	_landing_gap(18)

func _help_topic(title: String, text: String, expanded: bool) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _student_input_style(Color("ded0b8")))
	content.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	panel.add_child(stack)
	var toggle := Button.new()
	toggle.text = title
	UiIcon.button(toggle, UiIcon.EXPANDED if expanded else UiIcon.COLLAPSED, 24)
	toggle.accessibility_name = title
	toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.toggle_mode = true
	toggle.button_pressed = expanded
	toggle.custom_minimum_size.y = 100
	toggle.add_to_group("entry_targets")
	toggle.add_theme_font_size_override("font_size", 26)
	toggle.add_theme_color_override("font_color", Color("443255"))
	toggle.add_theme_color_override("font_pressed_color", Color("673899"))
	toggle.add_theme_color_override("font_hover_color", Color("443255"))
	for state in ["normal", "hover", "pressed"]:
		toggle.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	toggle.add_theme_stylebox_override("focus", _student_input_style(Color("7441b8"), true))
	stack.add_child(toggle)
	var detail := _label(text, 25, Color("75624f"))
	detail.add_theme_font_override("font", _font(400))
	detail.visible = expanded
	stack.add_child(detail)
	toggle.toggled.connect(func(value):
		detail.visible = value
		toggle.icon = UiIcon.EXPANDED if value else UiIcon.COLLAPSED)
	buttons.append(toggle)
	_landing_gap(18)

func _submit_login() -> void:
	if busy:
		return
	var username := str(fields.identity.text).strip_edges()
	if student_role:
		draft.identity = username
	else:
		draft.email = username
	var password := str(fields.password.text)
	if not student_role:
		fields.identity.text = username
		var errors := {}
		if not _teacher_email_valid(username):
			errors.identity = "Maglagay ng wastong email, gaya ng guro@paaralan.ph."
		if password.is_empty():
			errors.password = "Ilagay ang iyong password."
		if not _teacher_validate(errors):
			return
	if student_role:
		fields.identity.text = username
		var errors := {}
		if username.is_empty():
			errors.identity = "Ilagay ang username mula sa guro."
		if password.is_empty():
			errors.password = "Ilagay ang iyong password."
		if not _student_validate(errors):
			return
	var generation := _layout_generation
	_set_busy(true)
	var response: Dictionary
	if student_role:
		response = await Backend.login_student(username, password)
	else:
		response = await Backend.login_teacher(username, password)
	if generation != _layout_generation:
		return
	fields.password.clear()
	_set_busy(false)
	if not student_role and response.get("error", {}).get("code", "") == "email_not_confirmed":
		teacher_flow = "signup"
		_pending_signup_password = password
		show_teacher_verify()
		_status("Patunayan muna ang email. Maaari kang humiling ng bagong code.")
		return
	if _error(response):
		return
	if Backend.role == "teacher":
		await show_teacher_home()
	elif Backend.profile.get("must_change_password", true):
		_pending_student_password = password
		show_password_change()
	else:
		_student_destination()

func _student_destination() -> void:
	if Backend.profile.get("must_change_password", true):
		show_password_change()
	elif not Backend.profile.get("enrollment_confirmed", false):
		show_class_code()
	else:
		show_student_home()

func show_password_change() -> void:
	screen = "password_change"
	student_role = true
	_base("Sarili mong password", "Palitan ang pansamantalang password mula sa guro.", "Sarili mong password")
	if _pending_student_password.is_empty():
		_field("current", "Temporary password", true).text_submitted.connect(func(_text): _submit_password())
	var replacement := _field("replacement", "Bagong password", true)
	replacement.text_submitted.connect(func(_text): _submit_password())
	_student_hint(PASSWORD_MIN_HINT, fields.replacement)
	var confirmation := _field("confirmation", "Ulitin ang bagong password", true)
	confirmation.text_submitted.connect(func(_text): _submit_password())
	_student_action("I-save at magpatuloy", _submit_password, StudentEntryButton.FORWARD)
	_landing_gap(24)
	_student_hint("Ikaw lang ang dapat makaalam ng bagong password.")
	_student_link("Kailangan ng tulong?", _show_help)
	var first_field: LineEdit = fields.get("current", replacement)
	first_field.grab_focus()

func _entry_password_error(password: String) -> String:
	if password.to_utf8_buffer().size() > Backend.NEW_PASSWORD_MAX_BYTES:
		return "Hanggang %d byte lang ang password. Paikliin ito kung may emoji o iba pang espesyal na karakter." % Backend.NEW_PASSWORD_MAX_BYTES
	return PASSWORD_MIN_HINT

func _submit_password() -> void:
	if busy:
		return
	var current := _pending_student_password
	if fields.has("current"):
		current = str(fields.current.text)
	var replacement := str(fields.replacement.text)
	var errors := {}
	if current.is_empty():
		errors.current = "Ilagay ang temporary password mula sa guro."
	if not Backend.new_password_valid(replacement):
		errors.replacement = _entry_password_error(replacement)
	elif current == replacement:
		errors.replacement = "Pumili ng password na iba sa temporary password."
	if fields.confirmation.text.is_empty():
		errors.confirmation = "Ilagay muli ang bagong password."
	elif replacement != fields.confirmation.text:
		errors.confirmation = "Hindi magkatugma ang bagong password. Suriin muli."
	if not _student_validate(errors):
		return
	var generation := _layout_generation
	_set_busy(true, "Sine-save ang bagong password…")
	var response: Dictionary = await Backend.change_password(current, replacement)
	if generation != _layout_generation:
		return
	_set_busy(false)
	var code: String = response.get("error", {}).get("code", "")
	if response.get("password_changed", false) or code == "sign_in_again":
		Backend.clear_session()
		show_login(true)
		_status("Napalitan na ang password. Pumasok muli gamit ang bagong password.")
		return
	if code == "current_password" and not _pending_student_password.is_empty():
		_pending_student_password = ""
		show_password_change()
	for input in fields.values():
		input.clear()
	if not _error(response):
		_pending_student_password = ""
		_student_destination()
		Notifications.show_message(self, "success", "Napalitan na ang password", "Handa na ang iyong bagong password.", {"persistent": true})

func show_student_home() -> void:
	screen = "student_home"
	student_role = true
	_open_workspace(false)

func show_profile() -> void:
	screen = "profile"
	if is_instance_valid(workspace) and workspace.is_inside_tree():
		workspace.navigate(4)
	else:
		_open_workspace(not student_role, 4)

func show_teacher_home() -> void:
	screen = "teacher_home"
	student_role = false
	await _open_workspace(true)

func _open_workspace(teacher: bool, initial_tab := 0) -> void:
	_layout_generation += 1
	busy = false
	fields.clear()
	buttons.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	workspace = load("res://scripts/LearningWorkspace.gd").new()
	add_child(workspace)
	workspace.signed_out.connect(_sign_out)
	workspace.teacher_password_reset.connect(_show_teacher_reset_result)
	await workspace.open(teacher, initial_tab)

func _sign_out() -> void:
	Notifications.reset()
	GameAudio.end_session()
	Motion.seen.clear()
	draft = {"name": "", "email": "", "identity": "", "code": ""}
	Backend.logout()
	show_landing()

func _show_teacher_reset_result(unconfirmed: bool) -> void:
	var email := str(Backend.profile.get("email", draft.email))
	Notifications.reset()
	Backend.clear_session()
	GameAudio.end_session()
	Motion.seen.clear()
	draft = {"name": "", "email": email, "identity": "", "code": ""}
	show_login(false)
	if unconfirmed:
		_status("Hindi nakumpirma ang pag-save. Subukan muna ang bagong password bago humiling ng isa pang code.", "warning")
	else:
		_status("Napalitan ang password. Maaari ka nang mag-sign in.", "success")

func _on_expired() -> void:
	Notifications.reset()
	Backend.clear_session()
	GameAudio.end_session()
	Motion.seen.clear()
	show_login(student_role)
	var identity: Control = fields.identity
	Notifications.show_message(self, "warning", "Paso na ang session", "Pumasok muli para magpatuloy.", {
		"cue": "session", "persistent": true, "event": "session_expired", "once": true,
		"action_text": "Bumalik sa pag-sign in", "action": identity.grab_focus, "dismiss": identity.grab_focus
	})

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if KeyboardLayout.dismiss():
			return
		if not Notifications.back(true):
			if is_instance_valid(workspace) and workspace.is_inside_tree():
				workspace.system_back()
			elif screen != "landing":
				GameAudio.play_cue("ui-back")
				_entry_back()

func _role_card(learner: bool) -> void:
	var button := _button("", func(): _choose_role(learner), not learner)
	button.accessibility_name = "Mag-aaral — Matuto kasama ang iyong klase" if learner else "Guro — Gabayan ang bawat pagkatuto"
	button.custom_minimum_size.y = 134
	var normal := _box(Color("7644c6") if learner else Color("eaf6cc"), 40, Color("9566d5") if learner else Color("b7d688"))
	normal.set_border_width_all(4)
	normal.border_width_top = 6 if learner else 4
	normal.shadow_color = Color("512c91") if learner else Color("91b76b")
	normal.shadow_offset = Vector2(0, 10)
	normal.shadow_size = 1
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.expand_margin_top = -8
	pressed.expand_margin_bottom = 8
	pressed.shadow_offset = Vector2(0, 2)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.border_color = Color("c58b23")
	focus.set_border_width_all(4)
	focus.set_corner_radius_all(40)
	focus.expand_margin_left = 6
	focus.expand_margin_right = 6
	focus.expand_margin_top = 6
	focus.expand_margin_bottom = 16
	button.add_theme_stylebox_override("focus", focus)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 22
	row.offset_right = -22
	row.offset_top = 15
	row.offset_bottom = -15
	row.minimum_size_changed.connect(func(): button.custom_minimum_size.y = maxf(134, row.get_combined_minimum_size().y + 30))
	button.button_down.connect(func():
		pressed.expand_margin_top = 0 if Motion.reduced() else -8
		pressed.expand_margin_bottom = 0 if Motion.reduced() else 8)
	button.draw.connect(func():
		var face_pressed := button.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]
		var shift := pressed.expand_margin_bottom if face_pressed else 0.0
		row.offset_top = 15 + shift
		row.offset_bottom = -15 + shift)
	button.focus_entered.connect(func():
		var scroller := find_child("PageScroll", true, false) as ScrollContainer
		if scroller:
			scroller.ensure_control_visible(button))
	row.add_theme_constant_override("separation", 18)
	var icon := TextureRect.new()
	icon.texture = load("res://assets/entry/student-backpack-v4.webp" if learner else "res://assets/entry/teacher-book-v1.webp")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size.x = 80
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var color := Color.WHITE if learner else Color("305533")
	words.add_theme_constant_override("separation", 4)
	var title := _label("Mag-aaral" if learner else "Guro", 36, color)
	title.set_meta("landing_font", Vector2(36, 18))
	title.add_theme_font_override("font", _font(550))
	words.add_child(title)
	var detail := _label("Matuto kasama ang iyong klase." if learner else "Gabayan ang bawat pagkatuto.", 22, color)
	detail.set_meta("landing_font", Vector2(22, 12))
	detail.add_theme_font_override("font", _font(400))
	words.add_child(detail)
	var arrow := TextureRect.new()
	arrow.texture = load("res://assets/entry/role-arrow-v1.webp" if learner else "res://assets/entry/role-arrow-green-v1.webp")
	arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arrow.custom_minimum_size.x = 44
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(arrow)

func _choose_role(learner: bool) -> void:
	if busy or screen != "landing":
		return
	busy = true
	var generation := _layout_generation
	var frame := get_node("EntryFrame")
	var cast := frame.find_child("WelcomeCast", true, false) as Control
	if Motion.reduced():
		show_login(learner)
		return
	var tween := frame.create_tween()
	Motion.track(tween)
	var origin := cast.position.y
	tween.tween_property(cast, "position:y", origin - 10, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(cast, "position:y", origin, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(func():
		if generation == _layout_generation and screen == "landing":
			show_login(learner))

func _entry_back() -> void:
	if Notifications.back():
		return
	if is_instance_valid(workspace) and workspace.is_inside_tree():
		workspace.back()
		return
	if screen == "help":
		_help_back()
		return
	if fields.has("email"):
		draft.email = fields.email.text.strip_edges()
	if fields.has("name"):
		draft.name = fields.name.text.strip_edges()
	if fields.has("identity"):
		if student_role:
			draft.identity = fields.identity.text.strip_edges()
		else:
			draft.email = fields.identity.text.strip_edges()
	if screen == "signup_password":
		show_teacher_details()
	elif screen in ["teacher_details", "teacher_verify", "teacher_new_password"]:
		Backend.clear_session()
		show_login(false)
	elif screen in ["class_code", "class_confirm", "password_change"]:
		_sign_out()
	else:
		Backend.clear_session()
		show_landing()

func _start_teacher(flow: String) -> void:
	if fields.has("identity"):
		draft.email = fields.identity.text.strip_edges()
	teacher_flow = flow
	resend_at = 0
	show_teacher_details()

func show_teacher_details() -> void:
	_pending_signup_password = ""
	screen = "teacher_details"
	student_role = false
	_base("Ibalik ang iyong access" if teacher_flow == "recovery" else "Magsimula bilang guro", "Ilagay ang email na ginamit mo sa iyong account." if teacher_flow == "recovery" else "Ipakilala ang sarili at ilagay ang iyong email.", "I-reset ang password" if teacher_flow == "recovery" else "Account ng guro")
	if teacher_flow == "signup":
		_teacher_step(1)
		var name_field := _field("name", "Buong pangalan")
		name_field.text = draft.name
		name_field.text_submitted.connect(func(_value): _teacher_details_next())
		_teacher_hint("Ito ang pangalang makikita ng iyong klase.", name_field)
	var email := _field("email", "Email")
	email.text = draft.email
	if teacher_flow == "signup":
		_teacher_hint("Dito mo matatanggap ang verification code.", email)
	else:
		email.accessibility_description = "Ilagay ang email na ginamit mo sa iyong account."
	email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	email.text_submitted.connect(func(_value): _teacher_details_next())
	_button("Magpadala ng reset code" if teacher_flow == "recovery" else "Magpatuloy", _teacher_details_next)
	_teacher_footer("Gagamit ka ng code bago gumawa ng bagong password." if teacher_flow == "recovery" else "Susunod: gumawa ng password.")

func _teacher_details_next() -> void:
	if busy:
		return
	draft.email = fields.email.text.strip_edges()
	fields.email.text = draft.email
	var errors := {}
	if teacher_flow == "signup":
		draft.name = fields.name.text.strip_edges()
		fields.name.text = draft.name
		if draft.name.is_empty() or draft.name.length() > 120:
			errors.name = "Ilagay ang pangalan (1–120 character)."
	if not _teacher_email_valid(draft.email):
		errors.email = "Maglagay ng wastong email, gaya ng guro@paaralan.ph."
	if not _teacher_validate(errors):
		return
	if teacher_flow == "signup":
		show_teacher_password(false)
	else:
		await _teacher_send()

func show_teacher_password(recovery: bool) -> void:
	screen = "teacher_new_password" if recovery else "signup_password"
	student_role = false
	_base("Bagong password" if recovery else "Protektahan ang account", "Napatunayan ang code. Pumili ng bagong password." if recovery else "Gumawa ng password na madali mong matatandaan.", "Bagong password" if recovery else "Gumawa ng password")
	if not recovery:
		_teacher_step(2)
		var summary_start := content.get_child_count()
		_teacher_summary()
		get_node("EntryFrame").hide_while_typing(content.get_children().slice(summary_start))
	_field("replacement", "Bagong password" if recovery else "Password", true).text_submitted.connect(func(_value): _teacher_password_next())
	_teacher_hint(PASSWORD_MIN_HINT, fields.replacement)
	_field("confirmation", "Ulitin ang password", true).text_submitted.connect(func(_value): _teacher_password_next())
	_button("I-save ang password" if recovery else "Gumawa ng account", _teacher_password_next)
	if not recovery:
		_teacher_footer("Susunod: patunayan ang iyong email.")

func _teacher_password_next() -> void:
	if busy:
		return
	var password := str(fields.replacement.text)
	var errors := {}
	if not Backend.new_password_valid(password):
		errors.replacement = _entry_password_error(password)
	if fields.confirmation.text.is_empty() or password != fields.confirmation.text:
		errors.confirmation = "Hindi magkapareho ang dalawang password."
	if not _teacher_validate(errors):
		return
	var generation := _layout_generation
	_set_busy(true, "Sine-save ang bagong password…" if screen == "teacher_new_password" else "Ginagawa ang iyong account…")
	var response: Dictionary
	if screen == "teacher_new_password":
		response = await Backend.teacher_reset(password)
	else:
		response = await Backend.teacher_signup(draft.name, draft.email, password)
	if generation != _layout_generation:
		return
	_set_busy(false)
	fields.replacement.clear()
	fields.confirmation.clear()
	if response.get("error", {}).get("code", "") == "reset_unconfirmed":
		_show_teacher_reset_result(true)
		return
	if _error(response):
		return
	if screen == "teacher_new_password":
		_show_teacher_reset_result(false)
	else:
		_pending_signup_password = password
		resend_at = Time.get_ticks_msec() + 60000
		show_teacher_verify()
		Notifications.show_message(self, "information", "Suriin ang iyong email", "Kung may account sa email na ito, makakatanggap ka ng code para i-reset ang password." if teacher_flow == "recovery" else "Tinanggap ang kahilingan. Tingnan ang inbox at Spam folder para sa verification code.")

func _teacher_send() -> void:
	if busy:
		return
	if Time.get_ticks_msec() < resend_at:
		_status("Maghintay ng %s segundo bago magpadala muli." % ceili((resend_at - Time.get_ticks_msec()) / 1000.0))
		return
	var generation := _layout_generation
	_set_busy(true, "Ipinapadala ang code…")
	var response := await Backend.teacher_send_code(draft.email, teacher_flow == "recovery")
	if generation != _layout_generation:
		return
	_set_busy(false)
	if not _error(response):
		resend_at = Time.get_ticks_msec() + 60000
		show_teacher_verify()

func show_teacher_verify() -> void:
	screen = "teacher_verify"
	student_role = false
	_base("Ibalik ang iyong access" if teacher_flow == "recovery" else "Kumpirmahin ang email", "Kung may account sa email na ito, makakatanggap ka ng code para i-reset ang password." if teacher_flow == "recovery" else "Kung kailangan pang kumpirmahin ang email, hanapin ang code sa inbox o Spam.", "Code sa pag-reset" if teacher_flow == "recovery" else "Kumpirmahin ang email", true)
	if teacher_flow == "signup":
		_teacher_step(3)
	_teacher_summary()
	var edit := _teacher_link("Palitan ang email", show_teacher_details, HORIZONTAL_ALIGNMENT_RIGHT)
	edit.accessibility_name = "Palitan ang email: " + draft.email
	content.remove_child(edit)
	var email_row := HFlowContainer.new()
	email_row.name = "VerificationEmailActions"
	email_row.add_theme_constant_override("h_separation", 12)
	email_row.add_theme_constant_override("v_separation", 0)
	edit.name = "ChangeVerificationEmail"
	edit.set_meta("wrap_text", false)
	edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	email_row.add_child(edit)
	content.add_child(email_row)
	var code := _field("verification", "8-digit na code")
	code.accessibility_description = "Hanapin ang code sa inbox o Spam folder."
	code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.add_theme_font_size_override("font_size", 23)
	code.max_length = 64
	code.text_changed.connect(func(value):
		var normalized := _teacher_normalize_code(value)
		if normalized != value:
			var caret := code.caret_column
			code.text = normalized
			code.caret_column = mini(caret, normalized.length()))
	code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	code.text_submitted.connect(func(_value): _teacher_verify())
	_button("Kumpirmahin ang code" if teacher_flow == "recovery" else "Kumpirmahin ang email", _teacher_verify)
	_landing_gap(14)
	resend_button = _teacher_link("Humiling ng bagong code", _teacher_send)
	var help := VBoxContainer.new()
	help.name = "VerificationHelp"
	help.hide()
	var toggle := _teacher_link("Kailangan ng tulong?", func(): help.visible = not help.visible)
	toggle.name = "VerificationHelpToggle"
	toggle.toggle_mode = true
	content.add_child(help)
	help.add_child(_teacher_label("Walang code? Tingnan ang Spam folder.", 13, Color("70664f")))
	if teacher_flow == "signup":
		var login := _teacher_link("Mag-sign in", _entry_back)
		login.name = "VerificationSignIn"
		login.reparent(help)
		var recover := _teacher_link("Nakalimutan ang password?", _teacher_verify_recovery)
		recover.name = "VerificationRecovery"
		recover.reparent(help)

func _teacher_verify_recovery() -> void:
	if fields.has("email"):
		draft.email = fields.email.text.strip_edges()
	Backend.clear_session()
	# Signup and recovery are separate requests. The server still enforces mail limits.
	resend_at = 0
	teacher_flow = "recovery"
	show_teacher_details()

func _teacher_verify() -> void:
	if busy:
		return
	var code := _teacher_normalize_code(str(fields.verification.text))
	fields.verification.text = code
	if not Backend.teacher_code_valid(code):
		_invalid("verification", "Ilagay ang 8-digit na code mula sa email.")
		return
	var generation := _layout_generation
	_set_busy(true, "Sinusuri ang code…")
	var response := await Backend.teacher_verify(draft.email, code, teacher_flow == "recovery")
	if generation != _layout_generation:
		return
	fields.verification.clear()
	if response.has("error"):
		_set_busy(false)
		_error(response)
		return
	if teacher_flow == "recovery":
		_set_busy(false)
		show_teacher_password(true)
		Notifications.show_message(self, "success", "Kumpirmado na ang code", "Maaari ka nang gumawa ng bagong password.")
		return
	var password := _pending_signup_password
	_pending_signup_password = ""
	if not password.is_empty():
		response = await Backend.login_teacher(draft.email, password)
		if generation != _layout_generation:
			return
		if not response.has("error"):
			await show_teacher_home()
			Notifications.show_message(self, "success", "Kumpirmado na ang email", "Handa na ang iyong teacher account.")
			return
	show_login(false)
	_status("Kumpirmado na ang email. Mag-sign in gamit ang iyong password.", "success")

func show_class_code() -> void:
	screen = "class_code"
	student_role = true
	preview_class = {}
	_base("Hanapin ang iyong klase", "Ilagay ang class code na ibinigay ng iyong guro.", "Hanapin ang iyong klase")
	var input := _field("code", "Class code")
	input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	input.add_theme_font_size_override("font_size", 40)
	input.text = draft.code
	input.focus_exited.connect(func():
		input.text = _normalize_class_code(input.text))
	input.text_changed.connect(func(_text): preview_class = {})
	_student_hint("6 na letra o numero. Iba ito sa username.", input)
	input.text_submitted.connect(func(_value): _lookup_class())
	_student_action("Hanapin ang klase", _lookup_class, StudentEntryButton.FORWARD)
	_landing_gap(28)
	_student_hint("Walang code o hindi ito gumagana?")
	_student_link("Humingi ng tulong", _show_help)
	input.grab_focus()

func _lookup_class() -> void:
	if busy:
		return
	draft.code = _normalize_class_code(str(fields.code.text))
	fields.code.text = draft.code
	var pattern := RegEx.new()
	pattern.compile("^[A-Z0-9]{6}$")
	if not _student_validate({"code": "Ilagay ang 6 na letra o numero sa class code."} if pattern.search(draft.code) == null else {}):
		return
	var generation := _layout_generation
	_set_busy(true, "Hinahanap ang klase…")
	var response := await Backend.account({"action": "lookup_class", "code": draft.code})
	if generation != _layout_generation:
		return
	_set_busy(false)
	if _error(response):
		return
	show_class_confirmation(response.class)

func _normalize_class_code(value: String) -> String:
	var whitespace := RegEx.new()
	whitespace.compile("\\s")
	return whitespace.sub(value, "", true).to_upper()

func show_class_confirmation(classroom: Dictionary) -> void:
	preview_class = classroom
	screen = "class_confirm"
	_base("Ito ba ang iyong klase?", "Suriin ang pangalan bago sumali.")
	var ticket := PanelContainer.new()
	var style := _student_input_style(Color("d8c5e6"))
	style.bg_color = Color("fcf8ff")
	style.set_content_margin_all(28)
	ticket.add_theme_stylebox_override("panel", style)
	content.add_child(ticket)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 16)
	ticket.add_child(details)
	details.add_child(_label("NAHANAP NA KLASE", 21, Color("795b91")))
	var name_label := _label(str(preview_class.name), 38, Color("503364"))
	name_label.add_theme_font_override("font", _font(500))
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(name_label)
	details.add_child(_label("Class code: " + str(draft.code), 25, Color("75624f")))
	_student_action("Oo, sumali sa klase", _join_class, StudentEntryButton.FORWARD)
	_student_action("Palitan ang code", show_class_code)
	_landing_gap(24)
	_student_hint("Kung iba ang klase mo, humingi ng tamang code sa guro.")
	_student_link("Kailangan ng tulong?", _show_help)

func _join_class() -> void:
	if busy:
		return
	var generation := _layout_generation
	_set_busy(true, "Sumasali sa klase…")
	var response := await Backend.account({"action": "join_class", "code": draft.code})
	if generation != _layout_generation:
		return
	# Always reconcile the authoritative profile after a potentially lost reply.
	var profile := await Backend.load_profile()
	if generation != _layout_generation:
		return
	_set_busy(false)
	if profile.has("error"):
		_error(profile)
	elif Backend.profile.get("enrollment_confirmed", false):
		_student_destination()
		Notifications.show_message(self, "success", "Nakasali ka na!", "Maaari mo nang buksan ang mga aralin ng iyong klase.", {"persistent": true})
	else:
		_error(response)



# Teacher controls use the proposal's design-pixel dimensions inside EntryFrame.
func _teacher_style(fill: Color, edge: Color, radius := 13, padding := 13) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(padding)
	return style

func _teacher_label(text: String, pixels := 14, color := Color("443255")) -> Label:
	var label := _label(text, pixels, color)
	label.add_theme_font_override("font", _font(500 if pixels >= 14 else 400))
	return label

func _teacher_footer(text: String) -> void:
	var start := content.get_child_count()
	_landing_gap(20)
	var footer := _teacher_label(text, 12, Color("70664f"))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(footer)
	get_node("EntryFrame").hide_while_typing(content.get_children().slice(start))

func _teacher_button(text: String, action: Callable, secondary: bool) -> Button:
	var button := Button.new()
	button.set_script(preload("res://scripts/TeacherControl.gd"))
	button.set_meta("teacher_motion", "secondary" if secondary else "primary")
	button.text = text
	button.custom_minimum_size.y = 49 if secondary else 54
	button.add_theme_font_override("font", _font(650))
	button.add_theme_font_size_override("font_size", 16 if secondary else 17)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preload("res://scripts/TeacherControl.gd").raised(button, not secondary)
	if not secondary:
		preload("res://scripts/TeacherControl.gd").forward_icon(button)
		button.set_meta("teacher_submit", true)
		button.add_to_group("keyboard_primary")
	button.add_to_group("entry_targets")
	GameAudio.tag_button(button)
	button.pressed.connect(action)
	buttons.append(button)
	content.add_child(button)
	return button

func _teacher_link(text: String, action: Callable, alignment := HORIZONTAL_ALIGNMENT_CENTER) -> Button:
	var link := _teacher_button(text, action, true)
	link.set_meta("teacher_motion", "none")
	link.custom_minimum_size.y = 44
	link.alignment = alignment
	link.add_theme_font_size_override("font_size", 14)
	link.add_theme_font_override("font", _font(500))
	link.add_theme_color_override("font_disabled_color", Color("686e61"))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		link.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	link.draw.connect(func():
		var width := link.get_theme_font("font").get_string_size(link.text, HORIZONTAL_ALIGNMENT_LEFT, -1, link.get_theme_font_size("font_size")).x
		var left := (link.size.x - width) / 2
		if alignment == HORIZONTAL_ALIGNMENT_RIGHT:
			left = link.size.x - width
		elif alignment == HORIZONTAL_ALIGNMENT_LEFT:
			left = 0
		if not link.disabled:
			link.draw_line(Vector2(left, link.size.y / 2 + 9), Vector2(left + width, link.size.y / 2 + 9), Color("9cb293"), 1, true))
	return link

func _bind_password_eye(eye: Button, input: LineEdit, title: String, show_icon: Texture2D, hide_icon: Texture2D) -> void:
	input.deselect_on_focus_loss_enabled = false
	eye.set_script(preload("res://scripts/TeacherControl.gd"))
	eye.set("password_field", input)
	eye.toggle_mode = true
	eye.icon = show_icon
	eye.accessibility_name = "Ipakita ang password: " + title
	eye.toggled.connect(func(showing):
		var caret := input.caret_column
		var from := input.get_selection_from_column() if input.has_selection() else -1
		var to := input.get_selection_to_column() if input.has_selection() else -1
		input.secret = not showing
		input.caret_column = caret
		if to > from:
			input.select(from, to)
		eye.icon = hide_icon if showing else show_icon
		eye.accessibility_name = ("Itago" if showing else "Ipakita") + " ang password: " + title)

func _add_password_eye(input: LineEdit, title: String) -> void:
	var eye := Button.new()
	eye.expand_icon = true
	eye.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eye.add_theme_constant_override("icon_max_width", 30)
	eye.custom_minimum_size = Vector2(44,44)
	eye.add_to_group("entry_targets")
	var idle := _teacher_style(Color("f1f5e7"), Color.TRANSPARENT, 9, 0)
	for state in ["normal", "hover", "disabled"]:
		eye.add_theme_stylebox_override(state, idle)
	for state in ["pressed", "hover_pressed"]:
		eye.add_theme_stylebox_override(state, _teacher_style(Color("dbe8be"), Color.TRANSPARENT, 9, 0))
	eye.add_theme_stylebox_override("focus", _teacher_style(Color.TRANSPARENT, Color("d49e36"), 9, 0))
	_bind_password_eye(eye, input, title, preload("res://assets/entry/password-eye-show-v1.webp"), preload("res://assets/entry/password-eye-hide-v1.webp"))
	input.add_child(eye)
	eye.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	eye.offset_left = -48
	eye.offset_right = -4
	eye.offset_top = 4
	eye.offset_bottom = -4
	buttons.append(eye)

func _teacher_field(id: String, title: String, secret: bool, trailing_gap := 17) -> LineEdit:
	var label := _teacher_label(title)
	content.add_child(label)
	_landing_gap(7)
	var input := LineEdit.new()
	input.set_meta("keyboard_label", label)
	Presentation.style_caret(input, true)
	input.name = id
	input.accessibility_name = title
	input.secret = secret
	input.deselect_on_focus_loss_enabled = not secret
	input.max_length = 128 if secret else 254
	input.keep_editing_on_text_submit = true
	input.custom_minimum_size.y = 52
	input.add_to_group("entry_targets")
	input.add_theme_font_size_override("font_size", 16)
	input.add_theme_font_override("font", _font(400))
	input.add_theme_color_override("font_color", Color("40334d"))
	input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD if secret else LineEdit.KEYBOARD_TYPE_DEFAULT
	var normal := _teacher_style(Color("fffef9"), Color("c9c3aa"))
	normal.content_margin_top = 12
	normal.content_margin_bottom = 12
	if secret:
		normal.content_margin_right = 58
	var focused := normal.duplicate() as StyleBoxFlat
	focused.border_color = Color("4b8051")
	for state in ["normal", "read_only"]:
		input.add_theme_stylebox_override(state, normal)
	input.add_theme_stylebox_override("focus", focused)
	content.add_child(input)
	if secret:
		_add_password_eye(input, title)
	var error := _teacher_label("", 13, Color("9d3028"))
	error.visible = false
	content.add_child(error)
	field_errors[id] = error
	fields[id] = input
	input.text_changed.connect(func(_value):
		error.visible = false
		error.text = ""
		input.add_theme_stylebox_override("normal", normal)
		input.add_theme_stylebox_override("focus", focused))
	if trailing_gap > 0:
		_landing_gap(trailing_gap)
	return input

func _teacher_hint(text: String, input: LineEdit) -> void:
	input.accessibility_description = text
	var hint := _teacher_label(text, 12, Color("70664f"))
	content.add_child(hint)
	# Place guidance after its field/error and before the field's trailing gap.
	content.move_child(hint, content.get_child_count() - 2)

func _teacher_step(step: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	for index in range(3):
		var bar := Panel.new()
		bar.custom_minimum_size = Vector2(26,5)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("panel", _teacher_style(Color("4b8051") if index < step else Color("dbdfc6"), Color.TRANSPARENT, 3, 0))
		row.add_child(bar)
	var caption := _teacher_label("Hakbang %s sa 3" % step, 12, Color("246541"))
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(caption)
	content.add_child(row)
	content.move_child(row, 0)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	content.add_child(gap)
	content.move_child(gap, 1)
	var details: Array[Node] = [row, gap]
	get_node("EntryFrame").hide_while_typing(details)

func _teacher_summary() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _teacher_style(Color("edf4df"), Color("bfcda7"), 13, 13))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 3)
	if not draft.name.is_empty() and teacher_flow == "signup" and screen == "signup_password":
		stack.add_child(_teacher_label(draft.name, 14, Color("36533b")))
	var email := _teacher_label(draft.email, 14, Color("385c3c"))
	email.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(email)
	panel.add_child(stack)
	content.add_child(panel)
	_landing_gap(20)

func _teacher_email_valid(value: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$")
	return pattern.search(value) != null

func _teacher_normalize_code(value: String) -> String:
	return Backend.normalize_teacher_code(value)

func _teacher_validate(errors: Dictionary) -> bool:
	for id in field_errors:
		field_errors[id].visible = false
		field_errors[id].text = ""
		for state in ["normal", "focus"]:
			var clean := fields[id].get_theme_stylebox(state).duplicate() as StyleBoxFlat
			clean.border_color = Color("4b8051") if state == "focus" else Color("c9c3aa")
			clean.bg_color = Color("fffef9")
			fields[id].add_theme_stylebox_override(state, clean)
	if errors.is_empty():
		return true
	for id in errors:
		_invalid(id, errors[id], false)
	_validation_modal(errors)
	return false
