extends SceneTree
## Tests native held frames on the student tabs with fictional classroom data.

var _checks := 0
var _failures := 0
var _capture_directory := OS.get_environment("LW_STUDENT_PRESS_CAPTURES")

class GameSpeechStub extends Node:
	func available() -> bool:
		return true

	func cancel(_id: int) -> void:
		pass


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
		var pages: Array[Dictionary] = [{"text": "Halimbawang pahina"}]
		if index == 5:
			for number in range(2, 8):
				pages.append({"text": "Halimbawang pahina %d" % number})
		var content := {"title": title, "pages": pages, "glossary": [], "questions": [{"prompt": "Alin ang tamang sagot?"}], "activities": []}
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
	var words := content.get_node_or_null("RowWords") as Control
	if words:
		return words
	for child in content.get_children():
		if child is VBoxContainer:
			return child
	return null


func _swipe_target(workspace, route: String, target_name: String) -> void:
	var button := await _show_target(workspace, route, target_name)
	var pane := workspace.shell.scroll as ScrollContainer
	var point := _canvas_point(button, button.size * 0.5)
	var start_scroll := pane.scroll_vertical
	_touch(point, true)
	await _frame()
	_check(button.is_pressed(), target_name + " shows its held state on touch")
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
	_check(scrolled, "touch drag from %s scrolls the page (route: %s, initial offset: %d, final offset: %d)" % [target_name, workspace.route, start_scroll, pane.scroll_vertical if is_instance_valid(pane) else -1])
	_check(workspace.route == route and is_instance_valid(button) and not button.is_pressed(), target_name + " does not activate during a swipe")


func _input_cases(workspace) -> void:
	var completed := await _show_target(workspace, "lessons", "AralinCompleted")
	completed.pressed.emit()
	await _swipe_target(workspace, "lessons", "HomeLesson1")
	completed.pressed.emit()
	DisplayServer.window_set_size(Vector2i(320, 500))
	workspace.large_text = true
	await _swipe_target(workspace, "home", "HomePrimaryAction")
	DisplayServer.window_set_size(Vector2i(480, 854))
	workspace.large_text = false

	workspace.route = "profile"
	workspace.tab = 4
	workspace.render()
	await _settle()
	var button := workspace.find_child("AkoEditProfile", true, false) as Button
	_touch(_canvas_point(button, button.size * 0.5), true)
	_touch(_canvas_point(button, button.size * 0.5), false)
	await _settle()
	_check(workspace.route == "profile" and workspace.student_ui.profile_editor_open(), "touch opens the profile editor within Ako")
	button = workspace.find_child("AkoCloseProfileEditor", true, false) as Button
	_key(KEY_TAB, true)
	_key(KEY_TAB, false)
	button.grab_focus()
	_key(KEY_SPACE, true)
	_check(button.get_draw_mode() == BaseButton.DRAW_PRESSED and button.has_focus(true), "keyboard holds the profile editor's close button with visible focus")
	_key(KEY_SPACE, false)
	await _settle()
	_check(workspace.route == "profile" and not workspace.student_ui.profile_editor_open(), "keyboard release returns to the Ako landing screen")

	var activations := [0]
	button = workspace.button("Subok na pindutan", func(): activations[0] += 1, true)
	await _settle()
	workspace.shell.scroll.ensure_control_visible(button)
	await _settle()
	var point := _canvas_point(button, button.size * 0.5)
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


func _home_tasks(workspace) -> void:
	var lessons: Array = workspace.data.lessons
	var task: Dictionary = workspace._student_home_task(lessons, lessons)
	_check(task.kind == "questions" and task.item.id == "sample-0", "Home offers a follow-up assessment before new reading")
	workspace.data.reading.append({"lesson_id": "sample-6", "page": 0, "complete": false})
	task = workspace._student_home_task(lessons, lessons)
	_check(task.kind == "reading" and task.item.id == "sample-6" and task.resume, "Home prioritizes a saved first page over an earlier new lesson")
	lessons[6]["_unavailable"] = true
	task = workspace._student_home_task(lessons, lessons)
	_check(task.kind == "questions", "Home skips a saved lesson that cannot open offline")
	lessons[6].erase("_unavailable")
	workspace.data.reading.pop_back()
	for i in range(5):
		workspace.data.attempts.append({"lesson_id": "sample-%d" % i, "complete": true, "score": 1, "total": 1})
	task = workspace._student_home_task(lessons, lessons)
	_check(task.kind == "reading" and task.item.id == "sample-5" and not task.resume, "Home offers the first unlocked new reading in publication order")
	workspace.data.attempts.clear()
	_check(workspace._student_home_task([], []).kind == "empty", "Home explains when no work has been shared")
	var game := {"id": "sample-game", "content": {"kind": "game", "activities": [{"id": "game-1"}]}}
	_check(workspace._student_home_task([game], []).kind == "game", "Home offers an available standalone game")
	game["_unavailable"] = true
	_check(workspace._student_home_task([game], []).kind == "download", "Home offers recovery when a standalone game needs a download")
	workspace.data.reading.append({"lesson_id": "sample-5", "page": 2, "complete": false})


