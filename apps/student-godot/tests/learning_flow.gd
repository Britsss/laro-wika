extends SceneTree
var checks := 0
var failures: Array[String] = []
var app: Control
var backend: Node
var ws: Control
var output := ""
var authored_id := ""
var read_id := "66666666-6666-4666-8666-666666666666"

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	await process_frame
	await process_frame
	while is_instance_valid(ws) and ws.busy:
		await process_frame
	await process_frame
	await process_frame

func capture(name: String) -> void:
	await settle()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name+".png")) == OK, "capture " + name)

func login(teacher: bool, password: String) -> void:
	app.show_login(not teacher)
	app.fields.identity.text = "teacher@example.test" if teacher else "sample.learner"
	app.fields.password.text = password
	await app._submit_login()
	ws = app.workspace
	await settle()

func run() -> void:
	backend = root.get_node("Backend")
	if not backend.fixture_mode:
		quit(1)
		return
	output = OS.get_environment("LW_QA_OUTPUT")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../../output/learning-native")
	DirAccess.make_dir_recursive_absolute(output)
	app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	DisplayServer.window_set_size(Vector2i(480,854))
	await login(true,"FictionalTeacher!2026")
	check(ws.data.get("lessons",[]).size()>=2,"workspace loads published fixture content")
	check(ws.error_message.is_empty(),"teacher workspace request succeeds")
	await capture("teacher-home-480")
	ws.new_draft()
	ws.edit_fields.title.text = "Araling isinulat sa Godot"
	ws.edit_fields.topic.text = "Pang-uri"
	ws.edit_fields.description.text = "Kathang-isip na pagsubok ng buong daloy."
	ws.edit_fields.page_0.text = "Nagtulungan sina Maya at Luis sa hardin."
	ws.collect_editor()
	ws.editor.content.pages.append({"text":"Ang bayanihan ay pagtutulungan."})
	ws.editor.content.glossary.append({"word":"bayanihan","meaning":"Pagtutulungan"})
	ws.editor.content.questions.append({"prompt":"Ano ang bayanihan?","choices":["Pagtulog","Pagtutulungan","Pag-iisa"],"correct":1,"explanation":"Ang bayanihan ay pagtutulungan."})
	ws.render()
	await ws.save_draft()
	check(ws.editor.version==1,"native author saves versioned draft")
	authored_id = ws.editor.id
	await capture("editor-480")
	ws.preview = true
	ws.lesson = {"id":ws.editor.id,"content":ws.editor.content.duplicate(true)}
	ws.route = "preview"
	ws.render()
	await ws.turn_page(1)
	check(ws.pending.is_empty(),"teacher preview does not write reading progress")
	await capture("teacher-preview-480")
	ws.preview = false
	ws.route = "publish"
	ws.render()
	await capture("publish-review-480")
	ws.find_child("PublicationApproval", true, false).button_pressed = true
	await ws.publish_lesson()
	check(ws.data.lessons.any(func(l):return l.id==authored_id),"native author publishes lesson")
	app._sign_out()
	# A fresh fixture needs password setup. Account regression may already have changed it.
	app.show_login(true)
	app.fields.identity.text = "sample.learner"
	app.fields.password.text = "FictionalStudent!2026"
	await app._submit_login()
	if app.screen=="password_change":
		app.fields.current.text = "FictionalStudent!2026"
		app.fields.replacement.text = "FictionalNew!2026"
		app.fields.confirmation.text = "FictionalNew!2026"
		await app._submit_password()
	if app.screen=="student_login":
		await login(false,"FictionalNew!2026")
	if app.screen=="class_code":
		app.fields.code.text = "BUKAS6"
		await app._lookup_class()
		await app._join_class()
	ws = app.workspace
	await settle()
	check(ws.data.lessons.any(func(l):return l.id==authored_id),"student receives teacher-authored lesson")
	check(not JSON.stringify(ws.data.lessons).contains('"correct":'),"student lesson delivery excludes answer keys")
	for size in [Vector2i(320,854),Vector2i(390,844),Vector2i(480,854),Vector2i(720,1280),Vector2i(320,500),Vector2i(1200,800)]:
		DisplayServer.window_set_size(size)
		await settle()
		ws.route = "home"
		ws.tab = 0
		ws.render()
		await capture("student-home-"+str(size.x)+"x"+str(size.y))
		var viewport_width: float = root.get_visible_rect().size.x
		if ws.shell.size.x > viewport_width+1:
			print("LAYOUT ", size, " viewport=",root.get_visible_rect().size," shell=",ws.shell.size," minimum=",ws.shell.get_combined_minimum_size()," content=",ws.body.size," min=",ws.body.get_combined_minimum_size()," tabs=",ws.shell.tabs.get_combined_minimum_size())
			for b in ws.shell.tabs.get_children():
				print("TAB ",b.size," min=",b.get_combined_minimum_size())
		check(ws.shell.size.x <= viewport_width+1,"shell fits width "+str(size))
		check(ws.shell.content.get_global_rect().end.x<=viewport_width+1,"paper fits width "+str(size))
		check(ws.shell.tabs.get_global_rect().end.x<=viewport_width+1,"tabs fit width "+str(size))
		check(ws.shell.scroll.size.y>80,"usable scrolling pane "+str(size))
		for b in ws.shell.tabs.get_children():
			check((b.get_global_transform_with_canvas() * root.get_stretch_transform()).get_scale().y * b.size.y >= 43.99,"44px tab target "+str(size))
		for control in get_nodes_in_group("workspace_targets"):
			if ws.is_ancestor_of(control):
				check(control.size.y * control.get_global_transform_with_canvas().get_scale().y * root.get_stretch_transform().get_scale().y >= 43.99,"44px workspace target "+str(size))
		var header_y: float = ws.shell.header.global_position.y
		var tabs_y: float = ws.shell.tabs.global_position.y
		ws.shell.scroll.scroll_vertical = 400
		await settle()
		check(is_equal_approx(ws.shell.header.global_position.y,header_y) and is_equal_approx(ws.shell.tabs.global_position.y,tabs_y),"header and tabs stay fixed "+str(size))
		var home_scroll: int = ws.shell.scroll.scroll_vertical
		await ws.refresh()
		await settle()
		check(ws.shell.scroll.scroll_vertical == home_scroll,"successful Home refresh preserves position "+str(size))
		for target in [1,2,3,4]:
			ws.navigate(target)
			await settle()
			await capture("student-tab-%s-%sx%s" % [target,size.x,size.y])
			check(ws.shell.content.get_global_rect().end.x<=viewport_width+1,"student destination fits width "+str(target)+str(size))
	DisplayServer.window_set_size(Vector2i(480,854))
	await settle()
	var item: Dictionary = ws.data.lessons.filter(func(l):return l.id==authored_id)[0]
	ws.navigate(1)
	var locked_row: Button = ws.find_child("HomeLesson3", true, false)
	check(is_instance_valid(locked_row) and "Tapusin muna" in locked_row.accessibility_name and "Ang liham ni Lolo" in locked_row.accessibility_name, "locked row names the prerequisite")
	ws.open_lesson(item,true)
	check(ws.route == "lessons","locked lesson cannot open")
	for predecessor in ws.data.lessons:
		if predecessor.id == item.id:
			break
		check((await ws.write({"action":"reading","lesson_id":predecessor.id,"page":predecessor.content.pages.size()-1,"complete":true})).get("reading",{}).get("complete",false),"finish preceding reading")
	ws.route = "home"
	ws.tab = 0
	ws.render()
	var next_reading: Button = ws.find_child("HomePrimaryAction",true,false)
	check(next_reading.text.begins_with("Simulan ang pagbasa"),"Home prioritizes newly unlocked reading")
	next_reading.pressed.emit()
	check(ws.route == "reader" and ws.lesson.id == item.id,"Home opens the newly unlocked lesson")
	await capture("reader-480")
	ws.large_text = true
	ws.render()
	await capture("reader-large-480")
	ws.large_text = false
	await ws.turn_page(1)
	await ws.complete_reading()
	check(ws.reading_for(authored_id).complete,"reading completion confirmed")
	check(ws.data.achievements.any(func(a): return a.achievement_id == "reading_1"),"confirmed reading awards first badge")
	# Isolate the completed lesson to exercise Home's optional game action.
	var home_lessons: Array = ws.data.lessons
	ws.data.lessons = [item]
	ws.route = "home"
	ws.tab = 0
	ws.render()
	check(ws.find_child("HomePrimaryAction",true,false).text.begins_with("Maglaro"),"Home offers game for completed reading")
	ws.find_child("HomePrimaryAction",true,false).pressed.emit()
	await settle()
	check(ws.route == "question" and ws.lesson.id == authored_id,"Home game action opens the matching assessment")
	ws.data.lessons = home_lessons
	check(ws.find_child("AnswerSubmit",true,false).disabled,"answer submit is disabled until a choice is selected")
	await capture("question-480")
	ws.selected_choice = 0
	await ws.submit_answer()
	check(ws.attempt.complete and ws.attempt.score==0,"server records incorrect first answer as zero")
	check(ws.achievement_notices.any(func(a): return a.achievement_id == "activity_1"),"zero score earns completion badge")
	check(ws.attempt.answers[0].correct_choice==1,"server feedback returns correct answer after commitment")
	var answer_choices: Array = ws.lesson.content.questions[0].choices
	var answer_tiles: Array = ws.target_buttons.filter(func(target):
		return answer_choices.any(func(choice): return target.text.ends_with(choice)))
	check(answer_tiles.size() == 3 and answer_tiles.all(func(target): return target.disabled),"committed answer tiles remain locked")
	await capture("feedback-480")
	ws.route = "review"
	ws.render()
	await capture("result-480")
	check(find_label_text(ws.body,"1 sa 3 bituin"),"confirmed assessment result shows earned stars")
	ws.navigate(3)
	await settle()
	await capture("progress-480")
	check(find_label_text(ws.body,"40 XP · 1 bituin"),"progress includes three readings and one scored assessment")
	check(find_label_text(ws.body,"90% pataas") and find_label_text(ws.body,"70%") and find_label_text(ws.body,"10 XP sa unang"),"progress explains the star thresholds and XP award")
	# Known connection loss keeps the same immutable write for reconciliation.
	var read_only: Dictionary = ws.data.lessons.filter(func(l):return l.id==read_id)[0]
	ws.open_lesson(read_only,true)
	var base: String = backend.base_url
	backend.base_url = "http://127.0.0.1:1"
	await ws.turn_page(1)
	check(not ws.pending.is_empty(),"unconfirmed reading keeps pending operation")
	await capture("pending-save-480")
	backend.base_url = base
	await ws.check_pending()
	check(ws.pending.is_empty(),"pending write reconciles through same operation")
	ws.page = 1
	await ws.complete_reading()
	check(ws.reading_for(read_id).complete,"reading-only lesson completes without an assessment")
	var fixture_lesson: Dictionary = ws.data.lessons.filter(func(l):return l.id=="55555555-5555-4555-8555-555555555555")[0]
	ws.open_lesson(fixture_lesson,true)
	await ws.turn_page(1)
	await ws.complete_reading()
	await ws.start_game(fixture_lesson)
	ws.selected_choice = 0
	await ws.submit_answer()
	check(ws.attempt.answers[0].correct,"correct first answer receives positive server feedback")
	await capture("correct-feedback-480")
	root.get_node("Notifications").reset()
	ws.question_index = 1
	ws.selected_choice = 1
	ws.render()
	ws.navigate(0)
	check(is_instance_valid(ws.confirm) and ws.confirm.visible,"leaving an unsubmitted answer requests a decision")
	root.get_node("Notifications")._close(false)
	ws.selected_choice = -1
	app._sign_out()
	await login(false,"FictionalNew!2026")
	check(ws.reading_for(authored_id).complete,"reading survives new login")
	check(ws.attempt_for(authored_id).complete,"assessment survives new login")
	check(ws.data.achievements.size()==3,"earned badges survive new login")
	check(ws.achievement_notices.is_empty(),"new login does not replay past celebrations")
	app._sign_out()
	await login(true,"FictionalTeacher!2026")
	ws.tab = 3
	ws.route = "reports"
	ws.render()
	item = ws.data.lessons.filter(func(l):return l.id==authored_id)[0]
	await ws.load_report(item)
	check(ws.report.students[0].attempt.score==0,"teacher report agrees with student score")
	check(ws.report.students[0].achievements.size()==3,"teacher sees cumulative class achievements")
	var stamp: String = ws.report.students[0].attempt.recorded_at
	var recorded_day := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_datetime_string(stamp.substr(0, 19))) + 8 * 3600)
	await capture("teacher-report-480")
	await ws.navigate(-1)
	var topic_filter := ws.find_child("ReportTopic", true, false) as OptionButton
	check(is_instance_valid(topic_filter), "Ulat opens the class overview")
	check(ws.body.find_children("*","Label",true,false).any(func(l): return l.text == "0.0% mula sa 1 pagtataya"), "Ulat shows the weak-topic score and attempt count")
	await capture("teacher-ulat-overview-480")
	var filter_toggle := ws.find_child("ReportFilterToggle", true, false) as Button
	filter_toggle.pressed.emit()
	check(topic_filter.is_visible_in_tree(), "Ulat opens the accessible date and topic controls")
	await capture("teacher-ulat-filters-480")
	var apply_filter: Button = ws.target_buttons.filter(func(b): return b.text == "Ilapat ang salaan")[0]
	var from_field: LineEdit = ws.edit_fields.ReportDateFrom
	from_field.text = "2026-02-29"
	apply_filter.pressed.emit()
	check(from_field.has_focus() and ws.report_date_from.is_empty(), "invalid date returns focus to the field and keeps the applied range")
	for index in range(topic_filter.item_count):
		if topic_filter.get_item_text(index) == "Pang-uri":
			topic_filter.select(index)
	from_field.text = recorded_day
	ws.edit_fields.ReportDateTo.text = recorded_day
	apply_filter.pressed.emit()
	while not ws._teacher_report_loading.is_empty():
		await process_frame
	await settle()
	check(ws.report_topic == "pang-uri" and ws.report.publications.size() == 1, "combined topic and date filters narrow the list")
	await ws.load_report(item)
	check(ws._teacher_report_request.date_from == recorded_day and ws.report.students[0].attempt.score == 0, "filtered drill-down carries the range and the zero score")
	await ws.navigate(-1)
	check(ws.report_topic == "pang-uri" and ws.edit_fields.ReportDateFrom.text == recorded_day, "Back restores filters and the class overview")
	(ws.find_child("ReportFilterToggle", true, false) as Button).pressed.emit()
	var clear_filter: Button = ws.target_buttons.filter(func(b): return b.text == "I-clear ang salaan")[0]
	clear_filter.pressed.emit()
	while not ws._teacher_report_loading.is_empty():
		await process_frame
	await settle()
	check(ws.report_topic.is_empty() and ws.report_date_from.is_empty() and ws.report.publications.size() > 1, "clearing filters restores the all-time overview")
	for size in [Vector2i(320,854),Vector2i(390,844),Vector2i(480,854),Vector2i(720,1280),Vector2i(320,500),Vector2i(1200,800)]:
		DisplayServer.window_set_size(size)
		await settle()
		for target in [0,1,2,3,4]:
			ws.navigate(target)
			await settle()
			await capture("teacher-tab-%s-%sx%s" % [target,size.x,size.y])
			check(ws.shell.size.x<=root.get_visible_rect().size.x+1,"teacher destination fits "+str(target)+str(size))
	DisplayServer.window_set_size(Vector2i(480,854))
	await settle()
	# Empty data, long names and stale callback cleanup are rendered natively.
	ws.data = {"lessons":[],"drafts":[],"students":[]}
	ws.route = "home"
	ws.tab = 0
	backend.profile.display_name = "Napakahabang Pangalan ng Gurong Gumagabay sa Pagkatuto"
	ws.render()
	await capture("long-name-480")
	var page := ws.find_child("TeacherHomePage", true, false) as Control
	var name_labels := page.find_children("*", "Label", true, false).filter(func(text): return text.text == backend.profile.display_name)
	check(name_labels.size() == 1 and page.get_global_rect().encloses(name_labels[0].get_global_rect()), "long header grows to fit the visible name")
	ws.navigate(4)
	await settle()
	await capture("teacher-profile-480")
	backend.clear_session()
	app._on_expired()
	check(app.screen=="teacher_login","expiry returns to teacher sign-in")
	var result := {"checks":checks,"failures":failures,"source_fixture_only":true,"engine":Engine.get_version_info().string}
	var file := FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"  "))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)


func find_label_text(parent: Node, value: String) -> bool:
	for label in parent.find_children("*", "Label", true, false):
		if value in label.text:
			return true
	return false
