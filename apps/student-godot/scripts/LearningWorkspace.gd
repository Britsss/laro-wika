extends Control
## Signed-in feature controller. Backend remains the sole owner of credentials.
const UiIcon := preload("res://scripts/UiIcon.gd")
signal signed_out
var teacher := false
var tab := 0
var route := "home"
var selected_class: Dictionary = {}
var classes: Array = []
var data: Dictionary = {}
var _student_fresh_until := 0
var _lesson_return := "lessons"
var _game_return := "games"
var lesson: Dictionary = {}
var attempt: Dictionary = {}
var report: Dictionary = {}
var editor: Dictionary = {}
var pending: Dictionary = {}
var achievement_seen: Dictionary = {}
var achievement_notices: Array = []
var achievements_earned_only := false
var page := 0
var question_index := 0
var selected_choice := -1
var large_text := false
var preview := false
var dirty := false
var busy := false
var loading := true
var error_message := ""
var generation := 0
var shell: VBoxContainer
var body: VBoxContainer
var workspace_progress: Control
var _request_progress := ""
var _request_blocks_view := false
var edit_fields: Dictionary = {}
var target_buttons: Array[Button] = []
var confirm: Control
var _motion_route := ""
var _motion_page := -1
var _motion_tab := -1
var _motion_event := ""
var _motion_key := ""
var _motion_body: Control
var _checkpoint_lesson := ""
var read_aloud: Node
var activity_ui
var activity_editor
var lifecycle_pending: Dictionary = {}
var offline_poll := 0.0
var native_accounts
var report_mode := ""
var report_completion := ""
var report_student := ""
var report_topic := ""
var report_date_from := ""
var report_date_to := ""
var teacher_ui
var student_ui
var publish_approved := false
var preview_return := ""
var teacher_data = preload("res://scripts/TeacherData.gd").new()
var _teacher_view_key := ""
var _teacher_data_class := ""
var _teacher_scroll: Dictionary = {}
var _teacher_restoring_scroll := false
var _teacher_toolbar: HBoxContainer
var _teacher_read_status: Label
var _teacher_refresh_button: Button
var _teacher_report_key := ""
var _teacher_report_request: Dictionary = {}
var _teacher_report_views: Dictionary = {}
var _teacher_reads: Dictionary = {}
var _teacher_report_loading := ""
var _teacher_force := false
var _teacher_refresh_deferred := false
var _teacher_refresh_error := ""


func _queue_motion(payload: Dictionary, response: Dictionary) -> void:
	var action: String = payload.get("action", "")
	var key: String = str(payload.get("operation_id", ""))
	if action == "answer":
		var result: Dictionary = response.get("attempt", {})
		var answers: Array = result.get("answers", [])
		if answers.is_empty():
			return
		key = "answer:%s:%s" % [result.get("id", payload.get("lesson_id", "")), payload.get("index", answers.size()-1)]
		_motion_event = "burst" if result.get("complete", false) else ("sparkle" if answers.back().get("correct", false) else "feedback")
	elif action == "reading" and response.get("reading", {}).get("complete", false):
		_motion_event = "burst"
		key = "reading:" + str(payload.get("lesson_id", ""))
		if not Motion.seen.has(key):
			_checkpoint_lesson = str(payload.get("lesson_id", ""))
	elif action in ["save_draft", "publish"]:
		_motion_event = "check"
	else:
		return
	_motion_key = key

func _present_motion() -> void:
	if not is_instance_valid(shell) or not shell.is_inside_tree() or (not teacher and _motion_body == body):
		return
	_motion_body = body
	var changed := _motion_route != route
	if changed or (route == "reader" and _motion_page != page):
		Motion.reveal(body, 0.10 if teacher else (Motion.READER if route == "reader" else Motion.NAVIGATION))
		if route == "home":
			var mission := shell.find_child("TeacherMission" if teacher else "HomeMission", true, false) as Control
			if mission:
				Motion.reveal(mission, 0.10 if teacher else 0.22)
	if _motion_tab != tab and is_instance_valid(shell.tabs):
		var target := shell.tabs.get_node_or_null("Tab" + str(tab)) as Control
		if target and target.get_child_count() > 0:
			var column := target.get_child(0)
			if column.get_child_count() > 0:
				Motion.pop(column.get_child(0))
	_motion_tab = tab
	_motion_route = route
	_motion_page = page
	if not teacher and route == "home":
		shell.header.clip_contents = true
		var mascot := shell.header.find_child("MotionMascot", true, false) as Control
		if mascot:
			Motion.effect(mascot, "bob")
	if route == "home" and not _checkpoint_lesson.is_empty():
		var checkpoint := body.find_child("Checkpoint_" + _checkpoint_lesson, true, false) as Control
		if checkpoint:
			Motion.pop(checkpoint.get_child(0))
			_checkpoint_lesson = ""
	if not _motion_event.is_empty():
		var feedback := body.find_child("AnswerFeedback", true, false) as Control
		var destination: Control = feedback if feedback else body
		if Motion.claim(_motion_key):
			Motion.reveal(destination)
			if _motion_event != "feedback":
				Motion.effect(destination, _motion_event)
		_motion_event = ""
		_motion_key = ""
const Progress := preload("res://scripts/WorkspaceProgress.gd")
const INK := Color("3f3547")
const MUTED := Color("746b79")
const PAPER := Color("fffaf0")

func _ready() -> void:
	Notifications.presented.connect(_notification_presented)
	Backend.offline_progress.connect(_download_progress)
	teacher_ui = preload("res://scripts/TeacherWorkspace.gd").new(self)
	student_ui = preload("res://scripts/StudentTabPages.gd").new(self)
	native_accounts = preload("res://scripts/NativeAccounts.gd").new(self)
	activity_ui = preload("res://scripts/ActivityWorkspace.gd").new(self)
	activity_editor = preload("res://scripts/ActivityEditor.gd").new(self)
	read_aloud = preload("res://scripts/ReadAloudSession.gd").new()
	add_child(read_aloud)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = preload("res://assets/EntryTheme.tres")
	KeyboardLayout.changed.connect(_layout)
	Backend.expired.connect(_clear_teacher_cache)
	set_process(true)

func _exit_tree() -> void:
	if not teacher:
		Narration.set_context("")
	_clear_teacher_cache()

func _download_progress() -> void:
	if teacher or not Backend.offline_enabled() or not is_inside_tree():
		return
	data = Backend.offline_store.view()
	loading = false
	if route != "workspace_settings" and not (route == "profile" and student_ui.editing_avatar()):
		render()

func _notification_presented(spec: Dictionary) -> void:
	if spec.owner.get_ref() == self and spec.kind == "confirmation":
		confirm = Notifications.current

func _process(_delta: float) -> void:
	if teacher:
		if _teacher_refresh_deferred and _teacher_can_refresh_view():
			_teacher_refresh_deferred = false
			render()
	if activity_ui:
		activity_ui.tick()
	offline_poll += _delta
	if offline_poll >= 30.0:
		offline_poll = 0.0
		var timed_play: bool = route == "activity_play" and activity_ui.activity.get("mode") == "time_attack" and activity_ui.record.get("kind") == "assessment" and activity_ui.record.get("state") == "active"
		var editing_account: bool = route in ["account_password", "workspace_settings"] or route == "profile" and (student_ui.editing_name() or student_ui.editing_avatar())
		var recording_answer: bool = read_aloud.dictating_answer and read_aloud.active()
		if not teacher and Backend.offline_enabled() and not busy and not dirty and pending.is_empty() and selected_choice < 0 and not timed_play and not editing_account and not recording_answer:
			refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and teacher and not busy:
		refresh()
	if what == NOTIFICATION_APPLICATION_RESUMED and not teacher and Backend.offline_enabled() and not busy and not dirty:
		offline_poll = 30.0
	if what == NOTIFICATION_APPLICATION_PAUSED and native_accounts:
		native_accounts.credentials = []
		if route in ["account_credentials", "account_password"]:
			route = "classes" if teacher else "workspace_settings"
			dirty = false
			render()
	if what == NOTIFICATION_APPLICATION_PAUSED and activity_ui and not read_aloud.awaiting_android_permission():
		activity_ui.suspend()

func open(is_teacher: bool, initial_tab := 0) -> void:
	_student_fresh_until = 0
	_lesson_return = "lessons"
	_game_return = "games"
	_clear_teacher_cache()
	clear_achievement_state()
	teacher = is_teacher
	tab = initial_tab
	route = "home" if tab == 0 else "profile"
	render()
	await refresh()

func accent() -> Color:
	return Color("39734b") if teacher else Color("6741a5")

func _uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0,8),hex.substr(8,4),hex.substr(12,4),hex.substr(16,4),hex.substr(20,12)]

func _layout() -> void:
	if not is_instance_valid(shell):
		return
	if _pixel_home() or teacher:
		shell.layout_home()
		workspace_progress.refresh_layout()
		if student_gameplay() and Presentation.uses_android_sizing():
			var touch := maxf(48.0, ceilf(48 * Presentation.display_unit(shell)))
			for control in target_buttons:
				if is_instance_valid(control):
					control.custom_minimum_size.y = touch
					control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, touch)
			var answer_field := edit_fields.get("written_response") as Control
			if is_instance_valid(answer_field):
				answer_field.custom_minimum_size.y = touch
		if teacher:
			for target_control in get_tree().get_nodes_in_group("workspace_targets"):
				if is_ancestor_of(target_control):
					target_control.custom_minimum_size.y = 48
		return
	shell.content.custom_minimum_size.x = minf(750, maxf(200, get_viewport_rect().size.x - 78))
	var scale := get_viewport_rect().size.y / maxf(DisplayServer.window_get_size().y, 1)
	var target := maxf(94, ceilf(44 * scale))
	for control in get_tree().get_nodes_in_group("workspace_targets"):
		if is_ancestor_of(control):
			control.custom_minimum_size.y = target
	var area := KeyboardLayout.area_in(get_viewport())
	var viewport := get_viewport_rect()
	shell.offset_left = area.position.x - viewport.position.x
	shell.offset_top = area.position.y - viewport.position.y
	shell.offset_right = area.end.x - viewport.end.x
	shell.offset_bottom = area.end.y - viewport.end.y
	shell.layout_keyboard()

func _teacher_home() -> bool:
	return teacher and route == "home"

func _pixel_home() -> bool:
	return not teacher or route == "home"

func _student_home() -> bool:
	return not teacher and route == "home"

func text_label(value: String, size := 26, color := INK) -> Label:
	if teacher:
		color = Color("333e37") if color == INK else (Color("626953") if color == MUTED else color)
	if _pixel_home() or teacher:
		var pixels := maxi(Presentation.META_PX if size <= 23 else Presentation.BODY_PX, roundi(size * 0.56))
		if not teacher and large_text and size >= 25 and route in ["question","activity_play"]:
			pixels += 4
		return shell.home_text(value, pixels, color, 600 if size >= 31 else 450)
	var label := Label.new()
	if size <= 23:
		label.set_meta("text_role", "metadata")
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	var font := FontVariation.new()
	font.base_font = preload("res://assets/Fredoka.ttf")
	font.variation_opentype = {"wght":600 if size>=31 else 450}
	font.variation_embolden = 1.2 if size>=31 else 0.5
	label.add_theme_font_override("font", font)
	return label

func label(value: String, size := 26, color := INK) -> Label:
	var control := text_label(value, size, color)
	body.add_child(control)
	return control

func style(color: Color, border: Color) -> StyleBoxFlat:
	if _pixel_home() or teacher:
		return shell.home_box(color, border, 16, 0 if teacher else 2, 14)
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(28)
	box.shadow_color = border.darkened(0.15)
	box.shadow_size = 1
	box.shadow_offset = Vector2(0,5)
	box.content_margin_left = 24
	box.content_margin_right = 24
	box.content_margin_top = 22
	box.content_margin_bottom = 22
	return box

func style_option(option: OptionButton) -> void:
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.add_theme_font_size_override("font_size", 16 if teacher else 25)
	option.add_theme_color_override("font_color", INK)
	option.add_theme_color_override("font_hover_color", INK)
	option.add_theme_color_override("font_pressed_color", INK)
	for state in ["normal", "hover", "pressed"]:
		option.add_theme_stylebox_override(state, style(PAPER, Color("d9cbb5")))
	option.add_theme_stylebox_override("focus", style(PAPER, Color("d49e36")))

func button(value: String, action: Callable, secondary := false, parent: Node = null) -> Button:
	if _pixel_home() or teacher:
		var target: Button = shell.home_button(value, action, not secondary)
		if not teacher and (route in _tab_routes() or route == "workspace_settings"):
			# Keep the authored held style and let BaseButton clear it on cancellation.
			target.set_meta("student_tab_press", true)
			target.add_theme_stylebox_override("hover_pressed", target.get_theme_stylebox("pressed"))
		if student_game_detail():
			target.custom_minimum_size.y = maxf(48, target.custom_minimum_size.y)
			if not secondary:
				preload("res://scripts/StudentEntryButton.gd").style(target, true, false, true)
			if large_text:
				target.add_theme_font_size_override("font_size", 20)
		if not teacher and route == "progress":
			target.custom_minimum_size.y = maxf(48, target.custom_minimum_size.y)
			if large_text:
				target.add_theme_font_size_override("font_size", 20)
		target.disabled = busy
		Presentation.busy_appearance(target, busy)
		(parent if parent else body).add_child(target)
		if not secondary:
			target.add_to_group("keyboard_primary")
		target_buttons.append(target)
		return target
	var control := Button.new()
	control.text = value
	control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	control.custom_minimum_size.y = 94
	control.add_to_group("workspace_targets")
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.add_theme_font_size_override("font_size", 27)
	var font := FontVariation.new()
	font.base_font = preload("res://assets/Fredoka.ttf")
	font.variation_opentype = {"wght":550}
	font.variation_embolden = 0.8
	control.add_theme_font_override("font", font)
	control.add_theme_color_override("font_color", accent() if secondary else PAPER)
	control.add_theme_color_override("font_hover_color", accent() if secondary else PAPER)
	control.add_theme_color_override("font_pressed_color", accent() if secondary else PAPER)
	control.add_theme_stylebox_override("normal", style(PAPER if secondary else accent(), Color("d9cbb5") if secondary else accent().darkened(0.15)))
	control.add_theme_stylebox_override("hover", control.get_theme_stylebox("normal"))
	control.add_theme_stylebox_override("pressed", style(Color("f0e5d2") if secondary else accent().darkened(0.15), accent()))
	control.add_theme_stylebox_override("focus", style(Color.TRANSPARENT, Color("d49e36")))
	GameAudio.tag_button(control)
	control.pressed.connect(action)
	control.disabled = busy
	Presentation.busy_appearance(control, busy)
	(parent if parent else body).add_child(control)
	if not secondary:
		control.add_to_group("keyboard_primary")
	target_buttons.append(control)
	return control

func card(title: String, description: String, action := Callable(), cta := "", title_icon: Texture2D = null, cta_icon: Texture2D = null) -> Label:
	if not teacher and Backend.offline_enabled():
		for item in data.get("lessons", []):
			if item.content.title == title:
				description = (description + "\n" + Backend.offline_store.status(item.id)).strip_edges()
				break
	var panel := PanelContainer.new()
	if _student_home():
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", style(PAPER, Color("ded3b5")))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8 if teacher else 18)
	panel.add_child(column)
	var heading := text_label(title, 33, accent())
	if title_icon:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(UiIcon.art(title_icon, 26))
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(heading)
		column.add_child(line)
	else:
		column.add_child(heading)
	if not description.is_empty():
		column.add_child(text_label(description, 25, MUTED))
	if action.is_valid():
		var target := button(cta, action, false, column)
		if cta_icon:
			UiIcon.button(target, cta_icon, 20, true)
	body.add_child(panel)
	return heading

func result_card(title: String, description: String, kind := "neutral", icon: Texture2D = null) -> void:
	var heading := card(title, description, Callable(), "", icon)
	heading.add_theme_color_override("font_color", Presentation.ink(kind))
	var panel := body.get_child(body.get_child_count()-1) as PanelContainer
	panel.set_meta("result_kind", kind)
	panel.add_theme_stylebox_override("panel", style(Presentation.fill(kind), Presentation.ink(kind)))
	var column := panel.get_child(0)
	for child in column.get_children():
		if child is Label:
			child.add_theme_color_override("font_color", Presentation.ink(kind))

func feedback_card(answer: Dictionary, description: String) -> Control:
	var kind := Presentation.feedback_kind(answer)
	var icon: Texture2D = {"correct": UiIcon.CHECK, "review": UiIcon.RETRY}.get(kind, UiIcon.UNSELECTED)
	if answer.get("timeout", false):
		icon = preload("res://assets/workspace/notification-icons/timeout.png")
	result_card(Presentation.feedback_title(answer, false), description, kind, icon)
	var feedback := body.get_child(-1) as Control
	feedback.name = "AnswerFeedback"
	return feedback

func select_button(control: Button, selected: bool) -> void:
	control.toggle_mode = true
	control.set_pressed_no_signal(selected)
	control.accessibility_name = control.text
	if selected:
		var selected_style := style(Color("eee0f8"), accent())
		for state in ["normal", "hover", "pressed"]:
			control.add_theme_stylebox_override(state, selected_style)

func choice_card(control: Button, caption: String, selected: bool) -> void:
	control.text = caption
	UiIcon.button(control, UiIcon.CHECK if selected else UiIcon.UNSELECTED)
	control.alignment = HORIZONTAL_ALIGNMENT_LEFT
	control.custom_minimum_size.y = 48
	control.toggle_mode = true
	control.set_pressed_no_signal(selected)
	control.accessibility_name = caption
	if student_gameplay():
		student_ui.game_tile(control, selected)
		return
	var fill := Color("eee4fa") if selected else Color("fffdf6")
	var border := accent() if selected else Color("d9ccb5")
	var normal: StyleBoxFlat = shell.home_box(fill, border, 13, 2, 14)
	var pressed: StyleBoxFlat = shell.home_box(Color("eee4fa"), border, 13, 0, 14)
	control.add_theme_stylebox_override("normal", normal)
	control.add_theme_stylebox_override("hover", normal)
	control.add_theme_stylebox_override("pressed", pressed)

func activity_progress(completed: int, total: int, parent: Node = null) -> void:
	var meter := ProgressBar.new()
	meter.name = "ActivityProgress"
	meter.min_value = 0
	meter.max_value = maxi(1, total)
	meter.value = completed
	meter.show_percentage = false
	meter.accessibility_name = "Naitalang sagot: %s sa %s" % [completed, total]
	meter.custom_minimum_size.y = 14
	if not teacher:
		var game := student_gameplay()
		meter.custom_minimum_size.y = 6 if game else 5
		meter.add_theme_stylebox_override("background",shell.home_box(Color("e6d8f3") if game else Color("e9dfd2"),Color.TRANSPARENT,4,0,0))
		meter.add_theme_stylebox_override("fill",shell.home_box(Color("7644c6") if game else Color("8d6aaf"),Color.TRANSPARENT,4,0,0))
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else body).add_child(meter)