func _home_animatic(workspace, motion: Node) -> void:
	DisplayServer.window_set_size(Vector2i(480, 854))
	workspace.route = "home"
	workspace.tab = 0
	workspace.render()
	await process_frame
	var art := workspace.find_child("HomeAddie", true, false) as TextureRect
	var start := art.texture
	var action := workspace.find_child("HomePrimaryAction", true, false) as Button
	await process_frame
	var bounds := action.get_global_rect()
	var cast := workspace.find_child("HomeCast", true, false) as TextureRect
	var courtyard_still := cast.texture
	var animatic = workspace.student_ui.home_animatic
	await create_timer(0.98).timeout
	var trace: Texture2D = workspace.shell.home_texture("workspace/home/addie-trace.png")
	_check(art.texture == trace and action.get_global_rect() == bounds, "Addie starts by tracing the page while the Home action remains stationary")
	_check(cast.texture == courtyard_still, "The courtyard is still while Addie performs")
	workspace.render()
	await process_frame
	art = workspace.find_child("HomeAddie", true, false) as TextureRect
	cast = workspace.find_child("HomeCast", true, false) as TextureRect
	_check(art.texture == trace, "Rebuilding Home keeps the current pose")
	for pose in ["addie-notice", "addie-bookmark", "addie-tuck", "addie-settled"]:
		animatic._advance()
		_check(art.texture == workspace.shell.home_texture("workspace/home/" + pose + ".png") and cast.texture == courtyard_still, "Addie performs " + pose + " before the courtyard moves")
	animatic._advance()
	_check(art.texture == start and cast.texture == courtyard_still, "Both characters rest between scenes")
	var bench := Rect2i(0, 240, 510, 14)
	var bench_pixels := courtyard_still.get_image().get_region(bench).get_data()
	for pose in ["courtyard-nod", "", "courtyard-turn"]:
		animatic._advance()
		_check(art.texture == start, "Addie rests while the courtyard performs")
		if pose.is_empty():
			_check(cast.texture == courtyard_still, "Jeremiah settles before the page turn")
			continue
		var gesture := cast.texture.get_image()
		_check(cast.texture != courtyard_still and gesture.get_region(bench).get_data() == bench_pixels, "The bench stays pixel-identical during " + pose)
		if not _capture_directory.is_empty():
			var frame := await _frame()
			frame.save_png(_capture_directory.path_join("480x854-" + pose + ".png"))
	animatic._advance()
	_check(cast.texture == courtyard_still, "The courtyard returns to its resting pose")
	animatic._advance()
	animatic._advance()
	_check(art.texture == trace, "The animatic repeats after the shared rest")
	animatic.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(art.texture == start and cast.texture == courtyard_still and animatic._delay.is_stopped(), "Backgrounding the app stops the characters")
	animatic.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await process_frame
	animatic._advance()
	motion.set_reduced(true, false)
	await process_frame
	_check(art.texture == start and cast.texture == courtyard_still and animatic._delay.is_stopped(), "Reduced motion immediately stops both characters")
	await create_timer(0.50).timeout
	_check(art.texture == start, "Reduced motion keeps Addie on a still pose")
	motion.set_reduced(false, false)
	workspace.route = "lessons"
	workspace.render()
	workspace.route = "home"
	workspace.tab = 0
	workspace.render()
	await _settle()
	art = workspace.find_child("HomeAddie", true, false) as TextureRect
	action = workspace.find_child("HomePrimaryAction", true, false) as Button
	_check(art.texture == start, "Returning to Home starts a new animatic")
	var point := _canvas_point(action, action.size * 0.5)
	_mouse(point, true)
	_mouse(point, false)
	await _settle()
	_check(workspace.route == "reader" and workspace.lesson.id == "sample-5" and workspace.page == 2, "The Home action opens the exact saved reading page during the animatic")
	_check(not is_instance_valid(art) and animatic._delay.is_stopped(), "Leaving Home releases the artwork and stops the animatic")
	var original_data: Dictionary = workspace.data
	var finished_lesson: Dictionary = original_data.lessons[5]
	workspace.data = {"lessons": [finished_lesson], "reading": [{"lesson_id": finished_lesson.id, "page": 6, "complete": true}]}
	workspace.route = "home"
	workspace.tab = 0
	workspace.render()
	await process_frame
	var followup := workspace.find_child("HomePrimaryAction", true, false) as Button
	var mascot := workspace.find_child("HomeAddie", true, false) as TextureRect
	_check(mascot != null and mascot.is_visible_in_tree() and mascot.texture == start and followup.text.begins_with("Maglaro"), "The follow-up activity uses Addie's seated Home pose")
	animatic._advance()
	_check(mascot.texture == trace, "Addie animates on the follow-up activity after reading")
	if not _capture_directory.is_empty():
		var frame := await _frame()
		frame.save_png(_capture_directory.path_join("480x854-home-after-reading.png"))
	workspace.data.attempts = [{"lesson_id": finished_lesson.id, "complete": true, "score": 1, "total": 1}]
	workspace.large_text = true
	workspace.render()
	await process_frame
	followup = workspace.find_child("HomePrimaryAction", true, false) as Button
	mascot = workspace.find_child("HomeAddie", true, false) as TextureRect
	_check(mascot != null and mascot.is_visible_in_tree() and mascot.texture == trace and followup.text == "Tingnan ang progreso", "Addie's animatic continues on all-work-done Home with large text")
	animatic._advance()
	_check(mascot.texture == workspace.shell.home_texture("workspace/home/addie-notice.png"), "Addie advances to the next pose on the completion card")
	motion.set_reduced(true, false)
	_check(mascot.texture == start and animatic._delay.is_stopped(), "Reduced motion freezes Addie in the seated pose on the completion card")
	motion.set_reduced(false, false)
	workspace.large_text = false
	workspace.data = original_data
	workspace.route = "lessons"
	workspace.tab = 1
	workspace.render()


