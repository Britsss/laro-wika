extends SceneTree

## Home-only geometry, state and navigation checks using fictional local data.
var ws: Control
var backend: Node
var checks := 0
var failures: Array[String] = []
var output := ""
var sample: Dictionary
var reference_header := PackedByteArray()
var reference_nav := PackedByteArray()

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for i in range(8):
		await process_frame

func capture(title: String) -> void:
	await settle()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(output.path_join(title + ".png")) == OK, "capture " + title)

func reset() -> void:
	root.get_node("Notifications").reset()
	ws.teacher = true
	ws.route = "home"
	ws.tab = 0
	ws.loading = false
	ws.busy = false
	ws.error_message = ""
	ws.pending = {}
	ws.dirty = false
	ws.editor = {}
	ws.lesson = {}
	ws.selected_class = {"id":"class-demo", "name":"Sampaguita", "grade":3, "school_year":"2026–2027"}
	ws.data = sample.duplicate(true)
	backend.profile = {"display_name":"Guro Ana!"}
	ws.render()

func text_in(node: Node, value: String) -> bool:
	if (node is Label or node is Button) and value in node.text:
		return true
	for child in node.get_children():
		if text_in(child, value):
			return true
	return false

func pixels(control: Control) -> Rect2:
	return root.get_stretch_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func click(control: Control) -> void:
	await settle()
	var event := InputEventMouseButton.new()
	event.position = control.get_global_transform_with_canvas() * (control.size / 2)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	await settle()

func geometry(suffix: String) -> void:
	await settle()
	var frame := pixels(ws.shell)
	var window := Vector2(DisplayServer.window_get_size())
	check(frame.size.distance_to(window) < 1, "fills viewport " + suffix)
	check(frame.position.length() < 1, "viewport origin " + suffix)
	check(ws.shell.scroll.get_h_scroll_bar().max_value <= ws.shell.scroll.size.x + 1, "no horizontal overflow " + suffix)
	check(pixels(ws.shell.header).end.y <= pixels(ws.shell.scroll).position.y + 1, "header above pane " + suffix)
	check(ws.shell.scroll.size.y > 80, "usable pane " + suffix)
	check(ws.shell.tabs.get_parent().size.y == 78, "scaled navigation " + suffix)
	var account: Control = ws.find_child("HomeAccount",true,false)
	check(pixels(account).end.y <= pixels(ws.shell.header).end.y, "profile contained " + suffix)
	for target in get_nodes_in_group("workspace_targets"):
		if ws.is_ancestor_of(target):
			check(pixels(target).size.y >= 43.99, "touch height " + str(target.name) + suffix)
	for target in ws.shell.tabs.get_children():
		check(pixels(target).size.x >= 44, "tab width " + suffix)
	var header := pixels(ws.shell.header)
	var nav := pixels(ws.shell.tabs)
	ws.shell.scroll.scroll_vertical = 100000
	await settle()
	check(pixels(ws.shell.header) == header and pixels(ws.shell.tabs) == nav, "stationary shell " + suffix)
	var tip: Control = ws.body.get_child(ws.body.get_child_count() - 1)
	if tip:
		check(pixels(tip).end.y <= pixels(ws.shell.scroll).end.y + 1, "last content reachable " + suffix)
	ws.shell.scroll.scroll_vertical = 0

