extends SceneTree
## Run in windowed Godot to exercise Android layout at 1080x2208.

class WorkspaceOwner extends Node:
	var teacher := false

class EntryOwner extends Node:
	var screen := "student_login"
	var student_role := true
	var _layout_generation := 0

	func _student_entry() -> bool:
		return student_role

var failures: Array[String] = []
var checks := 0
var density := 1080.0 / 390.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	DisplayServer.window_set_size(Vector2i(1080, 2208))
	root.get_node("Presentation")._test_display_density = density
	await process_frame
	var phone = load("res://scripts/WorkspaceFrame.gd").new()
	phone.proportional_student = true
	root.add_child(phone)
	phone.build(false, "Kumusta!", "Tara, tuklas tayo!", 0, false, func(_tab): pass, true, false, true)
	var teacher := Control.new()
	root.add_child(teacher)
	load("res://scripts/TeacherLayout.gd").apply(teacher)
	for i in range(8):
		await process_frame
	var window := Vector2(DisplayServer.window_get_size())
	var transform: Transform2D = root.get_stretch_transform() * phone.get_global_transform_with_canvas()
	check(is_equal_approx(window.x, 1080.0), "Test needs a 1080-pixel-wide window")
	check(phone.scale.is_equal_approx(teacher.scale), "Both roles use the same scale")
	check(absf(phone.size.x - 414.0) < 1, "Phone uses a 414-unit layout")
	check(absf(phone.content.size.x * transform.get_scale().x / window.x - 0.90) < 0.02, "Content spans about 90% of phone width")
	check(phone.tabs.get_child_count() == 5, "All five tabs are present")
	for tab in phone.tabs.get_children():
		var bounds: Rect2 = root.get_stretch_transform() * tab.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, tab.size)
		check(Rect2(Vector2.ZERO, window).grow(1).encloses(bounds) and bounds.size.y >= 44 * transform.get_scale().y, "Tab fits with a full-size touch target")
	var workspace := WorkspaceOwner.new()
	root.add_child(workspace)
	var entry := EntryOwner.new()
	root.add_child(entry)
	await check_modal(workspace, "Student workspace", window)
	workspace.teacher = true
	await check_modal(workspace, "Teacher workspace", window)
	await check_modal(entry, "Student sign-in", window)
	entry.student_role = false
	entry.screen = "teacher_login"
	await check_modal(entry, "Teacher sign-in", window)
	await check_progress_and_switch(teacher, window)
	print(JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

func check_modal(owner: Node, context: String, window: Vector2) -> void:
	var notices := root.get_node("Notifications")
	var message := "Kakailanganin mong mag-sign in muli para buksan ang iyong mga klase."
	notices.show_message(owner, "confirmation", "Mag-sign out?", message, {"action_text": "Mag-sign out", "cancel_text": "Manatili rito"})
	for i in range(8):
		await process_frame
	var modal: Control = notices.current
	check(is_instance_valid(modal), context + " presents a modal")
	if not is_instance_valid(modal):
		return
	var canvas := root.get_stretch_transform()
	var modal_bounds := canvas * Rect2(modal.position, modal.size)
	check(absf(modal_bounds.size.x / density - 358.0) <= 2, context + " leaves 16 dp side gutters")
	check(modal_bounds.size.y / density <= 330, context + " short confirmation stays compact")
	check(Rect2(Vector2.ZERO, window).encloses(modal_bounds), context + " modal fits inside the viewport")
	check(modal_bounds.get_center().distance_to(window / 2) < 2, context + " modal stays centered after fitting")
	for button: Button in [modal.get_ok_button(), modal.get_cancel_button()]:
		check(button.size.y * canvas.get_scale().y / density >= 48, context + " action has at least 48 dp of touch height")
	var description := modal.find_child("ModalMessage", true, false) as Label
	var body_size := description.get_theme_font_size("font_size") * canvas.get_scale().y / density
	check(body_size >= 16 and body_size <= 17, context + " modal body uses the Android confirmation size")
	notices.reset()
	await process_frame

func check_progress_and_switch(teacher: Control, window: Vector2) -> void:
	var keyboard := root.get_node("KeyboardLayout")
	var motion := root.get_node("Motion")
	var toggle: CheckButton = motion.toggle(teacher, false, true)
	var progress: Control = load("res://scripts/WorkspaceProgress.gd").new()
	progress.accent = Color("286346")
	root.add_child(progress)
	progress.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	progress.present("Kumokonekta", true)
	await create_timer(0.35).timeout
	var canvas := root.get_stretch_transform()
	var label := progress.find_child("ProgressMessage", true, false) as Label
	var panel: Control = progress._status
	check(label != null and label.get_theme_font_size("font_size") * canvas.get_scale().y / density >= 15.7, "progress text is about 16 dp")
	check(absf((canvas * panel.get_global_rect()).size.x / density - 320) <= 1, "progress banner renders at 320 dp")
	var toggle_scale := (canvas * toggle.get_global_transform_with_canvas()).get_scale().y
	check(toggle.get_theme_font_size("font_size") * toggle_scale / density >= 16, "motion switch label is at least 16 dp")
	check(toggle.size.y * toggle_scale / density >= 48, "motion switch row is at least 48 dp")
	keyboard._set_test_height(roundi(window.y - 150 * density))
	progress.refresh_layout()
	await process_frame
	await process_frame
	var safe: Rect2 = keyboard.area_pixels()
	var panel_bounds := canvas * panel.get_global_rect()
	check(safe.encloses(panel_bounds) and panel_bounds.get_center().distance_to(safe.get_center()) <= 2, "progress stays centered above the keyboard")
	keyboard._set_test_height(0)
	progress.queue_free()