func _aralin_index(workspace, motion) -> void:
	DisplayServer.window_set_size(Vector2i(320, 500))
	workspace.large_text = true
	workspace.data = _fixture()
	workspace.data.lessons[5].content.description = "Kilalanin ang mga salitang ginagamit sa patalastas."
	workspace.data.lessons[5].content.pages[0].text = "Halimbawang patalastas para sa pagsasanay. ".repeat(20)
	workspace.data.reading.append({"lesson_id": "sample-5", "page": 0, "complete": false})
	workspace.render()
	var completed := await _show_target(workspace, "lessons", "AralinCompleted")
	var earlier := workspace.find_child("HomeLesson2", true, false) as Button
	_check(not earlier.is_visible_in_tree(), "completed lessons start collapsed")
	var resume := workspace.find_child("AralinResume", true, false) as Button
	_check(resume != null and "Pahina 1 sa 7" in resume.accessibility_name, "a saved first page has an inline resume action")
	var pane := workspace.shell.scroll as ScrollContainer
	_check(pane.get_global_rect().encloses(resume.get_global_rect()), "inline resume is visible on a 320 × 500 first screen with large text (%s in %s)" % [resume.get_global_rect(), pane.get_global_rect()])
	if not _capture_directory.is_empty():
		var frame := await _frame()
		frame.save_png(_capture_directory.path_join("320x500-aralin-index.png"))
	resume.pressed.emit()
	await _settle()
	_check(workspace.route == "reader" and workspace.lesson.id == "sample-5" and workspace.page == 0, "inline resume opens the saved page directly")
	var footer := workspace.find_child("StudentReaderFooter", true, false) as Control
	var next_page := workspace.find_child("ReaderNext", true, false) as Button
	var previous := workspace.find_child("ReaderPrevious", true, false) as Button
	var reader_pane := workspace.shell.scroll as ScrollContainer
	var reader_bounds := footer.get_global_rect()
	_check(previous.disabled and reader_pane.get_global_rect().end.y <= reader_bounds.position.y + 1.0, "first-page footer is separate from the scrollable passage")
	reader_pane.scroll_vertical = int(reader_pane.get_v_scroll_bar().max_value)
	await _settle()
	_check(reader_pane.scroll_vertical > 0 and footer.get_global_rect() == reader_bounds, "a long passage scrolls while page controls stay fixed")
	reader_pane.scroll_vertical = 0
	if not _capture_directory.is_empty():
		var frame := await _frame()
		frame.save_png(_capture_directory.path_join("320x500-aralin-reader.png"))
	workspace.fail_reading_save = true
	next_page.pressed.emit()
	await _settle()
	_check(workspace.page == 0, "a failed page save keeps the current page")
	workspace.fail_reading_save = false
	next_page.pressed.emit()
	await _settle()
	_check(workspace.page == 1 and workspace.reading_for("sample-5").page == 1, "the footer advances and saves the page")
	var help := workspace.find_child("ReadingHelpOptionsToggle", true, false) as Button
	var practice := workspace.find_child("ReadingHelpToggle", true, false) as Button
	_check(not practice.is_visible_in_tree(), "optional practice begins inside collapsed reading help")
	help.set_pressed(true)
	_check(practice.is_visible_in_tree(), "reading help reveals optional practice")
	help.set_pressed(false)
	await workspace.turn_page(0)
	await workspace._navigate_student_detail(-1)
	await _settle()
	var art = workspace.find_child("AralinOverviewCharacter", true, false)
	var read := workspace.find_child("AralinRead", true, false) as Button
	var status := workspace.find_child("AralinReadingStatus", true, false) as Label
	var start := art.texture as AtlasTexture
	var bounds := read.get_global_rect()
	_check(status.text == "Pahina 1 sa 7" and workspace.shell.scroll.get_global_rect().encloses(bounds), "overview shows the saved first page and keeps resume visible on the shortest phone")
	_check(start.atlas == workspace.shell.home_texture("workspace/classmates/mariella-reading.png"), "lesson six uses Mariella's reading poses")
	var was_active: bool = motion.active
	motion.active = true
	art._advance()
	var middle: Texture2D = art.texture
	art._advance()
	art._advance()
	_check(art.texture == start and read.get_global_rect() == bounds, "the three-pose loop returns to its first pose without moving the read button")
	art._advance()
	_check(middle != start and art.texture == middle, "Mariella lifts the bookmark again on the next loop")
	var back := workspace.shell.compact_header._back as Button
	_check(back.text == "Mga aralin" and not back.has_meta("motion_bound"), "the Aralin back button uses its authored held feedback")
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		_check(back.get_theme_color(state) == back.get_theme_color("font_color"), "Aralin back label keeps its color in " + state)
	var back_focus := back.get_theme_stylebox("focus") as StyleBoxFlat
	_check(not back_focus.draw_center and back_focus.border_width_top > 0, "Aralin keyboard focus draws an outline without a highlight fill")
	await _hold(back, "aralin-overview-back")
	motion.set_reduced(true, false)
	_check(art.texture == start and art._delay.is_stopped(), "reduced motion stops the loop immediately")
	motion.active = was_active
	await _hold(back, "aralin-overview-back-reduced-motion")
	if not _capture_directory.is_empty():
		var frame := await _frame()
		frame.save_png(_capture_directory.path_join("320x500-aralin-overview.png"))
	var backend := root.get_node("Backend")
	var original_class: Dictionary = backend.classroom
	backend.classroom = workspace.selected_class
	workspace._student_fresh_until = Time.get_ticks_msec() + 15000
	var point := _canvas_point(back, back.size * 0.5)
	_mouse(point, true)
	_mouse(point, false)
	await _settle()
	_check(workspace.route == "lessons" and not is_instance_valid(art), "returning to Aralin removes the overview animatic")
	completed = await _show_target(workspace, "lessons", "AralinCompleted")
	completed.pressed.emit()
	earlier = await _show_target(workspace, "lessons", "HomeLesson2")
	var old_offset: float = earlier.global_position.y - workspace.shell.scroll.global_position.y
	earlier.pressed.emit()
	await _settle()
	_check(workspace.route == "overview" and workspace.lesson.id == "sample-1", "a completed lesson can be reopened from the group")
	await workspace._navigate_student_detail(-1)
	await _settle()
	earlier = workspace.find_child("HomeLesson2", true, false) as Button
	var restored_offset: float = earlier.global_position.y - workspace.shell.scroll.global_position.y
	_check(earlier.is_visible_in_tree() and absf(restored_offset - old_offset) <= 2, "return restores the expanded group and lesson position (%s → %s at scroll %s)" % [old_offset, restored_offset, workspace.shell.scroll.scroll_vertical])
	workspace.open_lesson(workspace.data.lessons[5])
	await workspace.begin_lesson_reading(6)
	await _settle()
	var finish := workspace.find_child("ReaderFinish", true, false) as Button
	_check(finish != null and workspace.find_child("ReaderNext", true, false) == null, "the last page replaces advance with finish")
	finish.pressed.emit()
	await _settle()
	status = workspace.find_child("AralinReadingStatus", true, false) as Label
	_check(workspace.route == "overview" and status.text == "Tapos nang basahin", "finishing returns to the overview with completed reading status")
	_check(workspace.find_child("StudentReaderFooter", true, false) == null, "the reader footer is removed on return")
	root.get_node("Notifications").reset()
	await workspace._navigate_student_detail(-1)
	await _settle()
	var next := workspace.find_child("HomeLesson7", true, false) as Button
	_check("Handa nang basahin" in next.accessibility_name, "completing one reading unlocks the next lesson")
	workspace.data.lessons[6]["_unavailable"] = true
	workspace.render()
	await _settle()
	next = workspace.find_child("HomeLesson7", true, false) as Button
	_check("para ma-download" in next.accessibility_name, "a missing download has distinct status text")
	workspace.open_lesson(workspace.data.lessons[0])
	var character := workspace.find_child("AralinOverviewCharacter", true, false) as TextureRect
	var pose := character.texture as AtlasTexture
	_check(pose != null and pose.atlas == workspace.shell.home_texture("workspace/classmates/mariella-reading.png"), "lesson one also uses Mariella's reading poses")
	await workspace.begin_lesson_reading(0)
	await _settle()
	_check(workspace.find_child("ReaderPrevious", true, false) == null and workspace.find_child("ReaderFinish", true, false) != null, "a one-page reader has a single finish action")
	workspace.route = "lessons"
	workspace.data = _fixture()
	workspace.student_ui.reset_aralin()
	backend.classroom = original_class
	motion.set_reduced(false, false)
	workspace.render()