func field(id: String, title: String, value := "", multiline := false, parent: Node = null, track_changes := true) -> Control:
	var container := parent if parent else body
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 6)
	container.add_child(group)
	container = group
	var caption := text_label(title, 24)
	container.add_child(caption)
	var input: Control
	if multiline:
		var edit := TextEdit.new()
		edit.text = value
		edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		edit.custom_minimum_size.y = 170
		if track_changes:
			edit.text_changed.connect(func(): dirty = true)
		input = edit
	else:
		var edit := LineEdit.new()
		edit.text = value
		edit.max_length = 1000
		edit.custom_minimum_size.y = 48
		if track_changes:
			edit.text_changed.connect(func(_value): dirty = true)
		input = edit
	input.name = id
	input.set_meta("keyboard_label", caption)
	Presentation.style_caret(input, teacher)
	if not multiline:
		input.add_to_group("workspace_targets")
	input.accessibility_name = title
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 16)
	input.add_theme_color_override("font_color", Color("354237") if teacher else INK)
	input.add_theme_stylebox_override("normal", style(Color("fffdf7"), Color("e1d5c1")))
	input.add_theme_stylebox_override("focus", style(Color("fffdf7"), accent()))
	if teacher and route in teacher_ui.ARALIN_FORM_ROUTES:
		caption.add_theme_font_size_override("font_size", 16)
		caption.add_theme_color_override("font_color", Color("443354"))
		input.add_theme_stylebox_override("normal", shell.home_box(Color("fffef8"), Color("cbd3bf"), 12, 0, 12))
		input.add_theme_stylebox_override("focus", shell.home_box(Color("fffef8"), Color("8d6136"), 12, 0, 12))
		if input is LineEdit:
			input.add_theme_color_override("font_placeholder_color", Color("66735d"))
		if multiline:
			input.custom_minimum_size.y = 100 if id.begins_with("page_") or id == "activity_passage" else 64
	input.editable = not busy
	Presentation.busy_appearance(input, busy)
	container.add_child(input)
	edit_fields[id] = input
	return input

func _navigation_locked() -> bool:
	# Student tabs share the first workspace read. Keep its request lock while
	# letting learners choose which tab will show the completed response.
	return busy and (teacher or not loading or _request_blocks_view or _request_progress.is_empty())

func _set_busy(value: bool) -> void:
	busy = value
	if is_instance_valid(_teacher_refresh_button):
		_teacher_refresh_button.disabled = value
		Presentation.busy_appearance(_teacher_refresh_button, value)
	for control in target_buttons:
		if is_instance_valid(control):
			control.disabled = value or bool(control.get_meta("blocked", false)) or control.name == "ConfirmPublication" and not publish_approved or control.name == "TeacherClassSelector" and route in ["publish", "account_review", "account_pending", "account_credentials", "publication_done"]
			Presentation.busy_appearance(control, value)
	if is_instance_valid(shell):
		var navigation_locked := _navigation_locked()
		for control in shell.header.find_children("*", "Button", true, false):
			control.disabled = navigation_locked
			Presentation.busy_appearance(control, navigation_locked)
		if shell.full_screen_student and is_instance_valid(shell.compact_header):
			for control in shell.compact_header.find_children("*", "Button", true, false):
				control.disabled = navigation_locked
				Presentation.busy_appearance(control, navigation_locked)
		if is_instance_valid(shell.tabs):
			for control in shell.tabs.get_children():
				control.disabled = navigation_locked
				Presentation.busy_appearance(control, navigation_locked)
	for control in edit_fields.values():
		if control is LineEdit or control is TextEdit:
			control.editable = not value
		elif control is BaseButton:
			control.disabled = value
		Presentation.busy_appearance(control, value)

func _update_workspace_progress() -> void:
	if not is_instance_valid(workspace_progress):
		return
	var message := _request_progress
	if message.is_empty() and teacher and _teacher_reads.has(_teacher_key()):
		message = "Ina-update ang tala ng klase."
	var loading_content := loading or (route == "reports" and report.is_empty() and not _teacher_report_loading.is_empty())
	if loading_content and not _request_blocks_view:
		message = ""
	workspace_progress.present(message, _request_blocks_view)

func begin_request(message: String, blocking := true) -> void:
	_request_progress = message
	_request_blocks_view = blocking
	_set_busy(true)
	_update_workspace_progress()

func end_request() -> void:
	_request_progress = ""
	_request_blocks_view = false
	_update_workspace_progress()
	_set_busy(false)

func request(payload: Dictionary, accounts := false) -> Dictionary:
	var current := generation
	var class_id := str(payload.get("class_id", selected_class.get("id", "")))
	var changes_classes: bool = payload.get("action", "") in ["create_class", "rename_class", "archive_class", "reactivate_class", "restore_class"]
	var mutation: bool = teacher and payload.get("action", "") not in ["classes", "workspace", "report", "validate_roster", "roster_history", "roster_status", "operation_status"]
	if mutation:
		teacher_data.invalidate(class_id, changes_classes)
	var action: String = payload.get("action", "")
	var message: String = {
		"workspace": "Ina-update ang iyong workspace.",
		"reading": "Itinatala ang iyong pagbasa.",
		"answer": "Ipinapasa ang iyong sagot.",
		"submit_activity": "Ipinapasa ang iyong sagot.",
		"save_draft": "Sine-save ang draft.",
		"publish": "Ibinabahagi ang aralin.",
		"save_revision": "Sine-save ang mga pagbabago.",
		"publish_revision": "Inilalathala ang mga pagbabago.",
		"operation_status": "Sinusuri ang katayuan ng kahilingan.",
		"update_student_avatar": "Sine-save ang avatar.",
	}.get(action, "Pinoproseso ang iyong kahilingan.")
	begin_request(message, action not in ["workspace", "classes", "report"])
	var result: Dictionary = await Backend.account(payload) if accounts else await Backend.learning(payload)
	if not is_inside_tree() or current != generation:
		return {"error": {"code": "cancelled", "message": "Kinansela ang kahilingan."}}
	end_request()
	if teacher and not result.has("error"):
		if mutation or payload.get("action", "") == "operation_status" and result.get("confirmed", false):
			teacher_data.invalidate(class_id, changes_classes or payload.get("action", "") == "operation_status")
			teacher_data.patch(result.get("result", {}) if action == "operation_status" else result, class_id)
	if result.has("error"):
		error_message = str(result.error.get("message", "Hindi makakonekta."))
	else:
		error_message = ""
	if result.has("error") and result.error.get("code", "") not in ["session_invalid", "session_expired", "cancelled"]:
		var uncertain: bool = result.error.get("code", "") in ["unconfirmed", "response", "service_unavailable", "provider", "network"]
		if not uncertain or (pending.is_empty() and lifecycle_pending.is_empty() and native_accounts.operation.is_empty()):
			notify(error_message, "warning" if uncertain else "error", "Hindi pa kumpirmado" if uncertain else "Hindi makumpleto", {"cue":"pending"} if uncertain else {})
	if not result.has("error"):
		var success: String = {"create_class":"Nagawa na ang klase.", "rename_class":"Napalitan na ang pangalan ng klase.", "archive_class":"Na-archive na ang klase. Mananatili ang mga ulat.", "restore_class":"Naibalik na ang klase.", "deactivate_student":"Na-deactivate na ang account.", "reactivate_student":"Naibalik na ang access ng mag-aaral."}.get(payload.get("action", ""), "")
		if not success.is_empty():
			notify(success, "success", "Tagumpay", {"persistent":true, "event":"confirmed:" + str(payload.get("operation_id", "")), "once":true})
	return result

func retry_sync() -> void:
	await refresh(true)

func refresh(retry_parked := false) -> void:
	if busy:
		return
	if teacher:
		await _refresh_teacher()
		return
	var resolving_voice: bool = route == "activity_play" and activity_ui.voice_write_pending()
	var home_scroll: int = shell.scroll.scroll_vertical if _student_home() and is_instance_valid(shell) else 0
	selected_class = Backend.classroom.duplicate(true)
	if selected_class.is_empty():
		loading = false
		data = {}
		render()
		return
	var payload := {"action": "workspace", "class_id": selected_class.id}
	if retry_parked and Backend.offline_enabled():
		payload.retry_conflicts = true
	var response := await request(payload)
	if not is_inside_tree() or response.get("error", {}).get("code", "") == "cancelled":
		return
	_student_fresh_until = 0
	if not response.has("error"):
		data = response
		_student_fresh_until = Time.get_ticks_msec() + teacher_data.FRESH_MS
		if not teacher and Backend.offline_enabled():
			if not lesson.is_empty():
				for current_lesson in data.get("lessons", []):
					if current_lesson.id == lesson.id:
						lesson = current_lesson
						attempt = attempt_for(lesson.id)
				if not activity_ui.activity.is_empty():
					var current_attempt: Dictionary = Backend.offline_store.find_record(data, "activity_attempts", lesson.id, activity_ui.activity.id)
					var current_id: String = Backend.offline_store.state.bindings.get(activity_ui.record.get("id", ""), activity_ui.record.get("id", ""))
					for candidate in data.get("activity_attempts", []):
						if candidate.id == current_id:
							current_attempt = candidate
					if not current_attempt.is_empty():
						activity_ui.accept({"activity_attempt":current_attempt,"server_time":""})
		if route in ["overview", "reader", "question", "review", "activity_ready", "activity_play", "activity_result", "activity_cards"] and not lesson.is_empty() and not allow_lesson(lesson):
			read_aloud.clear()
			route = "lessons"
		if not teacher and Backend.offline_enabled():
			accept_achievements({"new_achievements": Backend.offline_store.take_synced_achievements()})
		for award in data.get("achievements", []):
			achievement_seen[award.achievement_id] = true
	else:
		data = {}
	loading = false
	if resolving_voice and route == "activity_play" and not activity_ui.voice_write_pending() and activity_ui.voice_accepted():
		await activity_ui.next_item()
		return
	render()
	if _student_home() and not response.has("error"):
		_restore_home_scroll(home_scroll)

func _restore_home_scroll(value: int) -> void:
	var frame := shell
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(frame) and frame == shell and _student_home():
		frame.scroll.scroll_vertical = value

func _tab_routes() -> Array:
	return ["home", "classes", "lessons", "reports", "profile"] if teacher else ["home", "lessons", "games", "progress", "profile"]

func open_account_tab(destination: String, focus_tab := false) -> void:
	if _navigation_locked() or route == destination:
		return
	guard(func():
		route = destination
		render()
		if focus_tab:
			var target := body.find_child("AccountSettingsTab" if destination == "workspace_settings" else "AccountProfileTab", true, false) as Button
			if target:
				Motion.transfer_focus.call_deferred(target))

func _account_tabs() -> void:
	var row := HBoxContainer.new()
	row.name = "AccountTabs"
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	for destination in ["profile", "workspace_settings"]:
		var settings: bool = destination == "workspace_settings"
		var selected: bool = route == destination
		var label_text := "Mga setting" if settings else "Profile"
		var target := button(label_text, func():
			var tab_button := row.get_node("AccountSettingsTab" if settings else "AccountProfileTab") as Button
			tab_button.set_pressed_no_signal(selected)
			open_account_tab(destination, true), true, row)
		target.name = "AccountSettingsTab" if settings else "AccountProfileTab"
		target.accessibility_name = label_text
		target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		target.custom_minimum_size.y = 48
		target.toggle_mode = true
		target.set_pressed_no_signal(selected)
		if selected:
			var fill := Color("e7efdc") if teacher else Color("efe5f8")
			var active: StyleBoxFlat = shell.home_box(fill, accent(), 12, 0, 8)
			for state in ["normal", "hover", "pressed", "hover_pressed"]:
				target.add_theme_stylebox_override(state, active)

func navigate(destination: int) -> void:
	if _navigation_locked():
		return
	var routes := _tab_routes()
	# A selected root is already open; detail routes still navigate normally.
	if destination >= 0 and destination < routes.size() and route == routes[destination] and not (teacher and route == "reports" and report.has("lesson")):
		return
	if route == "workspace_settings" and destination in [-1, 4]:
		open_account_tab("profile")
		return
	if not teacher and route == "account_password" and destination < 0:
		open_account_tab("workspace_settings")
		return
	if route == "activity_editor":
		activity_editor.collect()
		popup("Bumalik sa draft?", "Isama muna ang laro upang mapanatili ang iyong pagbabago.", activity_editor.keep)
		return
	if activity_ui.preview and route.begins_with("activity_"):
		activity_ui.preview = false
		route = "games" if editor.get("published", false) and editor.content.get("kind", "lesson") == "game" else "editor"
		render()
		return
	if _student_full_screen():
		await guard(func(): await _navigate_student_detail(destination))
		return
	if route == "activity_play" and not activity_ui.preview and activity_ui.record.get("state") == "active":
		await activity_ui.control("pause_activity")
	if destination<0 and route == "preview":
		preview = false
		route = preview_return if not preview_return.is_empty() else ("lessons" if editor.get("published",false) else "editor")
		preview_return = ""
		render()
		return
	if teacher and route == "reports" and destination < 0 and _report_is_activity():
		await _teacher_load_report(_teacher_report_payload({}))
		return
	if destination<0 and route == "report_detail":
		route = "reports"
		render()
		return
	if destination<0 and route == "publish":
		route = "editor"
		render()
		return
	if teacher and destination < 0 and route == "editor" and editor.get("is_revision", false):
		await guard(func():
			for draft in data.get("drafts", []):
				if draft.id == editor.id:
					editor = draft.duplicate(true)
					teacher_ui.open_route("teacher_lesson")
					return
			teacher_ui.open_route("lessons"))
		return
	if teacher and destination < 0:
		var returns := {"class_hub":"classes","roster":"class_hub","student_account":"roster","class_settings":"class_hub","class_create":"classes","teacher_lesson":"lessons","teacher_guide":"profile","publication_done":"lessons","account_create":"roster","account_review":"account_create","account_history":"roster"}
		if returns.has(route):
			if route == "account_review":
				route = "account_create"
				render()
			else:
				teacher_ui.open_route(returns[route])
			return
	guard(func(): _navigate_now(destination))

func _navigate_student_detail(destination: int) -> void:
	if route == "activity_play" and activity_ui.record.get("state") == "active":
		if not activity_ui.voice_write_pending():
			await activity_ui.control("pause_activity")
			if not is_inside_tree() or route != "activity_play" or not pending.is_empty() or activity_ui.record.get("state") == "active":
				return
	if destination >= 0:
		await _navigate_now(destination)
		return
	var previous: String = {
		"reader": "overview",
		"overview": _lesson_return,
		"activity_cards": "activity_result",
	}.get(route, _game_return)
	if previous in ["overview", "activity_result"]:
		route = previous
		render()
	else:
		await _navigate_now(_tab_routes().find(previous))

func _navigate_now(destination: int) -> void:
	var reuse_student_data := not teacher and destination >= 0 and (route in _tab_routes() or route == "workspace_settings") and not data.is_empty() and selected_class == Backend.classroom and error_message.is_empty() and Time.get_ticks_msec() < _student_fresh_until
	native_accounts.credentials = []
	preview_return = ""
	var previous_class := selected_class.duplicate(true)
	if teacher and destination in [0,2,4] and not selected_class.get("active", true):
		_teacher_save_class_view()
		selected_class = {}
		for available in classes:
			if available.get("active", true):
				selected_class = available
				break
	if teacher and previous_class.get("id", "") != selected_class.get("id", ""):
		_teacher_restore_class_view()
	preview = false
	selected_choice = -1
	if destination < 0:
		route = "lessons" if teacher or route == "overview" else "overview"
		if lesson.is_empty() or teacher:
			tab = 2 if teacher else 1
		else:
			tab = 1
	else:
		tab = destination
		route = _tab_routes()[tab]
	dirty = false
	if teacher:
		if destination == 3:
			_show_report_picker()
		_teacher_use_cached()
	render()
	if route != "overview" and not reuse_student_data:
		await refresh()

func guard(action: Callable) -> void:
	if not native_accounts.credentials.is_empty():
		popup("Tapos na ang pribadong handoff?", "Mawawala ang temporary password kapag umalis ka. Ibigay muna ito nang pribado sa mag-aaral.", action, "Tapos na ang handoff", "Manatili rito")
	elif not native_accounts.operation.is_empty():
		popup("May hindi pa kumpirmadong account request", "Ipagpatuloy muna ang parehong kahilingan.", native_accounts.retry_operation)
	elif not lifecycle_pending.is_empty():
		popup("May hindi pa kumpirmadong pagbabago", "Suriin muna ang katayuan ng klase bago umalis.", check_lifecycle)
	elif not pending.is_empty():
		popup("May hindi pa kumpirmadong save", "Suriin muna ang katayuan bago umalis sa gawaing ito.", func(): check_pending())
	elif dirty or selected_choice >= 0:
		popup("Iwan ang hindi pa naipapasa?", "Mawawala ang hindi pa naka-save na pagbabago o napiling sagot.", func():
			dirty = false
			selected_choice = -1
			action.call())
	else:
		await action.call()

func notify(message: String, kind := "information", heading := "", options := {}) -> void:
	var title: String = heading if not heading.is_empty() else {"error":"Hindi makumpleto", "warning":"Paalala", "success":"Tagumpay"}.get(kind, "Paalala")
	if kind == "answer_feedback" and student_gameplay():
		options = options.duplicate()
		options["student_game_feedback"] = true
		options["large_text"] = large_text
	Notifications.show_message(self, kind, title, message, options)

func validation(errors: Dictionary) -> void:
	var messages: Array[String] = []
	for id in errors:
		messages.append(str(errors[id]))
		if edit_fields.has(id):
			edit_fields[id].add_theme_stylebox_override("normal", style(Color("fff8f3"), Color("b44035")))
	var first: String = str(errors.keys()[0])
	var restore_focus := func():
		if edit_fields.has(first) and is_instance_valid(edit_fields[first]):
			edit_fields[first].grab_focus()
	notify("\n\n".join(messages), "error", "Suriin ang iyong inilagay", {"action_text":"Ayusin ang detalye", "action":restore_focus, "dismiss":restore_focus})

