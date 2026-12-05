extends SceneTree
## Walk the report UI with authorized-read fixtures in the teacher cache.

const SECTION := {"id":"sampaguita", "name":"Sampaguita", "active":true}
const PUBLICATION := {"id":"liham", "title":"Ang liham ni Lolo", "topic":"liham"}
const SECOND := {"id":"bayanihan", "title":"Bayanihan sa hardin", "topic":"liham"}
const GAME := {"id":"laro", "title":"Buo-pangungusap", "topic":"pangungusap"}
const TOPIC := {"key":"liham", "label":"Ang liham ni Lolo"}
const DATES := {"date_from":"2026-11-01", "date_to":"2026-11-30"}
var workspace
var failures := 0
var capture := false

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _settle() -> void:
	await process_frame
	await process_frame
	await process_frame

func _seed(payload: Dictionary, value: Dictionary) -> void:
	var cache = workspace.teacher_data
	var now: int = cache.clock.call()
	cache.entries[cache.key(payload)] = {"payload":payload, "value":value, "time":now, "used":now}

func _button(caption: String) -> Button:
	for target in workspace.target_buttons:
		if is_instance_valid(target) and target.is_visible_in_tree():
			if target.text == caption or target.accessibility_name.begins_with(caption):
				return target
	return null

func _press(caption: String) -> void:
	var target := _button(caption)
	_check(target != null, "Missing button: " + caption)
	if target:
		target.pressed.emit()
	await _settle()

func _status_picker() -> OptionButton:
	return workspace.body.find_child("ReportStatusPicker", true, false) as OptionButton

func _has_status(caption: String) -> bool:
	var picker := _status_picker()
	if picker and picker.visible:
		for index in picker.item_count:
			if picker.get_item_text(index) == caption:
				return true
		return false
	return _button(caption) != null

func _choose_status(caption: String) -> void:
	var picker := _status_picker()
	if picker and picker.visible:
		for index in picker.item_count:
			if picker.get_item_text(index) == caption:
				picker.select(index)
				picker.item_selected.emit(index)
				await _settle()
				return
	await _press(caption)

func _overview(items: Array, average: Variant) -> Dictionary:
	return {"topics":[TOPIC], "publications":items, "topic_summaries":[TOPIC.merged({"attempts":4 if average != null else 0, "average":average})]}

func _student(name: String, attempt: Variant = null, activities: Array = []) -> Dictionary:
	return {"id":name, "first_name":name, "last_name":"", "reading":{"complete":true}, "attempt":attempt, "activity_attempts":activities}

func _capture(screen: String) -> void:
	if not capture:
		return
	await create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	var path := "res://tmp/teacher-ulat-analytics/%dx%d-%s.png" % [root.size.x, root.size.y, screen]
	_check(root.get_texture().get_image().save_png(path) == OK, "Could not save " + path)

