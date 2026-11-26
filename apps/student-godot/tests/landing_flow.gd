extends SceneTree
## Source-only visual and navigation check; no backend or learner data required.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _mouse_button(position: Vector2, held: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = held
	root.push_input(event, true)

func _drag_to(position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)

func _check_card(button: Button, bounds: Rect2, down: bool, reduced: bool) -> void:
	await RenderingServer.frame_post_draw
	var face_down := button.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]
	var row := button.get_child(0) as HBoxContainer
	var shift := 8 if down and not reduced else 0
	if face_down != down or row.offset_top != 15 + shift or row.offset_bottom != -15 + shift or button.get_global_rect() != bounds:
		failures.append("role card press alignment: %s, down=%s, reduced=%s" % [button.accessibility_name, down, reduced])

func _check_drag(app, role: int, reduced: bool) -> void:
	app.show_landing()
	await create_timer(0.45).timeout
	var button: Button = app.buttons[role]
	var bounds := button.get_global_rect()
	var inside := button.get_global_transform_with_canvas() * (button.size / 2)
	var outside := Vector2(1, 1)
	_mouse_button(inside, true)
	await _check_card(button, bounds, true, reduced)
	_drag_to(outside)
	await _check_card(button, bounds, false, reduced)
	_mouse_button(outside, false)
	await create_timer(0.30).timeout
	if app.screen != "landing":
		failures.append("releasing outside opened sign-in")
		return
	_mouse_button(inside, true)
	_drag_to(outside)
	_drag_to(inside)
	await _check_card(button, bounds, true, reduced)
	_mouse_button(inside, false)
	await create_timer(0.30).timeout
	if app.screen != ("student_login" if role == 0 else "teacher_login"):
		failures.append("releasing inside did not open the chosen role")

func _run() -> void:
	var app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	var motion := root.get_node("Motion")
	var original_reduced: bool = motion.reduced()
	motion.set_reduced(false, false)
	var output := OS.get_environment("LW_QA_OUTPUT")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
	for dimensions in [Vector2i(320,500), Vector2i(320,854), Vector2i(390,844), Vector2i(480,854), Vector2i(720,1280), Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		for i in range(4):
			await process_frame
		app.show_landing()
		for i in range(4):
			await process_frame
		# Capture settled artwork rather than partially transparent entrance frames.
		await create_timer(0.45).timeout
		var scroll: ScrollContainer = app.find_child("PageScroll", true, false)
		if app.find_child("ReducedMotion", true, false) != null:
			failures.append("landing still exposes the motion control")
		for label in app.content.find_children("*", "Label", true, false):
			if label.has_meta("landing_font"):
				var sizing: Vector2 = label.get_meta("landing_font")
				if label.get_theme_font_size("font_size") * root.get_stretch_transform().get_scale().x < sizing.y:
					failures.append("small landing text at " + str(dimensions))
		var cast: Control = app.find_child("WelcomeCast", true, false)
		if cast.get_global_rect().end.y > app.content.get_parent().get_global_rect().position.y:
			failures.append("paper overlaps character frame at " + str(dimensions))
		if scroll.get_h_scroll_bar().max_value > scroll.size.x + 1:
			failures.append("horizontal overflow at " + str(dimensions))
		for button in app.buttons:
			if button.size.y * root.get_stretch_transform().get_scale().y < 44:
				failures.append("small role target at " + str(dimensions))
		await RenderingServer.frame_post_draw
		if not output.is_empty():
			root.get_texture().get_image().save_png(output.path_join("landing-%s-%s.png" % [dimensions.x, dimensions.y]))
		if dimensions == Vector2i(320,500):
			scroll.scroll_vertical = 10000
			await process_frame
			await RenderingServer.frame_post_draw
			if not scroll.get_global_rect().encloses(app.buttons[1].get_global_rect()):
				failures.append("teacher role cannot be reached on short screen")
			var footer := app.content.get_child(app.content.get_child_count() - 1) as Label
			if not scroll.get_global_rect().encloses(footer.get_global_rect()):
				failures.append("footer cannot be reached on short screen")
			await RenderingServer.frame_post_draw
			if not output.is_empty():
				root.get_texture().get_image().save_png(output.path_join("landing-short-scrolled.png"))
		app.buttons[0].grab_focus()
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = true
		root.push_input(key, true)
		await RenderingServer.frame_post_draw
		if app.buttons[0].get_child(0).offset_top != 23:
			failures.append("keyboard press does not depress role card")
		key = key.duplicate()
		key.pressed = false
		root.push_input(key, true)
		# A second activation during the greeting must not change the chosen role.
		app.buttons[1].pressed.emit()
		await create_timer(0.30).timeout
		if app.screen != "student_login":
			failures.append("student navigation")
		app.show_landing()
		app.buttons[1].pressed.emit()
		await create_timer(0.30).timeout
		if app.screen != "teacher_login":
			failures.append("teacher navigation")
	# Leaving the page while the greeting runs cancels its pending navigation.
	app.show_landing()
	app.buttons[0].pressed.emit()
	app.show_login(false)
	await create_timer(0.30).timeout
	if app.screen != "teacher_login":
		failures.append("stale landing transition replaced another screen")
	# Removing the landing control must still honor an existing motion preference.
	motion.set_reduced(true, false)
	for learner in [true, false]:
		app.show_landing()
		if not motion.reduced():
			failures.append("landing reset the reduced-motion preference")
		app.buttons[0 if learner else 1].pressed.emit()
		if app.screen != ("student_login" if learner else "teacher_login"):
			failures.append("reduced-motion navigation did not complete immediately")
	app.show_landing()
	await create_timer(0.45).timeout
	DisplayServer.window_set_size(Vector2i(480, 854))
	for reduced in [false, true]:
		motion.set_reduced(reduced, false)
		for role in [0, 1]:
			await _check_drag(app, role, reduced)
	motion.set_reduced(original_reduced, false)
	print("Landing visual/navigation check: ", "PASS" if failures.is_empty() else str(failures))
	quit(0 if failures.is_empty() else 1)