func popup(title: String, message: String, action: Callable, action_text := "", cancel_text := "Bumalik") -> void:
	var text := action_text
	if text.is_empty():
		if title.begins_with("I-reset"):
			text = "Gumawa ng bagong password"
		elif title.begins_with("I-archive"):
			text = "I-archive ang klase"
		elif title.begins_with("Alisin"):
			text = "Alisin ang laro"
		elif title.begins_with("Iwan"):
			text = "Umalis nang hindi sine-save"
		elif title.begins_with("Mag-sign out"):
			text = "Mag-sign out"
		elif title.begins_with("May hindi pa kumpirmadong account"):
			text = "Ipagpatuloy ang kahilingan"
		elif title.begins_with("May hindi pa kumpirmad"):
			text = "Suriin ang katayuan"
		elif title.begins_with("Bumalik sa draft"):
			text = "Isama sa draft"
		elif title.begins_with("Bago gamitin"):
			text = "Humiling ng pahintulot"
		else:
			text = "Kumpirmahin"
	Notifications.show_message(self, "confirmation", title, message, {"action_text":text, "action":action, "cancel_text":cancel_text, "cancel":_restore_recovery_notice, "destructive":text in ["I-archive ang klase", "I-deactivate ang account", "Alisin ang laro", "Gumawa ng bagong password", "Umalis nang hindi sine-save", "Burahin ang gawain at mag-sign out"]})
	Notifications._present()
	confirm = Notifications.current

func _restore_recovery_notice() -> void:
	if not native_accounts.operation.is_empty():
		native_accounts.pending_notice()
	elif not pending.is_empty() or not lifecycle_pending.is_empty():
		render()

func render() -> void:
	_render_content()
	if teacher and is_inside_tree() and is_instance_valid(_teacher_toolbar):
		preload("res://scripts/TeacherDesk.gd").apply(self)

func _render_content() -> void:
	call_deferred("_present_motion")
	if not is_inside_tree():
		return
	if teacher:
		match route:
			"home": tab = 0
			"classes", "class_hub", "class_create", "class_settings", "roster", "student_account", "account_create", "account_review", "account_pending", "account_credentials", "account_history": tab = 1
			"lessons", "games", "editor", "preview", "publish", "teacher_lesson", "publication_done", "activity_editor", "activity_ready", "activity_play", "activity_result", "activity_cards": tab = 2
			"reports", "report_detail": tab = 3
			"profile", "workspace_settings", "teacher_guide", "account_password": tab = 4
	else:
		if route in ["reader","overview"]:
			tab = 1
		elif route in ["question","review","activity_ready","activity_play","activity_result","activity_cards"]:
			tab = 2
		elif route in ["profile", "workspace_settings", "account_password"]:
			tab = 4
	var audio_context := ""
	if not teacher and not preview and not loading:
		audio_context = "reading" if route == "reader" else ("game" if route in ["games", "question", "review", "activity_ready", "activity_play", "activity_result", "activity_cards"] else "home")
	GameAudio.set_context(audio_context, self)
	if not teacher:
		Narration.set_context(_narration_context())
	var keep_answer: bool = not preview and not teacher and not loading and read_aloud.dictating_answer and read_aloud.context == activity_ui.voice_context()
	if not keep_answer and (route != "reader" or preview or teacher or loading or not pending.is_empty()):
		read_aloud.clear()
	var reuse_teacher: bool = teacher and is_instance_valid(shell) and shell.teacher_home
	var reuse_student: bool = not teacher and is_instance_valid(shell) and shell.student_remake
	if reuse_teacher:
		var previous_selector := _teacher_toolbar.get_node_or_null("TeacherClassContext")
		if previous_selector:
			_teacher_toolbar.remove_child(previous_selector)
			previous_selector.queue_free()
		if not _teacher_view_key.is_empty() and not _teacher_restoring_scroll:
			_teacher_scroll[_teacher_view_key] = shell.scroll.scroll_vertical
		for child in shell.content.get_children():
			shell.content.remove_child(child)
			child.queue_free()
	elif not reuse_student:
		for child in get_children():
			if child == read_aloud:
				continue
			remove_child(child)
			child.queue_free()
		var bg := ColorRect.new()
		bg.color = Color("fbf8ed") if teacher else Color("fff9eb")
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)
	edit_fields.clear()
	target_buttons.clear()
	var focus := route in ["editor", "preview", "reader", "question", "publish", "review", "overview", "report_detail", "activity_ready", "activity_play", "activity_result", "activity_cards", "activity_editor", "account_create", "account_review", "account_pending", "account_credentials", "account_history", "account_password", "class_hub", "roster", "student_account", "class_settings", "class_create", "teacher_lesson", "teacher_guide", "publication_done"]
	var title := "Kumusta, " + str(Backend.profile.get("display_name", Backend.profile.get("first_name", "kaibigan"))) + "!"
	if route != "home":
		title = {"classes":"Ang iyong klase", "lessons":"Mga aralin", "games":"Laro", "progress":"Ang aking progreso", "reports":"Pag-unlad ng klase", "profile":"Ang aking account", "editor":"Ihanda ang aralin", "preview":"Silip ng mag-aaral", "publish":"Ibahagi sa klase", "reader":"Oras ng pagbasa", "question":"Pili-salita", "review":"Balikan ang mga sagot", "overview":"Ang iyong aralin", "report_detail":"Tala ng mag-aaral"}.get(route, "Laro’t Wika")
	if teacher and route != "home":
		title = {"classes":"Mga klase ko","class_hub":"Ang iyong klase","roster":"Mga mag-aaral","student_account":"Account ng mag-aaral","class_settings":"Pamahalaan ang klase","class_create":"Bagong klase","teacher_lesson":"Detalye ng aralin","teacher_guide":"Gabay sa guro","publication_done":"Naibahagi na!","profile":"Ang iyong account"}.get(route,title)
	if _teacher_home():
		title = str(Backend.profile.get("display_name", "Guro"))
	if route.begins_with("activity_"):
		title = "Ihanda ang laro" if route == "activity_editor" else "Oras ng laro"
	elif route == "editor" and editor.get("content", {}).get("kind", "lesson") == "game":
		title = "Ihanda ang laro"
	elif route.begins_with("account_"):
		title = {"account_create":"Bagong mag-aaral", "account_review":"Suriin ang account", "account_pending":"Katayuan ng account", "account_credentials":"Pribadong password", "account_history":"Mga account request", "account_password":"Palitan ang password"}.get(route, "Account")
	if not teacher:
		title = {"lessons":"Mga aralin mo","games":"Matuto sa paglalaro","progress":"Ang iyong progreso","reader":"Tuklasin ang kuwento","review":"Resulta","activity_result":"Resulta"}.get(route,title)
		if route in ["activity_ready", "activity_play", "activity_cards"]:
			title = activity_ui.NAMES.get(activity_ui.activity.get("mode", ""), title)
	var subtitle := "Gumabay sa pagkatuto." if teacher else ("Oras ng pagbasa" if route == "reader" else "Ang iyong paglalakbay")
	var account_page := route in ["profile", "workspace_settings"]
	if route == "workspace_settings":
		title = "Mga setting"
	var full_screen_student := _student_full_screen()
	var compact_student := full_screen_student or (not teacher and (account_page or route in ["lessons", "overview", "games", "progress"]))
	if reuse_student:
		shell.update_student(title, subtitle, tab, focus, navigate, _student_home(), compact_student)
	elif reuse_teacher:
		shell.update_teacher(title, tab, focus, _teacher_home())
	else:
		shell = load("res://scripts/WorkspaceFrame.gd").new()
		add_child(shell)
		shell.build(teacher, title, subtitle, tab, focus, navigate, _student_home(), _teacher_home(), not teacher, compact_student)
		# A Node2D keeps this overlay out of the shell's container layout while
		# inheriting its safe area position and responsive scale.
		var progress_layer := Node2D.new()
		shell.add_child(progress_layer)
		workspace_progress = Progress.new()
		workspace_progress.name = "WorkspaceProgress"
		workspace_progress.accent = accent()
		progress_layer.add_child(workspace_progress)
		var progress := workspace_progress
		var frame := shell
		frame.resized.connect(func(): progress.size = frame.size)
		progress.size = frame.size
		if teacher:
			_build_teacher_toolbar()
			shell.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	var class_detail: bool = teacher and route in teacher_ui.DETAIL_ROUTES
	var aralin_task: bool = teacher and (route in teacher_ui.ARALIN_TASK_ROUTES or (activity_ui.preview and route.begins_with("activity_")))
	if class_detail and route == "class_hub":
		title = str(selected_class.get("name", title))
	shell.configure_keyboard_header(title, navigate.bind(-1) if focus else Callable(), not (teacher and route == "account_credentials"), full_screen_student)
	if is_instance_valid(shell.compact_header):
		shell.compact_header.gameplay = student_gameplay()
	if teacher:
		shell.teacher_classroom_page = route if route in ["classes", "class_create", "class_hub"] else ("detail" if class_detail or aralin_task or account_page or route in ["lessons", "teacher_lesson", "reports", "report_detail", "teacher_guide"] else "")
		_teacher_view_key = _teacher_key()
		_teacher_refresh_deferred = false
		_teacher_restoring_scroll = true
		_teacher_restore_scroll.call_deferred(_teacher_view_key)
		_teacher_toolbar.visible = not loading and (not aralin_task or route == "games") and not account_page and route not in ["account_credentials", "account_password", "account_pending", "report_detail", "teacher_guide"]
		_configure_teacher_refresh_button()
		_update_teacher_read_status()
	_layout()
	_update_workspace_progress()
	_set_busy(busy)
	body = shell.content
	var game_sync_needed := false
	if _student_home():
		student_ui.home_welcome(title)
	elif not teacher:
		if route == "lessons":
			student_ui.compact_heading("Mga aralin", "irah")
		elif route == "games":
			student_ui.compact_heading("Mga laro", "jeremia")
		elif route == "progress":
			student_ui.compact_heading("Ang aking progreso", "lein")
		elif account_page:
			student_ui.account_heading()
		if Backend.offline_enabled() and not account_page and route != "progress":
			var store = Backend.offline_store
			if route == "games":
				student_ui.copy(body, "Offline · Mga na-download na laro lang" if store.offline else "Online · Awtomatikong dina-download ang mga laro", 18 if large_text else 15)
			elif not student_game_detail():
				label("Offline · Mga na-download na aralin lang" if store.offline else "Online · Awtomatikong dina-download ang mga aralin", 20, MUTED)
			if store.waiting_count() > 0:
				label("%s kahilingan ang naka-save sa device at naghihintay ng sync." % store.waiting_count(), 20, MUTED)
			for conflict in store.state.get("conflicts", []):
				label(str(conflict), 20, MUTED)
			if not store.download_error.is_empty() or not store.storage_error.is_empty():
				label(store.storage_error if not store.storage_error.is_empty() else store.download_error, 20, MUTED)
			if student_game_detail():
				game_sync_needed = store.offline or store.pending_count() > 0 or not store.download_error.is_empty() or not store.storage_error.is_empty()
			else:
				button("Suriin ang download / Mag-sync muli", retry_sync, true)
	if Backend.fixture_mode and not _student_home() and not account_page and (teacher or route != "progress"):
		label("LOCAL FIXTURE · FICTIONAL CONTENT", 18, accent())
	if loading:
		show_loading_status()
		return
	if not pending.is_empty():
		notify("Hindi pa kumpirmado kung naitala ang ginawa mo. Suriin ang parehong kahilingan.", "warning", "Hindi pa kumpirmado", {"cue":"pending", "required":true, "event":"pending:" + str(pending.get("operation_id", "")), "action_text":"Suriin ang katayuan", "action":check_pending, "cancel_text":"Mag-sign out", "cancel":sign_out})
		return
	if not lifecycle_pending.is_empty():
		notify("Suriin ang katayuan ng parehong kahilingan bago magpatuloy.", "warning", "Hindi pa kumpirmado", {"cue":"pending", "required":true, "event":"lifecycle:" + str(lifecycle_pending.get("operation_id", "")), "action_text":"Suriin ang katayuan", "action":check_lifecycle, "cancel_text":"Mag-sign out", "cancel":sign_out})
		return
	if not error_message.is_empty() and not account_page and route != "account_password":
		if _teacher_home() and data.is_empty():
			var recovery := _teacher_mission(body, "Koneksyon", "home", "Hindi mabuksan ang workspace", error_message, _teacher_manual_refresh, "Subukan muli")
			button("Mag-sign out", sign_out, true, recovery)
			return
		if _student_home() and (data.is_empty() or selected_class.is_empty()):
			student_ui.home_panel("Hindi mabuksan ang Home", "Suriin ang koneksyon at subukan muli.", refresh, "Subukan muli")
			button("Mag-sign out", sign_out, true)
			return
		if not _student_home():
			UiIcon.button(button("Subukan muli", refresh, true), UiIcon.RETRY)
		if data.is_empty():
			button("Mag-sign out", sign_out, true)
			return
	if route.begins_with("account_"):
		if teacher and not class_detail and not selected_class.is_empty():
			_teacher_class_badge()
		if teacher and route == "account_credentials":
			shell.tabs.get_parent().visible = false
		native_accounts.render()
		_set_busy(busy)
		return
	if account_page:
		_account_tabs()
		if route == "workspace_settings":
			if teacher:
				teacher_ui.workspace_settings()
			else:
				student_ui.workspace_settings()
		else:
			show_profile()
			if not teacher:
				show_achievement_notices()
		return
	if selected_class.is_empty() and _teacher_home():
		_teacher_onboarding()
		return
	if teacher and route in ["classes", "class_create", "teacher_guide"]:
		if route == "classes":
			teacher_ui.class_list()
		elif route == "class_create":
			class_form()
		else:
			teacher_ui.guide()
		_layout()
		return
	if selected_class.is_empty():
		if _student_home():
			student_ui.home_panel("Hindi available ang klase", "Lumapit sa iyong guro para sa tulong.")
			return
		if teacher and route in ["lessons", "reports"]:
			teacher_ui.detail_card("Gumawa muna ng klase", "Ihanda ang klase upang makapagbahagi ng aralin.")
		else:
			card("Gumawa muna ng klase" if teacher else "Hindi available ang klase", "Ihanda ang klase upang makapagbahagi ng aralin." if teacher else "Lumapit sa iyong guro para sa tulong.")
		if teacher:
			class_form()
		return
	if teacher and not class_detail and not aralin_task and route not in ["profile", "classes", "class_create", "teacher_guide", "lessons", "teacher_lesson", "reports", "report_detail"]:
		_teacher_class_badge()
	elif _teacher_home():
		_teacher_class_badge()
	elif not teacher and route in ["classes", "reports"]:
		button(str(selected_class.get("name", "Klase")), func(): navigate(4), true)
	match route:
		"class_hub": teacher_ui.hub()
		"roster": teacher_ui.roster()
		"student_account": teacher_ui.student_account()
		"class_settings": teacher_ui.settings()
		"teacher_lesson": teacher_ui.lesson_detail()
		"publication_done": teacher_ui.published()
		"activity_ready": activity_ui.ready()
		"activity_play": activity_ui.play()
		"activity_result": activity_ui.results()
		"activity_cards": activity_ui.cards()
		"activity_editor": activity_editor.show_editor()
		"home":
			show_home()
			if not teacher:
				show_student_home_status()
				if body.has_node("HomeMission"):
					student_ui.home_rewards()
				if data.get("lessons", []).any(func(item): return item.content.get("kind", "lesson") != "game"):
					lesson_trail()
				if Backend.fixture_mode:
					label("LOCAL FIXTURE · FICTIONAL CONTENT", 18, accent())
		"classes": show_classes()
		"lessons": show_lessons()
		"games": show_teacher_games() if teacher else show_games()
		"progress": show_progress()
		"reports": show_reports()
		"editor": show_editor()
		"publish": show_publish()
		"preview", "reader": show_reader()
		"overview": show_overview()
		"question": show_question()
		"review": show_review()
		"report_detail": show_report_detail()
	if game_sync_needed:
		button("Suriin ang download / Mag-sync muli", retry_sync, true)
	if not teacher and route in ["home", "lessons", "games", "overview", "question", "review", "progress", "activity_play", "activity_result", "activity_cards"]:
		show_achievement_notices()
	_layout()
	_set_busy(busy)

const StudentProgression = preload("res://scripts/StudentProgression.gd")

func allow_lesson(item: Dictionary) -> bool:
	if teacher:
		return true
	var prerequisite := StudentProgression.locked_prerequisite(data, item.id)
	if prerequisite.is_empty():
		return true
	notify(StudentProgression.lock_text(prerequisite), "information", "Naka-lock ang aralin")
	return false

func reading_for(id: String) -> Dictionary:
	for item in data.get("reading", []):
		if item.lesson_id == id:
			return item
	return {"page":0,"complete":false}

func attempt_for(id: String) -> Dictionary:
	for item in data.get("attempts", []):
		if item.lesson_id == id:
			return item
	return {}

func show_home() -> void:
	if teacher:
		_show_teacher_home()
		return
	var shared: Array = data.get("lessons", [])
	var lessons := shared.filter(func(item): return item.content.get("kind", "lesson") != "game")
	if lessons.is_empty():
		if shared.any(func(item): return not item.get("_unavailable", false)):
			student_ui.mission("May laro para sa iyo!", "Tuklasin ang larong ibinahagi ng iyong guro.", func(): navigate(2), "Tingnan ang mga laro", "Misyon sa laro")
			return
		if not shared.is_empty():
			student_ui.home_panel("Kailangan pang i-download ang laro", "Kumonekta sa internet para makuha ang laro.", refresh, "Subukan muli")
		elif not error_message.is_empty():
			student_ui.home_panel("Hindi ma-update ang mga aralin", "Subukan muli para makuha ang pinakabagong aralin ng klase.", refresh, "Subukan muli")
		else:
			student_ui.empty_home()
		return
	var needs_download := false
	var has_locked_reading := false
	for item in lessons:
		var reading := reading_for(item.id)
		if item.get("_unavailable", false):
			needs_download = true
			continue
		if reading.complete:
			continue
		if not StudentProgression.locked_prerequisite(data, item.id).is_empty():
			has_locked_reading = true
			continue
		var resuming := int(reading.page) > 0
		var detail := "Pahina %s sa %s" % [int(reading.page) + 1, item.content.pages.size()] if resuming else "Tara, basahin natin ang bagong kuwento!"
		student_ui.mission(item.content.title, detail, func(): open_lesson(item, true), "Ituloy ang pagbasa" if resuming else "Simulan ang pagbasa", "Misyon sa pagbasa")
		return
	for item in lessons:
		if item.get("_unavailable", false) or not reading_for(item.id).complete or not StudentProgression.locked_prerequisite(data, item.id).is_empty():
			continue
		if not item.content.questions.is_empty() and not attempt_for(item.id).get("complete", false):
			student_ui.mission(item.content.title, "Natapos mo na ang pagbasa. Tara, maglaro!", func(): start_game(item), "Maglaro ng Pili-salita", "Misyon sa laro")
			return
		for a in item.content.get("activities", []):
			var done := false
			for recorded in data.get("activity_attempts", []):
				if recorded.lesson_id == item.id and recorded.activity_id == a.id and recorded.complete:
					done = true
			if not done:
				student_ui.mission(item.content.title, "Natapos mo na ang pagbasa. Tara, maglaro!", func(): activity_ui.open(item,a), "Maglaro ng " + str(activity_ui.NAMES[a.mode]), "Misyon sa laro")
				return
	if needs_download:
		student_ui.home_panel("Kailangan pang i-download ang aralin", "Kumonekta sa internet para makuha ang aralin.", refresh, "Subukan muli")
		return
	if has_locked_reading:
		student_ui.mission("May araling naka-lock", "Tingnan kung aling aralin ang kailangan mong tapusin muna.", func(): navigate(1), "Tingnan ang mga aralin", "Landas ng mga aralin")
		return
	student_ui.mission("Mahusay ang iyong pagsisikap!", "Naitala na ang iyong mga gawain. Maaari mong balikan ang mga aralin.", func(): navigate(3), "Tingnan ang progreso", "Natapos ang mga misyon")