func _run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	workspace = load("res://scripts/LearningWorkspace.gd").new()
	workspace.teacher = true
	root.add_child(workspace)
	workspace.loading = false
	workspace.large_text = "--large-text" in OS.get_cmdline_user_args()
	workspace.classes = [SECTION]
	workspace.selected_class = SECTION
	var snapshot := {"students":[], "drafts":[], "lessons":[]}
	workspace.data = snapshot
	workspace.route = "reports"
	var root_query := {"action":"report", "class_id":SECTION.id}
	var activity_query := root_query.merged({"lesson_id":PUBLICATION.id})
	var root_report := _overview([PUBLICATION, GAME], 50.0)
	var maya := _student("Maya Santos", {"id":"maya-attempt", "complete":true, "score":2, "total":5, "answers":[{"correct":false, "explanation":"Basahin muli ang liham."}]})
	var leo := _student("Leo Cruz", {"complete":true, "score":3, "total":5},
		[{"id":"pending-extra", "activity_id":"question", "kind":"assessment", "mode":"multiple_choice", "complete":true, "pending_sync":true}])
	var missing := _student("Ana Reyes")
	var ungraded := _student("Lia Ramos", {"complete":true, "score":null, "total":5})
	missing.reading = null
	ungraded.reading = null
	var ella := _student("Ella Reyes", null, [{"id":"ella-matching", "activity_id":"match", "kind":"assessment", "mode":"matching", "complete":true, "score":2, "total":1,
		"answers":[{"item_id":"pairs", "correct":false, "total":5, "explanation":"Hanapin ang tamang pares."}]}])
	var joel := _student("Joel Santos", {"complete":true, "score":3, "total":5})
	var activity := {"lesson":{"id":PUBLICATION.id, "content":{"title":PUBLICATION.title, "questions":[{}],
		"activities":[{"id":"match", "mode":"matching", "title":"Tambalang Salita", "items":[{"id":"pairs", "prompt":"Pagtapatin ang mga salita."}]}]}},
		"students":[maya, leo, missing, ungraded, ella, joel], "achievement_catalog":[]}
	var milestone := {"id":"reading_1", "name":"Unang Pagbasa", "count":1}
	root_report.merge({"learner_list":[maya, leo, missing, ungraded, ella, joel].map(func(student):
		return student.merged({"reading_count":int(student.reading != null), "graded_count":int(student.reading != null), "has_records":student != missing})),
		"class_progress":{"total":6, "reading":4, "graded":4}, "milestones":[milestone.merged({"count":4}, true)]})
	var learner_report := {"learner":maya, "reading_count":1, "assessments":[{"lesson_id":PUBLICATION.id, "title":PUBLICATION.title,
		"mode":"multiple_choice", "score":2, "total":5}], "milestones":[milestone]}
	_seed(root_query.merged(DATES).merged({"learner_id":maya.id}), learner_report)
	_seed(activity_query.merged(DATES).merged({"student_id":maya.id, "mode":"multiple_choice"}), activity.merged({"students":[maya]}, true))
	_seed(workspace._teacher_classes_payload(), {"classes":[SECTION]})
	_seed({"action":"workspace", "class_id":SECTION.id}, snapshot)
	_seed(root_query, root_report)
	_seed(activity_query, activity)
	_seed(activity_query.merged(DATES), activity)
	_seed(root_query.merged(DATES), root_report)
	workspace._show_report_picker()
	workspace.render()
	await _settle()
	_check(_button("Sampaguita") != null and _button("Lahat ng petsa") != null, "Overview shows class and date controls.")
	await _capture("overview")

	await _press("Lahat ng petsa")
	workspace.edit_fields.ReportDateFrom.text = DATES.date_from
	workspace.edit_fields.ReportDateTo.text = DATES.date_to
	await _press("Ilapat ang salaan")
	var meters: Array[Node] = workspace.body.find_children("TeacherReportProgress*", "ProgressBar", true, false)
	_check(meters.size() == 2 and meters[0].accessibility_name.ends_with("4 sa 6 mag-aaral"), "Class meters show distinct learners against the roster denominator.")
	await _press("Mga mag-aaral")
	await _capture("learners")
	var lookup := workspace.body.find_child("TeacherSearch", true, false) as LineEdit
	lookup.text = "maya"
	lookup.text_changed.emit("maya")
	_check(_button("Ana Reyes") == null and _button("Maya Santos") != null, "Ulat learner results respond to search.")
	await _press("Maya Santos")
	_check(workspace._report_is_learner() and workspace.report.reading_count == 1, "Learner progress loads in Ulat for the selected dates.")
	await _capture("learner-summary")
	await _press("Ang liham ni Lolo")
	_check(workspace.route == "report_detail" and workspace.report.selected_student.id == maya.id and workspace._teacher_report_request.mode == "multiple_choice", "A learner score opens that learner's scoped question evidence.")
	await _press("Bumalik sa Maya Santos")
	_check(workspace._report_is_learner(), "Evidence returns to learner analytics.")
	await _press("Bumalik sa Mga mag-aaral")
	_check(_button("Ana Reyes") == null and workspace.body.find_child("TeacherSearch", true, false).text == "maya", "Returning to the learner list restores its search.")
	await _press("Buod ng klase")
	await _press("Tingnan ang ulat")
	_check(workspace._teacher_report_request == activity_query.merged(DATES), "Single match opens directly with the overview dates.")
	_check(_has_status("May marka · 4") and _has_status("Walang tala · 1") and _has_status("Wala pang marka · 1"), "Both layouts expose the distinct graded, missing, and ungraded counts.")
	var mirrored := {"id":"same", "kind":"assessment", "mode":"multiple_choice", "complete":true, "score":1, "activity_id":"mc", "answers":[{"total":2}]}
	var legacy := {"id":"same", "complete":true, "score":1, "total":2}
	var shared: Dictionary = workspace._report_assessment(_student("Mirrored", legacy, [mirrored]), "")
	_check(shared.grades.size() == 1 and shared.grades[0].total == 2, "A mirrored Pili-salita record contributes one assessment.")
	await _choose_status("Naghihintay ng sync · 1")
	_check(_button("Leo Cruz") != null and _button("Maya Santos") == null, "A student with a confirmed grade can also appear in the pending list.")
	await _choose_status("Walang tala · 1")
	_check(_button("Ana Reyes") != null and _button("Lia Ramos") == null, "The missing list excludes ungraded work.")
	await _choose_status("May marka · 4")
	_check(_button("Maya Santos") != null and _button("Ana Reyes") == null, "The graded list uses the same classification as its count.")
	await _capture("activity")
	var scroll: ScrollContainer = workspace.shell.scroll
	if capture:
		var narrow := root.size.x <= 320
		_check(_status_picker().visible == narrow, "Status options use the picker on the narrow screen and inline controls on the wider screen.")
		if narrow:
			var first := _button("Maya Santos")
			var bounds := scroll.get_global_transform_with_canvas().affine_inverse() * first.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, first.size)
			_check(bounds.position.y >= 0 and bounds.end.y <= scroll.size.y, "The first student fits at 320 × 500 with enlarged text.")
	scroll.scroll_vertical = 70
	await _settle()
	var previous_scroll := scroll.scroll_vertical
	await _press("Maya Santos")
	_check(workspace.route == "report_detail" and workspace.report.selected_student.id == maya.id, "Student row opens the correct evidence.")
	_check(not workspace.body.find_child("ReportAchievements", true, false).visible, "Class-wide achievements start collapsed.")
	await _capture("evidence")
	await _press("Tingnan ang mga sagot")
	var answers: Control = workspace.body.find_child("ReportAnswers", true, false)
	_check(answers.visible and answers.get_parent() == workspace.body, "Answer feedback expands below the score card.")
	await _capture("answers")
	await _press("Bumalik sa Ang liham ni Lolo")
	_check(workspace.route == "reports" and workspace._report_quick_view == "graded" and workspace.report_date_to == DATES.date_to, "Back restores the report and its selected view and dates.")
	_check(scroll.scroll_vertical == previous_scroll, "Back restores the report scroll position.")
	_check(_button("Ella Reyes").accessibility_name.ends_with("2 sa 5"), "Matching uses available points per answer as the score denominator.")
	await _press("Ella Reyes")
	await _press("Tingnan ang mga sagot")
	var matching_answers: Control = workspace.body.find_child("ReportAnswers", true, false)
	_check(matching_answers.visible and matching_answers.find_children("*", "Label", true, false).any(func(label):
		return label.text == "Pagtapatin ang mga salita."), "Modern assessments show feedback with the matching item prompt.")
	await _press("Bumalik sa Ang liham ni Lolo")
	await _press("Bumalik sa Mga ulat ng klase")

	var multiple := _overview([PUBLICATION, SECOND, GAME], 50.0)
	_seed(root_query.merged(DATES), multiple)
	workspace.report = multiple
	workspace.render()
	await _press("Tingnan ang mga ulat")
	_check(_button("Bayanihan sa hardin") != null and _button("Buo-pangungusap") == null, "A multi-report topic shows only matching publications.")
	_check(_button("Salain ang ulat") != null and _button("2026-11-01 – 2026-11-30") == null, "The topic date appears in its header and the filter keeps its own action label.")
	await _capture("topic")
	await _press("Ang liham ni Lolo")
	await _press("Bumalik sa Ang liham ni Lolo")
	_check(workspace._report_topic_focus.get("key") == TOPIC.key and _button("Buo-pangungusap") == null, "Back from a matching report restores the topic list.")
	await _press("Bumalik sa Mga ulat ng klase")

	workspace.report = _overview([PUBLICATION, GAME], null)
	workspace.render()
	await _settle()
	_check(_button("Ang liham ni Lolo") != null and _button("Tingnan ang ulat") == null, "With no grades, the overview leads with available reports.")
	workspace.route = "teacher_lesson"
	workspace.teacher_ui.open_lesson_report(PUBLICATION.id)
	await _settle()
	_check(workspace.route == "reports" and workspace._teacher_report_request.lesson_id == PUBLICATION.id, "Aralin opens the same activity report.")
	if capture:
		await _choose_status("May marka · 4")
		var original_size := root.size
		DisplayServer.window_set_size(Vector2i(390, 844) if original_size.x <= 320 else Vector2i(320, 500))
		await create_timer(0.35).timeout
		_check(_status_picker().visible == (original_size.x > 320) and workspace._report_quick_view == "graded" and _button("Maya Santos") != null, "Resizing changes the control while keeping the selected status and student list.")
		var long_title := "Ang Mahabang Kuwento ng mga Mag-aaral sa Aming Paaralan at Pamayanan"
		workspace.report.lesson.content.title = long_title
		workspace.selected_class = SECTION.merged({"name":"Sampaguita na May Mahabang Pangalan ng Seksyon"}, true)
		workspace.render()
		await _settle()
		var heading: Label
		for label in workspace.shell.desk_heading.find_children("*", "Label", true, false):
			if label.text == long_title:
				heading = label
				break
		_check(heading != null and heading.size.x <= workspace.shell.scroll.size.x and heading.size.y > heading.get_line_height(), "Long report titles wrap within the viewport.")

	if failures == 0:
		print("Teacher Ulat flow checks passed")
	workspace.free()
	quit(0 if failures == 0 else 1)
