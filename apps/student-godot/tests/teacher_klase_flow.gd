extends SceneTree
## Verify the teacher's class and roster navigation with in-memory class data.

const VENUS := {"id":"venus", "name":"Venus", "active":true, "grade":6, "school_year":"2026–2027", "code":"ABC123"}
const EARTH := {"id":"earth", "name":"Earth na May Napakahabang Pangalan ng Seksyon", "active":true}
const MARS := {"id":"mars", "name":"Mars", "active":false}
const ANA := {"id":"ana", "first_name":"Ana", "last_name":"Reyes", "username":"ana.reyes", "status":"active", "enrollment_confirmed":true}
const LEO := {"id":"leo", "first_name":"Leo", "last_name":"Santos", "username":"leo.santos", "status":"active"}
var workspace
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _settle() -> void:
	await create_timer(0.12).timeout
	await process_frame

func _button(label: String) -> Button:
	for control in workspace.target_buttons:
		var button := control as Button
		if is_instance_valid(button) and button.is_visible_in_tree():
			if button.text == label or button.accessibility_name.begins_with(label):
				return button
	return null

func _press(label: String) -> void:
	var button := _button(label)
	_check(is_instance_valid(button), "Expected a visible button for " + label)
	if is_instance_valid(button):
		button.pressed.emit()
	await _settle()

func _seed(payload: Dictionary, value: Dictionary) -> void:
	var cache = workspace.teacher_data
	var now: int = cache.clock.call()
	cache.entries[cache.key(payload)] = {"payload":payload, "value":value, "time":now, "used":now}

func _first_screen(scroll: ScrollContainer, control: Control) -> bool:
	var bounds := scroll.get_global_transform_with_canvas().affine_inverse() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
	return bounds.position.y >= 0 and bounds.end.y <= scroll.size.y