func show_student_home_status() -> void:
	var has_retry := body.has_node("HomeStatus")
	if not error_message.is_empty() and not has_retry:
		label("Hindi ma-update ang mga aralin. Ipinapakita ang huling nakuha.", 20, MUTED)
		var retry := button("Subukan muli", refresh, true)
		UiIcon.button(retry, UiIcon.RETRY)
		retry.custom_minimum_size.y = 48
	if not Backend.offline_enabled():
		return
	var store = Backend.offline_store
	if store.offline:
		label("Offline · Mga na-download na aralin lang", 20, MUTED)
	if store.waiting_count() > 0:
		label("%s kahilingan ang naka-save sa device at naghihintay ng sync." % store.waiting_count(), 20, MUTED)
	for conflict in store.state.get("conflicts", []):
		label(str(conflict), 20, MUTED)
	if not store.download_error.is_empty() or not store.storage_error.is_empty():
		label(store.storage_error if not store.storage_error.is_empty() else store.download_error, 20, MUTED)
	if not has_retry and error_message.is_empty():
		button("Suriin ang download / Mag-sync muli", retry_sync, true).custom_minimum_size.y = 48

func lesson_trail() -> void:
	if _student_home():
		_home_trail()
		return
	label("Mga aralin mo", 32, accent())
	var index := 1
	for item in data.get("lessons", []):
		if item.content.get("kind", "lesson") == "game":
			continue
		var reading := reading_for(item.id)
		var detail := ("Natapos ang pagbasa" if reading.complete else "May babasahin") + " · %s pahina" % item.content.pages.size()
		if Backend.offline_enabled():
			detail = (detail + "\n" + Backend.offline_store.status(item.id)).strip_edges()
		card("%02d · %s" % [index,item.content.title], detail, func(): open_lesson(item), "Tingnan ang aralin", null, UiIcon.FORWARD)
		index += 1

func _home_trail() -> void:
	student_ui.lesson_list()

func choose_class() -> void:
	if not busy:
		teacher_ui.open_route("classes")

func class_form() -> void:
	if route in ["class_create", "lessons"] and teacher:
		body.add_child(shell.home_text("Ikaw ang mamamahala sa mga account at aralin ng klaseng ito.", 16, Color("625842")))
		field("class_name", "Pangalan ng bagong klase")
		var caption: Label = edit_fields.class_name.get_meta("keyboard_label")
		caption.add_theme_font_size_override("font_size", 16)
		caption.add_theme_color_override("font_color", Color("443354"))
		_style_teacher_home_primary(button("Gumawa ng klase", create_class))
		return
	label("Ikaw ang mamamahala sa mga account at aralin ng klaseng ito.", 25, MUTED)
	field("class_name", "Pangalan ng bagong klase")
	button("Gumawa ng klase", create_class)

func create_class() -> void:
	if busy:
		return
	var name_value: String = edit_fields.class_name.text.strip_edges()
	if name_value.is_empty() or name_value.length()>100:
		validation({"class_name":"Gumamit ng pangalan na may 1–100 character."})
		return
	# Keep the same request across a lost response.
	if not editor.has("class_request") or editor.get("class_name", "") != name_value:
		editor = {"class_request":_uuid(),"class_name":name_value}
	var result := await request({"action":"create_class","name":name_value,"operation_id":editor.class_request}, true)
	if not result.has("error"):
		dirty = false
		editor = {}
		selected_class = result.class
		route = "class_hub"
		await refresh()

func show_classes() -> void:
	teacher_ui.class_list()

func open_portal() -> void:
	if Backend.portal_url.begins_with("https://") or Backend.portal_url.begins_with("http://127.0.0.1:"):
		OS.shell_open(Backend.portal_url)

func lifecycle(action: String, extra: Dictionary = {}) -> void:
	if busy or not lifecycle_pending.is_empty():
		return
	lifecycle_pending = {"action":action,"class_id":selected_class.id,"operation_id":_uuid()}
	lifecycle_pending.merge(extra)
	var result := await request(lifecycle_pending, true)
	if result.has("error"):
		if result.error.get("code") not in ["unconfirmed","response","service_unavailable","provider","network"]:
			lifecycle_pending = {}
		render()
		return
	lifecycle_pending = {}
	dirty = false
	await refresh()

func check_lifecycle() -> void:
	if busy or lifecycle_pending.is_empty():
		return
	var result := await request({"action":"operation_status","operation_id":lifecycle_pending.operation_id})
	if result.has("error"):
		render()
		return
	if not result.confirmed:
		result = await request(lifecycle_pending,true)
		if result.has("error"):
			render()
			return
	lifecycle_pending = {}
	await refresh()

func activity_summary(recorded: Dictionary) -> String:
	var title: String = activity_ui.NAMES.get(recorded.mode, recorded.mode)
	return title + " · " + _activity_result_text(recorded)

func _activity_result_text(recorded: Dictionary) -> String:
	if recorded.get("pending_sync", false):
		return "Naka-save sa device, naghihintay ng sync"
	if not recorded.complete:
		return "hindi pa natapos"
	if recorded.kind == "practice":
		return "natapos na ang pagsasanay, walang marka"
	if recorded.get("score") == null:
		return "wala pang marka"
	return Presentation.score_text(int(recorded.score), activity_points_possible(recorded)) + ", unang pagtataya"

func activity_points_possible(recorded: Dictionary) -> int:
	return StudentProgression.points_possible(recorded)

func show_lessons() -> void:
	if not teacher:
		student_ui.aralin_list()
		return
	teacher_ui.lessons()

func new_draft() -> void:
	publish_approved = false
	preview_return = ""
	editor = {"id":_uuid(),"version":0,"published":false,"content":{"title":"","description":"","pages":[{"text":""}],"glossary":[],"questions":[]}}
	dirty = false
	route = "editor"
	render()

func edit_draft(draft: Dictionary) -> void:
	publish_approved = false
	preview_return = ""
	editor = draft.duplicate(true)
	dirty = false
	if editor.published and editor.content.get("kind", "lesson") == "game":
		activity_ui.open({"id":editor.id,"content":editor.content}, editor.content.activities[0], true)
		return
	if editor.published:
		preview = true
		lesson = {"id":editor.id,"content":editor.content}
		page = 0
		route = "preview"
	else:
		route = "editor"
	render()

func show_editor() -> void:
	if editor.content.get("kind", "lesson") == "game":
		field("title", "Pamagat ng laro", str(editor.content.title))
		_add_topic_field()
		field("description", "Maikling paglalarawan", str(editor.content.description), true)
		activity_editor.overview()
		teacher_ui.detail_action("I-save ang draft", save_draft)
		button("Suriin bago ibahagi", func():
			collect_editor()
			await save_draft(true), true)
		return
	field("title", "Pamagat", str(editor.content.title))
	_add_topic_field()
	field("description", "Maikling paglalarawan", str(editor.content.description), true)
	aralin_section("Mga pahina ng babasahin")
	for i in range(editor.content.pages.size()):
		field("page_"+str(i), "Pahina " + str(i+1), str(editor.content.pages[i].text), true)
		if editor.content.pages.size()>1:
			button("Alisin ang pahina " + str(i+1), func():
				collect_editor()
				editor.content.pages.remove_at(i)
				dirty = true
				render(), true)
	button("Magdagdag ng pahina", func():
		collect_editor()
		if editor.content.pages.size()<20:
			editor.content.pages.append({"text":""})
			dirty = true
			render(), true)
	aralin_section("Talasalitaan · opsyonal")
	for i in range(editor.content.glossary.size()):
		field("word_"+str(i), "Salita " + str(i+1), str(editor.content.glossary[i].word))
		field("meaning_"+str(i), "Kahulugan", str(editor.content.glossary[i].meaning), true)
		button("Alisin ang salita " + str(i+1), func():
			collect_editor()
			editor.content.glossary.remove_at(i)
			dirty = true
			render(), true)
	button("Magdagdag ng salita", func():
		collect_editor()
		if editor.content.glossary.size()<40:
			editor.content.glossary.append({"word":"","meaning":""})
			dirty = true
			render(), true)
	activity_editor.overview()
	aralin_section("Pili-salita · opsyonal")
	teacher_ui.detail_note("Maaaring ibahagi bilang babasahin lamang.")
	for i in range(editor.content.questions.size()):
		var q: Dictionary = editor.content.questions[i]
		field("prompt_"+str(i), "Tanong " + str(i+1), str(q.prompt), true)
		for j in range(3):
			field("choice_%s_%s" % [i,j], "Pagpipilian " + str(j+1), str(q.choices[j]))
		body.add_child(shell.home_text("Tamang sagot", 16, Color("443354")))
		var correct := OptionButton.new()
		correct.custom_minimum_size.y = 48
		correct.accessibility_name = "Tamang sagot sa tanong " + str(i+1)
		correct.add_to_group("workspace_targets")
		style_option(correct)
		for j in range(3):
			correct.add_item("Pagpipilian " + str(j+1))
		correct.selected = int(q.correct)
		correct.item_selected.connect(func(_value): dirty = true)
		body.add_child(correct)
		edit_fields["correct_"+str(i)] = correct
		field("explanation_"+str(i), "Paliwanag", str(q.explanation), true)
		button("Alisin ang tanong " + str(i+1), func():
			collect_editor()
			editor.content.questions.remove_at(i)
			dirty = true
			render(), true)
	button("Magdagdag ng tanong", func():
		collect_editor()
		if editor.content.has("activities"):
			notify("Gamitin ang editor ng Pili-salita sa Mga laro.")
			return
		if editor.content.questions.size()<20:
			editor.content.questions.append({"prompt":"","choices":["","",""],"correct":0,"explanation":""})
			dirty = true
			render(), true)
	_teacher_home_divider(body)
	teacher_ui.detail_action("I-save ang draft", save_draft)
	button("Silipin bilang mag-aaral", func():
		collect_editor()
		lesson = {"id":editor.id,"content":editor.content.duplicate(true)}
		preview = true
		page = 0
		route = "preview"
		render(), true)
	button("Suriin bago ibahagi", func():
		collect_editor()
		await save_draft(true), true)

func aralin_section(title: String) -> void:
	_teacher_home_divider(body)
	body.add_child(shell.home_text(title, 20, Color("443354"), 600))

func _add_topic_field() -> void:
	var input: LineEdit = field("topic", "Paksa (opsyonal)", str(editor.content.get("topic", "")))
	input.max_length = 160
	input.placeholder_text = "Hal. Pang-uri"

func collect_editor() -> void:
	if not edit_fields.has("title"):
		return
	editor.content.title = edit_fields.title.text
	if edit_fields.has("topic"):
		editor.content.topic = edit_fields.topic.text.strip_edges()
	editor.content.description = edit_fields.description.text
	for i in range(editor.content.pages.size()):
		editor.content.pages[i].text = edit_fields["page_"+str(i)].text
	for i in range(editor.content.glossary.size()):
		editor.content.glossary[i] = {"word":edit_fields["word_"+str(i)].text,"meaning":edit_fields["meaning_"+str(i)].text}
	for i in range(editor.content.questions.size()):
		editor.content.questions[i] = {"prompt":edit_fields["prompt_"+str(i)].text,"choices":[edit_fields["choice_%s_0" % i].text,edit_fields["choice_%s_1" % i].text,edit_fields["choice_%s_2" % i].text],"correct":edit_fields["correct_"+str(i)].selected,"explanation":edit_fields["explanation_"+str(i)].text}

func save_draft(review_after := false) -> void:
	if busy:
		return
	collect_editor()
	if JSON.stringify(editor.content).to_utf8_buffer().size() > 58000:
		notify("Masyadong mahaba ang aralin. Hatiin ito sa mas maiikling aralin bago i-save.", "error")
		return
	var action := "save_revision" if editor.get("is_revision", false) else "save_draft"
	var response := await write({"action":action,"lesson_id":editor.id,"class_id":selected_class.id,"version":editor.version,"content":editor.content.duplicate(true)})
	if response.has("error"):
		return
	accept_saved_draft(response.draft, action == "save_revision")
	if review_after:
		publish_approved = false
		route = "publish"
	render()
	notify("Naka-save na ang draft.", "success")

func accept_saved_draft(draft: Dictionary, is_revision: bool) -> void:
	editor = draft.duplicate(true)
	dirty = false
	if is_revision:
		teacher_data.update_draft(data, draft)
		editor.content = editor.revision_content
		editor.is_revision = true
		editor.published = false

func discard_revision(item: Dictionary) -> void:
	var result := await write({"action":"discard_revision","class_id":selected_class.id,"lesson_id":item.id,"version":item.version})
	if not result.has("error"):
		finish_discard_revision(result.draft)

func finish_discard_revision(draft: Dictionary) -> void:
	teacher_data.update_draft(data, draft)
	editor = draft.duplicate(true)
	route = "teacher_lesson"
	render()
	notify("Naitapon na ang draft ng mga pagbabago.", "success")

func show_publish() -> void:
	var standalone: bool = editor.content.get("kind", "lesson") == "game"
	var summary: String = "Klase: " + selected_class.name
	if not standalone:
		summary += "\n%s pahina · %s tanong" % [editor.content.pages.size(),editor.content.questions.size()]
	teacher_ui.detail_card(editor.content.title, summary)
	var activities: Array = editor.content.get("activities", [])
	if not activities.is_empty():
		var disclosure := button("Mga laro (%s)" % activities.size(), func(): pass, true)
		UiIcon.button(disclosure, UiIcon.DOWN, 20, true)
		disclosure.toggle_mode = true
		var activity_list := VBoxContainer.new()
		activity_list.hide()
		body.add_child(activity_list)
		for activity in activities:
			teacher_ui.detail_note(str(activity_ui.NAMES[activity.mode]) + " · %s gawain" % activity.items.size(), activity_list)
		disclosure.toggled.connect(func(expanded):
			activity_list.visible = expanded
			disclosure.text = "Itago ang mga laro" if expanded else "Mga laro (%s)" % activities.size()
			disclosure.icon = UiIcon.UP if expanded else UiIcon.DOWN)
	if editor.get("is_revision", false):
		teacher_ui.detail_note("Makikita ng mga magsisimula pa lang ang bagong bersiyon. Magpapatuloy ang ibang mag-aaral sa bersiyong nasimulan nila.")
	else:
		teacher_ui.detail_note("Makikita na ito ng mga mag-aaral pagkatapos ibahagi.")
	var approval := CheckBox.new()
	approval.name = "PublicationApproval"
	approval.text = "Nasuri ko ang mga pagbabago para sa kasalukuyang aralin." if editor.get("is_revision", false) else "Nasuri ko ang nilalaman at tama ang napiling klase."
	approval.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	approval.button_pressed = publish_approved
	approval.custom_minimum_size.y = 48
	approval.add_to_group("workspace_targets")
	approval.add_theme_font_size_override("font_size", 16)
	approval.disabled = busy
	for font_state in ["font_color", "font_hover_color", "font_pressed_color"]:
		approval.add_theme_color_override(font_state, Color("354237"))
	body.add_child(approval)
	edit_fields["publication_approval"] = approval
	var is_revision: bool = editor.get("is_revision", false)
	var publish_button: Button = teacher_ui.detail_action("Ilathala ang mga pagbabago" if is_revision else "Oo, ibahagi sa klase", publish_lesson)
	publish_button.accessibility_name = publish_button.text if is_revision else "Ibahagi sa " + str(selected_class.name)
	publish_button.name = "ConfirmPublication"
	publish_button.disabled = busy or not publish_approved
	approval.toggled.connect(func(value):
		publish_approved = value
		publish_button.disabled = busy or not value)
	button("Bumalik sa draft", func():
		route = "editor"
		render(), true)

func publish_lesson() -> void:
	if busy or not publish_approved:
		return
	var action := "publish_revision" if editor.get("is_revision", false) else "publish"
	var result := await write({"action":action,"class_id":selected_class.id,"lesson_id":editor.id,"version":editor.version})
	if not result.has("error"):
		await finish_publication(result)

func finish_publication(result := {}) -> void:
	dirty = false
	publish_approved = false
	var is_revision: bool = editor.get("is_revision", false)
	var published_draft: Dictionary = result.get("draft", editor).duplicate(true)
	published_draft.published = true
	teacher_data.update_draft(data, published_draft)
	editor = published_draft
	var destination := "games" if editor.content.get("kind", "lesson") == "game" else "lessons"
	teacher_ui.publication = {"lesson_id":editor.id,"title":editor.content.title,"class_name":selected_class.name,"return_to":destination,"is_revision":is_revision}
	route = "publication_done"
	tab = 2
	await refresh()
	if is_revision:
		notify("Nailathala na sa klase ang mga pagbabago.", "success")
	else:
		notify("Naibahagi na sa klase ang iyong ginawa.", "success", "Naibahagi na")

func write(payload: Dictionary) -> Dictionary:
	if busy or not pending.is_empty():
		return {"error":{"message":"May hinihintay pang save."}}
	if not teacher and payload.get("lesson_id") == lesson.get("id") and lesson.has("lesson_revision"):
		payload.lesson_revision = int(lesson.lesson_revision)
	payload.operation_id = _uuid()
	pending = payload.duplicate(true)
	var response := await request(payload)
	if not is_inside_tree():
		return {"error":{}}
	if response.has("error"):
		var code: String = response.error.get("code", "")
		if not teacher and Backend.offline_enabled():
			pending = {}
			return response
		if code in ["unconfirmed", "response", "service_unavailable", "provider", "network"]:
			render()
		else:
			pending = {}
		return response
	if not response.get("pending_sync", false) and not response.get("voice_pending", false) and not response.get("voice_retry", false):
		_queue_motion(payload, response)
		_confirm_audio(payload, response)
		accept_achievements(response)
	if not teacher:
		if Backend.offline_enabled():
			data = Backend.offline_store.view()
		else:
			StudentProgression.merge_confirmed_records(data, response)
	pending = {}
	return response

