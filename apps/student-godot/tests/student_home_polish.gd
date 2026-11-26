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
	var header := image.get_region(Rect2i(pixels(ws.shell.header))).get_data()
	var nav := image.get_region(Rect2i(pixels(ws.shell.tabs))).get_data()
	if title == "home-390x844":
		reference_header = header
		reference_nav = nav
	if title in ["game-ready","all-complete","empty","loading","error","unavailable"]:
		check(header == reference_header, "header renders consistently after navigation: " + title)
		check(nav == reference_nav, "navigation renders consistently after navigation: " + title)

func reset() -> void:
	root.get_node("Notifications").reset()
	ws.teacher = false
	ws.route = "home"
	ws.tab = 0
	ws.loading = false
	ws.busy = false
	ws.error_message = ""
	ws.pending = {}
	ws.selected_class = {"id":"class-demo", "name":"Baitang 6 · Sampaguita"}
	ws.data = sample.duplicate(true)
	backend.profile = {"first_name":"Maya"}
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
	if ws.shell.scroll.is_ancestor_of(control):
		ws.shell.scroll.ensure_control_visible(control)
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

func swipe_up(control: Control) -> void:
	await settle()
	var start := control.get_global_transform_with_canvas() * (control.size / 2)
	# Godot 4.7's scroller handles touch through emulated mouse input.
	var touch := InputEventMouseButton.new()
	touch.position = start
	touch.button_index = MOUSE_BUTTON_LEFT
	touch.pressed = true
	root.push_input(touch, true)
	await process_frame
	for step in range(1,6):
		var drag := InputEventMouseMotion.new()
		drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		drag.position = start + Vector2(0,-20*step)
		drag.relative = Vector2(0,-20)
		root.push_input(drag, true)
		await process_frame
	touch = InputEventMouseButton.new()
	touch.button_index = MOUSE_BUTTON_LEFT
	touch.position = start + Vector2(0,-100)
	touch.pressed = false
	root.push_input(touch, true)
	await settle()

func geometry(suffix: String) -> void:
	await settle()
	var frame := pixels(ws.shell)
	var window := Vector2(DisplayServer.window_get_size())
	check(frame.size.distance_to(window) < 1, "fills native window " + suffix)
	check(frame.position.length() < 1, "starts at native window origin " + suffix)
	check(ws.shell.scroll.get_h_scroll_bar().max_value <= ws.shell.scroll.size.x + 1, "no horizontal overflow " + suffix)
	check(pixels(ws.shell.header).end.y <= pixels(ws.shell.scroll).position.y + 1, "header above pane " + suffix)
	check(ws.shell.scroll.size.y > 80, "usable pane " + suffix)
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
	var tip: Control = ws.find_child("HomeEncouragement",true,false)
	if tip:
		check(pixels(tip).end.y <= pixels(ws.shell.scroll).end.y + 1, "last content reachable " + suffix)
	ws.shell.scroll.scroll_vertical = 0

