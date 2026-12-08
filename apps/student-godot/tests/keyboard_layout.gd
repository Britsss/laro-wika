extends SceneTree
## Render real native routes with a test-only keyboard height.
var keyboard: Node
var app: Control
var workspace: Control
var checks := 0
var failures: Array[String] = []
var output := ""

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(5):
		await process_frame
	await RenderingServer.frame_post_draw

func pixels(control: Control) -> Rect2:
	return root.get_stretch_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func visible_in(scroll: ScrollContainer, control: Control) -> bool:
	return pixels(scroll).grow(1).encloses(pixels(control))

func capture(name: String) -> void:
	var image := root.get_texture().get_image()
	check(image.save_png(output.path_join(name + ".png")) == OK, "saved " + name)

func show_field(field: Control, pane: ScrollContainer, description: String) -> void:
	field.grab_focus()
	await settle()
	check(field.has_focus() and visible_in(pane, field), description)

func entry_checks() -> void:
	for dimensions in [Vector2i(320, 640), Vector2i(390, 844), Vector2i(720, 1280)]:
		DisplayServer.window_set_size(dimensions)
		await settle()
		app.show_login(true)
		await settle()
		var field: LineEdit = app.fields.password
		field.text = "Fictional sample"
		field.grab_focus()
		field.select(0, 4)
		var frame := app.get_node("EntryFrame")
		var pane: ScrollContainer = frame.scroll
		var submit := app.find_children("*", "Button", true, false).filter(func(button): return button.text == "Pumasok")[0] as Button
		keyboard._set_test_height(300)
		await settle()
		check(field.has_focus() and visible_in(pane, field), "student password immediately visible at " + str(dimensions))
		check(frame.compact_header.visible and not frame.illustrated_header.visible, "entry header compacts at " + str(dimensions))
		check(absf(pixels(frame).size.y - (dimensions.y - 300)) < 2, "entry frame uses the available height")
		check(visible_in(pane, submit), "sign-in action appears alongside the password at " + str(dimensions))
		if dimensions.x == 320:
			capture("student-sign-in-320-keyboard")
		app._notification(Control.NOTIFICATION_WM_GO_BACK_REQUEST)
		await settle()
		check(app.screen == "student_login" and keyboard.height == 0, "first Back dismisses the keyboard")
		check(frame.illustrated_header.visible and not frame.compact_header.visible, "illustration returns on dismissal")
		check(field == app.fields.password and field.text == "Fictional sample" and field.get_selected_text() == "Fict", "editing state survives dismissal")
		app._notification(Control.NOTIFICATION_WM_GO_BACK_REQUEST)
		await settle()
		check(app.screen == "landing", "second Back follows entry navigation")

	DisplayServer.window_set_size(Vector2i(320, 640))
	app.show_login(false)
	await settle()
	var frame := app.get_node("EntryFrame")
	keyboard._set_test_height(360)
	await show_field(app.fields.password, frame.scroll, "scaled teacher password remains visible")
	keyboard._set_test_height(250)
	await show_field(app.fields.identity, frame.scroll, "teacher email is revealed after the keyboard height changes")
	app.show_teacher_verify()
	await settle()
	frame = app.get_node("EntryFrame")
	check(app.fields.verification.virtual_keyboard_type == LineEdit.KEYBOARD_TYPE_NUMBER, "verification still requests numeric input")
	await show_field(app.fields.verification, frame.scroll, "numeric code stays visible")
	DisplayServer.window_set_size(Vector2i(390, 844))
	await settle()
	check(frame.compact_header.visible and app.fields.verification.has_focus() and visible_in(frame.scroll, app.fields.verification), "resizing with keyboard open keeps the current field visible")
	keyboard._set_test_height(0)
	DisplayServer.window_set_size(Vector2i(320, 640))
	await settle()

func welcome_artwork() -> Array[Control]:
	var frame := app.get_node("EntryFrame")
	return [
		frame.find_child("WelcomeLogo", true, false) as Control,
		frame.find_child("WelcomeCast", true, false) as Control,
	]

