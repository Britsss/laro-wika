extends SceneTree
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)

func run() -> void:
	var config := ConfigFile.new()
	check(config.load("res://config/public.cfg") == OK and config.has_section("backend") and config.has_section_key("backend", "url"),"Godot parses the backend section and does not ignore it as a comment")
	var ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	await process_frame
	ws.teacher = true
	ws.loading = false
	ws.selected_class = {"id":"fictional-local-class","name":"Fictional Grade 6","active":false,"code":"BUKAS6"}
	var quiz := {"id":"quiz","complete":true,"score":1,"total":1}
	var activities := [
		{"id":"quiz","activity_id":"choice","mode":"multiple_choice","kind":"assessment","complete":true,"score":1,"answers":[{}]},
		{"id":"matching-attempt","activity_id":"matching","mode":"matching","kind":"assessment","complete":true,"score":1,"answers":[{"total":4}]},
		{"mode":"matching","kind":"practice","complete":true,"score":null},
		{"mode":"typing","kind":"assessment","complete":false,"score":null}
	]
	var rows := [{"attempt":quiz,"activity_attempts":activities},{"attempt":{"complete":true,"score":0,"total":2}}]
	check(ws.report_accuracy(rows, "") == "Karaniwang tamang sagot · 42% mula sa 3 pagtataya", "average counts distinct graded attempts, including zero")
	check(ws.report_accuracy(rows, "matching") == "Karaniwang tamang sagot · 25% mula sa 1 pagtataya", "matching uses possible points for each answer")
	check(ws.report_accuracy(rows, "multiple_choice") == "Karaniwang tamang sagot · 50% mula sa 2 pagtataya", "Pili-salita includes legacy scores once")
	check(ws.report_accuracy(rows, "typing").begins_with("Wala pang"), "unfinished attempts have no average")
	ws.report = {"lesson":{"content":{"title":"Ulat","questions":[{}]}},"students":[{"first_name":"Maya","last_name":"Demo","reading":null,"attempt":quiz}]}
	ws.route = "reports"
	ws.render()
	var visible_average := false
	for report_label in ws.body.find_children("*", "Label", true, false):
		if report_label.text == "Karaniwang tamang sagot · 100% mula sa 1 pagtataya":
			visible_average = true
	check(visible_average, "teacher report renders the average for the selected lesson")
	ws.report = {}
	ws.route = "classes"
	ws.render()
	var create_buttons: Array = ws.target_buttons.filter(func(target): return target.text == "Gumawa ng klase" and not target.disabled and target.is_visible_in_tree())
	check(create_buttons.size() == 1,"new class action remains available when the selected class is archived")
	if create_buttons.size() == 1:
		create_buttons[0].pressed.emit()
	check(ws.route == "class_create" and ws.edit_fields.has("class_name"),"new class action opens the native creation form")
	ws.lifecycle_pending = {"operation_id":"fictional-pending"}
	ws.render()
	var notices := root.get_node("Notifications")
	notices._present()
	check(notices.active.get("cancel_text") == "Mag-sign out","uncertain lifecycle modal retains sign-out")
	ws.activity_ui.record = {"fictional_private_result":true}
	ws.activity_ui.activity = {"fictional_private_preview":true}
	ws.activity_editor.activity = {"fictional_private_draft":true}
	notices._close(false)
	await process_frame
	await process_frame
	check(is_instance_valid(ws.confirm),"uncertain lifecycle sign-out explains recovery")
	ws.confirm.confirmed.emit()
	check(ws.lifecycle_pending.is_empty(),"sign-out clears pending lifecycle state")
	check(ws.activity_ui.record.is_empty() and ws.activity_ui.activity.is_empty(),"sign-out clears private activity state")
	check(ws.activity_editor.activity.is_empty(),"sign-out clears private author state")
	ws.route = "workspace_settings"
	ws.render()
	var exits: Array = []
	ws.signed_out.connect(func(): exits.append(true))
	var profile_exit: Button
	for target in ws.target_buttons:
		if target.text == "Mag-sign out":
			profile_exit = target
	check(is_instance_valid(profile_exit), "teacher settings offer sign-out")
	if is_instance_valid(profile_exit):
		profile_exit.pressed.emit()
		check(notices.active.get("cancel_text") == "Manatili rito" and exits.is_empty(), "teacher can stay signed in")
		notices._close(false)
		await process_frame
		check(ws.route == "workspace_settings" and exits.is_empty(), "cancel keeps the teacher in settings")
		profile_exit.pressed.emit()
		notices._close(true)
		await process_frame
		check(exits.size() == 1, "confirm signs the teacher out exactly once")
	print(JSON.stringify({"checks":checks,"failures":failures,"fictional_local_only":true}))
	ws.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
