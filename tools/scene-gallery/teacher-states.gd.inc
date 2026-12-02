# Supplemental gallery cases use the studio's native workspace and classroom.
func gallery_need(ok: bool, message: String) -> void:
	if not ok:
		fixture_error = message

func gallery_state() -> void:
	var id: String = spec.id
	match id:
		"teacher-retry":
			ws.data = {}
			ws.error_message = "Hindi makakonekta. Subukan muli."
			ws.render()
		"classes-search-empty", "lesson-search-empty":
			ws.edit_fields.teacher_search.text = "Walang Tugma"
			ws.edit_fields.teacher_search.text_changed.emit("Walang Tugma")
		"classes-other-active", "classes-archived-populated":
			var archived := id == "classes-archived-populated"
			ws.classes.append({"id":"gallery-rosal", "name":"Grade 6 · Rosal", "active":not archived})
			ws.teacher_ui.class_filter = "archived" if archived else "active"
			ws.render()
		"classes-loading", "lesson-loading":
			ws.loading = true
			ws.data = {}
			ws.render()
		"class-create-invalid":
			ws.edit_fields.class_name.clear()
			await press("Gumawa ng klase")
			gallery_need(notices.has_modal(), "Class name validation did not open")
		"roster-empty":
			ws.data.students = []
			ws.render()
		"roster-pending":
			var pending: Dictionary = ws.data.students[0].duplicate(true)
			var password: Dictionary = pending.duplicate(true)
			pending.merge({"first_name":"Ina", "last_name":"Demo", "username":"ina.demo", "enrollment_confirmed":false, "must_change_password":false}, true)
			password.merge({"first_name":"Leo", "last_name":"Demo", "username":"leo.demo", "enrollment_confirmed":false, "must_change_password":true}, true)
			ws.data.students.append_array([pending, password])
			ws.render()
		"student-restore-confirm":
			ws.teacher_ui.chosen_student.status = "inactive"
			ws.render()
			gallery_need(await press("Ibalik ang account") and notices.has_modal(), "Restore student confirmation did not open")
		"lesson-incomplete":
			var incomplete: Dictionary = ws.editor.duplicate(true)
			incomplete.content.title = "Kathang-isip na draft"
			incomplete.content.pages = []
			ws.data.drafts.append(incomplete)
			ws.teacher_ui.lesson_filters[ws.selected_class.id] = "incomplete"
			ws.render()
		"lesson-no-class", "report-no-class":
			ws.selected_class = {}
			ws.render()
		"editor-new":
			ws.new_draft()
		"game-archived":
			ws.selected_class.active = false
			ws.render()
		"reports", "report-date-filters", "report-date-invalid", "report-date-reversed", "report-dates-applied", "report-topic-applied":
			ws.report = await ws.request(ws._teacher_report_payload({}))
			ws.render()
			gallery_need(not ws.report.get("publications", []).is_empty(), "Report overview did not load")
			if id == "reports" or not fixture_error.is_empty():
				return
			gallery_need(await press("#ReportFilterToggle"), "Report filters did not open")
			if id == "report-date-filters" or not fixture_error.is_empty():
				return
			if id == "report-topic-applied":
				var topic: OptionButton = ws.find_child("ReportTopic", true, false)
				gallery_need(topic.item_count > 1, "No report topic available")
				if topic.item_count < 2:
					return
				topic.select(1)
			else:
				ws.edit_fields.ReportDateFrom.text = {"report-date-invalid":"2026-02-30", "report-date-reversed":"2026-12-20"}.get(id,"2026-01-01")
				ws.edit_fields.ReportDateTo.text = "2026-12-01" if id == "report-date-reversed" else "2026-12-31"
			gallery_need(await press("Ilapat ang salaan"), "Apply report filters was unavailable")
			if id in ["report-date-invalid","report-date-reversed"]:
				var field: LineEdit = ws.edit_fields.ReportDateTo if id == "report-date-reversed" else ws.edit_fields.ReportDateFrom
				gallery_need(field.has_focus(), "Invalid date was not focused")
				ws.shell.scroll.ensure_control_visible(field.get_parent())
			elif id == "report-topic-applied":
				gallery_need(not ws.report_topic.is_empty(), "Topic filter did not apply")
			else:
				gallery_need(ws.report_date_from == "2026-01-01", "Date filter did not apply")
		"reports-empty":
			ws.report = {"publications":[], "topics":[]}
			ws.render()
		"report-mode", "report-student":
			var item: Dictionary = ws.report.get("lesson", {})
			gallery_need(not item.is_empty(), "Missing report lesson")
			if not fixture_error.is_empty():
				return
			if id == "report-mode":
				ws.report_mode = "multiple_choice"
			else:
				ws.report_student = ws.data.students[0].id
			await ws.load_report(item)
			gallery_need(ws.report.get("lesson", {}).get("id") == item.id, "Filtered report did not load")
		"report-topic-empty", "report-topic-weak", "report-topic-strong":
			ws.report = await ws.request(ws._teacher_report_payload({}))
			gallery_need(not ws.report.get("topics", []).is_empty(), "No report topics available")
			if not fixture_error.is_empty():
				return
			var sample: Dictionary = ws.report.topics[0]
			if id == "report-topic-empty":
				ws.report_topic = sample.key
				ws.report.publications = []
			else:
				ws.report.topic_summaries = [{"label":sample.label, "attempts":4, "average":50 if id == "report-topic-weak" else 75}]
			ws.render()
		"report-loading":
			ws.report = {}
			ws._teacher_report_loading = "gallery-report"
			ws.render()
		"teacher-profile", "teacher-profile-no-classes", "teacher-motion":
			if id == "teacher-profile-no-classes":
				ws.classes = []
			root.get_node("Motion").set_reduced(id == "teacher-motion", false)
			ws.render()
		"teacher-signout":
			ws.sign_out()
			gallery_need(notices.has_modal(), "Teacher sign-out confirmation did not open")