func _run() -> void:
	DisplayServer.window_set_size(Vector2i(320, 500))
	workspace = load("res://scripts/LearningWorkspace.gd").new()
	workspace.teacher = true
	root.add_child(workspace)
	workspace.loading = false
	workspace.classes = [EARTH, VENUS, MARS]
	for index in range(24):
		workspace.classes.append({"id":"section-%s" % index, "name":"Section %s" % index, "active":true})
	workspace.selected_class = EARTH
	var classes_query: Dictionary = workspace._teacher_classes_payload()
	_seed(classes_query, {"classes":workspace.classes})
	_seed({"action":"workspace", "class_id":VENUS.id}, {"students":[ANA, LEO], "drafts":[], "lessons":[]})
	_seed({"action":"workspace", "class_id":EARTH.id}, {"students":[], "drafts":[], "lessons":[]})
	_seed({"action":"workspace", "class_id":MARS.id}, {"students":[], "drafts":[], "lessons":[]})
	workspace.route = "classes"
	workspace.render()
	await _settle()
	var scroll: ScrollContainer = workspace.shell.scroll
	scroll.scroll_vertical = 220
	await _settle()
	var index_scroll := scroll.scroll_vertical
	await _press("Venus")
	_check(workspace.route == "roster" and workspace.selected_class.id == VENUS.id, "Selecting Venus opens its roster directly.")
	_check(_button("Ana Reyes").accessibility_name.ends_with("Nakasali sa klase"), "Roster includes the student's accessible status.")
	_check(_first_screen(scroll, _button("Magdagdag ng mag-aaral")), "Add student fits before scrolling at 320 × 500.")
	var search := workspace.find_child("TeacherSearch", true, false) as LineEdit
	search.text = "leo.santos"
	search.text_changed.emit(search.text)
	_check(_button("Ana Reyes") == null and _button("Leo Santos") != null, "Search filters by username.")
	await _press("Leo Santos")
	_check(workspace.route == "student_account" and workspace.teacher_ui.chosen_student.id == LEO.id, "Student row opens the selected account.")
	_check(_button("Bumalik sa Venus") != null and _button("Palitan") == null and _button("I-reset ang password") != null, "Student account keeps a class-scoped header and exposes reset.")
	var account_labels: Array[Node] = workspace.shell.desk_heading.find_children("*", "Label", true, false)
	_check(account_labels.any(func(label: Label): return label.text == "Leo Santos"), "The student name is the page heading.")
	await _press("Bumalik")
	_check(workspace.route == "roster" and _button("Ana Reyes") == null, "Returning from an account restores roster search.")
	await _press("Magdagdag ng mag-aaral")
	_check(workspace.route == "account_create", "Add student opens native account creation.")
	_check(_button("Bumalik sa Mga mag-aaral") != null and _button("I-refresh") == null, "Account form exposes its parent link and keeps the draft free of refresh controls.")
	var keyboard = root.get_node("KeyboardLayout")
	var last_name := workspace.edit_fields.last_name as LineEdit
	last_name.grab_focus()
	keyboard._set_test_height(230)
	await _settle()
	_check(workspace.shell.compact_header.visible and _first_screen(scroll, last_name), "The keyboard keeps the focused last-name field in view.")
	last_name.release_focus()
	keyboard._set_test_height(-1)
	await _settle()
	workspace.native_accounts.row = {"username":"ana.reyes", "first_name":"Ana", "last_name":"Reyes"}
	workspace.route = "account_review"
	workspace.render()
	await _settle()
	await _press("Bumalik sa Detalye ng account")
	_check(workspace.route == "account_create" and workspace.edit_fields.username.text == "ana.reyes" and workspace.edit_fields.last_name.text == "Reyes", "Review returns to the populated account form.")
	await _press("Bumalik")
	_check(workspace.route == "roster" and workspace.selected_class.id == VENUS.id, "Creation returns to the same roster.")
	workspace.native_accounts.credentials = [{"username":"ana.reyes", "temporary_password":"fixture-only"}]
	workspace.route = "account_credentials"
	workspace.render()
	await _settle()
	_check(_button("Bumalik") == null and _button("I-refresh") == null and not workspace.shell.tabs.get_parent().visible, "The private handoff omits navigation and refresh.")
	await _press("Tapos na ang pribadong handoff")
	_check(workspace.route == "roster" and workspace.native_accounts.credentials.is_empty(), "Completing the private handoff clears the temporary credential.")
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		var previous := DisplayServer.clipboard_get()
		await _press("Kopyahin")
		var status := workspace.find_child("TeacherClassCodeStatus", true, false) as Label
		_check(status.text == "Nakopya ang code", "Copy acknowledges the selected class code action.")
		if DisplayServer.clipboard_get() == VENUS.code:
			DisplayServer.clipboard_set(previous)
	await _press("Mga tool ng klase")
	await _press("Pamahalaan ang klase")
	_check(workspace.route == "class_settings", "Class tools lead to class settings.")
	_check(_button("Bumalik sa Venus") != null and _button("Palitan") == null, "Class settings identify the parent class without a class switcher.")
	await _press("Bumalik")
	_check(workspace.route == "roster" and _button("Pamahalaan ang klase") != null, "Settings return to the roster with tools still expanded.")
	await _press("Mga klase ko")
	_check(workspace.route == "classes" and scroll.scroll_vertical == index_scroll, "Class index scroll is shared across class selections.")
	await _press("Gumawa ng klase")
	_check(workspace.route == "class_create" and _button("Bumalik sa Mga klase ko") != null and _button("I-refresh") == null, "New class uses the same task header without a refresh control.")
	await _press("Bumalik sa Mga klase ko")
	search = workspace.find_child("TeacherSearch", true, false) as LineEdit
	search.text = "earth"
	search.text_changed.emit(search.text)
	await _press("Earth")
	_check(workspace.route == "roster" and workspace.body.has_node("RosterEmptyState"), "Another class uses its own roster and empty state.")
	for label: Label in workspace.shell.desk_heading.find_children("*", "Label", true, false):
		label.add_theme_font_size_override("font_size", roundi(label.get_theme_font_size("font_size") * 1.25))
	var add := _button("Magdagdag ng mag-aaral")
	add.add_theme_font_size_override("font_size", roundi(add.get_theme_font_size("font_size") * 1.25))
	await _settle()
	_check(_first_screen(scroll, add), "The add action fits with enlarged text and a long class name.")
	await _press("Mga klase ko")
	search = workspace.find_child("TeacherSearch", true, false) as LineEdit
	_check(search.text == "earth", "Returning from a class restores index search.")
	search.clear()
	search.text_changed.emit(search.text)
	await _press("Naka-archive")
	await _press("Mars")
	_check(workspace.route == "roster" and _button("Ibalik ang klase") != null and _button("Magdagdag ng mag-aaral") == null, "Archived classes expose restore and hide active account actions.")
	await _press("Mga klase ko")
	_check(_button("Mars") != null and _button("Earth") == null, "Returning preserves the archive filter.")
	workspace.teacher_ui.open_route("home_class_picker")
	await _settle()
	await _press("Mars")
	_check(workspace.route == "home" and workspace.selected_class.id == MARS.id, "The Home picker still returns to Home.")
	workspace.free()
	if failures == 0:
		print("Teacher Klase flow checks passed")
	quit(1 if failures else 0)
