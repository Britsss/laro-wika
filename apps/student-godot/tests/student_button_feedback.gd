extends SceneTree
## Tests native held frames on the student tabs with fictional classroom data.

var _checks := 0
var _failures := 0
var _capture_directory := OS.get_environment("LW_STUDENT_PRESS_CAPTURES")


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _mouse(position: Vector2, held: bool, move := false) -> void:
	var event: InputEventMouse
	if move:
		event = InputEventMouseMotion.new()
	else:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = held
		event = click
	event.position = position
	event.global_position = position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)


func _touch(position: Vector2, held: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = root.get_stretch_transform() * position
	event.window_id = root.get_window_id()
	event.pressed = held
	# Godot 4.7.2's scroll container uses the mouse events synthesized from touch.
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(keycode: Key, held: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = held
	root.push_input(event, true)


func _frame() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _canvas_point(control: Control, local: Vector2) -> Vector2:
	return control.get_global_transform_with_canvas() * local


func _region(frame: Image, control: Control) -> Image:
	var transform := root.get_stretch_transform() * control.get_global_transform_with_canvas()
	var pixels := Rect2i(transform * Rect2(Vector2.ZERO, control.size))
	return frame.get_region(pixels.intersection(Rect2i(Vector2i.ZERO, frame.get_size())))


func _settle() -> void:
	await create_timer(0.22).timeout
	await process_frame


func _ink_pixels(frame: Image, control: Control, ink: Color) -> PackedInt32Array:
	var region := _region(frame, control)
	var pixels := PackedInt32Array()
	for y in range(region.get_height()):
		for x in range(region.get_width()):
			if region.get_pixel(x, y).is_equal_approx(ink):
				pixels.append(y * region.get_width() + x)
	return pixels


func _hold(button: Button, caption: String, keep_readable: Control = null, ink := Color.TRANSPARENT) -> void:
	var bounds := button.get_global_rect()
	var point := _canvas_point(button, button.size * 0.5)
	var activations := [0]
	var track_press := func(): activations[0] += 1
	button.pressed.connect(track_press)
	_mouse(point, false, true)
	var idle := await _frame()
	_mouse(point, true)
	var held := await _frame()
	_check(button.is_pressed() and activations[0] == 0, caption + " enters held state without activating")
	_check(_region(idle, button).get_data() != _region(held, button).get_data(), caption + " changes on first held frame")
	_check(button.get_global_rect() == bounds, caption + " retains its hit area")
	if keep_readable:
		if ink.a == 0:
			_check(_region(idle, keep_readable).get_data() == _region(held, keep_readable).get_data(), caption + " keeps its content visible")
		else:
			var idle_ink := _ink_pixels(idle, keep_readable, ink)
			_check(not idle_ink.is_empty() and idle_ink == _ink_pixels(held, keep_readable, ink), caption + " keeps its text visible over the held color")
	var outside := Vector2(-10, -10)
	_mouse(outside, true, true)
	var cancelled := await _frame()
	_check(_region(idle, button).get_data() == _region(cancelled, button).get_data(), caption + " clears on drag out")
	_mouse(outside, false)
	var released := await _frame()
	_check(_region(idle, button).get_data() == _region(released, button).get_data() and activations[0] == 0, caption + " clears on release without activating")
	button.pressed.disconnect(track_press)
	if not _capture_directory.is_empty():
		var label := "%dx%d-%s" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y, caption]
		_check(idle.save_png(_capture_directory.path_join(label + "-idle.png")) == OK, caption + " saves idle capture")
		_check(held.save_png(_capture_directory.path_join(label + "-held.png")) == OK, caption + " saves held capture")


func _fixture() -> Dictionary:
	var lessons: Array[Dictionary] = []
	var reading: Array[Dictionary] = []
	for index in range(8):
		var lesson_id := "sample-%d" % index
		var title := "Q4 · Linggo %d · Patalastas at mga Bahagi ng Pananalita" % (index + 1)
		var content := {"title": title, "pages": ["Halimbawang pahina"], "questions": [{"prompt": "Alin ang tamang sagot?"}], "activities": []}
		lessons.append({"id": lesson_id, "content": content})
		if index < 5:
			reading.append({"lesson_id": lesson_id, "page": 0, "complete": true})
	return {
		"lessons": lessons,
		"reading": reading,
		"attempts": [],
		"achievement_catalog": [{
			"id": "sample-reading",
			"category": "reading",
			"threshold": 1,
			"name": "Unang Pagbasa",
			"description": "Tapusin ang isang aralin."
		}],
	}


func _show_target(workspace, route: String, target_name: String) -> Button:
	if workspace.route != route or not is_instance_valid(workspace.shell):
		workspace.route = route
		workspace.tab = workspace._tab_routes().find(route)
		workspace.render()
	await _settle()
	var button := workspace.find_child(target_name, true, false) as Button
	if button and workspace.shell.scroll.is_ancestor_of(button):
		workspace.shell.scroll.ensure_control_visible(button)
		await _settle()
	return button


func _row_text(button: Button) -> Control:
	var content := button.get_parent().get_child(1) as HBoxContainer
	for child in content.get_children():
		if child is VBoxContainer:
			return child
	return null


func _input_cases(workspace) -> void:
	var button := await _show_target(workspace, "lessons", "HomeLesson1")
	var pane := workspace.shell.scroll as ScrollContainer
	var point := _canvas_point(button, button.size * 0.5)
	var start_scroll := pane.scroll_vertical
	_touch(point, true)
	await _frame()
	_check(button.is_pressed(), "touch shows the lesson's held state")
	var drag_position := point
	var transform := root.get_stretch_transform()
	for step in range(4):
		var delta := Vector2(0, -25)
		drag_position += delta
		var drag := InputEventScreenDrag.new()
		drag.window_id = root.get_window_id()
		drag.position = transform * drag_position
		drag.relative = transform.basis_xform(delta)
		drag.screen_relative = drag.relative
		Input.parse_input_event(drag)
		Input.flush_buffered_events()
		await process_frame
	_touch(drag_position, false)
	await _settle()
	var scrolled := is_instance_valid(pane) and pane.scroll_vertical > start_scroll
	_check(scrolled, "touch drag scrolls the lesson list (route: %s, initial offset: %d, final offset: %d)" % [workspace.route, start_scroll, pane.scroll_vertical if is_instance_valid(pane) else -1])
	_check(workspace.route == "lessons" and is_instance_valid(button) and not button.is_pressed(), "touch drag cancels the lesson action")

	workspace.route = "profile"
	workspace.tab = 4
	workspace.render()
	await _settle()
	button = workspace.find_child("AccountSettingsTab", true, false) as Button
	_touch(_canvas_point(button, button.size * 0.5), true)
	_touch(_canvas_point(button, button.size * 0.5), false)
	await _settle()
	_check(workspace.route == "workspace_settings", "touch opens Ako settings")
	button = workspace.find_child("AccountProfileTab", true, false) as Button
	_key(KEY_TAB, true)
	_key(KEY_TAB, false)
	button.grab_focus()
	_key(KEY_SPACE, true)
	_check(button.get_draw_mode() == BaseButton.DRAW_PRESSED and button.has_focus(true), "keyboard holds the Ako tab with visible focus")
	_key(KEY_SPACE, false)
	await _settle()
	_check(workspace.route == "profile", "keyboard release opens Ako profile")

	var activations := [0]
	button = workspace.button("Subok na pindutan", func(): activations[0] += 1, true)
	await _settle()
	workspace.shell.scroll.ensure_control_visible(button)
	await _settle()
	point = _canvas_point(button, button.size * 0.5)
	_mouse(point, false, true)
	var idle := await _frame()
	for index in range(3):
		_mouse(point, true)
		await _frame()
		_mouse(point, false)
		var released := await _frame()
		_check(_region(idle, button).get_data() == _region(released, button).get_data(), "utility action clears on first release frame")
	_check(activations[0] == 3, "rapid clicks activate once each")
	button.disabled = true
	_mouse(point, true)
	_mouse(point, false)
	_check(activations[0] == 3 and not button.is_pressed(), "disabled utility cannot activate")


func _run() -> void:
	var workspace = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(workspace)
	var classroom := {"id": "press-class", "name": "Venus", "active": true}
	workspace.selected_class = classroom
	workspace.classes = [classroom]
	workspace.loading = false
	workspace.data = _fixture()
	var motion := root.get_node("Motion")
	motion.set_reduced(false, false)
	for dimensions in [Vector2i(480, 854), Vector2i(320, 500), Vector2i(1200, 800)]:
		DisplayServer.window_set_size(dimensions)
		workspace.large_text = dimensions.x == 320
		var button := await _show_target(workspace, "home", "HomePrimaryAction")
		await _hold(button, "home-primary")
		button = await _show_target(workspace, "home", "HomeRewards")
		await _hold(button, "home-rewards", button.get_parent().get_child(1).get_child(1), Color("594020"))
		button = await _show_target(workspace, "home", "HomeLesson1")
		await _hold(button, "home-lesson", _row_text(button))
		button = await _show_target(workspace, "lessons", "HomeLesson1")
		await _hold(button, "aralin-lesson", _row_text(button))
		button = await _show_target(workspace, "lessons", "HomeLesson7")
		await _hold(button, "aralin-locked", _row_text(button))
		button = await _show_target(workspace, "games", "LaroGame1")
		await _hold(button, "laro-game", _row_text(button))
		button = await _show_target(workspace, "games", "Tab2")
		await _hold(button, "nav-current")
		button = await _show_target(workspace, "games", "Tab3")
		await _hold(button, "nav-destination")

	DisplayServer.window_set_size(Vector2i(480, 854))
	var progress_action := await _show_target(workspace, "progress", "ProgressGoToGames")
	await _hold(progress_action, "progress-action")
	var avatar_action := await _show_target(workspace, "profile", "AkoChangeAvatar")
	await _hold(avatar_action, "ako-avatar")
	await _input_cases(workspace)
	var primary := await _show_target(workspace, "home", "HomePrimaryAction")
	motion.set_reduced(true, false)
	await _hold(primary, "reduced-motion-primary")
	var normal := primary.get_theme_stylebox("normal") as StyleBoxFlat
	var held := primary.get_theme_stylebox("pressed") as StyleBoxFlat
	_check(is_equal_approx(normal.content_margin_top, held.content_margin_top) and normal.bg_color != held.bg_color, "reduced motion retains contrast with stationary content")
	workspace.queue_free()
	await process_frame
	print("Student button feedback: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
