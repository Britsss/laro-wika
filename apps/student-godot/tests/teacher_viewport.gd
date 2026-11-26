extends SceneTree
## All signed-in teacher routes, using fictional data without network requests.
var failures: Array[String] = []
var checks := 0
var ws: Control
var output := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for i in range(5):
		await process_frame

func pixels(control: Control) -> Rect2:
	return root.get_stretch_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func run() -> void:
	root.get_node("Motion").set_reduced(true, false)
	output = ProjectSettings.globalize_path("res://../../output/teacher-viewport")
	DirAccess.make_dir_recursive_absolute(output)
	var backend := root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	backend.profile = {"display_name":"Guro Demo"}
	ws = load("res://tests/teacher_home_workspace.gd").new()
	root.add_child(ws)
	ws.teacher = true
	ws.loading = false
	ws.busy = false
	ws.selected_class = {"id":"class-demo", "name":"Sampaguita", "code":"DEMO"}
	ws.classes = [ws.selected_class]
	var content := {"title":"Kathang-isip na aralin", "description":"Halimbawang paglalarawan", "pages":[{"text":"Halimbawang babasahin."}], "glossary":[], "questions":[]}
	ws.editor = {"id":"draft-demo", "version":1, "published":false, "content":content}
	ws.lesson = {"id":"lesson-demo", "content":content}
	var student := {"id":"student-demo", "first_name":"Maya", "last_name":"Demo", "username":"maya.demo", "reading":null, "attempt":null, "enrollment_confirmed":true, "must_change_password":false, "status":"active"}
	ws.data = {"students":[student], "drafts":[ws.editor], "lessons":[ws.lesson]}
	ws.report = {"lesson":ws.lesson, "students":[student], "selected_student":student}
	for dimensions in [Vector2i(320,500),Vector2i(320,854),Vector2i(390,844),Vector2i(480,854),Vector2i(720,1280),Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		await settle()
		var routes := [] if "--dialogs-only" in OS.get_cmdline_user_args() else ["home","classes","lessons","reports","profile","editor","preview","publish","report_detail"]
		for route in routes:
			ws.route = route
			ws.preview = route == "preview"
			ws.render()
			await settle()
			var label := "%s-%sx%s" % [route, dimensions.x, dimensions.y]
			var rect := pixels(ws.shell)
			check(rect.position.length() < 1 and rect.size.distance_to(Vector2(dimensions)) < 1, "fills viewport " + label)
			check(ws.shell.scroll.get_h_scroll_bar().max_value <= ws.shell.scroll.size.x + 1, "no horizontal overflow " + label)
			check(ws.shell.scroll.size.y > 0, "usable scroll pane " + label)
			for target in get_nodes_in_group("workspace_targets"):
				if ws.is_ancestor_of(target):
					check(pixels(target).size.y >= 43.9, "touch height " + label)
			if is_instance_valid(ws.shell.tabs):
				check(pixels(ws.shell.tabs).end.y <= dimensions.y + 1, "navigation contained " + label)
			ws.shell.scroll.scroll_vertical = 100000
			await settle()
			var visible_rows: Array = ws.body.get_children().filter(func(child): return child is Control and child.is_visible_in_tree())
			var last: Control = visible_rows.back()
			check(pixels(last).end.y <= pixels(ws.shell.scroll).end.y + 1, "last content reachable " + label)
			ws.shell.scroll.scroll_vertical = 0
			await settle()
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(output.path_join(label + ".png")) == OK, "capture " + label)
		ws.popup("Iwan ang draft?", "Halimbawang kumpirmasyon bago umalis.", func(): pass)
		await settle()
		var bounds := Rect2i(root.get_visible_rect())
		check(bounds.encloses(Rect2i(ws.confirm.position, ws.confirm.size)), "dialog contained " + str(dimensions) + " " + str(bounds) + " " + str(Rect2i(ws.confirm.position, ws.confirm.size)))
		var button_scale := root.get_stretch_transform().get_scale().y
		check(ws.confirm.get_ok_button().size.y * button_scale >= 43.9, "dialog touch target " + str(dimensions) + " embedded=" + str(root.gui_embed_subwindows) + " size=" + str(ws.confirm.get_ok_button().size))
		root.get_node("Notifications").reset()
		await settle()
	ws.queue_free()
	await settle()
	DisplayServer.window_set_size(Vector2i(480,854))
	var app := load("res://scenes/Main.tscn").instantiate() as Control
	root.add_child(app)
	for learner in [true, false]:
		app.show_login(learner)
		await settle()
		var frame := pixels(app.get_node("EntryFrame"))
		check(frame.position.length() < 1 and frame.size.distance_to(Vector2(480,854)) < 1, "comparison fills viewport " + str(learner))
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(output.path_join("student-login-480x854.png" if learner else "teacher-login-480x854.png")) == OK, "comparison capture " + str(learner))
	var result := {"checks":checks,"failures":failures,"fictional_local_data_only":true}
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