func check_welcome_centered(artwork: Array[Control], context: String) -> void:
	var frame := app.get_node("EntryFrame") as Control
	var center := pixels(frame).get_center().x
	for image in artwork:
		check(absf(pixels(image).get_center().x - center) < 2, str(image.name) + " stays centered " + context)

func welcome_return_checks() -> void:
	var motion := root.get_node("Motion")
	for student in [true, false]:
		for reduced in [false, true]:
			motion.set_reduced(reduced, false)
			for resized in [false, true]:
				var dimensions := Vector2i(390, 844) if resized else Vector2i(320, 640)
				var context := "(student=%s, reduced motion=%s, window resizes=%s)" % [student, reduced, resized]
				DisplayServer.window_set_size(dimensions)
				app.show_landing()
				await create_timer(0.35).timeout
				await settle()
				var original: Array[Rect2] = []
				for image in welcome_artwork():
					original.append(pixels(image))

				app.show_login(student)
				await settle()
				app.fields.password.grab_focus()
				if resized:
					DisplayServer.window_set_size(Vector2i(dimensions.x, dimensions.y - 300))
				keyboard._set_test_height(300)
				await settle()
				var sign_in := app.get_node("EntryFrame")
				var back := sign_in.compact_header.find_children("*", "Button", true, false)[0] as Button
				check(app.fields.password.has_focus() and back.is_visible_in_tree(), "back button is available while typing " + context)
				back.pressed.emit()
				await RenderingServer.frame_post_draw
				check(app.screen == "landing" and keyboard.height > 0, "back returns before the keyboard closes " + context)
				var artwork := welcome_artwork()
				var frame := app.get_node("EntryFrame") as Control
				check(pixels(frame).is_equal_approx(keyboard.area_pixels(false)), "welcome uses the full window " + context)
				check_welcome_centered(artwork, "before keyboard closes " + context)

				DisplayServer.window_set_size(dimensions)
				keyboard._set_test_height(0)
				for sample in range(5):
					await process_frame
					await RenderingServer.frame_post_draw
					check_welcome_centered(artwork, "during keyboard close " + context)
				await create_timer(0.35).timeout
				await settle()
				for index in range(artwork.size()):
					check(pixels(artwork[index]).is_equal_approx(original[index]), str(artwork[index].name) + " returns to its initial bounds " + context)
		app.show_login(student)
		await settle()
		app.fields.password.grab_focus()
		keyboard._set_test_height(300)
		var sign_in_screen: String = app.screen
		app._notification(Control.NOTIFICATION_WM_GO_BACK_REQUEST)
		check(app.screen == sign_in_screen and keyboard.height == 0, "first system Back dismisses keyboard on " + sign_in_screen)
		app._notification(Control.NOTIFICATION_WM_GO_BACK_REQUEST)
		check(app.screen == "landing", "second system Back returns to the role picker from " + sign_in_screen)
	motion.set_reduced(true, false)

func nested_pane_check() -> void:
	var surface := Control.new()
	root.add_child(surface)
	surface.scale = Vector2(0.8, 0.8)
	var outer := ScrollContainer.new()
	outer.size = Vector2(400, 320)
	surface.add_child(outer)
	keyboard.register_pane(outer)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(content)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 400
	content.add_child(spacer)
	var inner := ScrollContainer.new()
	inner.custom_minimum_size.y = 220
	content.add_child(inner)
	var inner_content := VBoxContainer.new()
	inner_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(inner_content)
	var inner_spacer := Control.new()
	inner_spacer.custom_minimum_size.y = 500
	inner_content.add_child(inner_spacer)
	var field := LineEdit.new()
	inner_content.add_child(field)
	await settle()
	field.grab_focus()
	keyboard._set_test_height(300)
	await settle()
	check(inner.scroll_vertical > 0 and outer.scroll_vertical > 0 and visible_in(inner, field) and visible_in(outer, field), "focus reveal scrolls both nested panes under a scaled ancestor")
	keyboard._set_test_height(0)
	surface.free()

