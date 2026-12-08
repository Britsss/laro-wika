extends SceneTree
## Revised teacher presentation: fictional local state, no account/network requests.
var ws
var checks := 0
var failures: Array[String] = []
var output := ""

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for i in range(8):
		await process_frame
	# Resize events and Presentation's 120ms font-floor pass must settle
	# before comparing physical viewport geometry or capturing the frame.
	await create_timer(0.16).timeout

func pixels(control: Control) -> Rect2:
	return root.get_stretch_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,control.size)

func has_ink(image: Image, rectangle: Rect2) -> bool:
	var area := Rect2i(rectangle).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	var count := 0
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var color := image.get_pixel(x,y)
			if minf(color.r,minf(color.g,color.b)) < 0.45:
				count += 1
	return count > 12

func run() -> void:
	root.get_node("Motion").set_reduced(true,false)
	var backend := root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	backend.fixture_mode = false
	backend.profile = {"display_name":"Guro Ana"}
	output = ProjectSettings.globalize_path("res://../../output/teacher-workspace")
	DirAccess.make_dir_recursive_absolute(output)
	ws = load("res://tests/teacher_home_workspace.gd").new()
	root.add_child(ws)
	ws.teacher = true
	ws.loading = false
	var classroom := {"id":"c1","name":"Sampaguita ng Paaralang Pagsubok sa Baitang Anim","grade":3,"school_year":"2026–2027","code":"SAMP23","active":true}
	ws.selected_class = classroom
	ws.classes = [classroom,{"id":"c2","name":"Ilang-ilang","active":true},{"id":"c3","name":"Rosal","active":false}]
	var content := {"title":"Mga pangngalan","description":"Kathang-isip na babasahin","pages":[{"text":"Ang pangngalan ay ngalan ng tao, bagay, hayop, lugar o pangyayari."}],"glossary":[],"questions":[],"activities":[]}
	ws.editor = {"id":"l1","version":1,"published":false,"content":content}
	ws.lesson = {"id":"l2","content":content}
	var learner := {"id":"s1","first_name":"Maya","last_name":"Demo","username":"maya.demo","status":"active","enrollment_confirmed":true,"must_change_password":false,"reading":null,"attempt":null}
	ws.data = {"students":[learner],"drafts":[ws.editor,{"id":"l2","version":1,"published":true,"content":content}],"lessons":[ws.lesson]}
	ws.report = {"lesson":ws.lesson,"students":[learner],"selected_student":learner}
	ws.teacher_ui.chosen_student = learner
	ws.teacher_ui.publication = {"lesson_id":"l2","title":content.title,"class_name":classroom.name}
	ws.native_accounts.row = {"username":"maya.demo","first_name":"Maya","last_name":"Demo"}
	for dimensions in [Vector2i(320,500),Vector2i(320,854),Vector2i(390,844),Vector2i(480,854),Vector2i(720,1280),Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		await settle()
		for destination in ["home","classes","class_hub","roster","student_account","class_settings","class_create","lessons","teacher_lesson","account_create","account_review","publish","publication_done","reports","profile","teacher_guide"]:
			ws.route = destination
			ws.tab = 0 if destination == "home" else (2 if destination in ["lessons","teacher_lesson","publish","publication_done"] else (3 if destination == "reports" else (4 if destination in ["profile","teacher_guide"] else 1)))
			ws.render()
			await settle()
			var key := "%s-%sx%s" % [destination,dimensions.x,dimensions.y]
			check(pixels(ws.shell).size.distance_to(Vector2(dimensions)) < 1,"viewport " + key + " actual=" + str(pixels(ws.shell).size))
			check(ws.shell.scroll.get_h_scroll_bar().max_value <= ws.shell.scroll.size.x+1,"no horizontal overflow " + key)
			check(ws.shell.scroll.size.y > 0,"usable paper " + key)
			if ws._teacher_toolbar.visible:
				check(ws._teacher_refresh_button.size.x >= 96 and pixels(ws._teacher_refresh_button).size.y >= 44, "compact readable refresh action " + key)
			for target in get_nodes_in_group("workspace_targets"):
				if ws.is_ancestor_of(target) and target.is_visible_in_tree():
					check(pixels(target).size.y >= 43.9,"touch target " + key + " " + str(target.name))
			if destination not in ["home", "classes", "lessons", "profile"]:
				var back := ws.find_child("TeacherDeskBack",true,false) as Button
				check(back != null and back.is_visible_in_tree() and back.autowrap_mode == TextServer.AUTOWRAP_OFF, "readable Back action " + key)
			ws.shell.scroll.scroll_vertical = 100000
			await settle()
			var visible_rows: Array = ws.body.get_children().filter(func(child): return child is Control and child.is_visible_in_tree())
			var last: Control = visible_rows.back()
			check(pixels(last).end.y <= pixels(ws.shell.scroll).end.y+1,"last action reachable " + key)
			ws.shell.scroll.scroll_vertical = 0
			if dimensions in [Vector2i(390,844),Vector2i(1200,800)]:
				await settle()
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				for nav_target in ws.shell.tabs.get_children():
					var column: Control = nav_target.get_child(0)
					check(has_ink(image,pixels(column.get_child(0))),"navigation icon rendered " + key + " " + str(nav_target.name))
					check(has_ink(image,pixels(column.get_child(1))),"navigation label rendered " + key + " " + str(nav_target.name))
				check(image.save_png(output.path_join(key+".png")) == OK,"capture " + key)
	ws.route = "classes"
	ws.render()
	await settle()
	var search := ws.find_child("TeacherSearch",true,false) as LineEdit
	search.grab_focus()
	search.text = "ilang"
	search.text_changed.emit(search.text)
	check(search.has_focus(),"search retains keyboard focus")
	var count := 0
	for child in ws.find_child("TeacherClassResults", true, false).get_children():
		if child.has_meta("search_text") and child.is_visible_in_tree():
			count += 1
	check(count == 1,"class search filters visible rows")
	search.text = "missing"
	search.text_changed.emit(search.text)
	check("0 resulta" in ws.find_child("TeacherSearchResults",true,false).text,"no-match search feedback")
	ws.teacher_ui.searches.clear()
	ws.route = "lessons"
	ws.teacher_ui.lesson_filters["c1"] = "draft"
	ws.render()
	count = 0
	for child in ws.body.find_children("*", "Control", true, false):
		if child.has_meta("filter_category") and child.is_visible_in_tree():
			count += 1
	check(count == 1,"draft filter excludes publication")
	ws.teacher_ui.lesson_filters["c1"] = "all"
	ws.route = "publish"
	ws.publish_approved = false
	ws.render()
	check(ws.find_child("ConfirmPublication",true,false).disabled,"publication requires approval")
	ws._set_busy(true)
	ws._set_busy(false)
	check(ws.find_child("ConfirmPublication",true,false).disabled,"busy cleanup preserves approval requirement")
	ws.find_child("PublicationApproval",true,false).button_pressed = true
	check(not ws.find_child("ConfirmPublication",true,false).disabled,"approval enables publication")
	var selector := ws.find_child("TeacherClassSelector",true,false) as Button
	var publish := ws.find_child("ConfirmPublication",true,false) as Button
	check((selector == null or selector.disabled) and str(classroom.name) in publish.accessibility_name,"target class fixed during publication review")
	ws.route = "reports"
	ws.render()
	check(ws.find_child("TeacherReportProgress",true,false).value == 0,"missing reading remains zero completed, no assessment invented")
	var overview := {"topics":[], "publications":[], "topic_summaries":[]}
	var overview_payload: Dictionary = ws._teacher_report_payload({})
	ws.teacher_data.entries[ws.teacher_data.key(overview_payload)] = {"payload":overview_payload, "time":Time.get_ticks_msec(), "value":overview}
	ws.system_back()
	check(ws.route == "reports" and ws.report == overview and not ws._teacher_report_request.has("lesson_id"), "Back opens the class report overview")
	ws.route = "account_review"
	ws.render()
	ws.navigate(-1)
	check(ws.route == "account_create" and ws.edit_fields.username.text == "maya.demo","account review returns to retained details")
	ws.native_accounts.credentials = [{"username":"fictional","temporary_password":"fictional-never-captured"}]
	ws.route = "account_credentials"
	ws.render()
	check(not ws.shell.tabs.get_parent().visible,"private credentials hide navigation")
	ws._notification(Control.NOTIFICATION_APPLICATION_PAUSED)
	check(ws.native_accounts.credentials.is_empty() and ws.route != "account_credentials","application pause disposes credential surface")
	ws.teacher_ui.clear()
	check(ws.teacher_ui.searches.is_empty() and ws.teacher_ui.chosen_student.is_empty(),"teacher presentation state clears")
	var result := {"checks":checks,"failures":failures,"fictional_local_data_only":true}
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