func run() -> void:
	root.get_node("Motion").set_reduced(true, false)
	output = ProjectSettings.globalize_path("res://../../output/teacher-home-polish")
	DirAccess.make_dir_recursive_absolute(output)
	backend = root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	backend.fixture_mode = false
	ws = load("res://tests/teacher_home_workspace.gd").new()
	root.add_child(ws)
	sample = {"students":[{"id":"student-demo","enrollment_confirmed":true,"must_change_password":false,"status":"active","first_name":"Maya","last_name":"Demo","username":"maya.demo"}], "drafts":[{"id":"draft-demo", "published":false, "content":{"title":"Mga salitang naglalarawan", "description":"Kathang-isip", "glossary":[], "pages":[{"text":"Kuwento"}], "questions":[]}}], "lessons":[{"id":"published-demo", "content":{"title":"Kuwento", "pages":[], "questions":[]}}], "reading":[], "attempts":[]}
	for dimensions in [Vector2i(320,854),Vector2i(390,844),Vector2i(480,854),Vector2i(720,1280),Vector2i(320,500),Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		await settle()
		var suffix := "-%sx%s" % [dimensions.x,dimensions.y]
		for state in ["home","no-class","no-students","published","new-lesson","long","loading","error","pending"]:
			reset()
			match state:
				"no-class": ws.selected_class = {}
				"no-students": ws.data.students = []
				"published": ws.data.drafts = []
				"new-lesson":
					ws.data.drafts = []
					ws.data.lessons = []
				"long":
					backend.profile.display_name = "Guro Marikit na Napakahabang Pangalan sa Paaralan"
					ws.selected_class.name = "Sampaguita — Pangkat ng mga batang masigasig sa pagbasa at pagkatuto"
					ws.data.drafts[0].content.title = "Napakahabang pamagat ng babasahin tungkol sa pagtutulungan sa paaralan"
				"loading": ws.loading = true
				"error":
					ws.error_message = "Hindi makakonekta. Subukan muli."
					ws.data = {}
				"pending": ws.pending = {"action":"save"}
			ws.render()
			await geometry(state + suffix)
			await capture(state + suffix)
			var expected: String = {"home":"Ituloy ang aralin","no-class":"Gumawa ng unang klase","no-students":"Magdagdag ng mag-aaral","published":"Tingnan ang pag-unlad","new-lesson":"Gumawa ng aralin","long":"Napakahabang","loading":"Binubuksan","error":"Subukan muli","pending":"Suriin ang katayuan"}[state]
			check(ws.find_child("WorkspaceLoading",true,false) != null if state == "loading" else text_in(root if state == "pending" else ws, expected), "state presentation " + state + suffix)
			if state == "home":
				check(ws.shell.header.size.y >= 154, "scaled header " + suffix)
			if state == "long":
				ws.shell.scroll.scroll_vertical = 100000
				await capture("long-scrolled" + suffix)
	DisplayServer.window_set_size(Vector2i(390,844))
	await settle()
	for destination in range(5):
		reset()
		ws.shell.tabs.get_child(destination).pressed.emit()
		check(ws.route == ["home","classes","lessons","reports","profile"][destination], "tab destination " + str(destination))
		check(ws.selected_class.id == "class-demo", "selected class retained")
	for destination in range(1,4):
		reset()
		await click(ws.find_child("TeacherShortcut" + str(destination),true,false))
		check(ws.tab == destination, "shortcut destination " + str(destination))
	reset()
	ws.find_child("HomeAccount",true,false).pressed.emit()
	check(ws.route == "profile", "header profile")
	reset()
	ws.find_child("TeacherPrimaryAction",true,false).pressed.emit()
	check(ws.route == "editor" and ws.editor.id == "draft-demo", "continue draft")
	reset()
	ws.selected_class = {}
	ws.render()
	await click(ws.find_child("TeacherFirstClass",true,false))
	check(ws.route == "class_create" and ws.edit_fields.has("class_name"), "first class opens existing form")
	reset()
	ws.find_child("TeacherClassSelector",true,false).pressed.emit()
	check(text_in(ws,"Gumawa ng klase"), "class picker opens")
	reset()
	ws._set_busy(true)
	check(ws.find_child("TeacherPrimaryAction",true,false).disabled and ws.find_child("HomeAccount",true,false).disabled, "busy locks actions")
	check(ws.find_child("TeacherPrimaryAction",true,false).text == "Ituloy ang aralin", "busy preserves the action label")
	ws._set_busy(false)
	check(ws.find_child("TeacherPrimaryAction",true,false).text == "Ituloy ang aralin", "busy restores label")
	reset()
	ws.data.drafts = []
	ws.render()
	ws.find_child("TeacherPrimaryAction",true,false).pressed.emit()
	check(ws.route == "reports", "published action opens reports")
	reset()
	ws.data.drafts = []
	ws.data.lessons = []
	ws.render()
	ws.find_child("TeacherPrimaryAction",true,false).pressed.emit()
	check(ws.route == "editor" and ws.editor.version == 0 and ws.editor.content.title.is_empty(), "new lesson opens draft editor")
	reset()
	ws.data.students = []
	ws.render()
	var connections: Array = ws.find_child("TeacherPrimaryAction",true,false).get_signal_connection_list("pressed")
	check(connections[0].callable.get_method() == "start", "roster action opens native account creation")
	reset()
	ws.pending = {"action":"save"}
	ws.render()
	ws.navigate(1)
	check(ws.route == "home" and is_instance_valid(ws.confirm), "pending operation guards navigation")
	ws.confirm.queue_free()
	reset()
	backend.fixture_mode = true
	ws.render()
	check(text_in(ws,"LOCAL FIXTURE"), "fictional indicator retained")
	await capture("fixture-390x844")
	var result := {"checks":checks,"failures":failures,"fictional_local_data_only":true}
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