func _laro_gallery(workspace) -> void:
	DisplayServer.window_set_size(Vector2i(320, 500))
	workspace.large_text = true
	var backend := root.get_node("Backend")
	var original_class: Dictionary = backend.classroom
	backend.classroom = workspace.selected_class
	workspace._student_fresh_until = Time.get_ticks_msec() + 60000
	var activity := {"id": "timed", "mode": "time_attack", "title": "Mga Pang-ugnay",
		"instructions": "Piliin ang sagot.", "items": [{"prompt": "Halimbawa"}]}
	workspace.data.lessons[4].content.activities = [activity]
	var attempt := {"id": "saved-game", "lesson_id": "sample-4", "activity_id": "timed",
		"kind": "assessment", "state": "paused", "complete": false, "answers": [{}]}
	workspace.data.activity_attempts = [attempt]
	workspace.route = "games"
	workspace.tab = 2
	workspace.render()
	await _settle()
	var featured := workspace.find_child("LaroFeatured", true, false) as Button
	_check(featured.text == "Ituloy ang laro" and "Mga Pang-ugnay" in featured.accessibility_name, "Laro gives a saved game priority over unstarted games")
	_check(workspace.shell.scroll.get_global_rect().encloses(featured.get_global_rect()), "Laro shows resume above the tab bar on the shortest phone")
	var ready: Node = workspace.find_child("LaroReady", true, false)
	_check(ready.get_child_count() == 5, "Laro lists each of the other playable games once")
	if not _capture_directory.is_empty():
		var frame := await _frame()
		frame.save_png(_capture_directory.path_join("320x500-laro-resume.png"))
	featured.pressed.emit()
	await _settle()
	_check(workspace.route == "activity_play" and workspace.activity_ui.record.get("id") == attempt.id and workspace.activity_ui.record.answers.size() == 1, "resume opens the existing activity with its saved answers")
	workspace.activity_ui.record.merge({"complete": true, "state": "complete", "answers": [], "score": 0}, true)
	workspace.route = "activity_result"
	workspace.render()
	await workspace._navigate_student_detail(-1)
	await _settle()
	var completed := workspace.find_child("LaroCompleted", true, false) as Control
	_check(completed.is_visible_in_tree(), "after completion, returning to Laro reveals the result")
	var result := completed.find_children("*", "Button", true, false)[0] as Button
	result.pressed.emit()
	await _settle()
	_check(workspace.route == "activity_result" and workspace.activity_ui.record.id == attempt.id, "a completed activity opens its existing result")
	await workspace._navigate_student_detail(-1)
	await _settle()
	var reading := workspace.find_child("LaroReadingToggle", true, false) as Button
	reading.pressed.emit()
	await _settle()
	var locked_games := workspace.find_child("LaroReading", true, false) as Control
	var locked := locked_games.find_children("*", "Button", true, false)[0] as Button
	_check("Linggo 6" in locked.accessibility_name and "Tapusin muna" in locked.accessibility_name, "a blocked game names the reading needed next")
	locked.pressed.emit()
	await _settle()
	_check(workspace.route == "overview" and workspace.lesson.id == "sample-5", "the blocked game opens its reading")
	await workspace.begin_lesson_reading(6)
	var finish := workspace.find_child("ReaderFinish", true, false) as Button
	finish.pressed.emit()
	await _settle()
	await workspace._navigate_student_detail(-1)
	await _settle()
	locked_games = workspace.find_child("LaroReading", true, false)
	ready = workspace.find_child("LaroReady", true, false)
	_check(workspace.route == "games" and locked_games.visible and ready.get_child_count() == 5, "finishing the reading unlocks its game and restores the expanded group")

	workspace.data.activity_attempts = []
	var original_store: RefCounted = backend.offline_store
	backend.offline_store = load("res://scripts/OfflineLearning.gd").new()
	backend.offline_store.offline = true
	var entry: Dictionary = workspace.student_ui._game_entry(workspace.data.lessons[4], activity, {}, true)
	_check(entry.caption == "Magsanay offline" and "Walang marka" in entry.detail, "offline timed practice displays its ungraded status")
	backend.offline_store = original_store
	workspace.data.activity_attempts = [
		{"id":"graded", "lesson_id":"sample-4", "activity_id":"timed", "kind":"assessment", "complete":true},
		{"id":"practice", "lesson_id":"sample-4", "activity_id":"timed", "kind":"practice", "complete":false},
	]
	entry = workspace.student_ui._game_entry(workspace.data.lessons[4], activity, {}, true)
	_check(entry.caption == "Ituloy ang laro" and "Walang marka" in entry.detail, "an active offline practice takes priority over its completed assessment")
	backend.classroom = original_class
	workspace.data = _fixture()
	workspace.student_ui.reset_laro()
	workspace.render()