func run() -> void:
	root.get_node("Motion").set_reduced(true, false)
	output = ProjectSettings.globalize_path("res://../../output/student-home-polish")
	DirAccess.make_dir_recursive_absolute(output)
	backend = root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	backend.fixture_mode = false
	ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	sample = {"lessons":[
		{"id":"one", "content":{"title":"Bayanihan sa hardin", "description":"Kathang-isip na kuwento.", "pages":[{"text":"Una"},{"text":"Ikalawa"},{"text":"Ikatlo"}], "glossary":[], "questions":[{"prompt":"Ano?", "choices":["A","B","C"]}]}},
		{"id":"two", "content":{"title":"Ang liham ni Lolo", "description":"Pagbasa lamang.", "pages":[{"text":"Kuwento"}], "glossary":[], "questions":[]}}
	],"reading":[],"attempts":[]}
	for dimensions in [Vector2i(320,854),Vector2i(390,844),Vector2i(480,854),Vector2i(720,1280),Vector2i(320,500),Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		await settle()
		reset()
		var suffix := "-%sx%s" % [dimensions.x,dimensions.y]
		await geometry(suffix)
		await capture("home" + suffix)
		ws.data.reading = [{"lesson_id":"one", "page":1, "complete":false}]
		ws.render()
		await capture("resume" + suffix)
		check(text_in(ws, "Ituloy ang pagbasa"), "resume label " + suffix)
		ws.find_child("HomePrimaryAction",true,false).pressed.emit()
		check(ws.route == "reader" and ws.page == 1, "resume opens bookmarked page " + suffix)
		reset()
		backend.profile.first_name = "Napakahabang Pangalan ng Mag-aaral"
		ws.selected_class.name = "Baitang 6 · Napakahabang Pangalan ng Seksyon sa Paaralan"
		ws.data.lessons[0].content.title = "Napakahabang pamagat ng kuwentong tungkol sa pagtutulungan sa paaralan at pamayanan"
		for i in range(6):
			ws.data.lessons.append(ws.data.lessons[1].duplicate(true))
		ws.render()
		await geometry("long" + suffix)
		await capture("long" + suffix)
		ws.shell.scroll.scroll_vertical = 100000
		await capture("long-scrolled" + suffix)
		ws.shell.scroll.scroll_vertical = 0
		var last_row: Button = ws.find_child("HomeLesson8",true,false)
		last_row.grab_focus()
		await settle()
		check(pixels(last_row).end.y <= pixels(ws.shell.scroll).end.y + 1 and pixels(last_row).position.y >= pixels(ws.shell.scroll).position.y - 1, "keyboard focus reveals lesson " + suffix)
		if dimensions == Vector2i(320,500):
			backend.profile.first_name = "Marikit na Napakahabang Pangalan ng Mag-aaral na Masayang Natututo sa Ating Paaralan"
			ws.render()
			await geometry("maximum-name" + suffix)
			await capture("maximum-name" + suffix)
	DisplayServer.window_set_size(Vector2i(390,844))
	await settle()
	reset()
	await click(ws.find_child("HomePrimaryAction",true,false))
	check(ws.route == "reader" and ws.page == 0, "first action starts reading")
	reset()
	await swipe_up(ws.find_child("HomeLesson1",true,false))
	check(ws.route == "home" and ws.shell.scroll.scroll_vertical > 0, "swiping a lesson row scrolls without opening it")
	reset()
	await swipe_up(ws.find_child("HomePrimaryAction",true,false))
	check(ws.route == "home" and ws.shell.scroll.scroll_vertical > 0, "swiping the mission button scrolls without starting reading")
	for destination in range(5):
		reset()
		ws.shell.tabs.get_child(destination).pressed.emit()
		check(ws.route == ["home","lessons","games","progress","profile"][destination], "tab destination " + str(destination))
	reset()
	ws.find_child("HomeAccount",true,false).pressed.emit()
	check(ws.route == "profile", "header Ako opens profile")
	reset()
	ws.find_child("HomeAllLessons",true,false).pressed.emit()
	check(ws.route == "lessons", "all lessons opens Aralin")
	reset()
	ws.shell.scroll.scroll_vertical = 100000
	var trail_target: Control = ws.find_child("HomeLesson2",true,false)
	ws.shell.scroll.ensure_control_visible(trail_target)
	await settle()
	await click(trail_target)
	check(ws.route == "overview" and ws.lesson.id == "two", "trail opens selected lesson: route=" + ws.route + " lesson=" + str(ws.lesson.get("id", "")))
	reset()
	await settle()
	ws.shell.scroll.scroll_vertical = 100000
	var current_frame: Node = ws.shell
	var current_scroll: int = ws.shell.scroll.scroll_vertical
	ws.navigate(0)
	check(ws.shell == current_frame and ws.shell.scroll.scroll_vertical == current_scroll and ws.error_message.is_empty(), "selected Home tab preserves scroll without rebuilding or requesting data")
	ws.render()
	ws._restore_home_scroll(60)
	await settle()
	var scroll_limit := maxi(0,int(ws.shell.scroll.get_v_scroll_bar().max_value-ws.shell.scroll.get_v_scroll_bar().page))
	check(ws.shell.scroll.scroll_vertical == mini(60,scroll_limit), "Home refresh restores scroll within available content after layout")
	ws.render()
	ws._restore_home_scroll(100)
	ws.route = "lessons"
	ws.tab = 1
	ws.render()
	await settle()
	check(ws.shell.scroll.scroll_vertical == 0, "stale Home restoration cannot scroll another screen")
	reset()
	ws._set_busy(true)
	check(ws.find_child("HomeAccount",true,false).disabled and ws.find_child("HomePrimaryAction",true,false).disabled and ws.find_child("HomeLesson1",true,false).disabled and ws.find_child("HomeAllLessons",true,false).disabled, "busy locks all Home actions")
	check(ws.find_child("HomePrimaryAction",true,false).text.begins_with("Simulan ang pagbasa"), "busy preserves the action label")
	ws.navigate(1)
	check(ws.route == "home", "repeated navigation is ignored while waiting")
	for target in ws.shell.tabs.get_children():
		check(target.disabled, "busy locks navigation")
	await capture("busy")
	ws._set_busy(false)
	check(ws.find_child("HomePrimaryAction",true,false).text.begins_with("Simulan ang pagbasa") and not ws.find_child("HomePrimaryAction",true,false).disabled, "completion restores action label and enabled state")
	ws.busy = true
	ws.loading = true
	ws.render()
	check(ws.find_child("HomeAccount",true,false).disabled and ws.shell.tabs.get_child(1).disabled, "rebuilding a loading screen keeps navigation locked")
	reset()
	ws.data.reading = [{"lesson_id":"one","page":2,"complete":true}]
	ws.render()
	check(text_in(ws,"Maglaro"), "finished reading offers game")
	await capture("game-ready")
	ws.data.attempts = [{"lesson_id":"one","complete":true,"score":1,"total":1}]
	ws.render()
	check(text_in(ws,"Ang liham ni Lolo") and text_in(ws,"Simulan ang pagbasa"), "next reading-only lesson offered")
	ws.data.reading.append({"lesson_id":"two","page":0,"complete":true})
	ws.render()
	check(text_in(ws,"Tingnan ang progreso") and text_in(ws,"Naitala ang laro"), "completed work shows recorded status")
	await capture("all-complete")
	ws.target_buttons[0].pressed.emit()
	check(ws.route == "progress", "completed action opens progress")
	for state in ["empty","loading","error","pending","unavailable"]:
		reset()
		match state:
			"empty": ws.data.lessons = []
			"loading": ws.loading = true
			"error":
				ws.error_message = "Hindi makakonekta. Subukan muli."
				ws.data = {}
			"pending": ws.pending = {"action":"reading"}
			"unavailable": ws.selected_class = {}
		ws.render()
		await settle()
		var expected: String = {"empty":"May darating na kuwento","loading":"Binubuksan","error":"Subukan muli","pending":"Suriin ang katayuan","unavailable":"Hindi available ang klase"}[state]
		check(ws.find_child("WorkspaceLoading",true,false) != null if state == "loading" else text_in(root if state == "pending" else ws, expected), "state presentation " + state)
		await capture(state)
		if state == "pending":
			check(not ws.find_child("HomeMission",true,false), "pending save takes priority")
			ws.navigate(1)
			check(ws.route == "home" and is_instance_valid(ws.confirm), "pending navigation is guarded")
	var result := {"checks":checks, "failures":failures, "fictional_local_data_only":true}
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