func check_pending() -> void:
	if busy or pending.is_empty():
		return
	var response := await request({"action":"operation_status","operation_id":pending.operation_id})
	if response.has("error"):
		render()
		return
	if not response.confirmed:
		# Retry the original immutable request; never manufacture another operation.
		response = await request(pending)
		if response.has("error"):
			if response.error.get("code", "") in ["operation_conflict", "not_allowed", "lesson_locked", "lesson_invalid", "activity_invalid", "lesson_size", "duplicate"]:
				pending = {}
			render()
			return
	else:
		response = response.result
	var action: String = pending.action
	var voice: bool = pending.get("input_method") == "voice"
	if not response.get("voice_retry", false):
		_queue_motion(pending, response)
		_confirm_audio(pending, response)
		accept_achievements(response)
	if not teacher:
		StudentProgression.merge_confirmed_records(data, response)
	pending = {}
	if voice:
		await activity_ui.accept_voice(response)
		return
	if action in ["save_draft", "save_revision"]:
		accept_saved_draft(response.draft, action == "save_revision")
		route = "editor"
	elif action == "publish":
		dirty = false
		route = "games" if editor.get("content", {}).get("kind", "lesson") == "game" else "lessons"
	elif action == "publish_revision":
		await finish_publication(response)
		return
	elif action == "discard_revision":
		finish_discard_revision(response.draft)
		return
	elif action in ["start_attempt", "answer"]:
		attempt = response.attempt
		question_index = maxi(0, attempt.answers.size()-1) if action == "answer" else attempt.answers.size()
		selected_choice = -1
		route = "review" if action == "start_attempt" and attempt.complete else "question"
	elif action in ["start_activity", "submit_activity", "advance_activity", "pause_activity", "resume_activity"]:
		activity_ui.accept(response)
		route = "activity_play"
	elif action == "reading":
		page = int(response.reading.page)
		route = "overview" if response.reading.complete else "reader"
	await refresh()

func open_lesson(item: Dictionary, resume := false) -> void:
	if not allow_lesson(item):
		return
	if item.get("_unavailable", false):
		show_missing_download()
		return
	if item.content.get("kind", "lesson") == "game":
		activity_ui.open(item, item.content.activities[0])
		return
	if not teacher and route in _tab_routes():
		_lesson_return = route
	lesson = item
	preview = false
	attempt = attempt_for(item.id)
	page = clampi(int(reading_for(item.id).page), 0, item.content.pages.size()-1)
	route = "overview"
	if resume:
		await begin_lesson_reading(page)
	else:
		render()

func begin_lesson_reading(destination: int) -> void:
	if busy:
		return
	if lesson.has("lesson_revision") and not reading_for(lesson.id).has("lesson_id"):
		var result := await write({"action":"reading","lesson_id":lesson.id,"page":destination,"complete":false})
		if result.has("error"):
			render()
			return
	page = destination
	route = "reader"
	render()

func show_missing_download() -> void:
	var heading := "Kailangan pang i-download" if route == "lessons" else "Hindi pa available offline"
	var subject := "laro" if route == "games" else "aralin"
	notify("Kumonekta sa internet para ma-download ang %s." % subject, "information", heading, {"cue":"connection", "action_text":"Subukan muli", "action":refresh})

func show_overview() -> void:
	if lesson.is_empty():
		route = "lessons"
		render()
		return
	if not teacher:
		student_ui.overview()
		return
	card(lesson.content.title, str(lesson.content.description))
	label("%s pahina · %s" % [lesson.content.pages.size(),"May laro" if activity_ui.has_games(lesson.content) else "Pagbasa lamang"], 26, MUTED)
	var reading := reading_for(lesson.id)
	button("Basahin muli" if reading.complete else "Ituloy ang pagbasa", func():
		page = 0 if reading.complete else int(reading.page)
		route = "reader"
		render())
	if reading.complete and not lesson.content.questions.is_empty():
		button("Balikan ang resulta" if attempt_for(lesson.id).get("complete", false) else "Pili-salita", func(): start_game(lesson), true)
	if reading.complete:
		for a in lesson.content.get("activities", []):
			button(str(activity_ui.NAMES[a.mode]), func(): activity_ui.open(lesson,a), true)

func show_reader() -> void:
	if lesson.is_empty() or lesson.content.pages.is_empty():
		if teacher and preview:
			teacher_ui.detail_card("Wala pang pahina", "Magdagdag muna ng pahina sa draft.")
			teacher_ui.detail_action("Bumalik sa draft", navigate.bind(-1))
			return
		label("Magdagdag muna ng pahina sa draft.")
		button("Bumalik sa draft", func():
			route = "editor"
			preview = false
			render(), true)
		return
	if not teacher and not preview:
		student_ui.reader()
		return
	var page_text := "Pahina %s sa %s" % [page+1,lesson.content.pages.size()]
	if teacher and preview:
		teacher_ui.detail_card(str(lesson.content.title), page_text)
		teacher_ui.detail_note("Silip lamang · Walang itatalang pagbasa o puntos.")
	else:
		label(lesson.content.title, 34, accent())
		label(page_text, 24, MUTED)
	if preview and not teacher:
		label("SILIP LAMANG · Walang itatalang pagbasa o puntos.", 22, accent())
	button("Karaniwang teksto" if large_text else "Mas malaking teksto", func():
		large_text = not large_text
		render(), true)
	label(str(lesson.content.pages[page].text), 38 if large_text else 30)
	if not preview and not teacher:
		read_aloud.configure(str(lesson.id) + ":" + str(page), str(lesson.content.pages[page].text))
		var practice := preload("res://scripts/ReadAloudPanel.gd").new()
		body.add_child(practice)
		practice.build(self, read_aloud)
	for word in lesson.content.glossary:
		button(word.word + " · kahulugan", func():
			notify(word.meaning, "information", word.word), true).set_meta("audio_cue", "word-reveal")
	if page>0:
		var previous := button("Nakaraang pahina", func(): turn_page(page-1), true)
		UiIcon.button(previous, UiIcon.BACK)
		previous.set_meta("audio_silent", true)
	if page<lesson.content.pages.size()-1:
		var next := button("Susunod na pahina", func(): turn_page(page+1))
		UiIcon.button(next, UiIcon.FORWARD, 20, true)
		next.set_meta("audio_silent", true)
	elif not preview:
		button("Tapos ko nang basahin", complete_reading)
	if preview and teacher:
		button("Bumalik sa mga aralin" if editor.get("published", false) and preview_return.is_empty() else ("Bumalik sa detalye ng aralin" if preview_return == "teacher_lesson" else "Bumalik sa draft"), navigate.bind(-1), true)
	elif preview:
		button("Bumalik sa mga aralin" if editor.get("published", false) else "Bumalik sa draft", func():
			preview = false
			route = "lessons" if editor.get("published", false) else "editor"
			render(), true)

func turn_page(destination: int) -> void:
	if busy:
		return
	Narration.stop()
	read_aloud.cancel()
	if not preview:
		var response := await write({"action":"reading","lesson_id":lesson.id,"page":destination,"complete":false})
		if response.has("error"):
			return
	page = destination
	if not preview and not teacher:
		GameAudio.play_cue("page-turn")
	render()
	shell.scroll.scroll_vertical = 0

func complete_reading() -> void:
	if busy:
		return
	Narration.stop()
	read_aloud.clear()
	var result := await write({"action":"reading","lesson_id":lesson.id,"page":page,"complete":true})
	if not result.has("error"):
		route = "overview"
		await refresh()
		if result.get("pending_sync", false):
			notify(preload("res://scripts/OfflineLearning.gd").WAITING, "information", "Naka-save sa device")
		else:
			notify("Naitala na ang iyong pagbasa.", "success", "Natapos mo ang pagbasa!")

func show_games() -> void:
	if not teacher:
		student_ui.gallery()
		return
	activity_ui.gallery()
	var count := 0
	for item in data.get("lessons", []):
		if item.content.questions.is_empty():
			continue
		count += 1
		var ready: bool = reading_for(item.id).complete
		card("Pili-salita · " + item.content.title, "%s tanong · walang timer\n" % item.content.questions.size() + ("Handa nang sagutan" if ready else "Tapusin muna ang pagbasa"), func():
			if ready:
				start_game(item)
			else:
				open_lesson(item), "Tingnan ang resulta" if attempt_for(item.id).get("complete", false) else ("Magsimula" if ready else "Basahin ang aralin"))
	var activity_count := 0
	for item in data.get("lessons", []):
		activity_count += item.content.get("activities", []).size()
		if item.get("_unavailable", false) and (item.get("_has_games", false) or item.content.get("kind") == "game"):
			activity_count += 1
	if count == 0 and activity_count == 0:
		card("Wala pang larong ibinahagi", "Maaaring magbahagi ang iyong guro ng Pili-salita kasama ng babasahin.")

func start_game(item: Dictionary) -> void:
	if busy or not allow_lesson(item):
		return
	remember_student_game_entry()
	lesson = item
	var response := await write({"action":"start_attempt","lesson_id":item.id})
	if response.has("error"):
		return
	attempt = response.attempt
	selected_choice = -1
	question_index = attempt.answers.size()
	route = "review" if attempt.complete else "question"
	render()

func _narration_context() -> String:
	if loading or preview or not pending.is_empty() or lesson.is_empty():
		return ""
	var id := str(lesson.get("id", ""))
	match route:
		"reader": return "page:%s:%s" % [id, page]
		"activity_ready": return "instructions:%s:%s" % [id, activity_ui.activity.get("id", "")]
		"question": return "question:%s:%s" % [id, question_index]
	return ""

func narration_control(caption: String, passage: String, parent: VBoxContainer = null) -> void:
	if _narration_context().is_empty() or passage.strip_edges().is_empty():
		return
	var control := button(caption, func(): Narration.toggle(passage), true, parent)
	control.name = "NarrationToggle"
	control.set_meta("audio_silent", true)
	var status: Label = shell.home_text("", 17 if large_text else 15, MUTED) if parent else text_label("", 22, MUTED)
	status.name = "NarrationStatus"
	if parent:
		control.custom_minimum_size.y = 48
		control.alignment = HORIZONTAL_ALIGNMENT_LEFT
	(parent if parent else body).add_child(status)
	var update := func():
		if not control.is_inside_tree():
			return
		control.text = "Itigil ang pakikinig" if Narration.active() else caption
		control.accessibility_name = control.text
		status.text = Narration.message()
		status.visible = not status.text.is_empty()
	Narration.changed.connect(update)
	control.tree_exiting.connect(func(): Narration.changed.disconnect(update), CONNECT_ONE_SHOT)
	update.call()

func student_game_detail() -> bool:
	return not teacher and not activity_ui.preview and route in ["activity_ready", "activity_play", "activity_result", "activity_cards", "question", "review"]

func student_gameplay() -> bool:
	return student_game_detail() and route != "activity_ready"

func _student_full_screen() -> bool:
	return not teacher and not preview and (route in ["overview", "reader"] or student_game_detail())

func remember_student_game_entry() -> void:
	if not teacher and (route == "overview" or route in _tab_routes()):
		_game_return = route

func show_question() -> void:
	var q: Dictionary = lesson.content.questions[question_index]
	var committed: bool = question_index < attempt.get("answers", []).size()
	const INSTRUCTIONS := "Piliin ang sagot, saka pindutin ang “Sagot ko na.”"
	if student_game_detail():
		var position := "Tanong %s sa %s · Pagtataya" % [question_index + 1, lesson.content.questions.size()]
		student_ui.game_round(str(lesson.content.title), position, attempt.get("answers", []).size(), lesson.content.questions.size())
		student_ui.game_prompt(q.prompt, INSTRUCTIONS)
	else:
		var progress := "Tanong %s sa %s · %s nasagutan" % [question_index+1,lesson.content.questions.size(),attempt.get("answers", []).size()]
		label(lesson.content.title, 30, accent())
		label(progress, 23, MUTED)
		activity_progress(attempt.get("answers", []).size(), lesson.content.questions.size())
		card(q.prompt, INSTRUCTIONS)
	if not teacher:
		narration_control("Pakinggan ang panuto", INSTRUCTIONS)
	var cards: Array[Button] = []
	for i in range(3):
		var prefix := ""
		if committed:
			var feedback: Dictionary = attempt.answers[question_index]
			if i == int(feedback.choice) and (feedback.get("pending_sync", false) or i != int(feedback.correct_choice)):
				prefix = "Pinili mo · "
		var answer_button := button(prefix + str(q.choices[i]), func():
			selected_choice = i
			for n in range(cards.size()):
				choice_card(cards[n], str(q.choices[n]), n == i)
			var submit: Button = body.get_node("AnswerSubmit")
			submit.set_meta("blocked", false)
			submit.disabled = busy
			Motion.pop(cards[i]), true)
		answer_button.disabled = busy or committed
		answer_button.set_meta("blocked", committed)
		if committed:
			var feedback: Dictionary = attempt.answers[question_index]
			var correct: bool = not feedback.get("pending_sync", false) and i == int(feedback.get("correct_choice", -1))
			var wrong: bool = not feedback.get("pending_sync", false) and not correct and i == int(feedback.choice)
			var kind := "correct" if correct else ("review" if wrong else "neutral")
			if correct:
				UiIcon.button(answer_button, UiIcon.CHECK)
				answer_button.accessibility_name = "Tamang sagot: " + answer_button.text
			var fill := Presentation.fill(kind)
			var border := Presentation.ink(kind)
			answer_button.add_theme_stylebox_override("disabled", style(fill,border))
			answer_button.add_theme_color_override("font_disabled_color", Presentation.ink(kind))
		else:
			choice_card(answer_button, str(q.choices[i]), i == selected_choice)
		cards.append(answer_button)
	if committed:
		var feedback: Dictionary = attempt.answers[question_index]
		var advance := func():
			question_index += 1
			route = "review" if attempt.complete else "question"
			render()
		if feedback.get("pending_sync", false):
			if student_gameplay():
				student_ui.game_saved_panel()
			else:
				label(preload("res://scripts/OfflineLearning.gd").WAITING, 25, MUTED)
		else:
			var message := str(feedback.explanation)
			if student_gameplay():
				var lines: Array[String] = [str(q.prompt)]
				var chosen := int(feedback.get("choice", -1))
				if chosen >= 0 and chosen < q.choices.size():
					lines.append("Ipinasa mo: " + str(q.choices[chosen]))
				if not message.is_empty():
					lines.append(message)
				var correct := int(feedback.get("correct_choice", -1))
				if correct >= 0 and correct < q.choices.size():
					lines.append("Tamang sagot: " + str(q.choices[correct]))
				message = "\n\n".join(lines)
			notify(message, "answer_feedback", Presentation.feedback_title(feedback, false), {"feedback_kind":Presentation.feedback_kind(feedback), "timeout":feedback.get("timeout", false), "event":"answer:" + str(attempt.id) + ":" + str(question_index), "once":true, "required":true, "action_text":"Tingnan ang resulta" if attempt.complete else "Susunod na tanong", "action":advance})
		button("Tingnan ang resulta" if attempt.complete else "Susunod na tanong", advance)
	else:
		var submit := button("Sagot ko na", submit_answer)
		submit.name = "AnswerSubmit"
		submit.disabled = busy or selected_choice < 0
		submit.set_meta("blocked", selected_choice < 0)

func _scroll_feedback() -> void:
	if route == "question" and is_instance_valid(shell):
		shell.scroll.scroll_vertical = int(shell.scroll.get_v_scroll_bar().max_value)

func submit_answer() -> void:
	if busy or selected_choice<0:
		return
	Narration.stop()
	var response := await write({"action":"answer","lesson_id":lesson.id,"index":question_index,"choice":selected_choice})
	if not response.has("error"):
		attempt = response.attempt
		selected_choice = -1
		render()

func show_review() -> void:
	if attempt.get("pending_sync", false):
		if student_game_detail():
			student_ui.game_heading(str(lesson.content.title))
			student_ui.game_saved_panel()
		else:
			card("Naka-save sa device", preload("res://scripts/OfflineLearning.gd").WAITING)
		button("Tingnan ang progreso", func(): navigate(3))
		return
	if not teacher:
		student_ui.legacy_result()
		return
	result_card("Naitala na ang iyong resulta", Presentation.score_text(int(attempt.get("score",0)), int(attempt.get("total",0))) + " · unang pagtataya")
	activity_progress(attempt.get("answers", []).size(), int(attempt.get("total", 0)))
	for i in range(attempt.get("answers", []).size()):
		var answer: Dictionary = attempt.answers[i]
		var q: Dictionary = lesson.content.questions[i]
		label("%s · %s" % [i+1,q.prompt], 29)
		feedback_card(answer, "Sagot mo: " + str(q.choices[int(answer.choice)]) + "\n" + str(answer.explanation))
	button("Tingnan ang progreso", func(): navigate(3))
	button("Magsanay muli · walang bagong marka", func(): activity_ui.legacy_practice(lesson), true)

func clear_achievement_state() -> void:
	if student_ui:
		student_ui.expanded.clear()
	achievement_seen.clear()
	achievement_notices.clear()
	achievements_earned_only = false

func accept_achievements(response: Dictionary) -> void:
	if teacher:
		return
	for award in response.get("new_achievements", []):
		if not achievement_seen.has(award.achievement_id):
			achievement_seen[award.achievement_id] = true
			achievement_notices.append(award.duplicate(true))

func achievement_date(award: Dictionary) -> String:
	# Show the server calendar date explicitly in UTC, independent of device timezone.
	var date := str(award.get("awarded_at", "")).left(10)
	return "Naitala noong %s (UTC)." % date + (" Kinikilala nito ang dati mong natapos na gawain." if award.get("backfilled", false) else "")

func show_achievements() -> void:
	label("Mga Nakamit", 35, accent()).name = "AchievementHeading"
	label("Mga badge ng pagtatapos ng gawain. Hindi ito marka ng pag-unawa o kasanayan.", 23, MUTED)
	var catalog: Array = data.get("achievement_catalog", [])
	if catalog.is_empty():
		notify("Suriin muli ang koneksiyon upang makuha ang kumpirmadong tala.", "warning", "Hindi pa makuha ang mga badge", {"cue":"connection", "action_text":"Suriin muli", "action":refresh})
		return
	var filters := HFlowContainer.new()
	filters.name = "AchievementFilters"
	filters.add_theme_constant_override("h_separation", 10)
	body.add_child(filters)
	var cards := VBoxContainer.new()
	cards.name = "AchievementCollection"
	cards.add_theme_constant_override("separation", 10)
	body.add_child(cards)
	var selections := ButtonGroup.new()
	for only_earned in [false, true]:
		var filter: Button = button("Nakamit" if only_earned else "Lahat",
			_show_achievement_cards.bind(cards, catalog, only_earned), true, filters)
		filter.name = "AchievementsEarned" if only_earned else "AchievementsAll"
		filter.toggle_mode = true
		filter.button_group = selections
		filter.set_pressed_no_signal(only_earned == achievements_earned_only)
	_show_achievement_cards(cards, catalog, achievements_earned_only)