func _game_detail(workspace, motion: Node) -> void:
	DisplayServer.window_set_size(Vector2i(320, 500))
	workspace.large_text = true
	var activity := {"id":"detail-timed", "title":"Mga Pang-ugnay", "mode":"time_attack",
		"instructions":"Piliin ang pang-ugnay na bubuo sa pangungusap.", "items":[
			{"id":"word", "prompt":"Magbabasa ako ___ magsusulat mamaya.", "choices":["at", "ng", "sa"]},
			{"id":"word-2", "prompt":"Basahin ___ sagutin.", "choices":["at", "ng", "sa"]},
		]}
	var item: Dictionary = workspace.data.lessons[0]
	var original_content: Dictionary = item.content.duplicate(true)
	var saved_sort := {"id":"old-sort", "title":"Salita-sort", "mode":"drag_match",
		"instructions":"Basahin at kumpirmahin ang sagot.", "items":[]}
	item.content = {"kind":"game", "title":"Salita-sort", "activities":[saved_sort], "questions":[], "pages":[]}
	workspace.activity_ui.open(item, saved_sort)
	await _settle()
	var heading := workspace.find_child("GameHeading", true, false).get_child(0) as Label
	_check(heading.text == "Pangkatin ang mga Pahayag" and heading.get_line_count() > 1 and heading.get_global_rect().end.x <= workspace.get_viewport_rect().end.x, "the old sorting title wraps inside the narrow game heading")
	_check(workspace._report_publication_title(item.id, item.content.title) == heading.text, "the report resolves the same standalone game title")
	saved_sort.title = "Mga Pahayag Tungkol sa Kalikasan"
	saved_sort.instructions = "Hanapin ang pahayag tungkol sa ulan."
	workspace.activity_ui.open(item, saved_sort)
	await _settle()
	heading = workspace.find_child("GameHeading", true, false).get_child(0) as Label
	_check(heading.text == saved_sort.title and workspace.GameWording.display_instructions(saved_sort) == saved_sort.instructions, "custom titles and directions survive the label change")
	_check(workspace.GameWording.display_title("story", "Kuwento-quest") == "Pag-unawa sa Kuwento" and workspace.GameWording.display_title("story", "Salita-sort") == "Salita-sort", "only the matching mode's former default is renamed")
	item.content = original_content.duplicate(true)
	item.content.title = "Mga Pang-ugnay"
	item.content.activities = [activity]
	item.content.questions = [{"prompt":"Alin ang pang-ugnay?", "choices":["at", "mabilis", "bata"]}]
	workspace.route = "games"
	workspace.activity_ui.open(item, activity)
	await _settle()
	var art := workspace.find_child("LeinPanuto", true, false) as TextureRect
	var start := _game_detail_button(workspace, "Magsimula")
	var bounds := start.get_global_rect()
	var first: Texture2D = workspace.shell.home_texture("workspace/games/lein_panuto-1.png")
	var footer := workspace.find_child("StudentGameFooter", true, false) as Control
	_check(not workspace.shell.scroll.is_ancestor_of(footer) and bounds.end.y < workspace.get_viewport_rect().end.y, "the start action stays in view outside the scrolling rules")
	_check(footer.is_ancestor_of(_game_detail_button(workspace, "Magsanay nang walang oras")), "untimed practice is visible before the timed assessment")
	var lifted: Texture2D = workspace.shell.home_texture("workspace/games/lein_panuto-2.png")
	var deadline := Time.get_ticks_msec() + 2700
	while art.texture != lifted and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(art.texture == lifted and start.get_global_rect() == bounds, "Lein lifts the card without moving the start action")
	deadline = Time.get_ticks_msec() + 2700
	while art.texture != first and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(art.texture == first and start.get_global_rect() == bounds, "Lein returns to the first pose and repeats on Panuto")
	if not _capture_directory.is_empty():
		var frame := await _frame()
		frame.save_png(_capture_directory.path_join("320x500-laro-panuto.png"))
	motion.set_reduced(true, false)
	var resting: Texture2D = workspace.shell.home_texture("workspace/games/lein_panuto-3.png")
	_check(art.texture == resting, "reduced motion settles Lein into her resting drawing")
	workspace.render()
	await _settle()
	art = workspace.find_child("LeinPanuto", true, false) as TextureRect
	_check(art.texture == resting, "refreshing instructions keeps the resting drawing under reduced motion")
	motion.set_reduced(false, false)

	workspace.activity_ui.record = {"id":"detail-attempt", "kind":"assessment", "state":"active", "complete":false, "answers":[]}
	workspace.activity_ui.timer_until = Time.get_ticks_msec() + 14000
	workspace.route = "activity_play"
	workspace.render()
	await _settle()
	var submit := workspace.find_child("AnswerSubmit", true, false) as Button
	var choice := _game_detail_button(workspace, "at")
	var status: Control = workspace.find_child("GameRoundStatus", true, false)
	var timer_strip := workspace.find_child("TimedRoundStrip", true, false) as Control
	_check(timer_strip.is_ancestor_of(status) and timer_strip.is_ancestor_of(workspace.find_child("ActivityCountdown", true, false)), "a timed round keeps the readout, pause and rail in one strip")
	_check(submit.disabled and is_instance_valid(choice) and workspace.shell.scroll.is_ancestor_of(submit), "the timed answer action is beside the play surface and starts disabled")
	choice.pressed.emit()
	await _settle()
	_check(not submit.disabled and workspace.activity_ui.response == 0, "a timed choice enables the fixed answer action")
	if not _capture_directory.is_empty():
		var frame := await _frame()
		frame.save_png(_capture_directory.path_join("320x500-laro-round.png"))

	workspace.dirty = false
	workspace.activity_ui.response = null
	workspace.activity_ui.record = {"id":"detail-result", "lesson_id":item.id, "activity_id":activity.id,
		"kind":"assessment", "state":"complete", "complete":true, "score":1, "answers":[
			{"response":1, "correct":false, "solution":0, "explanation":"Pinag-uugnay ng “at” ang dalawang kilos."},
			{"response":0, "correct":true, "solution":0},
		]}
	workspace.route = "activity_result"
	workspace.render()
	await _settle()
	art = workspace.find_child("AddieResulta", true, false) as TextureRect
	var review := _game_detail_button(workspace, "Balikan ang mga sagot")
	bounds = review.get_global_rect()
	first = workspace.shell.home_texture("workspace/games/addie_resulta-1.png")
	var raised: Texture2D = workspace.shell.home_texture("workspace/games/addie_resulta-2.png")
	deadline = Time.get_ticks_msec() + 2700
	while art.texture != raised and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(art.texture == raised and review.get_global_rect() == bounds, "Addie raises a star without moving the review action")
	if not _capture_directory.is_empty():
		var frame := await _frame()
		frame.save_png(_capture_directory.path_join("320x500-laro-resulta.png"))
	deadline = Time.get_ticks_msec() + 2700
	while art.texture != first and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(art.texture == first and review.get_global_rect() == bounds, "Addie repeats the animatic while Resulta is open")
	motion.set_reduced(true, false)
	var addie_resting: Texture2D = workspace.shell.home_texture("workspace/games/addie_resulta-3.png")
	_check(art.texture == addie_resting, "reduced motion switches Addie to the resting pose")
	motion.set_reduced(false, false)
	review.set_pressed(true)
	_check((workspace.find_child("ActivityReview_detail-result", true, false) as Control).visible, "the fixed action opens answer review in the page")
	workspace.activity_ui.record.pending_sync = true
	workspace.render()
	await _settle()
	_check(workspace.find_child("AddieResulta", true, false) == null and is_instance_valid(_game_detail_button(workspace, "Bumalik sa Laro")), "a result awaiting sync shows recovery text and a way back")

	workspace.route = "question"
	workspace.lesson = item
	workspace.question_index = 0
	workspace.selected_choice = -1
	workspace.attempt = {"id":"old-detail", "answers":[], "complete":false}
	workspace.render()
	await _settle()
	submit = workspace.find_child("AnswerSubmit", true, false) as Button
	_game_detail_button(workspace, "at").pressed.emit()
	_check(not submit.disabled and workspace.selected_choice == 0, "legacy Pili-salita choices enable the fixed answer action")

	activity.mode = "typed_answer"
	activity.items = [{"id":"typed-word", "prompt":"Isulat ang pang-ugnay."}]
	workspace.activity_ui.activity = activity
	workspace.activity_ui.record = {"id":"detail-typed", "kind":"practice", "state":"active", "complete":false, "answers":[]}
	workspace.activity_ui.feedback_index = -1
	workspace.activity_ui.timer_until = 0
	workspace.route = "activity_play"
	workspace.render()
	await _settle()
	var keyboard := root.get_node("KeyboardLayout")
	var input: LineEdit = workspace.edit_fields.written_response
	input.grab_focus()
	keyboard._set_test_height(180)
	await _settle()
	submit = workspace.find_child("AnswerSubmit", true, false) as Button
	_check(submit.get_global_rect().end.y <= keyboard.area_in(root).end.y + 1.0, "the typed answer action remains above the software keyboard")
	keyboard._set_test_height(-1)
	item.content = original_content
	workspace.selected_choice = -1
	workspace.route = "games"
	workspace.render()