func workspace_checks() -> void:
	workspace = load("res://tests/teacher_home_workspace.gd").new()
	root.add_child(workspace)
	workspace.loading = false
	workspace.selected_class = {"id": "keyboard-class", "name": "Fictional class", "active": true}
	workspace.classes = [workspace.selected_class]
	workspace.data = {}
	workspace.teacher = true
	workspace.route = "class_create"
	workspace.render()
	await settle()
	keyboard._set_test_height(300)
	await show_field(workspace.edit_fields.class_name, workspace.shell.scroll, "class name is visible")
	check(not workspace.shell.tabs.is_visible_in_tree(), "teacher tabs are hidden while editing")
	check(workspace.shell.compact_header.visible and not workspace.shell.desk_heading.visible and not workspace.shell.header.visible, "only the compact teacher header appears while editing")
	keyboard._set_test_height(0)
	await settle()
	check(workspace.shell.tabs.is_visible_in_tree(), "teacher tabs return on dismissal")
	check(workspace.shell.desk_heading.visible and not workspace.shell.compact_header.visible and not workspace.shell.header.visible, "only the desk heading returns on dismissal")

	workspace.editor = {"id":"keyboard-lesson","version":0,"content":{"title":"Sample lesson","description":"Sample text","pages":[{"text":"Fictional passage\n".repeat(35)}],"glossary":[],"questions":[],"activities":[]}}
	workspace.route = "editor"
	workspace.render()
	await settle()
	var passage: TextEdit = workspace.edit_fields.page_0
	passage.custom_minimum_size.y = 480
	await settle()
	passage.set_caret_line(22)
	passage.set_caret_column(3)
	passage.grab_focus()
	keyboard._set_test_height(450)
	await settle()
	var pane: ScrollContainer = workspace.shell.scroll
	var caret := root.get_stretch_transform() * passage.get_global_transform_with_canvas() * passage.get_caret_draw_pos()
	check(pixels(passage).size.y > pixels(pane).size.y and pixels(pane).grow(1).has_point(caret), "oversized lesson editor reveals its caret at %s within %s" % [caret, pixels(pane)])
	capture("teacher-lesson-caret-keyboard")
	var before := pane.scroll_vertical
	pane.scroll_vertical = 0
	await settle()
	check(before > 0 and pane.scroll_vertical == 0, "manual scroll is retained with keyboard open")
	var save := workspace.target_buttons.filter(func(button): return button.text == "I-save ang draft")[0] as Button
	var save_bottom := (pane.get_global_transform_with_canvas().affine_inverse() * save.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, save.size)).end.y
	pane.scroll_vertical += ceili(save_bottom - pane.size.y + 8)
	await settle()
	check(visible_in(pane, save), "lesson save is reachable by scrolling")
	keyboard._set_test_height(300)
	workspace.activity_editor.activity = {"id":"keyboard-game","title":"Sample game","instructions":"Sample instructions","mode":"typed_answer","items":[{"prompt":"Isulat ang salita","accepted":["wika"],"hint":"","explanation":"Sample feedback."}]}
	workspace.route = "activity_editor"
	workspace.render()
	await settle()
	await show_field(workspace.edit_fields.activity_accepted, workspace.shell.scroll, "activity editor multiline answer list is visible")

	keyboard._set_test_height(0)
	workspace.free()
	workspace = load("res://tests/teacher_home_workspace.gd").new()
	root.add_child(workspace)
	workspace.loading = false
	workspace.route = "profile"
	workspace.render()
	await settle()
	keyboard._set_test_height(300)
	workspace.find_child("AkoEditProfile", true, false).pressed.emit()
	workspace.find_child("AkoEditName", true, false).pressed.emit()
	await show_field(workspace.edit_fields.nickname, workspace.shell.scroll, "student nickname is visible")
	check(not workspace.shell.tabs.is_visible_in_tree(), "student tabs are hidden while editing")
	workspace.selected_class = {"id":"keyboard-class","name":"Fictional class","active":true}
	workspace.lesson = {"id":"keyboard-lesson","content":{"title":"Sample lesson"}}
	workspace.activity_ui.activity = {"id":"keyboard-game","mode":"typed_answer","items":[{"prompt":"Isulat ang salita"}]}
	workspace.activity_ui.record = {"id":"keyboard-record","kind":"practice","state":"active","answers":[]}
	workspace.route = "activity_play"
	workspace.render()
	await settle()
	var answer: LineEdit = workspace.edit_fields.written_response
	await show_field(answer, workspace.shell.scroll, "typed game answer is visible")
	answer.text = "wika"
	answer.text_changed.emit(answer.text)
	await settle()
	var submit := workspace.target_buttons.filter(func(button): return button.text == "Sagot ko na")[0] as Button
	check(visible_in(workspace.shell.scroll, submit) and not submit.disabled, "typed answer action is visible and enabled")
	capture("student-typed-answer-keyboard")
	keyboard._set_test_height(0)
	await settle()
	check(answer == workspace.edit_fields.written_response and workspace.activity_ui.response == "wika", "game input survives dismissal")
	check(not workspace.shell.tabs.is_visible_in_tree() and workspace.shell.compact_header.is_visible_in_tree(), "typed game stays full screen on keyboard dismissal")
	workspace.free()