func _show_achievement_cards(cards: VBoxContainer, catalog: Array, only_earned: bool) -> void:
	achievements_earned_only = only_earned
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	var awards := {}
	for award in data.get("achievements", []):
		awards[award.achievement_id] = award
	var groups := {
		"reading":"Pagbasa", "activity":"Pili-salita", "flashcard":"Flashcards",
		"story":"Pag-unawa sa Kuwento", "timed":"Oras-salita", "matching":"Pagtutugma",
		"sentence":"Pagbuo ng Pangungusap", "written":"Isulat ang Sagot",
		"spoken":"Sabihin ang Sagot", "variety":"Iba’t Ibang Laro", "lesson_pair":"Basahin at Magsanay",
	}
	var shown := 0
	for group in groups:
		var definitions := catalog.filter(func(definition):
			return definition.category == group and (not only_earned or awards.has(definition.id)))
		if definitions.is_empty():
			continue
		shown += definitions.size()
		cards.add_child(text_label(groups[group], 30, accent()))
		var next_tier := true
		for definition in definitions:
			var award: Dictionary = awards.get(definition.id, {})
			var count := int(data.get("achievement_counts", {}).get(definition.category, 0))
			var threshold := int(definition.threshold)
			var panel := PanelContainer.new()
			panel.name = "Badge_" + str(definition.id)
			panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.add_theme_stylebox_override("panel", style(PAPER if award.is_empty() else Color("fff0cf"), Color("d8c7df") if award.is_empty() else Color("c8a65e")))
			var column := VBoxContainer.new()
			panel.add_child(column)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 18)
			var medal := preload("res://scripts/AchievementMedal.gd").new()
			medal.name = "Medal"
			medal.achievement_id = str(definition.id)
			medal.earned = not award.is_empty()
			medal.reading = group == "reading"
			medal.tier = 1 if threshold == 1 else (2 if threshold == 3 else 3)
			row.add_child(medal)
			var title := text_label(definition.name, 30, accent())
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(title)
			column.add_child(row)
			column.add_child(text_label(definition.description, 24, MUTED))
			var state := "Hindi pa nakamit"
			if not award.is_empty():
				state = "Nakamit · %d sa %d\n%s" % [threshold, threshold, achievement_date(award)]
			elif next_tier:
				state += " · %d sa %d" % [mini(count, threshold), threshold]
				next_tier = false
			column.add_child(text_label(state, 24, INK))
			cards.add_child(panel)
	if shown == 0:
		cards.add_child(text_label("Wala ka pang nakamit na badge.", 23, MUTED))

func show_achievement_notices() -> void:
	if Notifications.active.get("kind", "") == "achievement":
		return
	if achievement_notices.is_empty():
		return
	var names: Array[String] = []
	var award_ids: Array[String] = []
	var artwork_id := ""
	for award in achievement_notices:
		for definition in data.get("achievement_catalog", []):
			if definition.id == award.achievement_id:
				names.append(definition.name)
				award_ids.append(str(award.achievement_id))
				artwork_id = str(definition.id)
	if names.is_empty():
		return
	notify("\n".join(names), "achievement", "May bago kang nakamit!", {"achievement_id":artwork_id if names.size() == 1 else "", "event":"achievements:" + ":".join(award_ids), "once":true, "persistent":true, "action_text":"Isara ang pagbati", "action":func(): _acknowledge_achievements(award_ids), "dismiss":func(): _acknowledge_achievements(award_ids)})

func _acknowledge_achievements(ids: Array[String]) -> void:
	achievement_notices = achievement_notices.filter(func(award): return str(award.achievement_id) not in ids)
	if not achievement_notices.is_empty():
		show_achievement_notices()

func show_progress() -> void:
	if not teacher:
		student_ui.progress()
		return
	show_achievements()
	if data.get("lessons", []).is_empty():
		card("Wala pang tala", "Lilitaw dito ang kumpirmadong pagbasa at resulta ng iyong gawain.")
	for item in data.get("lessons", []):
		var reading := reading_for(item.id)
		var result := attempt_for(item.id)
		var assessment := "Pagbasa lamang · walang pagtataya"
		if not item.content.get("activities", []).is_empty():
			assessment = "%s larong ibinahagi" % item.content.activities.size()
		if not item.content.questions.is_empty():
			if result.get("pending_sync", false):
				assessment = "Pili-salita · Naka-save sa device, naghihintay ng sync"
			else:
				assessment = "Pili-salita · " + Presentation.score_text(int(result.score), int(result.total)) if result.get("complete",false) else "Pili-salita: hindi pa naitala"
		card(item.content.title, ("Larong walang babasahin" if item.content.get("kind", "lesson") == "game" else ("Pagbasa: natapos" if reading.complete else "Pagbasa: hindi pa natapos")) + "\n" + assessment, func(): open_lesson(item), "Balikan ang aralin")
		for recorded in data.get("activity_attempts", []):
			if recorded.lesson_id == item.id:
				label(activity_summary(recorded), 25, MUTED)
	label("Ang pagtatapos ng pagbasa ay tala ng iyong pagbasa, hindi marka ng pag-unawa.", 23, MUTED)

func _show_report_picker() -> void:
	_teacher_report_request = {} if selected_class.is_empty() else _teacher_report_payload({})
	_teacher_report_key = "" if _teacher_report_request.is_empty() else teacher_data.key(_teacher_report_request)
	_teacher_report_loading = ""
	report = {} if _teacher_report_request.is_empty() else teacher_data.peek(_teacher_report_request)

func show_loading_status() -> void:
	var message: String = {
		"home": "Inihahanda ang iyong Home.",
		"classes": "Kinukuha ang mga klase.",
		"lessons": "Binubuksan ang mga aralin.",
		"games": "Binubuksan ang mga laro.",
		"reports": "Kinukuha ang ulat.",
	}.get(route, "Kinukuha ang iyong mga tala.")
	var panel := Progress.status_panel(message, accent())
	panel.name = "WorkspaceLoading"
	body.add_child(panel)

func _report_is_activity() -> bool:
	return report.has("lesson") or _teacher_report_request.has("lesson_id")

func _report_activity_title() -> String:
	if report.has("lesson"):
		return str(report.lesson.content.title)
	var id := str(_teacher_report_request.get("lesson_id", ""))
	for item in data.get("lessons", []):
		if str(item.id) == id:
			return str(item.content.title)
	return "Ulat ng aralin o laro"

func _report_student_name(item: Dictionary) -> String:
	return ("%s %s" % [item.get("first_name", ""), item.get("last_name", "")]).strip_edges()

func _report_heading(title: String, parent: Control = null) -> void:
	(parent if parent else body).add_child(shell.home_text(title, 19, Color("443354"), 600))

func show_reports() -> void:
	if report.is_empty():
		if not _teacher_report_loading.is_empty():
			show_loading_status()
		return
	var report_lesson: Dictionary = report.get("lesson", {})
	if report_lesson.is_empty():
		_show_report_overview()
	else:
		_show_report_date_filters(report_lesson)
		_show_report_activity()
	if not report_lesson.is_empty() or not report.get("publications", []).is_empty():
		teacher_ui.detail_note("Lilitaw ang offline na gawain pagkatapos kumonekta at mag-sync ang mag-aaral.")

func _show_report_activity() -> void:
	var total: int = report.students.size()
	if total == 0:
		if _report_has_filters(report.lesson):
			teacher_ui.detail_card("Walang mag-aaral na tugma", "I-clear ang salaan o pumili ng ibang halaga.")
			teacher_ui.detail_action("I-clear ang salaan", _clear_report_filters.bind(report.lesson), true)
		else:
			teacher_ui.detail_card("Wala pang mag-aaral sa ulat", "")
		return
	var games: Array = report.lesson.content.get("activities", []).filter(func(a): return report_mode.is_empty() or a.mode == report_mode)
	var has_questions: bool = report_mode in ["", "multiple_choice"] and not report.lesson.content.questions.is_empty()
	var has_reading: bool = report.lesson.content.get("kind", "lesson") != "game"
	var has_assessment := has_questions or games.any(func(a): return not StudentProgression.practice_only(a))
	var has_practice := has_questions or not games.is_empty()
	var completed := 0
	var scored := 0
	var practiced := 0
	var rows: VBoxContainer = teacher_ui.detail_list()
	var missing := "walang tala sa napiling petsa" if not _report_date_label().is_empty() else "hindi pa naitala"
	for item in report.students:
		var reading_done: bool = item.reading != null and item.reading.complete
		var legacy_attempt: bool = report_mode in ["", "multiple_choice"] and item.attempt != null and item.attempt.complete
		var attempts: Array = item.get("activity_attempts", []).filter(func(a):
			return a.get("complete", false) and (report_mode.is_empty() or a.mode == report_mode))
		var confirmed := attempts.filter(func(a): return not a.get("pending_sync", false))
		var assessment_done: bool = (legacy_attempt and not item.attempt.get("pending_sync", false)) or confirmed.any(func(a): return a.kind == "assessment")
		var practice_done := confirmed.any(func(a): return a.kind == "practice")
		var assessment_pending: bool = (legacy_attempt and item.attempt.get("pending_sync", false)) or attempts.any(func(a): return a.kind == "assessment" and a.get("pending_sync", false))
		var practice_pending := attempts.any(func(a): return a.kind == "practice" and a.get("pending_sync", false))
		completed += int(reading_done)
		scored += int(assessment_done)
		practiced += int(practice_done)
		var statuses: Array[String] = []
		if has_reading:
			statuses.append("Pagbasa • " + ("natapos" if reading_done else missing))
		if has_assessment:
			statuses.append(_report_category_status("Pagtataya", assessment_done, assessment_pending, missing))
		if has_practice:
			statuses.append(_report_category_status("Pagsasanay", practice_done, practice_pending, missing))
		var row: VBoxContainer = teacher_ui.detail_row(rows, _report_student_name(item), "\n".join(statuses), "", func():
			report["selected_student"] = item
			route = "report_detail"
			render())
		row.name = "ReportStudentRow"
	var summary: VBoxContainer = teacher_ui.detail_card("Progreso sa ulat", "Mga mag-aaral na may kumpirmadong tala")
	summary.get_parent().name = "ReportSummary"
	if has_reading:
		teacher_ui.report_meter("Pagbasa", completed, total, summary)
	if has_assessment:
		teacher_ui.report_meter("Pagtataya", scored, total, summary)
	if has_practice or practiced > 0:
		teacher_ui.report_meter("Pagsasanay", practiced, total, summary)
	if has_assessment:
		teacher_ui.detail_note(report_accuracy(report.students, report_mode), summary)
	_report_heading("Mga mag-aaral")
	body.add_child(rows)

func _report_category_status(title: String, complete: bool, awaiting_sync: bool, missing: String) -> String:
	var status := "may tala" if complete else missing
	if awaiting_sync:
		status = status + " · may hinihintay na sync" if complete else "naghihintay ng sync"
	return title + " • " + status

func _report_date_label() -> String:
	var dates: Array[String] = []
	if not report_date_from.is_empty():
		dates.append("Mula " + report_date_from)
	if not report_date_to.is_empty():
		dates.append("Hanggang " + report_date_to)
	return " · ".join(dates)

func _report_has_filters(item: Dictionary) -> bool:
	return not _report_date_label().is_empty() or (not report_topic.is_empty() if item.is_empty() else not (report_mode.is_empty() and report_student.is_empty() and report_completion.is_empty()))

func _report_filter_option(parent: VBoxContainer, key: String, title: String, choices: Array, selected: String) -> OptionButton:
	parent.add_child(shell.home_text(title, 16, Color("443354"), 500))
	var option := OptionButton.new()
	option.name = key
	option.accessibility_name = title
	option.fit_to_longest_item = false
	option.clip_text = true
	for choice in choices:
		option.add_item(choice[1])
		var index := option.item_count - 1
		option.set_item_metadata(index, choice[0])
		if choice[0] == selected:
			option.select(index)
	style_option(option)
	option.custom_minimum_size.y = 48
	option.add_to_group("workspace_targets")
	parent.add_child(option)
	return option

func _show_report_date_filters(item: Dictionary) -> void:
	var filters := VBoxContainer.new()
	filters.name = "ReportFilters"
	filters.add_theme_constant_override("separation", 8)
	var toggle := _report_disclosure("Salain ang ulat", "Itago ang mga salaan", filters)
	toggle.name = "ReportFilterToggle"
	var form := filters
	if not item.is_empty():
		preload("res://scripts/TeacherControl.gd").raised(toggle, false, true)
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		panel.add_theme_stylebox_override("panel", shell.home_box(Color("fffdf5"), Color("dfd6ba"), 16, 0, 14))
		filters.add_child(panel)
		form = VBoxContainer.new()
		form.add_theme_constant_override("separation", 8)
		panel.add_child(form)
	var applied: Array[String] = []
	var options: Dictionary = {}
	if item.is_empty():
		var topics: Array = [["", "Lahat ng paksa"]]
		for topic in report.get("topics", []):
			topics.append([str(topic.key), str(topic.label)])
		options["topic"] = _report_filter_option(filters, "ReportTopic", "Paksa", topics, report_topic)
	else:
		var modes: Array = [["", "Lahat ng laro"]]
		for mode in activity_ui.NAMES:
			modes.append([mode, activity_ui.NAMES[mode]])
		var students: Array = [["", "Lahat ng mag-aaral"]]
		for student in data.get("students", []):
			students.append([str(student.id), _report_student_name(student)])
		options["mode"] = _report_filter_option(form, "ReportMode", "Uri ng laro", modes, report_mode)
		options["student"] = _report_filter_option(form, "ReportStudent", "Mag-aaral", students, report_student)
		options["completion"] = _report_filter_option(form, "ReportCompletion", "Katayuan", [["", "Lahat ng katayuan"], ["complete", "Natapos"], ["unfinished", "Hindi pa natapos"]], report_completion)
	for option: OptionButton in options.values():
		if option.selected > 0:
			applied.append(option.get_item_text(option.selected))
	var dates := _report_date_label()
	if not dates.is_empty():
		applied.append(dates)
	if not applied.is_empty():
		var note: Label = shell.home_text(" · ".join(applied), 15, Color("625842"))
		body.add_child(note)
		body.move_child(note, filters.get_index())
	var from_field: LineEdit = field("ReportDateFrom", "Mula (YYYY-MM-DD)", report_date_from, false, form, false)
	var to_field: LineEdit = field("ReportDateTo", "Hanggang (YYYY-MM-DD)", report_date_to, false, form, false)
	var date_errors: Dictionary = {}
	for date_field in [from_field, to_field]:
		var caption: Label = date_field.get_meta("keyboard_label")
		caption.add_theme_font_size_override("font_size", 16)
		caption.add_theme_color_override("font_color", Color("443354"))
		date_field.max_length = 10
		date_field.placeholder_text = "Anumang petsa"
		date_field.add_theme_color_override("font_placeholder_color", Color("626953"))
		var error: Label = shell.home_text("", 15, Color("982c23"))
		date_errors[date_field] = error
		var group: Node = date_field.get_parent()
		group.add_child(error)
		group.move_child(error, date_field.get_index())
		error.hide()
	var apply := button("Ilapat ang salaan", func():
		for error: Label in date_errors.values():
			error.hide()
		var from_date := from_field.text.strip_edges()
		var to_date := to_field.text.strip_edges()
		for date_field in [from_field, to_field]:
			if not _valid_report_date(date_field.text.strip_edges()):
				date_errors[date_field].text = "Maglagay ng wastong petsa sa anyong YYYY-MM-DD."
				date_errors[date_field].show()
				date_field.grab_focus()
				return
		if not from_date.is_empty() and not to_date.is_empty() and from_date > to_date:
			date_errors[to_field].text = "Dapat mauna ang petsang Mula sa petsang Hanggang."
			date_errors[to_field].show()
			to_field.grab_focus()
			return
		report_date_from = from_date
		report_date_to = to_date
		if item.is_empty():
			report_topic = str(options.topic.get_selected_metadata())
		else:
			report_mode = str(options.mode.get_selected_metadata())
			report_student = str(options.student.get_selected_metadata())
			report_completion = str(options.completion.get_selected_metadata())
		_close_report_filters(filters, toggle)
		await _teacher_load_report(_teacher_report_payload(item)), false, form)
	_style_teacher_home_primary(apply)
	var clear := button("I-clear ang salaan", func():
		for option: OptionButton in options.values():
			option.select(0)
		from_field.clear()
		to_field.clear()
		for error: Label in date_errors.values():
			error.hide()
		_close_report_filters(filters, toggle)
		await _clear_report_filters(item), true, form)
	_style_teacher_home_utility(clear)

func _report_disclosure(title: String, collapse_title: String, content: VBoxContainer) -> Button:
	var toggle := button(title, func():
		content.visible = not content.visible
		var control: Button = content.get_meta("disclosure_button")
		control.text = collapse_title if content.visible else title
		control.icon = UiIcon.EXPANDED if content.visible else UiIcon.COLLAPSED
		_layout(), true)
	UiIcon.button(toggle, UiIcon.COLLAPSED, 20, true)
	_style_teacher_home_utility(toggle)
	content.set_meta("disclosure_button", toggle)
	body.add_child(content)
	content.hide()
	return toggle

func _close_report_filters(filters: VBoxContainer, toggle: Button) -> void:
	filters.hide()
	toggle.text = "Salain ang ulat"
	toggle.icon = UiIcon.COLLAPSED
	_layout()

func _clear_report_filters(item: Dictionary) -> void:
	report_date_from = ""
	report_date_to = ""
	if item.is_empty():
		report_topic = ""
	else:
		report_mode = ""
		report_student = ""
		report_completion = ""
	await _teacher_load_report(_teacher_report_payload(item))

func _valid_report_date(value: String) -> bool:
	if value.is_empty():
		return true
	var digits := value.replace("-", "")
	if value.length() != 10 or value[4] != "-" or value[7] != "-" or digits.length() != 8:
		return false
	for digit in digits:
		if digit < "0" or digit > "9":
			return false
	var year := int(value.substr(0, 4))
	var month := int(value.substr(5, 2))
	var day := int(value.substr(8, 2))
	if year < 1 or month < 1 or month > 12 or day < 1:
		return false
	var days := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if year % 4 == 0 and (year % 100 != 0 or year % 400 == 0):
		days[1] = 29
	return day <= days[month - 1]

