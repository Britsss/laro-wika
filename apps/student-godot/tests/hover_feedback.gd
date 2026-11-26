extends SceneTree
## Render real pointer events against fictional, offline screens.
var failures: Array[String] = []
var checks := 0
var output := "res://../../output/hover-feedback"

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func click_at(position: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = button
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	await settle()

func key(code: Key, unicode := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.unicode = unicode
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	await settle()

func _initialize() -> void:
	call_deferred("run")

func settle() -> void:
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw

func move_pointer(position: Vector2) -> void:
	root.warp_mouse(position)
	var event := InputEventMouseMotion.new()
	event.position = position
	root.push_input(event, true)
	await settle()

func snapshot(rect: Rect2i) -> Image:
	return root.get_texture().get_image().get_region(rect)

func compare_hover(control: Control, label: String, focused := false) -> void:
	var rect := Rect2i(control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size))
	if not control.is_visible_in_tree() or not Rect2i(Vector2i.ZERO, root.size).encloses(rect) or not rect.has_area():
		return
	if focused:
		control.grab_focus()
	else:
		var owner := root.gui_get_focus_owner()
		if owner:
			owner.release_focus()
	await move_pointer(Vector2(1, 1))
	var before := snapshot(rect)
	await move_pointer(Vector2(rect.get_center()))
	checks += 1
	var after := snapshot(rect)
	if label in ["student-login-StudentBack", "student-home-HomeAccount"]:
		before.save_png(output.path_join(label + "-verified-idle.png"))
		after.save_png(output.path_join(label + "-verified-hover.png"))
	if before.get_data() != after.get_data():
		failures.append(label)
		var filename := label.validate_filename()
		before.save_png(output.path_join(filename + "-idle.png"))
		after.save_png(output.path_join(filename + "-hover.png"))
		push_error("Pointer changes rendered pixels: " + label)

func screen_controls(node: Node, label: String) -> void:
	if node is Button:
		await compare_hover(node, label + "-" + str(node.name))
		if not node.disabled and node.focus_mode != Control.FOCUS_NONE:
			await compare_hover(node, label + "-" + str(node.name) + "-focused", true)
	for child in node.get_children():
		await screen_controls(child, label)

func run() -> void:
	output = ProjectSettings.globalize_path(output)
	DirAccess.make_dir_recursive_absolute(output)
	root.gui_embed_subwindows = true
	DisplayServer.window_set_size(Vector2i(720, 1280))
	root.get_node("Motion").set_reduced(true, false)
	var backend := root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	var app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await settle()
	await screen_controls(app, "welcome")
	for student in [true, false]:
		app.show_login(student)
		await settle()
		await screen_controls(app, "student-login" if student else "teacher-login")
	app.queue_free()
	await settle()
	var ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	for teacher in [false, true]:
		ws.teacher = teacher
		ws.selected_class = {"id":"fictional-class", "name":"Sampaguita", "grade":3, "school_year":"2026–2027"}
		ws.classes = [ws.selected_class]
		backend.profile = {"first_name":"Maya", "display_name":"Guro Ana"}
		ws.data = {"students":[], "drafts":[], "lessons":[{"id":"fictional-lesson", "content":{"title":"Bayanihan", "description":"Kathang-isip", "pages":[{"text":"Kuwento"}], "glossary":[], "questions":[]}}], "reading":[], "attempts":[]}
		for route in (["home", "classes", "lessons", "profile"] if teacher else ["home", "lessons", "profile"]):
			ws.route = route
			ws.tab = 0 if route == "home" else (4 if route == "profile" else 1)
			ws.render()
			await settle()
			await screen_controls(ws, ("teacher-" if teacher else "student-") + route)
	ws.queue_free()
	await settle()
	var option := OptionButton.new()
	option.position = Vector2(100, 100)
	option.size = Vector2(240, 70)
	option.add_item("Pagpipilian 1")
	option.add_item("Pagpipilian 2")
	root.add_child(option)
	await settle()
	await compare_hover(option, "option")
	await compare_hover(option, "option-focused", true)
	var changed := StyleBoxFlat.new()
	changed.bg_color = Color("eaf2db")
	option.add_theme_stylebox_override("normal", changed)
	option.add_theme_color_override("font_color", Color("443255"))
	await settle()
	await compare_hover(option, "option-restyled")
	option.get_popup().popup(Rect2i(100, 200, 240, 120))
	await settle()
	var menu := option.get_popup()
	await move_pointer(Vector2(1, 1))
	menu.set_focused_item(-1)
	await settle()
	var menu_rect := Rect2i(menu.position, menu.size)
	var before := snapshot(menu_rect)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(40, 15)
	menu.push_input(motion, true)
	await settle()
	checks += 1
	var after := snapshot(menu_rect)
	before.save_png(output.path_join("popup-verified-idle.png"))
	after.save_png(output.path_join("popup-verified-hover.png"))
	if before.get_data() != after.get_data():
		failures.append("popup")
		before.save_png(output.path_join("popup-idle.png"))
		after.save_png(output.path_join("popup-hover.png"))
	menu.hide()
	var probe := Button.new()
	probe.text = "Piliin"
	probe.toggle_mode = true
	probe.position = Vector2(100, 400)
	probe.size = Vector2(200, 70)
	root.add_child(probe)
	await settle()
	await click_at(Vector2(180, 430))
	check(probe.button_pressed, "pointer click toggles the button")
	await compare_hover(probe, "selected-button", true)
	probe.disabled = true
	await compare_hover(probe, "disabled-button")
	await click_at(Vector2(180, 430))
	check(probe.button_pressed, "disabled button ignores clicks")
	probe.disabled = false
	probe.grab_focus()
	await key(KEY_SPACE)
	check(not probe.button_pressed, "keyboard activation toggles the button")
	check(probe.get_theme_stylebox("focus") != probe.get_theme_stylebox("normal"), "button retains its focus indicator")
	check(probe.get_theme_stylebox("pressed") != probe.get_theme_stylebox("normal"), "button retains press feedback")
	var field := LineEdit.new()
	field.position = Vector2(100, 500)
	field.size = Vector2(240, 70)
	root.add_child(field)
	field.grab_focus()
	await key(KEY_A, 97)
	check(field.text == "a", "text input remains editable")
	await key(KEY_TAB)
	check(root.gui_get_focus_owner() != field, "Tab moves keyboard focus")
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(100, 600)
	scroll.size = Vector2(240, 180)
	var contents := Control.new()
	contents.custom_minimum_size = Vector2(200, 800)
	scroll.add_child(contents)
	root.add_child(scroll)
	await settle()
	await click_at(Vector2(180, 650), MOUSE_BUTTON_WHEEL_DOWN)
	check(scroll.scroll_vertical > 0, "mouse wheel still scrolls")
	FileAccess.open(output.path_join("report.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks": checks, "failures": failures}))
	print("Rendered hover checks: ", checks, "; failures: ", failures.size(), " ", failures)
	quit(1 if not failures.is_empty() else 0)
