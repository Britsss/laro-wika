extends SceneTree
## Exercise the live teacher controls with viewport input and fictional data.

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _settle() -> void:
	await create_timer(0.18).timeout
	await process_frame


func _center(button: Button) -> Vector2:
	return button.get_global_transform_with_canvas() * (button.size * 0.5)


func _mouse_move(position: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)


func _mouse_button(position: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


func _touch(position: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = position
	event.pressed = down
	root.push_input(event, true)


func _key(keycode: Key, down: bool, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = down
	event.shift_pressed = shift
	root.push_input(event, true)


func _click(button: Button) -> void:
	var position := _center(button)
	_mouse_move(position)
	_mouse_button(position, true)
	_mouse_button(position, false)


func _button_frame(button: Button) -> Image:
	await RenderingServer.frame_post_draw
	var pixels := root.get_texture().get_image()
	var transform := root.get_stretch_transform() * button.get_global_transform_with_canvas()
	var area := Rect2i(transform * Rect2(Vector2.ZERO, button.size))
	return pixels.get_region(area.intersection(Rect2i(Vector2i.ZERO, pixels.get_size())))


func _hold_and_cancel(button: Button, label: String) -> void:
	var normal := button.get_theme_stylebox("normal")
	var authored_held := button.get_theme_stylebox("pressed") as StyleBoxFlat
	var bounds := button.get_global_rect()
	var position := _center(button)
	_mouse_move(position)
	var resting_frame := await _button_frame(button)
	_mouse_button(position, true)
	var pressed_frame := await _button_frame(button)
	var held := button.get_theme_stylebox("pressed") as StyleBoxFlat
	_check(button.is_pressed(), label + " receives real mouse down")
	_check(pressed_frame.get_data() != resting_frame.get_data(), label + " draws the pressed appearance on the first frame")
	_check(held != null and held.content_margin_top > normal.get_margin(SIDE_TOP), label + " depresses its content")
	_check(held != null and held.bg_color == authored_held.bg_color, label + " retains its authored pressed palette")
	if normal is StyleBoxFlat:
		var face := normal as StyleBoxFlat
		var down := face.expand_margin_top - held.expand_margin_top
		_check(down > 0.0 and is_equal_approx(held.expand_margin_bottom - face.expand_margin_bottom, down), label + " moves both face edges down")
	_check(button.get_global_rect() == bounds, label + " keeps its hit target in place")
	_check(button.has_focus() and not button.has_focus(true), label + " keeps mouse focus visually hidden")
	_mouse_move(Vector2(-10, -10), true)
	var canceled_frame := await _button_frame(button)
	_check(canceled_frame.get_data() == resting_frame.get_data(), label + " draws the resting appearance on the first frame of drag cancellation")
	_mouse_button(Vector2(-10, -10), false)
	var released_frame := await _button_frame(button)
	_check(released_frame.get_data() == resting_frame.get_data(), label + " draws the resting appearance on the first frame after release")


func _run() -> void:
	var motion := root.get_node("Motion")
	var notices := root.get_node("Notifications")
	var workspace = load("res://scripts/LearningWorkspace.gd").new()
	workspace.teacher = true
	root.add_child(workspace)
	workspace.loading = false
	var classroom := {"id": "feedback-class", "name": "Sampaguita", "active": true}
	workspace.selected_class = classroom
	workspace.classes = [classroom]
	workspace.data = {"students": [], "drafts": [], "lessons": []}
	motion.set_reduced(false, false)
	for size in [Vector2i(390, 844), Vector2i(1200, 800)]:
		DisplayServer.window_set_size(size)
		workspace.hide()
		var entry = load("res://scenes/Main.tscn").instantiate()
		root.add_child(entry)
		entry.show_login(false)
		await _settle()
		var sign_in: Button
		for button: Button in entry.buttons:
			if button.has_meta("teacher_submit"):
				sign_in = button
				break
		await _hold_and_cancel(sign_in, "Teacher sign-in reference")
		entry.queue_free()
		await process_frame
		workspace.show()
		workspace.route = "home"
		workspace.render()
		await _settle()
		motion.active = true
		await _hold_and_cancel(workspace.find_child("TeacherPrimaryAction", true, false), "Home action")
		await _hold_and_cancel(workspace.find_child("TeacherRefresh", true, false), "Refresh")

		workspace.route = "classes"
		workspace.render()
		await _settle()
		await _hold_and_cancel(workspace.find_child("TeacherCreateClass", true, false), "Class action")
		var archived := workspace.find_child("Filter_archived", true, false) as Button
		_click(archived)
		_check(archived.button_pressed and not archived.has_focus(true), "selected filter keeps its state and hides mouse focus")

		var activations := [0]
		var command: Button = workspace.shell.home_button("Test action", func(): activations[0] += 1, true)
		workspace.body.add_child(command)
		await _settle()
		var command_style := command.get_theme_stylebox("normal")
		var command_bounds := command.get_global_rect()
		var command_position := _center(command)
		_mouse_move(command_position)
		var command_idle := await _button_frame(command)
		_mouse_button(command_position, true)
		await _button_frame(command)
		_mouse_button(command_position, false)
		var command_released := await _button_frame(command)
		_check(command_released.get_data() == command_idle.get_data(), "successful click draws the resting style on the first release frame")
		activations[0] = 0
		for attempt in range(3):
			_click(command)
			await process_frame
		await _settle()
		_check(activations[0] == 3 and command.get_global_rect() == command_bounds, "rapid clicks activate once each with a fixed hit target")
		_check(command.get_theme_stylebox("normal") == command_style, "rapid clicks restore the authored style")
		activations[0] = 0
		workspace.body.remove_child(command)
		command.queue_free()

		var caller: Button = workspace.shell.home_button("Test dialog", func():
			workspace.popup("Test dialog", "Fictional confirmation", func(): activations[0] += 1, "Continue", "Cancel"), true)
		workspace.body.add_child(caller)
		await _settle()
		_click(caller)
		await _settle()
		var primary: Button = notices.current.get_ok_button()
		var cancel: Button = notices.current.get_cancel_button()
		_check(cancel.has_focus() and not cancel.has_focus(true), "pointer-opened dialog has hidden default focus")
		await _hold_and_cancel(primary, "Dialog action")
		_key(KEY_TAB, true)
		_key(KEY_TAB, false)
		_check(cancel.has_focus(true), "Tab reveals dialog keyboard focus")
		_key(KEY_TAB, true, true)
		_key(KEY_TAB, false, true)
		_check(primary.has_focus(true), "Shift+Tab keeps visible focus within the dialog")
		_key(KEY_SPACE, true)
		_check(primary.is_pressed(), "keyboard activation uses the held state")
		_key(KEY_SPACE, false)
		await _settle()
		_check(activations[0] == 1 and caller.has_focus(true), "keyboard confirms once and restores visible caller focus")

		var caller_position := _center(caller)
		_touch(caller_position, true)
		_touch(caller_position, false)
		await _settle()
		cancel = notices.current.get_cancel_button()
		_check(cancel.has_focus() and not cancel.has_focus(true), "touch-opened dialog has hidden default focus")
		var cancel_position := _center(cancel)
		_touch(cancel_position, true)
		_touch(cancel_position, false)
		await _settle()
		_check(activations[0] == 1 and caller.has_focus() and not caller.has_focus(true), "touch cancel restores hidden caller focus")

		var normal := caller.get_theme_stylebox("normal") as StyleBoxFlat
		motion.set_reduced(true, false)
		_mouse_move(caller_position)
		_mouse_button(caller_position, true)
		await process_frame
		var reduced_style := caller.get_theme_stylebox("pressed") as StyleBoxFlat
		var stationary := reduced_style.expand_margin_top == normal.expand_margin_top and reduced_style.expand_margin_bottom == normal.expand_margin_bottom
		_check(caller.is_pressed() and stationary and reduced_style.bg_color != normal.bg_color, "reduced motion uses a stationary native pressed style")
		caller.disabled = true
		_mouse_button(caller_position, false)
		_click(caller)
		await _settle()
		_check(not notices.has_modal(), "disabled actions neither activate nor stay depressed")
		caller.queue_free()
		motion.set_reduced(false, false)

		workspace.route = "profile"
		workspace.render()
		await _settle()
		_check(workspace.find_child("AccountTabs", true, false) == null, "Teacher Profile shows account and settings on one page")
		var guide := workspace.find_child("TeacherProfileGuide", true, false) as Button
		var guide_position := _center(guide)
		_touch(guide_position, true)
		_touch(guide_position, false)
		await _settle()
		var back := workspace.find_child("TeacherDeskBack", true, false) as Button
		_check(workspace.route == "teacher_guide" and back != null and back.text == "Profile", "touch opens the guide with a named Profile back link")
		_click(back)
		await _settle()
		guide = workspace.find_child("TeacherProfileGuide", true, false) as Button
		_check(workspace.route == "profile" and guide.has_focus() and not guide.has_focus(true), "returning from the guide restores hidden pointer focus")
		_key(KEY_SPACE, true)
		_key(KEY_SPACE, false)
		await _settle()
		back = workspace.find_child("TeacherDeskBack", true, false) as Button
		back.grab_focus()
		_key(KEY_SPACE, true)
		_key(KEY_SPACE, false)
		await _settle()
		guide = workspace.find_child("TeacherProfileGuide", true, false) as Button
		_check(workspace.route == "profile" and guide.has_focus(true), "returning from the guide restores visible keyboard focus")

	workspace.open_account_tab("workspace_settings")
	_check(workspace.route == "profile", "the teacher settings entry resolves to Profile")
	var toggle := workspace.find_child("ReducedMotion", true, false) as CheckButton
	_click(toggle)
	await _settle()
	var preference := ConfigFile.new()
	_check(toggle.button_pressed and motion.reduced() and preference.load(motion.SETTINGS_PATH) == OK and preference.get_value("motion", "reduced") == true, "the Profile motion switch applies and saves the preference")
	motion.set_reduced(false)
	var signout := workspace.find_child("TeacherSettingsSignOut", true, false) as Button
	var ended := [false]
	workspace.signed_out.connect(func(): ended[0] = true)
	_click(signout)
	await _settle()
	_check(notices.active.get("title") == "Mag-sign out?", "Profile opens the existing sign-out confirmation")
	_click(notices.current.get_cancel_button())
	await _settle()
	_check(not ended[0] and workspace.route == "profile" and signout.has_focus(), "canceling sign-out keeps the session and restores focus")
	workspace.native_accounts.credentials = [{"username":"fixture-student", "temporary_password":"fixture-only"}]
	_click(signout)
	await _settle()
	_check(notices.active.get("title") == "Tapos na ang pribadong handoff?" and not ended[0], "sign-out protects an unfinished credential handoff")
	_click(notices.current.primary)
	await _settle()
	_check(ended[0] and workspace.native_accounts.credentials.is_empty(), "confirming sign-out ends the session and clears the private handoff")
	workspace.queue_free()
	await process_frame
	print("Teacher button feedback: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