func modal_checks() -> void:
	app.show_login(true)
	await settle()
	app.fields.password.grab_focus()
	keyboard._set_test_height(480)
	await settle()
	var notices := root.get_node("Notifications")
	notices.show_message(app, "confirmation", "Suriin ang sagot", "Fictional long message. ".repeat(32), {"cancel_text":"Bumalik","action_text":"Magpatuloy"})
	await settle()
	var modal: Control = notices.current
	var pane: ScrollContainer = notices._scroll
	check(keyboard.area_pixels().grow(1).encloses(pixels(modal)), "short keyboard-open modal fits the available area")
	check(pane.is_ancestor_of(modal.get_ok_button()), "short modal actions share the scroll pane")
	pane.scroll_vertical = int(pane.get_v_scroll_bar().max_value)
	await settle()
	check(visible_in(pane, modal.get_cancel_button()), "cancel is reachable at the bottom of the modal")
	keyboard.reveal_control(pane, modal.get_ok_button())
	await settle()
	check(visible_in(pane, modal.get_ok_button()), "confirmation is reachable by scrolling up")
	app._notification(Control.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settle()
	check(keyboard.height == 0 and notices.has_modal(), "Back dismisses keyboard before modal")
	app._notification(Control.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settle()
	check(not notices.has_modal() and app.fields.password.has_focus(), "modal dismissal restores the field on the same route")
	keyboard._set_test_height(300)
	app._set_busy(true)
	await create_timer(0.3).timeout
	await settle()
	var progress := app.get_node("LoginProgress")
	check(progress.visible and keyboard.area_pixels().grow(1).encloses(pixels(progress._status)), "blocking progress stays above the keyboard")
	app._set_busy(false)

func check_phone_header(header: Control, title: String, teacher: bool, expected_height: float) -> void:
	var back := header.find_children("*", "Button", true, false).front() as Button
	var caption := header.find_children("*", "Label", true, false).front() as Label
	var paper := header.get_theme_stylebox("panel") as StyleBoxFlat
	var bounds := pixels(header)
	check(header.is_visible_in_tree() and absf(bounds.size.y - expected_height) <= 3, title + " uses the reference height")
	check(caption.text == title and caption.get_theme_color("font_color") == Color("315a3c" if teacher else "503473"), title + " keeps its title and role color")
	check(paper.bg_color == Color("f3f5e6" if teacher else "f5edf9"), title + " keeps its role background")
	check(bounds.grow(1).encloses(pixels(back)) and bounds.grow(1).encloses(pixels(caption)), title + " keeps the back button and title inside the header")

func android_compact_header_checks() -> void:
	var presentation := root.get_node("Presentation")
	for dimensions: Vector2i in [Vector2i(1080, 2208), Vector2i(720, 1440)]:
		var density := float(dimensions.x) / (390.0 if dimensions.x == 1080 else 320.0)
		presentation._test_display_density = density
		DisplayServer.window_set_size(dimensions)
		var reference_height := 56.0 * dimensions.x / 414.0
		for student in [false, true]:
			app.show_login(student)
			await settle()
			app.fields.password.grab_focus()
			keyboard._set_test_height(roundi(250 * density))
			await settle()
			var entry = app.get_node("EntryFrame")
			var title: String = entry.compact_header._title.text
			check_phone_header(entry.compact_header, title, not student, reference_height)
			if dimensions.x == 1080:
				capture("android-student-sign-in" if student else "android-teacher-sign-in")
			keyboard._set_test_height(0)
			await settle()
			check(entry.illustrated_header.visible and not entry.compact_header.visible, title + " restores its regular header")
		app.hide()
		workspace = load("res://tests/teacher_home_workspace.gd").new()
		root.add_child(workspace)
		workspace.loading = false
		workspace.data = {}
		workspace.teacher = false
		workspace.selected_class = {"id":"header-class","name":"Fictional class","active":true}
		workspace.lesson = {"id":"header-lesson","content":{"title":"Linawin ang Patalastas"}}
		workspace.activity_ui.activity = {"id":"header-game","mode":"multiple_choice","title":"Linawin ang Patalastas","instructions":"Pumili ng sagot.","items":[]}
		workspace.route = "activity_ready"
		workspace.render()
		workspace.shell.proportional_student = true
		workspace._layout()
		await settle()
		check_phone_header(workspace.shell.compact_header, "Pili-salita", false, reference_height)
		capture("android-pili-salita-%d" % dimensions.x)
		workspace.activity_ui.record = {"pending_sync":true,"answers":[]}
		workspace.route = "activity_result"
		workspace.render()
		await settle()
		var gameplay_height := 12.0 * dimensions.x / 414.0 + maxf(44.0 * dimensions.x / 414.0, 48 * density)
		check_phone_header(workspace.shell.compact_header, "Resulta", false, gameplay_height)
		workspace.free()

		workspace = load("res://tests/teacher_home_workspace.gd").new()
		root.add_child(workspace)
		workspace.loading = false
		workspace.teacher = true
		workspace.selected_class = {"id":"header-class","name":"Fictional class","active":true}
		workspace.route = "class_create"
		workspace.render()
		await settle()
		workspace.edit_fields.class_name.grab_focus()
		keyboard._set_test_height(roundi(250 * density))
		await settle()
		var teacher_header: Control = workspace.shell.compact_header
		check_phone_header(teacher_header, teacher_header._title.text, true, reference_height)
		keyboard._set_test_height(0)
		await settle()
		check(workspace.shell.desk_heading.visible and not teacher_header.visible, "teacher class form restores its regular header")
		workspace.free()
		app.show()
	presentation._test_display_density = 0.0

func run() -> void:
	keyboard = root.get_node("KeyboardLayout")
	root.get_node("Motion").set_reduced(true, false)
	output = OS.get_environment("LW_QA_OUTPUT")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../../output/keyboard-layout")
	DirAccess.make_dir_recursive_absolute(output)
	var screen := Rect2(0, 0, 390, 844)
	var safe := Rect2(0, 30, 390, 790)
	check(keyboard.usable_area(screen, screen, safe, 300) == Rect2(0, 30, 390, 514), "keyboard and safe area intersect")
	check(keyboard.usable_area(Rect2(0, 0, 390, 544), screen, safe, 300) == Rect2(0, 30, 390, 514), "Android-resized window does not subtract the keyboard twice")
	app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await entry_checks()
	app.hide()
	await nested_pane_check()
	await workspace_checks()
	app.show()
	await modal_checks()
	keyboard._set_test_height(0)
	await welcome_return_checks()
	await android_compact_header_checks()
	keyboard._set_test_height(-1)
	var result := JSON.stringify({"checks": checks, "failures": failures})
	FileAccess.open(output.path_join("report.json"), FileAccess.WRITE).store_string(result)
	print(result)
	quit(0 if failures.is_empty() else 1)