func _game_formats(workspace, motion: Node) -> void:
	DisplayServer.window_set_size(Vector2i(320, 500))
	workspace.large_text = true
	var lesson: Dictionary = workspace.data.lessons[0]
	var previous_attempts: Array = workspace.data.get("activity_attempts", []).duplicate()
	workspace.lesson = lesson
	var modes := {
		"multiple_choice": {"prompt":"Alin ang pang-uri?", "choices":["Mabilis","Bahay","Tumakbo"]},
		"time_attack": {"prompt":"Magbabasa ako ___ magsusulat.", "choices":["at","ng","sa"]},
		"matching": {"prompt":"Itapat ang salita sa kahulugan.", "left":[{"id":"a","text":"Masaya"},{"id":"b","text":"Matulin"}], "right":[{"id":"x","text":"Natutuwa"},{"id":"y","text":"Mabilis"}]},
		"drag_match": {"prompt":"Pangkatin ang mga salita.", "left":[{"id":"a","text":"Bata"},{"id":"b","text":"Sumulat"}], "right":[{"id":"x","text":"Pangngalan"},{"id":"y","text":"Pandiwa"}]},
		"flashcard": {"prompt":"masaya", "meaning":"natutuwa"},
		"story": {"prompt":"Ano ang inalagaan ni Lila?", "passage":"Araw-araw dinidiligan ni Lila ang punla.", "choices":["Punla","Ibon","Isda"]},
		"typing": {"prompt":"Ayusin ang mga salita.", "tokens":[{"id":"a","text":"Nagbasa"},{"id":"b","text":"si"},{"id":"c","text":"Lila"}]},
		"typed_answer": {"prompt":"Kabaligtaran ng mabagal."},
		"spoken_answer": {"prompt":"Kabaligtaran ng mabagal."},
	}
	var symbols := {}
	var icons := preload("res://scripts/GameIcons.gd")
	for mode in modes:
		var speech_adapter: Node = workspace.read_aloud.adapter
		var speech_stub: Node
		if mode == "spoken_answer":
			speech_stub = GameSpeechStub.new()
			workspace.read_aloud.add_child(speech_stub)
			workspace.read_aloud.adapter = speech_stub
			workspace.data.voice_answers = true
		var activity: Dictionary = {"id":mode, "mode":mode, "title":workspace.activity_ui.NAMES[mode], "items":[modes[mode]]}
		workspace.route = "activity_play"
		workspace.activity_ui.activity = activity
		workspace.activity_ui.record = {"id":"format-test-" + mode, "lesson_id":lesson.id, "activity_id":mode,
			"state":"active", "kind":"practice", "complete":false, "answers":[]}
		workspace.activity_ui.feedback_index = -1
		workspace.activity_ui.reset_response()
		workspace.activity_ui.timer_until = Time.get_ticks_msec() + 20000 if mode == "time_attack" else 0
		workspace.render()
		await _settle()
		var symbol := icons.for_mode(mode)
		var footer := workspace.find_child("StudentGameFooter", true, false) as Control
		_check(symbol != null and not symbols.has(symbol) and workspace.shell.compact_header._format_icon.texture == symbol, mode + " has a unique format icon")
		_check(workspace.shell.compact_header._back.text == "Laro", mode + " uses the shipped Laro label")
		symbols[symbol] = true
		if mode in ["time_attack", "drag_match", "typing", "flashcard"]:
			var inline_answer := workspace.find_child("AnswerSubmit", true, false) as Button
			if mode == "flashcard":
				inline_answer = _game_detail_button(workspace, "Buksan ang kahulugan")
			_check(not is_instance_valid(footer) and workspace.shell.scroll.is_ancestor_of(inline_answer), mode + " puts the answer action directly after the play area")
		else:
			_check(footer != null and not workspace.shell.scroll.is_ancestor_of(footer) and footer.get_global_rect().end.y <= workspace.get_viewport_rect().end.y + 1.0, mode + " keeps its action at the bottom")
		if not _capture_directory.is_empty():
			var frame := await _frame()
			frame.save_png(_capture_directory.path_join("320x500-game-" + mode + ".png"))
			DisplayServer.window_set_size(Vector2i(390, 844))
			workspace.large_text = false
			workspace.render()
			await _settle()
			frame = await _frame()
			frame.save_png(_capture_directory.path_join("390x844-game-" + mode + ".png"))
			DisplayServer.window_set_size(Vector2i(320, 500))
			workspace.large_text = true
			workspace.render()
			await _settle()
		match mode:
			"time_attack":
				var choices := workspace.find_child("TimedChoices", true, false) as BoxContainer
				_check(not choices.vertical, "short timed answers fit in a row on a small phone")
				_check(workspace.find_child("ActivityCountdown", true, false).visible and workspace.find_child("TimedPause", true, false).visible, "the timed round has a visible countdown rail and pause")
				workspace.find_child("TimedPause", true, false).pressed.emit()
				await _settle()
				_check(workspace.activity_ui.record.state == "paused" and _game_detail_button(workspace, "Ituloy") != null, "the countdown pause uses the existing pause flow")
				_game_detail_button(workspace, "Ituloy").pressed.emit()
				await _settle()
				_check(workspace.activity_ui.record.state == "active" and workspace.find_child("ActivityCountdown", true, false).visible, "resuming restores the countdown")
				workspace.activity_ui.timer_until = 0
				workspace.render()
				_check(workspace.find_child("ActivityCountdown", true, false) == null, "untimed practice has no countdown")
				workspace.activity_ui.activity.items[0].choices[0] = "Mahabang sagot na kailangang basahin nang buo."
				workspace.render()
				await _settle()
				choices = workspace.find_child("TimedChoices", true, false) as BoxContainer
				_check(choices.vertical, "a long timed answer uses full-width rows")
			"matching", "drag_match":
				if mode == "drag_match":
					var trays := workspace.find_child("SortingTrays", true, false) as GridContainer
					_check(trays.columns == 2 and trays.get_child(0).position.y == trays.get_child(1).position.y, "short category names show both trays together on a small phone")
				_game_format_target(workspace, "source:a").pressed.emit()
				_game_format_target(workspace, "destination:x").pressed.emit()
				await _settle()
				var destination := _game_format_target(workspace, "destination:y")
				var drop: Array = destination.get_meta("board_drop")
				var payload := {"kind":"statement", "board":workspace.activity_ui.board_revision, "id":"b"}
				_check(drop[0].call(Vector2.ZERO, payload), mode + " accepts a tile on the drop target")
				drop[1].call(Vector2.ZERO, payload)
				await _settle()
				var submit := workspace.find_child("AnswerSubmit", true, false) as Button
				_check(workspace.activity_ui.board == {"a":"x", "b":"y"} and not submit.disabled, mode + " accepts both tap and drag placements")
				if mode == "drag_match":
					_check(workspace.shell.scroll.get_global_rect().encloses(submit.get_global_rect()), "short sorting content keeps the action visible on a small phone")
				if not _capture_directory.is_empty():
					var frame := await _frame()
					frame.save_png(_capture_directory.path_join("320x500-game-" + mode + "-placed.png"))
				if mode == "drag_match":
					workspace.activity_ui.right_order[0].text = "Mga salitang naglalarawan ng kilos at galaw"
					workspace.render()
					await _settle()
					var long_trays := workspace.find_child("SortingTrays", true, false) as GridContainer
					_check(long_trays.columns == 1, "long category names use full-width sorting trays")
			"flashcard":
				motion.set_reduced(true, false)
				_game_detail_button(workspace, "Buksan ang kahulugan").pressed.emit()
				await _settle()
				var card := workspace.find_child("ReviewFlashcard", true, false) as Control
				_check(workspace.activity_ui.reveal and card.scale == Vector2.ONE and _game_detail_button(workspace, "Naaalala ko") != null, "flashcard reveal works with reduced motion")
				var review := _game_detail_button(workspace, "Balikan ko")
				var known := _game_detail_button(workspace, "Naaalala ko")
				_check(review.get_parent() == known.get_parent() and review.global_position.y > card.global_position.y, "both recall actions sit together directly after the card")
				if not _capture_directory.is_empty():
					var frame := await _frame()
					frame.save_png(_capture_directory.path_join("320x500-game-flashcard-revealed.png"))
				motion.set_reduced(false, false)
			"story":
				var passage := workspace.find_child("GameStoryPassage", true, false) as Control
				_check(passage.global_position.y < _game_detail_button(workspace, "Punla").global_position.y, "the story appears before the answers")
				var story_toggle := workspace.find_child("StoryPassageToggle", true, false) as Button
				_check(story_toggle.size.y < 66 and story_toggle.size.x >= 76, "the story toggle stays on one line on a small phone")
				_game_detail_button(workspace, "Punla").pressed.emit()
				story_toggle.pressed.emit()
				story_toggle.pressed.emit()
				_check(passage.visible and workspace.activity_ui.response == 0, "reopening the story keeps the selected answer")
			"typing":
				_game_format_target(workspace, "word:a").pressed.emit()
				_check(workspace.activity_ui.tiles == ["a"] and workspace.find_child("SentenceStrip", true, false) != null, "a word moves into the sentence strip")
				_check(workspace.find_child("SentenceInsertionPoint", true, false) != null, "the sentence still shows where the next word goes")
				if not _capture_directory.is_empty():
					var frame := await _frame()
					frame.save_png(_capture_directory.path_join("320x500-game-typing-placed.png"))
			"typed_answer", "spoken_answer":
				if mode == "spoken_answer":
					var microphone := workspace.find_child("MicrophoneControl", true, false) as Button
					_check(microphone != null and microphone.get_theme_stylebox("normal").texture == icons.MICROPHONE_FACE and _game_detail_button(workspace, "Isulat ang sagot").visible, "spoken play shows its illustrated microphone and typing fallback")
					_check(not workspace.shell.student_footer.visible, "spoken play has no empty footer while waiting to record")
					workspace.data.erase("voice_answers")
					workspace.read_aloud.adapter = speech_adapter
					speech_stub.queue_free()
					workspace.render()
				var input: LineEdit = workspace.edit_fields.written_response
				_check(input.is_visible_in_tree(), mode + " keeps writing available when speech is unavailable")
	workspace.dirty = false
	workspace.data.activity_attempts = previous_attempts
	workspace.route = "games"
	workspace.render()