func _show_report_overview() -> void:
	var publications: Array = report.get("publications", [])
	var overview_unavailable: bool = report.get("overview_unavailable", false)
	if overview_unavailable:
		teacher_ui.detail_note("Hindi pa available sa server ang buod at mga salaan para sa buong klase. Pumili ng aralin o laro para makita ang ulat nito.")
	if publications.is_empty():
		if overview_unavailable or not _report_has_filters({}):
			teacher_ui.detail_card("Wala pang ulat", "Magbahagi muna ng aralin o laro sa napiling klase.")
		else:
			teacher_ui.detail_card("Walang tugmang ulat", "Pumili ng ibang paksa o i-clear ang salaan.")
			teacher_ui.detail_action("I-clear ang salaan", _clear_report_filters.bind({}), true)
		if not overview_unavailable:
			_show_report_date_filters({})
		return
	if not overview_unavailable:
		_show_report_topic_summary()
		_show_report_date_filters({})
	_report_heading("Mga aralin at laro")
	var rows: VBoxContainer = teacher_ui.detail_list()
	body.add_child(rows)
	for publication in publications:
		teacher_ui.detail_row(rows, str(publication.title), "", "", load_report.bind(publication))

func _show_report_topic_summary() -> void:
	_report_heading("Mga paksang kailangang sanayin")
	var has_graded := false
	var weak_topics: VBoxContainer = teacher_ui.detail_list()
	body.add_child(weak_topics)
	for summary in report.get("topic_summaries", []):
		if summary.average == null:
			continue
		has_graded = true
		if float(summary.average) >= 75.0 - 1e-10:
			continue
		if weak_topics.get_child_count() > 0:
			_teacher_home_divider(weak_topics)
		var percent := floorf(float(summary.average) * 10.0) / 10.0
		weak_topics.add_child(shell.home_text(str(summary.label), 16, Color("443354"), 600))
		teacher_ui.detail_note("%.1f%% mula sa %d pagtataya" % [percent, int(summary.attempts)], weak_topics)
	if not has_graded:
		teacher_ui.detail_note("Walang namarkahang pagtataya sa napiling paksa at petsa.")
	elif weak_topics.get_child_count() == 0:
		teacher_ui.detail_note("Umabot sa 75% ang lahat ng paksang may namarkahang pagtataya.")

func report_accuracy(students: Array, mode: String) -> String:
	var percentage_sum := 0.0
	var count := 0
	for student in students:
		var legacy = student.get("attempt")
		var mirrored := false
		for activity in student.get("activity_attempts", []):
			if activity.get("kind") != "assessment" or activity.get("pending_sync", false) or not activity.get("complete") or activity.get("score") == null:
				continue
			if not mode.is_empty() and activity.get("mode") != mode:
				continue
			var total := activity_points_possible(activity)
			if total > 0:
				percentage_sum += 100.0 * activity.score / total
				count += 1
				# A Pili-salita activity can also appear in the legacy assessment table.
				if legacy != null and activity.has("id") and activity.id == legacy.get("id"):
					mirrored = true
		if not mirrored and mode in ["", "multiple_choice"] and legacy != null and legacy.get("complete") and not legacy.get("pending_sync", false) and legacy.get("score") != null and int(legacy.get("total", 0)) > 0:
			percentage_sum += 100.0 * legacy.score / legacy.total
			count += 1
	if count == 0:
		return "Wala pang namarkahang pagtataya sa napiling ulat."
	return "Karaniwang tamang sagot · %d%% mula sa %d pagtataya" % [roundi(percentage_sum / count), count]

func load_report(item: Dictionary) -> void:
	if busy:
		return
	var payload := _teacher_report_payload(item)
	if teacher:
		# This explicit action also opens reports from Home/lesson details.
		# Background refreshes use _teacher_load_report directly and retain its
		# stale-route guard when the teacher leaves during a request.
		route = "reports"
		tab = 3
		await _teacher_load_report(payload)
		return
	var response := await request(payload)
	if not response.has("error"):
		report = response
		render()

func _report_evidence_row(parent: VBoxContainer, title: String, result: String) -> void:
	if parent.get_child_count() > 0:
		_teacher_home_divider(parent)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var name_label: Label = shell.home_text(title, 15, Color("443354"), 550)
	var result_label: Label = shell.home_text(result.left(1).to_upper() + result.substr(1), 15, Color("625842"))
	for column in [name_label, result_label]:
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)

func _report_student_evidence(item: Dictionary, evidence: VBoxContainer) -> void:
	var content: Dictionary = report.lesson.content
	var dated := not _report_date_label().is_empty()
	var missing := "walang tala sa napiling petsa" if dated else "hindi pa naitala"
	if content.get("kind", "lesson") != "game":
		var read_done: bool = item.reading != null and item.reading.complete
		var reading_status := "natapos" if read_done else (missing if dated and item.reading == null else "hindi pa natapos")
		_report_evidence_row(evidence, "Pagbasa", reading_status)
	var records: Array = item.get("activity_attempts", []).filter(func(a):
		return report_mode.is_empty() or a.mode == report_mode)
	var legacy = item.get("attempt")
	if not content.questions.is_empty() and report_mode in ["", "multiple_choice"]:
		var legacy_mirrored := legacy != null and records.any(func(a): return a.has("id") and a.id == legacy.get("id"))
		if not legacy_mirrored:
			var result := missing
			if legacy != null and legacy.get("pending_sync", false):
				result = "naghihintay ng sync"
			elif legacy != null and legacy.complete and legacy.get("score") != null:
				result = Presentation.score_text(int(legacy.score), int(legacy.total))
			_report_evidence_row(evidence, "Pili-salita", result)
	for recorded in records:
		_report_evidence_row(evidence, str(activity_ui.NAMES.get(recorded.mode, recorded.mode)), _activity_result_text(recorded))
	for activity in content.get("activities", []):
		if not report_mode.is_empty() and activity.mode != report_mode:
			continue
		if not records.any(func(recorded): return recorded.activity_id == activity.id):
			_report_evidence_row(evidence, str(activity_ui.NAMES.get(activity.mode, activity.mode)), missing if dated else "hindi pa nasisimulan")

func show_report_detail() -> void:
	var item: Dictionary = report.get("selected_student", {})
	if item.is_empty() or not report.has("lesson"):
		teacher_ui.detail_note("Bumalik sa ulat upang pumili ng mag-aaral.")
		return
	var dates := _report_date_label()
	if not dates.is_empty():
		teacher_ui.detail_note(dates)
	if not str(item.get("username", "")).is_empty():
		teacher_ui.detail_note(str(item.username))
	var attempt = item.get("attempt")
	if report_mode in ["", "multiple_choice"] and attempt != null and not attempt.get("answers", []).is_empty():
		var answers := VBoxContainer.new()
		answers.name = "ReportAnswers"
		answers.add_theme_constant_override("separation", 8)
		var toggle := _report_disclosure("Tingnan ang mga sagot", "Itago ang mga sagot", answers)
		preload("res://scripts/TeacherControl.gd").raised(toggle, false, true)
		for i in range(attempt.answers.size()):
			var answer: Dictionary = attempt.answers[i]
			_report_heading("Tanong " + str(i + 1), answers)
			feedback_card(answer, str(answer.get("explanation", ""))).reparent(answers, false)
	var evidence: VBoxContainer = teacher_ui.detail_card("Naitalang gawain", "")
	var rows := VBoxContainer.new()
	rows.name = "ReportEvidence"
	rows.add_theme_constant_override("separation", 7)
	evidence.add_child(rows)
	_report_student_evidence(item, rows)
	if rows.get_child_count() == 0:
		teacher_ui.detail_note("Walang naitalang gawain para sa napiling salaan.", evidence)
	_report_heading("Mga Nakamit · kabuuan sa klase")
	if item.get("achievements", []).is_empty():
		teacher_ui.detail_note("Wala pang badge. Lilitaw dito ang mga nakamit sa mga natapos na gawain.")
	for definition in report.get("achievement_catalog", []):
		for award in item.get("achievements", []):
			if award.achievement_id == definition.id:
				teacher_ui.detail_card(definition.name, definition.description + "\n" + achievement_date(award))

func show_profile() -> void:
	if teacher:
		teacher_ui.profile()
	else:
		student_ui.profile()

func sign_out(handoff_confirmed := false) -> void:
	if not handoff_confirmed and not native_accounts.credentials.is_empty():
		popup("Tapos na ang pribadong handoff?", "Mawawala ang temporary password kapag nag-sign out ka. Ibigay muna ito nang pribado.", func(): sign_out(true), "Tapos na, mag-sign out", "Manatili rito")
		return
	if busy:
		return
	var finish := func():
		Notifications.reset()
		GameAudio.end_session()
		read_aloud.clear()
		native_accounts.clear()
		teacher_ui.clear()
		publish_approved = false
		clear_achievement_state()
		_clear_teacher_cache()
		generation += 1
		data = {}
		editor = {}
		pending = {}
		lifecycle_pending = {}
		report = {}
		lesson = {}
		attempt = {}
		activity_ui.activity = {}
		activity_ui.record = {}
		activity_ui.reset_response()
		activity_editor.activity = {}
		signed_out.emit()
	if not teacher and Backend.offline_enabled() and Backend.offline_store.pending_count() > 0:
		popup("May hindi pa na-sync na gawain", "Mawawala ang hindi pa na-sync na gawain at mga download kapag nag-sign out. Kumonekta muna upang ma-sync ito.", finish, "Burahin ang gawain at mag-sign out", "Manatiling naka-sign in")
	elif not pending.is_empty() or not lifecycle_pending.is_empty() or not native_accounts.operation.is_empty() or dirty or selected_choice>=0:
		popup("Mag-sign out?", "May hindi pa kumpirmado o naipapasang gawain. Maaaring mawala ang hindi pa naipapasa; babalikan ang server records sa susunod na pagpasok.", finish)
	elif teacher and not handoff_confirmed:
		popup("Mag-sign out?", "Kakailanganin mong mag-sign in muli para buksan ang iyong mga klase.", finish, "Mag-sign out", "Manatili rito")
	else:
		finish.call()

func _confirm_audio(payload: Dictionary, response: Dictionary) -> void:
	if teacher or preview:
		return
	var already_complete := false
	if payload.get("action") == "reading":
		already_complete = reading_for(str(payload.get("lesson_id", ""))).get("complete", false)
	GameAudio.confirmed(payload, response, already_complete)

func system_back() -> void:
	if _navigation_locked() or route == "home":
		return
	GameAudio.play_cue("ui-back")
	back()

func back() -> void:
	if not teacher and route == "profile" and student_ui.editing_avatar():
		student_ui.cancel_avatar_edit()
		return
	if not teacher and route == "profile" and student_ui.editing_name():
		student_ui.cancel_name_edit()
		return
	if route == "workspace_settings" or (not teacher and route == "account_password"):
		navigate(-1)
		return
	if _student_full_screen() or (teacher and (route not in _tab_routes() or (route == "reports" and report.has("lesson")))) or route in ["reader","question","review","overview","editor","preview","publish","report_detail"]:
		navigate(-1)
	else:
		navigate(0)

func _teacher_class_badge() -> void:
	var home := _teacher_home()
	var target := button("", choose_class, true)
	target.name = "TeacherClassSelector"
	target.disabled = busy or route in ["publish", "account_review", "account_pending", "account_credentials", "publication_done"]
	var class_name_text := str(selected_class.get("name", "Klase"))
	target.accessibility_name = "Palitan ang klase: " + class_name_text
	var panel := PanelContainer.new()
	var face: StyleBoxFlat = shell.home_box(Color("fffdf6"), Color("ded4bb"), 14, 0, 5) if home else shell.home_box(Color("edf2e2"), Color("d5dfc6"), 16, 0, 12)
	if home:
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		face.content_margin_left = 11
		face.content_margin_right = 11
	panel.add_theme_stylebox_override("panel", face)
	body.remove_child(target)
	body.add_child(panel)
	target.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	target.add_theme_stylebox_override("hover", target.get_theme_stylebox("normal"))
	target.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	panel.add_child(target)
	if home:
		target.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.move_child(target, 0)
		# The hit area stays inset. Extend only the paint to the card's edges.
		var held := face.duplicate() as StyleBoxFlat
		held.bg_color = Color("eff2e4")
		for edge in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			held.set_expand_margin(edge, face.get_margin(edge))
		held.set_content_margin_all(0)
		target.add_theme_stylebox_override("pressed", held)
		target.add_theme_stylebox_override("hover_pressed", held)
	else:
		target.add_theme_stylebox_override("pressed", shell.home_box(Color("b8d39d66"), Color.TRANSPARENT, 14, 0, 0))
	row.add_child(shell.home_art("workspace/teacher-nav-classes-v1.webp", Vector2(29,29)))
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if home:
		copy.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(copy)
	copy.add_child(shell.home_text(class_name_text, 15, Color("365d3b"), 500))
	var metadata: Array[String] = []
	if selected_class.has("grade"):
		metadata.append("Baitang " + str(selected_class.grade))
	if selected_class.has("school_year"):
		metadata.append(str(selected_class.school_year))
	if not metadata.is_empty():
		copy.add_child(shell.home_text(" · ".join(metadata), 11, Color("886427")))
	var change: Label = shell.home_text("Palitan" if home else ("Klase" if target.disabled else "Palitan"), 14, Color("365d3b"))
	change.autowrap_mode = TextServer.AUTOWRAP_OFF
	change.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(change)
	if not home and not target.disabled:
		row.add_child(UiIcon.art(UiIcon.DOWN, 16))

func _show_teacher_home() -> void:
	if not selected_class.get("active", true):
		var archive := _teacher_mission(body, "Ulat", "reports", "Naka-archive ang klase", "Maaari mo pa ring tingnan ang mga ulat. Ibalik ang klase sa Klase para makapag-edit muli.", navigate.bind(3), "Tingnan ang mga ulat")
		button("Pamahalaan ang klase", navigate.bind(1), true, archive)
		return
	var columns := BoxContainer.new()
	columns.name = "TeacherHomeColumns"
	columns.vertical = true
	columns.add_theme_constant_override("separation", 18)
	body.add_child(columns)
	columns.resized.connect(func(): columns.vertical = columns.size.x < 650)
	var work := VBoxContainer.new()
	work.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	work.size_flags_stretch_ratio = 1.2
	columns.add_child(work)
	var tools := VBoxContainer.new()
	tools.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_theme_constant_override("separation", 8)
	columns.add_child(tools)

	var drafts: Array = data.get("drafts", []).filter(func(item): return not item.get("published", false))
	if data.get("students", []).is_empty():
		_teacher_mission(work, "Paghahanda ng klase", "classes", "Idagdag ang unang mag-aaral", "Gumawa ng account para makapasok ang mag-aaral sa klase.", native_accounts.start, "Magdagdag ng mag-aaral")
	elif not drafts.is_empty():
		var draft: Dictionary = drafts[0]
		var game: bool = draft.content.get("kind", "lesson") == "game"
		var title := str(draft.content.get("title", "")).strip_edges()
		if title.is_empty():
			title = "Larong walang pamagat" if game else "Araling walang pamagat"
		var pages: int = draft.content.get("pages", []).size()
		var detail := "Wala pang pahina ng babasahin." if pages == 0 else "%s pahina ng babasahin" % pages
		_teacher_mission(work, "Draft na laro" if game else "Draft na aralin", "lessons", title, "" if game else detail, edit_draft.bind(draft), "Ituloy ang laro" if game else "Ituloy ang aralin")
	elif not data.get("lessons", []).is_empty():
		_teacher_mission(work, "Ulat", "reports", "Tingnan ang progreso ng klase", "Balikan ang mga tala ng pagbasa at pagtataya.", navigate.bind(3), "Tingnan ang pag-unlad")
	else:
		_teacher_mission(work, "Paghahanda ng aralin", "lessons", "Ihanda ang unang aralin", "Magdagdag ng babasahin. Maaari mo rin itong sundan ng laro.", new_draft, "Gumawa ng aralin")
	_teacher_links(tools, drafts.size())

func _teacher_mission(parent: Control, caption: String, icon: String, title: String, description: String, action: Callable, cta: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = "TeacherMission"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", shell.home_box(Color("edf2df"), Color("d4debf"), 20, 0, 14))
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	panel.add_child(column)
	var kicker := HBoxContainer.new()
	kicker.add_theme_constant_override("separation", 8)
	column.add_child(kicker)
	kicker.add_child(shell.home_art("workspace/teacher-nav-" + icon + "-v1.webp", Vector2(22, 22)))
	var caption_label: Label = shell.home_text(caption, 14, Color("365d3b"), 500)
	caption_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kicker.add_child(caption_label)
	column.add_child(shell.home_text(title, 26, Color("294936"), 600))
	if not description.is_empty():
		column.add_child(shell.home_text(description, 15, Color("4f5c43")))
	var primary := button(cta, action, false, column)
	primary.name = "TeacherPrimaryAction"
	_style_teacher_home_primary(primary)
	return column

func _style_teacher_home_primary(target: Button) -> void:
	const ControlStyle = preload("res://scripts/TeacherControl.gd")
	ControlStyle.raised(target, true, true)
	ControlStyle.forward_icon(target)
	var pressed := target.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	pressed.bg_color = pressed.bg_color.darkened(0.08)
	pressed.shadow_offset.y = 1
	target.add_theme_stylebox_override("pressed", pressed)
	target.add_theme_stylebox_override("hover_pressed", pressed)

func _style_teacher_home_utility(target: Button) -> void:
	var resting := StyleBoxEmpty.new()
	resting.content_margin_left = 8
	resting.content_margin_right = 8
	resting.content_margin_top = 2
	resting.content_margin_bottom = 2
	var held: StyleBoxFlat = shell.home_box(Color("e6edd6"), Color.TRANSPARENT, 10, 0, 0)
	held.set_border_width_all(0)
	held.content_margin_left = 8
	held.content_margin_right = 8
	held.content_margin_top = 2
	held.content_margin_bottom = 2
	for state in ["normal", "hover", "disabled"]:
		target.add_theme_stylebox_override(state, resting)
	for state in ["pressed", "hover_pressed"]:
		target.add_theme_stylebox_override(state, held)
	target.custom_minimum_size = Vector2(48, 48)
	target.set_meta("wrap_text", false)
	target.autowrap_mode = TextServer.AUTOWRAP_OFF

func _teacher_links(parent: VBoxContainer, drafts: int) -> void:
	parent.add_child(shell.home_text("Sa klase mo", 20, Color("443354"), 600))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	parent.add_child(list)
	_teacher_shortcut(list, "Mga mag-aaral", "%s mag-aaral" % data.get("students", []).size(), "classes", 1)
	_teacher_shortcut(list, "Mga aralin", "%s nailathala · %s draft" % [data.get("lessons", []).size(), drafts], "lessons", 2)
	_teacher_shortcut(list, "Pag-unlad ng klase", "Pagbasa at pagtataya", "reports", 3)
	_teacher_home_divider(list)
	teacher_ui.class_code(list)

func _teacher_home_divider(parent: Control) -> ColorRect:
	var divider := ColorRect.new()
	divider.custom_minimum_size.y = 1
	divider.color = Color("e2d8bc")
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(divider)
	return divider

func _teacher_shortcut(list: VBoxContainer, title: String, detail: String, icon: String, destination: int) -> void:
	if list.get_child_count() > 0:
		_teacher_home_divider(list)
	var target := _teacher_list_row(list, title, detail, icon, func(): teacher_ui.open_route("roster") if destination == 1 else navigate(destination))
	target.name = "TeacherShortcut" + str(destination)

func _teacher_list_row(list: VBoxContainer, title: String, detail: String, icon: Variant, action: Callable, current := false) -> Button:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_child(panel)
	var padding := StyleBoxEmpty.new()
	padding.content_margin_top = 3
	padding.content_margin_bottom = 3
	panel.add_theme_stylebox_override("panel", padding)
	var target := button("", action, true, panel)
	target.accessibility_name = title if detail.is_empty() else title + ". " + detail
	target.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	target.add_theme_stylebox_override("hover", target.get_theme_stylebox("normal"))
	target.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	target.add_theme_stylebox_override("hover_pressed", target.get_theme_stylebox("pressed"))
	target.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	if icon is Texture2D:
		row.add_child(UiIcon.art(icon, 28))
	elif not icon.is_empty():
		var icon_prefix := "nav-" if icon == "games" else "teacher-nav-"
		row.add_child(shell.home_art("workspace/" + icon_prefix + icon + "-v1.webp", Vector2(28,28)))
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	copy.add_child(shell.home_text(title, 16, Color("365d3b") if current else Color("443354"), 550 if current else 500))
	if not detail.is_empty():
		copy.add_child(shell.home_text(detail, 13, Color("365d3b") if current else Color("625842")))
	var arrow_slot := CenterContainer.new()
	arrow_slot.custom_minimum_size.x = 32
	arrow_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(arrow_slot)
	var arrow := UiIcon.art(UiIcon.FORWARD, 21)
	arrow_slot.add_child(arrow)
	target.draw.connect(func():
		if target.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]:
			var center := Vector2(target.size.x - arrow_slot.size.x / 2.0, target.size.y / 2.0)
			target.draw_circle(center, 15, Color("d5e4bd"), true, -1.0, true))
	return target


