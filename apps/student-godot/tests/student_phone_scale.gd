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

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	DisplayServer.window_set_size(Vector2i(1080, 2208))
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
	root.get_node("Notifications").proportional_modals = true
	await check_modal(workspace, "Student workspace", window, transform.get_scale().y)
	workspace.teacher = true
	await check_modal(workspace, "Teacher workspace", window, transform.get_scale().y)
	await check_modal(entry, "Student sign-in", window, transform.get_scale().y)
	entry.student_role = false
	entry.screen = "teacher_login"
	await check_modal(entry, "Teacher sign-in", window, transform.get_scale().y)
	print("Phone layout and modal checks: failures=", failures.size())
	quit(0 if failures.is_empty() else 1)

func check_modal(owner: Node, context: String, window: Vector2, magnification: float) -> void:
	var notices := root.get_node("Notifications")
	var message := "May hindi pa tapos na sagot. Balikan ang laro para ipagpatuloy ang pagsasanay."
	notices.show_message(owner, "confirmation", "Babalik ka ba?", message, {"cancel_text": "Ipagpatuloy ang pagsasanay"})
	for i in range(8):
		await process_frame
	var modal: Control = notices.current
	check(is_instance_valid(modal), context + " presents a modal")
	if not is_instance_valid(modal):
		return
	var canvas := root.get_stretch_transform()
	var modal_bounds := canvas * Rect2(modal.position, modal.size)
	check(modal_bounds.size.x / window.x > 0.87, context + " modal scales with the app")
	check(Rect2(Vector2.ZERO, window).encloses(modal_bounds), context + " modal fits inside the viewport")
	check(modal_bounds.get_center().distance_to(window / 2) < 2, context + " modal stays centered after fitting")
	var button: Button = modal.get_ok_button()
	check(button.size.y * canvas.get_scale().y >= 48 * magnification - 1, context + " modal button uses scaled touch sizing")
	var description := modal.find_child("ModalMessage", true, false) as Label
	check(description.get_theme_font_size("font_size") * canvas.get_scale().y >= 17 * magnification - 1, context + " modal body text scales")
	notices.reset()
	await process_frame