func _game_format_target(workspace, key: String) -> Button:
	for button in workspace.target_buttons:
		if is_instance_valid(button) and button.get_meta("activity_focus", "") == key:
			return button
	return null


func _game_detail_button(workspace, caption: String) -> Button:
	for button in workspace.target_buttons:
		if is_instance_valid(button) and button is Button and button.text == caption:
			return button
	return null


func _progress_record(workspace, key: String, group: String) -> Button:
	for target in workspace.target_buttons:
		if target.get_meta("progress_key", "") == key and target.get_meta("progress_group", "") == group:
			return target
	return null


func _progress_flow(workspace) -> void:
	var backend := root.get_node("Backend")
	var previous_class: Dictionary = backend.classroom
	workspace.selected_class = workspace.classes[0].duplicate()
	backend.classroom = workspace.selected_class.duplicate()
	workspace.data = _fixture()
	workspace.data.erase("achievement_catalog")
	var saved: Dictionary = workspace.data.lessons[5]
	saved.content.title = "Ang liham ni Lolo"
	workspace.data.reading.append({"lesson_id": saved.id, "page": 2, "complete": false, "updated_at": "2026-12-03T08:00:00Z"})
	var assessed: Dictionary = workspace.data.lessons[0]
	assessed.content.title = "Mga Bahagi ng Pananalita"
	var question := {"id": "word", "prompt": "Basahin ___ sagutin.", "choices": ["at", "ng"]}
	var activity := {
		"id": "progress-game", "title": "Mga Pang-ugnay", "mode": "time_attack",
		"instructions": "Piliin ang sagot.", "items": [question],
	}
	assessed.content.activities = [activity]
	assessed.content.questions = [question]
	var recorded := {
		"id": "assessment", "lesson_id": assessed.id, "activity_id": activity.id, "mode": activity.mode,
		"kind": "assessment", "state": "complete", "complete": true, "score": 1,
		"answers": [{"response": 0, "correct": true, "solution": 0, "total": 1}],
		"updated_at": "2026-12-03T09:30:00Z",
	}
	var pending := recorded.duplicate(true)
	pending.merge({"id": "practice", "kind": "practice", "pending_sync": true, "updated_at": "2026-12-03T07:00:00Z"}, true)
	var legacy := {
		"id": "legacy", "lesson_id": assessed.id, "complete": true, "score": 1, "total": 1,
		"answers": [{"choice": 0, "correct": true}], "updated_at": "2026-12-03T06:30:00Z",
	}
	workspace.data.activity_attempts = [pending, recorded]
	workspace.data.attempts = [legacy]
	workspace.route = "home"
	workspace.tab = 0
	workspace.render()
	await _settle()
	(workspace.find_child("HomeProgress", true, false) as Button).pressed.emit()
	await _settle()
	_check(workspace.route == "progress" and workspace.tab == 3, "Home opens Progreso with its tab selected")
	for dimensions in [Vector2i(390, 844), Vector2i(320, 500)]:
		DisplayServer.window_set_size(dimensions)
		workspace.large_text = dimensions.x == 320
		workspace.render()
		await _settle()
		var feature := _progress_record(workspace, "result:assessment", "featured")
		_check(feature != null and feature.get_global_rect().end.y <= workspace.shell.scroll.get_global_rect().end.y, "the featured result fits above the navigation bar at " + str(dimensions))
		if not _capture_directory.is_empty():
			var frame := await _frame()
			frame.save_png(_capture_directory.path_join("%dx%d-progreso.png" % [dimensions.x, dimensions.y]))
	var notifications := root.get_node("Notifications")
	var badge_retry := workspace.find_child("ProgressRetryBadges", true, false) as Button
	_check(not is_instance_valid(notifications.current) and badge_retry != null and not badge_retry.is_visible_in_tree(), "missing badge data stays out of the way of the records")
	(workspace.find_child("ProgressAchievementsToggle", true, false) as Button).set_pressed(true)
	_check(badge_retry.is_visible_in_tree() and not is_instance_valid(notifications.current), "badge retry appears inside the achievements disclosure")

	var reading := _progress_record(workspace, "reading:" + str(saved.id), "recent")
	reading.pressed.emit()
	_check(workspace.route == "reader" and workspace.page == 2 and workspace.lesson.id == saved.id, "a recent reading opens its exact saved page")
	await workspace.navigate(-1)
	await _settle()
	_check(workspace.route == "progress", "the reader returns directly to Progreso")

	var history := workspace.find_child("ProgressAllRecordsToggle", true, false) as Button
	history.set_pressed(true)
	var older := _progress_record(workspace, "result:legacy", "ProgressAssessments")
	workspace.shell.scroll.ensure_control_visible(older)
	await _settle()
	var previous_y: float = workspace.student_ui._aralin_row_y(older)
	older.pressed.emit()
	_check(workspace.route == "review" and workspace.attempt.id == legacy.id, "history opens the exact legacy result without a write")
	await workspace.navigate(-1)
	await _settle()
	older = _progress_record(workspace, "result:legacy", "ProgressAssessments")
	_check(workspace.route == "progress" and older.is_visible_in_tree() and absf(workspace.student_ui._aralin_row_y(older) - previous_y) <= 2, "return keeps the history open at the same row")

	_progress_record(workspace, "result:assessment", "featured").pressed.emit()
	_check(workspace.route == "activity_result" and workspace.activity_ui.record.id == recorded.id, "the featured activity opens the chosen assessment instead of its practice attempt")
	await workspace.navigate(-1)
	await _settle()
	_check(workspace.route == "progress", "the activity result returns to Progreso")

	workspace.data.attempts[0].lesson_revision = 2
	workspace.data.activity_attempts[1].pending_sync = true
	workspace.render()
	await _settle()
	var count := workspace.find_child("ProgressAssessmentCount", true, false) as Label
	_check(count.text.begins_with("1 ") and _progress_record(workspace, "result:assessment", "featured") == null, "pending assessments do not count or become the featured result")
	older = _progress_record(workspace, "result:legacy", "ProgressAssessments")
	older.pressed.emit()
	await _settle()
	_check(workspace.route == "progress" and str(notifications.active.get("message", "")).contains("1 sa 1"), "a result from an unavailable revision keeps its score accessible")
	notifications.reset()
	var resume := _progress_record(workspace, "reading:" + str(saved.id), "featured")
	_check(resume != null and resume.text == "Ituloy ang pagbasa", "a saved reading becomes the action when no answers can be reviewed")
	workspace.data.activity_attempts[1].pending_sync = false
	workspace.render()
	await _settle()
	count = workspace.find_child("ProgressAssessmentCount", true, false) as Label
	_check(count.text.begins_with("2 ") and _progress_record(workspace, "result:assessment", "featured") != null, "a synced assessment counts once and can be reviewed")

	workspace.data = {"lessons": [], "reading": [], "attempts": [], "activity_attempts": []}
	workspace.render()
	await _settle()
	_check(workspace.find_child("ProgressPrimaryAction", true, false) == null and workspace.find_child("ProgressAllRecordsToggle", true, false) == null and not is_instance_valid(notifications.current), "an empty class has no empty actions or blocking badge prompt")
	backend.classroom = previous_class