func _teacher_onboarding() -> void:
	var column := _teacher_mission(body, "Paghahanda ng klase", "classes", "Ihanda ang unang klase", "Pagkatapos gumawa ng klase, makapagdagdag ka ng mga mag-aaral at makapagbahagi ng aralin.", teacher_ui.open_route.bind("class_create"), "Gumawa ng unang klase")
	column.get_node("TeacherPrimaryAction").name = "TeacherFirstClass"

func show_teacher_games() -> void:
	if not selected_class.get("active", true):
		teacher_ui.detail_card("Naka-archive ang klase", "Ibalik muna ang klase upang gumawa ng laro.")
		return
	body.add_child(shell.home_text("Gumawa ng hiwalay na laro", 20, Color("443354"), 600))
	var choices := HFlowContainer.new()
	choices.add_theme_constant_override("h_separation", 8)
	choices.add_theme_constant_override("v_separation", 8)
	body.add_child(choices)
	for mode in activity_ui.NAMES:
		var choice := button(str(activity_ui.NAMES[mode]), new_game.bind(mode), true, choices)
		UiIcon.button(choice, UiIcon.ADD)
		choice.custom_minimum_size = Vector2(136, 48)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var game_drafts: Array = data.get("drafts", []).filter(func(draft): return draft.content.get("kind", "lesson") == "game")
	if not game_drafts.is_empty():
		aralin_section("Mga laro ng klase")
	for draft in game_drafts:
		var game: VBoxContainer = teacher_ui.detail_card(draft.content.title, "Naibahagi na" if draft.published else "Pribadong draft")
		button("Silipin" if draft.published else "I-edit", edit_draft.bind(draft), true, game)
		if draft.published:
			button("Kopyahin sa bagong game draft", func():
				editor = {"id":_uuid(),"version":0,"published":false,"content":draft.content.duplicate(true)}
				dirty = true
				route = "editor"
				render(), true, game)

func new_game(mode: String) -> void:
	editor = {"id":_uuid(),"version":0,"published":false,"content":{"kind":"game","schema_version":2,"title":activity_ui.NAMES[mode],"description":"","pages":[],"glossary":[],"questions":[],"activities":[]}}
	activity_editor.activity = {"id":"game-"+_uuid().substr(0,8),"mode":mode,"title":activity_ui.NAMES[mode],"instructions":activity_ui.SPOKEN_INSTRUCTIONS if mode == "spoken_answer" else "Basahin at kumpirmahin ang sagot.","items":[activity_editor.new_item(mode)]}
	activity_editor.item_index = 0
	dirty = true
	route = "activity_editor"
	render()


func _clear_teacher_cache() -> void:
	teacher_data.clear()
	if teacher_ui:
		teacher_ui.clear()
	if teacher:
		classes = []
		selected_class = {}
		data = {}
		report = {}
		lesson = {}
	_teacher_report_key = ""
	_teacher_report_request = {}
	_teacher_report_loading = ""
	_teacher_report_views.clear()
	report_mode = ""
	report_completion = ""
	report_student = ""
	report_topic = ""
	report_date_from = ""
	report_date_to = ""
	_teacher_scroll.clear()
	_teacher_restoring_scroll = false
	_teacher_view_key = ""
	_teacher_data_class = ""
	_teacher_refresh_error = ""
	_teacher_refresh_deferred = false

func _teacher_key() -> String:
	var key := str(selected_class.get("id", "")) + ":" + route
	if route in ["reports", "report_detail"] and _report_is_activity():
		key += ":" + str(_teacher_report_request.get("lesson_id", report.get("lesson", {}).get("id", "")))
		if route == "report_detail":
			key += ":" + str(report.get("selected_student", {}).get("id", ""))
	return key

func _teacher_classes_payload() -> Dictionary:
	return {"action":"classes", "include_archived":true}

func _teacher_use_cached() -> void:
	var cached: Dictionary = teacher_data.peek(_teacher_classes_payload())
	if not cached.is_empty():
		classes = cached.get("classes", [])
	if route in ["profile", "workspace_settings", "teacher_guide", "classes", "class_create"]:
		loading = route == "classes" and classes.is_empty() and cached.is_empty()
		return
	if not selected_class.is_empty():
		var snapshot: Dictionary = teacher_data.peek({"action":"workspace", "class_id":selected_class.id})
		if not snapshot.is_empty():
			data = snapshot
			_teacher_data_class = str(selected_class.id)
		elif _teacher_data_class != str(selected_class.id) and not (_teacher_data_class.is_empty() and not data.is_empty()):
			data = {}
		loading = data.is_empty()

func _teacher_can_refresh_view() -> bool:
	if busy or dirty or not pending.is_empty() or not lifecycle_pending.is_empty() or not native_accounts.operation.is_empty() or not native_accounts.credentials.is_empty():
		return false
	if is_instance_valid(confirm) and confirm.is_inside_tree():
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focus) and focus != _teacher_refresh_button and is_instance_valid(shell) and shell.scroll.is_ancestor_of(focus):
		return false
	return route in ["home", "classes", "class_hub", "roster", "lessons", "games", "reports"]

func _teacher_present_refresh() -> void:
	if _teacher_view_key != _teacher_key():
		render()
	elif _teacher_can_refresh_view():
		render()
	else:
		_teacher_refresh_deferred = true

func _build_teacher_toolbar() -> void:
	_teacher_toolbar = HBoxContainer.new()
	_teacher_toolbar.name = "TeacherRefreshBar"
	_teacher_toolbar.alignment = BoxContainer.ALIGNMENT_END
	_teacher_toolbar.add_theme_constant_override("separation", 8)
	# Outside replaceable paper content, within the same scrolling margin.
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	var parent: Node = shell.content.get_parent()
	parent.remove_child(shell.content)
	parent.add_child(column)
	column.add_child(_teacher_toolbar)
	column.add_child(shell.content)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_teacher_read_status = Label.new()
	_teacher_read_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_teacher_read_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_teacher_read_status.add_theme_font_size_override("font_size", 14)
	_teacher_read_status.add_theme_color_override("font_color", Color("626953"))
	_teacher_toolbar.add_child(_teacher_read_status)

func _configure_teacher_refresh_button() -> void:
	var utility: bool = _teacher_home() or route in ["classes", "lessons", "teacher_lesson", "reports", "report_detail"] or route in teacher_ui.DETAIL_ROUTES
	if is_instance_valid(_teacher_refresh_button):
		if bool(_teacher_refresh_button.get_meta("compact_utility", false)) == utility:
			return
		_teacher_toolbar.remove_child(_teacher_refresh_button)
		_teacher_refresh_button.queue_free()
	_teacher_refresh_button = shell.home_button("I-refresh", _teacher_manual_refresh)
	UiIcon.button(_teacher_refresh_button, UiIcon.RETRY, 18)
	_teacher_refresh_button.name = "TeacherRefresh"
	_teacher_refresh_button.set_meta("compact_utility", utility)
	_teacher_refresh_button.set_meta("wrap_text", false)
	_teacher_refresh_button.autowrap_mode = TextServer.AUTOWRAP_OFF
	_teacher_refresh_button.custom_minimum_size = Vector2(96, 48)
	if utility:
		_style_teacher_home_utility(_teacher_refresh_button)
	_teacher_refresh_button.accessibility_name = "I-refresh ang pinakabagong tala"
	_teacher_toolbar.add_child(_teacher_refresh_button)

func _update_teacher_read_status() -> void:
	if not is_instance_valid(_teacher_read_status):
		return
	_teacher_read_status.text = _teacher_refresh_error
	if _teacher_read_status.get_parent() != _teacher_toolbar:
		_teacher_read_status.visible = _teacher_toolbar.visible and not _teacher_refresh_error.is_empty() and not (not error_message.is_empty() and data.is_empty())
	if is_instance_valid(shell) and not shell.header.visible:
		_teacher_read_status.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if _teacher_read_status.text.is_empty() else Control.SIZE_EXPAND_FILL
	var retry := not _teacher_refresh_error.is_empty()
	_teacher_refresh_button.text = "Subukan muli" if retry else "I-refresh"
	_teacher_refresh_button.accessibility_name = "Subukan muli ang pagkuha ng tala" if retry else "I-refresh ang pinakabagong tala"
	_teacher_refresh_button.disabled = busy
	_update_workspace_progress()

func _teacher_manual_refresh() -> void:
	if busy:
		return
	_teacher_force = true
	await refresh()

func _teacher_read(payload: Dictionary, force := false) -> Dictionary:
	var current := generation
	var session: int = Backend._generation
	var view_key := _teacher_key()
	_teacher_reads[view_key] = int(_teacher_reads.get(view_key, 0)) + 1
	_update_workspace_progress()
	var result: Dictionary = await teacher_data.read(payload, _teacher_transport, force)
	if _teacher_reads[view_key] == 1:
		_teacher_reads.erase(view_key)
	else:
		_teacher_reads[view_key] -= 1
	if not is_inside_tree() or current != generation or session != Backend._generation:
		return {"error":{"code":"cancelled", "message":"Kinansela ang kahilingan."}}
	_update_workspace_progress.call_deferred()
	return result

func _teacher_transport(payload: Dictionary) -> Dictionary:
	if payload.action == "classes":
		return await Backend.account(payload)
	var response := await Backend.learning(payload)
	if payload.action != "report" or payload.has("lesson_id") or response.get("error", {}).get("code") != "invalid_id":
		return response
	# Older learning APIs require a lesson ID. Use the published list from the authorized workspace read.
	var workspace: Dictionary = teacher_data.peek({"action":"workspace", "class_id":payload.class_id})
	if not workspace.has("lessons"):
		return response
	var publications: Array[Dictionary] = []
	for lesson_item in workspace.lessons:
		publications.append({"id":lesson_item.id, "title":lesson_item.content.title})
	publications.sort_custom(func(a: Dictionary, b: Dictionary): return a.title.naturalnocasecmp_to(b.title) < 0)
	return {"publications":publications, "overview_unavailable":true}

func _refresh_teacher() -> void:
	var current := generation
	var view := route
	var class_id := str(selected_class.get("id", ""))
	var force := _teacher_force
	_teacher_force = false
	if view in ["profile", "workspace_settings", "teacher_guide"]:
		loading = false
		if _teacher_view_key != _teacher_key():
			render()
		return
	_teacher_use_cached()
	if _teacher_view_key != _teacher_key() or loading:
		render()
	var initial_loading := loading
	var before_classes := classes.duplicate(true)
	var response := await _teacher_read(_teacher_classes_payload(), force)
	if not is_inside_tree() or current != generation or view != route or class_id != str(selected_class.get("id", "")):
		return
	if response.has("error"):
		if response.error.get("code") == "cancelled":
			return
		_teacher_refresh_error = str(response.error.get("message", "Hindi ma-update ang tala."))
		var was_loading := loading
		loading = false
		_update_teacher_read_status()
		if classes.is_empty() or was_loading:
			error_message = _teacher_refresh_error
			_teacher_present_refresh()
		return
	classes = response.get("classes", [])
	if selected_class.is_empty() and not classes.is_empty():
		selected_class = classes[0]
		for available in classes:
			if available.get("active", true):
				selected_class = available
				break
	elif not selected_class.is_empty():
		selected_class = {}
		for available in classes:
			if available.id == class_id:
				selected_class = available
				break
	_teacher_refresh_error = ""
	error_message = ""
	if view in ["classes", "class_create"] or selected_class.is_empty():
		loading = false
		if selected_class.is_empty():
			data = {}
		if initial_loading or before_classes != classes or _teacher_view_key != _teacher_key():
			_teacher_present_refresh()
		_update_teacher_read_status()
		return
	class_id = str(selected_class.id)
	var before := data.duplicate(true)
	var snapshot: Dictionary = teacher_data.peek({"action":"workspace", "class_id":class_id})
	if not snapshot.is_empty():
		data = snapshot
		loading = false
		if _teacher_view_key != _teacher_key():
			render()
	response = await _teacher_read({"action":"workspace", "class_id":class_id}, force)
	if not is_inside_tree() or current != generation or view != route or class_id != str(selected_class.get("id", "")):
		return
	if response.has("error"):
		if response.error.get("code") == "cancelled":
			return
		_teacher_refresh_error = str(response.error.get("message", "Hindi ma-update ang tala."))
		loading = false
		if data.is_empty():
			error_message = _teacher_refresh_error
			_teacher_present_refresh()
		_update_teacher_read_status()
		return
	data = response
	_teacher_data_class = class_id
	var was_loading := loading
	loading = false
	error_message = ""
	_teacher_refresh_error = ""
	if was_loading or before != data or before_classes != classes or _teacher_view_key != _teacher_key():
		_teacher_present_refresh()
	_update_teacher_read_status()
	if view == "reports":
		var report_payload := _teacher_report_request
		if report_payload.is_empty():
			report_payload = _teacher_report_payload({})
		if force or report.is_empty() or not teacher_data.fresh(report_payload):
			await _teacher_load_report(report_payload, force)

func _teacher_report_payload(item: Dictionary) -> Dictionary:
	var payload := {"action":"report", "class_id":selected_class.id}
	if not report_date_from.is_empty():
		payload.date_from = report_date_from
	if not report_date_to.is_empty():
		payload.date_to = report_date_to
	if item.is_empty():
		if not report_topic.is_empty():
			payload.topic = report_topic
		return payload
	payload.lesson_id = item.id
	if not report_mode.is_empty():
		payload.mode = report_mode
	if not report_completion.is_empty():
		payload.completion = report_completion
	if not report_student.is_empty():
		payload.student_id = report_student
	return payload

func _teacher_load_report(payload: Dictionary, force := false) -> void:
	var current := generation
	var view := route
	var class_id := str(selected_class.get("id", ""))
	var expected := teacher_data.key(payload)
	var previous_key := _teacher_report_key
	_teacher_report_key = expected
	_teacher_report_request = payload.duplicate(true)
	var cached: Dictionary = teacher_data.peek(payload)
	_teacher_report_loading = expected if cached.is_empty() else ""
	if not cached.is_empty():
		var changed := report != cached or previous_key != expected
		report = cached
		if changed and view == "reports":
			render()
	else:
		report = {}
		if view == "reports":
			render()
	var response := await _teacher_read(payload, force)
	if not is_inside_tree() or current != generation or class_id != str(selected_class.get("id", "")) or route != view or _teacher_report_key != expected:
		return
	_teacher_report_loading = ""
	if response.has("error"):
		if response.error.get("code") != "cancelled":
			_teacher_refresh_error = str(response.error.get("message", "Hindi ma-update ang ulat."))
			_update_teacher_read_status()
		if cached.is_empty() and view == "reports":
			_teacher_present_refresh()
		return
	_teacher_refresh_error = ""
	_update_teacher_read_status()
	if report != response or cached.is_empty():
		report = response
		if view == "reports":
			_teacher_present_refresh()

func _teacher_restore_scroll(key: String) -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if is_inside_tree() and is_instance_valid(shell) and key == _teacher_view_key:
		_layout()
		if KeyboardLayout.height == 0:
			shell.scroll.scroll_vertical = int(_teacher_scroll.get(key, 0))
		_teacher_restoring_scroll = false


func _teacher_save_class_view() -> void:
	if not selected_class.is_empty():
		_teacher_report_views[str(selected_class.id)] = {"mode":report_mode, "completion":report_completion, "student":report_student, "topic":report_topic, "date_from":report_date_from, "date_to":report_date_to, "request":_teacher_report_request.duplicate(true)}

func _teacher_restore_class_view() -> void:
	var view: Dictionary = _teacher_report_views.get(str(selected_class.get("id", "")), {})
	report_mode = view.get("mode", "")
	report_completion = view.get("completion", "")
	report_student = view.get("student", "")
	report_topic = view.get("topic", "")
	report_date_from = view.get("date_from", "")
	report_date_to = view.get("date_to", "")
	_teacher_report_request = view.get("request", {}).duplicate(true)
	_teacher_report_key = teacher_data.key(_teacher_report_request) if not _teacher_report_request.is_empty() else ""
	_teacher_report_loading = ""
	report = teacher_data.peek(_teacher_report_request) if not _teacher_report_request.is_empty() else {}

func _teacher_switch_class(item: Dictionary) -> void:
	_teacher_save_class_view()
	selected_class = item
	data = {}
	lesson = {}
	_teacher_restore_class_view()