func _run() -> void:
	var workspace = load("res://tests/student_reading_fixture.gd").new()
	root.add_child(workspace)
	var classroom := {"id": "press-class", "name": "Venus", "grade": 6, "active": true}
	workspace.selected_class = classroom
	workspace.classes = [classroom]
	workspace.loading = false
	workspace.data = _fixture()
	if "--progress-only" in OS.get_cmdline_user_args():
		await _progress_flow(workspace)
		workspace.queue_free()
		await process_frame
		print("Student Progreso: %d checks, %d failures" % [_checks, _failures])
		quit(0 if _failures == 0 else 1)
		return
	var motion := root.get_node("Motion")
	motion.set_reduced(false, false)
	_home_tasks(workspace)
	await _home_animatic(workspace, motion)
	await _aralin_index(workspace, motion)
	await _laro_gallery(workspace)
	await _game_detail(workspace, motion)
	await _game_formats(workspace, motion)
	for dimensions in [Vector2i(480, 854), Vector2i(320, 500), Vector2i(1200, 800)]:
		DisplayServer.window_set_size(dimensions)
		workspace.large_text = dimensions.x == 320
		var button := await _show_target(workspace, "home", "HomePrimaryAction")
		await _hold(button, "home-primary")
		button = await _show_target(workspace, "home", "HomeProgress")
		await _hold(button, "home-progress", _row_text(button), Color("3e304c"))
		button = await _show_target(workspace, "home", "HomeAllLessons")
		await _hold(button, "home-all-lessons")
		button = await _show_target(workspace, "lessons", "AralinCompleted")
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
	var profile_action := await _show_target(workspace, "profile", "AkoEditProfile")
	await _hold(profile_action, "ako-edit-profile")
	await _input_cases(workspace)
	var primary := await _show_target(workspace, "home", "HomePrimaryAction")
	motion.set_reduced(true, false)
	await _hold(primary, "reduced-motion-primary")
	var normal := primary.get_theme_stylebox("normal") as StyleBoxFlat
	var held := primary.get_theme_stylebox("pressed") as StyleBoxFlat
	_check(is_equal_approx(normal.content_margin_top, held.content_margin_top) and normal.bg_color != held.bg_color, "reduced motion retains contrast with stationary content")
	var home_progress := await _show_target(workspace, "home", "HomeProgress")
	var point := _canvas_point(home_progress, home_progress.size * 0.5)
	_touch(point, true)
	_touch(point, false)
	await _settle()
	_check(workspace.route == "progress", "tapping HomeProgress opens Progreso")
	await _progress_flow(workspace)
	workspace.queue_free()
	await process_frame
	print("Student button feedback: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
