extends RefCounted
## Teacher presentation only. Existing workspace/account services remain authoritative.
const UiIcon := preload("res://scripts/UiIcon.gd")
const DETAIL_ROUTES := ["class_hub", "roster", "student_account", "class_settings", "account_create", "account_review", "account_pending", "account_credentials", "account_history"]
const ARALIN_TASK_ROUTES := ["games", "editor", "activity_editor", "preview", "publish", "publication_done"]
const ARALIN_FORM_ROUTES := ["editor", "activity_editor"]
const ControlStyle = preload("res://scripts/TeacherControl.gd")
var w
var class_filter := "active"
var lesson_filter := "all"
var searches: Dictionary = {}
var chosen_student: Dictionary = {}
var publication: Dictionary = {}
var lesson_filters: Dictionary = {}
var _filter_update: Callable

func _init(workspace) -> void:
	w = workspace

func clear() -> void:
	searches.clear()
	lesson_filters.clear()
	_filter_update = Callable()
	chosen_student = {}
	publication = {}
	class_filter = "active"
	lesson_filter = "all"

func open_route(destination: String) -> void:
	if w.busy:
		return
	w.guard(func():
		w.route = destination
		w.tab = 1 if destination in ["classes","class_create","class_hub","roster","student_account","class_settings"] else w.tab
		if destination in ["home", "classes", "class_hub", "roster", "lessons", "games", "reports"]:
			w._teacher_use_cached()
		w.render()
		if destination in ["home", "classes", "class_hub", "roster", "lessons", "games", "reports"]:
			w.refresh())

func metadata(item: Dictionary) -> String:
	var parts: Array[String] = []
	if item.has("grade"):
		parts.append("Baitang " + str(item.grade))
	if item.has("school_year"):
		parts.append(str(item.school_year))
	return " · ".join(parts)

func searchable(title: String, hint: String, key: String, results: VBoxContainer = null) -> Callable:
	var field_parent: VBoxContainer = w.body
	var caption: Label
	if results:
		field_parent = VBoxContainer.new()
		field_parent.add_theme_constant_override("separation", 6)
		w.body.add_child(field_parent)
		caption = w.shell.home_text(title, 16, Color("443354"), 500)
		field_parent.add_child(caption)
	else:
		caption = w.label(title, 23, Color("465b42"))
	var input := LineEdit.new()
	input.set_meta("keyboard_label", caption)
	Presentation.style_caret(input, true)
	input.name = "TeacherSearch"
	input.placeholder_text = hint
	input.right_icon = UiIcon.SEARCH
	input.clear_button_enabled = true
	input.accessibility_name = title
	input.text = searches.get(key, "")
	input.custom_minimum_size.y = 48
	input.add_to_group("workspace_targets")
	input.add_theme_font_size_override("font_size", 16)
	input.add_theme_color_override("font_color", Color("354237"))
	input.add_theme_color_override("font_placeholder_color", Color("66735d"))
	input.add_theme_stylebox_override("normal", w.shell.home_box(Color("fffef8"), Color("cbd3bf"), 12, 0, 12))
	input.add_theme_stylebox_override("focus", w.shell.home_box(Color("fffef8"), Color("8d6136"), 12, 0, 12))
	field_parent.add_child(input)
	w.edit_fields["teacher_search"] = input
	var count: Label
	if results:
		count = w.shell.home_text("", 14, Color("625842"))
		results.add_child(count)
	else:
		count = w.label("", 21, Color("626953"))
	count.name = "TeacherSearchResults"
	var rows: Array[Control] = []
	var lesson_search := key.begins_with("lessons:")
	var update := func(value: String):
		searches[key] = value
		var query := value.strip_edges().to_lower()
		var selected := class_filter if key == "classes" else lesson_filter
		var found := 0
		for panel in rows:
			var matches: bool = query.is_empty() or query in str(panel.get_meta("search_text", ""))
			var category: String = str(panel.get_meta("filter_category", ""))
			var in_category := category.is_empty() or selected == "all" or selected == category or (selected == "draft" and category == "incomplete")
			panel.visible = matches and in_category
			if panel.visible:
				if results:
					panel.get_node("ClassRowDivider").visible = found > 0
				found += 1
		var no_match := " · Subukan ang ibang pangalan ng klase." if key == "classes" else " · Subukan ang ibang pangalan o pamagat."
		if key.begins_with("roster:"):
			no_match = " · Subukan ang ibang pangalan o username."
		count.text = ("%s resulta" % found) + (no_match if found == 0 else "") if not query.is_empty() else ""
		count.visible = not count.text.is_empty()
		if lesson_search and found == 0:
			count.hide()
		if results:
			results.visible = found > 0 or count.visible
		var roster_empty := w.body.get_node_or_null("RosterEmptyState") as Control
		if roster_empty:
			roster_empty.visible = query.is_empty()
		var empty := w.body.get_node_or_null("TeacherEmptyFilter") as Label
		if empty:
			if key == "classes":
				empty.text = "Walang naka-archive na klase." if selected == "archived" else "Walang aktibong klase."
			empty.visible = found == 0 and query.is_empty()
			if lesson_search:
				empty.text = "Walang araling tumutugma sa paghahanap." if not query.is_empty() else "Walang aralin sa napiling katayuan."
				empty.visible = found == 0
				w.body.get_node("TeacherClearLessonFilters").visible = empty.visible
	_filter_update = func(): update.call(input.text)
	input.text_changed.connect(update)
	return func():
		var parent: Control = results if results else w.body
		for panel in parent.get_children():
			if panel.has_meta("search_text"):
				rows.append(panel)
		update.call(input.text)

func filters(options: Array, selected: String, action: Callable) -> void:
	var segmented: bool = w.route == "classes"
	var compact: bool = w.route == "lessons"
	var line: Container
	if segmented:
		line = HBoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		var track := PanelContainer.new()
		track.mouse_filter = Control.MOUSE_FILTER_PASS
		track.add_theme_stylebox_override("panel", w.shell.home_box(Color("f1eddc"), Color.TRANSPARENT, 14, 0, 3))
		w.body.add_child(track)
		track.add_child(line)
	else:
		line = HFlowContainer.new()
		line.add_theme_constant_override("h_separation", 4 if compact else 8)
		line.add_theme_constant_override("v_separation", 8)
		w.body.add_child(line)
	for option in options:
		var target: Button = w.button(option[1], func():
			action.call(option[0])
			for sibling in line.get_children():
				sibling.set_pressed_no_signal(sibling.name == "Filter_" + option[0])
				style_filter(sibling, segmented, compact)
			if _filter_update.is_valid():
				_filter_update.call(), true, line)
		target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		target.toggle_mode = true
		target.set_meta("wrap_text", false)
		target.autowrap_mode = TextServer.AUTOWRAP_OFF
		target.custom_minimum_size = Vector2(48, 48) if compact else Vector2(target.custom_minimum_size.x, 48)
		target.set_pressed_no_signal(selected == option[0])
		target.name = "Filter_" + option[0]
		target.add_theme_font_size_override("font_size", 13 if compact else 14)
		style_filter(target, segmented, compact)

func style_filter(target: Button, segmented: bool, compact: bool) -> void:
	var face: StyleBox = w.shell.home_box(Color("eaf1dd") if target.button_pressed else Color("fffef8"), Color("cbd8bd"), 12, 0, 6 if compact else 8)
	if segmented and not target.button_pressed:
		face = StyleBoxEmpty.new()
	target.add_theme_stylebox_override("normal", face)
	if segmented or compact:
		target.add_theme_stylebox_override("hover", face)
		target.add_theme_stylebox_override("disabled", face)
		var held: StyleBox = w.shell.home_box(Color("dfebd0"), Color("cbd8bd"), 12, 0, 6 if compact else 8)
		for state in ["pressed", "hover_pressed"]:
			target.add_theme_stylebox_override(state, held)

func select_class(item: Dictionary) -> void:
	w.guard(func():
		w._teacher_switch_class(item)
		w.tab = 1
		w.route = "class_hub"
		w.refresh())

func class_list() -> void:
	var create_class := open_route.bind("class_create")
	if w.classes.is_empty():
		var setup: VBoxContainer = w._teacher_mission(w.body, "Paghahanda ng klase", "classes", "Ihanda ang unang klase", "Gumawa ng klase para makapagdagdag ng mga mag-aaral at makapagbahagi ng aralin.", create_class, "Gumawa ng klase")
		setup.get_node("TeacherPrimaryAction").name = "TeacherCreateClass"
		return
	var results := VBoxContainer.new()
	results.name = "TeacherClassResults"
	results.add_theme_constant_override("separation", 0)
	var finish := searchable("Hanapin ang klase", "Halimbawa: Sampaguita", "classes", results)
	filters([["active","Aktibo"],["archived","Naka-archive"]], class_filter, func(value): class_filter = value)
	w.body.add_child(results)
	for item in w.classes:
		var detail := metadata(item)
		var current: bool = item.id == w.selected_class.get("id", "")
		if current:
			detail += (" · " if not detail.is_empty() else "") + "Kasalukuyan"
		var group := detail_row(results, item.name, detail, "classes", select_class.bind(item), current)
		group.set_meta("filter_category", "active" if item.get("active", true) else "archived")
	var empty: Label = w.shell.home_text("", 16, Color("625842"))
	empty.name = "TeacherEmptyFilter"
	w.body.add_child(empty)
	var create := detail_action("Gumawa ng klase", create_class, true)
	create.name = "TeacherCreateClass"
	create.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	create.set_meta("wrap_text", false)
	create.autowrap_mode = TextServer.AUTOWRAP_OFF
	finish.call()

func detail_list() -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	return list

func detail_row(list: VBoxContainer, title: String, detail: String, icon: Variant, action: Callable, current := false) -> VBoxContainer:
	var group := detail_list()
	list.add_child(group)
	var divider: ColorRect = w._teacher_home_divider(group)
	divider.name = "ClassRowDivider"
	divider.visible = list.get_child_count() > 1
	var target: Button = w._teacher_list_row(group, title, detail, icon, action, current)
	target.custom_minimum_size.y = 48
	target.size_flags_vertical = Control.SIZE_FILL
	group.set_meta("search_text", (title + " " + detail).to_lower())
	return group

func detail_card(title: String, detail: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", w.shell.home_box(Color("fffdf5"), Color("dfd6ba"), 16, 0, 14))
	w.body.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	panel.add_child(content)
	if not title.is_empty():
		content.add_child(w.shell.home_text(title, 19, Color("443354"), 550))
	if not detail.is_empty():
		content.add_child(w.shell.home_text(detail, 15, Color("625842")))
	return content

func detail_note(value: String, parent: Control = null) -> void:
	(parent if parent else w.body).add_child(w.shell.home_text(value, 15, Color("625842")))

func detail_field(id: String, title: String, value := "") -> LineEdit:
	var input: LineEdit = w.field(id, title, value)
	var label: Label = input.get_meta("keyboard_label")
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color("443354"))
	return input

func detail_action(title: String, action: Callable, secondary := false) -> Button:
	var target: Button = w.button(title, action, secondary)
	target.custom_minimum_size.y = 48
	if not secondary:
		w._style_teacher_home_primary(target)
		return target
	ControlStyle.raised(target, false, true)
	return target

func detail_risk_action(title: String, action: Callable) -> void:
	var target: Button = w.button(title, action, true)
	target.custom_minimum_size.y = 48
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		target.add_theme_color_override(state, Color("8a3b37"))

func class_code(home_tools: VBoxContainer) -> void:
	var code: String = w.selected_class.get("code", "")
	if code.is_empty() or not w.selected_class.get("active", true):
		return
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_top", 8)
	home_tools.add_child(inset)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	inset.add_child(row)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var status: Label = w.shell.home_text("Code ng klase", 13, Color("625842"))
	words.add_child(status)
	words.add_child(w.shell.home_text(code, 18, Color("365d3b"), 550))
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		var copy: Button = w.button("Kopyahin", func():
			DisplayServer.clipboard_set(code)
			status.text = "Nakopya ang code", true, row)
		copy.accessibility_name = "Kopyahin ang code ng klase"
		w._style_teacher_home_utility(copy)

func hub() -> void:
	if not w.selected_class.get("active", true):
		detail_card("Naka-archive ang klase", "Nananatili ang mga account, aralin at dating ulat.")
		detail_action("Ibalik ang klase", func(): w.popup("Ibalik ang klase?", "Makakagamit muli ang mga mag-aaral ng %s ng kanilang account at nailathalang aralin." % w.selected_class.name, func(): w.lifecycle("reactivate_class"), "Ibalik ang klase"))
		detail_action("Tingnan ang mga ulat", w.navigate.bind(3), true)
		return
	if not str(w.selected_class.get("code", "")).is_empty():
		var join := detail_card("", "")
		class_code(join)
		detail_note("Para sa mag-aaral na may account na ginawa mo. Hindi gumagawa ng account ang code.", join)
	var links := detail_list()
	w.body.add_child(links)
	detail_row(links, "Mga mag-aaral", "%s account sa klase" % w.data.get("students", []).size(), "classes", open_route.bind("roster"))
	detail_row(links, "Mga aralin", "Mga draft at nailathalang babasahin", "lessons", w.navigate.bind(2))
	detail_row(links, "Ulat ng klase", "Naitalang pagbasa at pagtataya", "reports", w.navigate.bind(3))
	detail_row(links, "Pamahalaan ang klase", "", "classes", open_route.bind("class_settings"))

func roster() -> void:
	if not w.selected_class.get("active", true):
		hub()
		return
	var students: Array = w.data.get("students", [])
	detail_note("%s mag-aaral sa klaseng ito." % students.size())
	UiIcon.button(detail_action("Magdagdag ng mag-aaral", w.native_accounts.start), UiIcon.STUDENT_ADD, 25, true)
	var results := detail_list()
	var finish := searchable("Hanapin ang mag-aaral", "Pangalan o username", "roster:" + str(w.selected_class.id), results)
	w.body.add_child(results)
	for item in students:
		var detail: String = str(item.username) + " · " + learner_status(item)
		detail_row(results, item.first_name + " " + item.last_name, detail, "profile", func():
			chosen_student = item
			open_route("student_account"))
	if students.is_empty():
		var empty := detail_card("Wala pang mag-aaral", "Gumawa ng account para sa unang mag-aaral sa klaseng ito.")
		empty.get_parent().name = "RosterEmptyState"
	w._teacher_home_divider(w.body)
	var tools := detail_list()
	w.body.add_child(tools)
	detail_row(tools, "Ipagpatuloy ang account request", "", UiIcon.REQUEST, w.native_accounts.history)
	var upload := detail_action("Bulk upload", w.open_portal, true)
	UiIcon.button(upload, UiIcon.UPLOAD, 25, true)
	upload.accessibility_description = "Bubukas ang portal sa browser."
	finish.call()

func learner_status(item: Dictionary) -> String:
	if item.get("status", "") == "inactive":
		return "Hindi aktibo"
	if item.get("status", "") == "resetting":
		return "Nagre-reset ng password"
	if item.get("must_change_password", false):
		return "Palitan ang temporary password"
	return "Nakasali sa klase" if item.get("enrollment_confirmed", false) else "Hindi pa kumpirmado ang klase"

func student_account() -> void:
	var item := chosen_student
	detail_card(str(item.first_name) + " " + str(item.last_name), "Username: " + str(item.username) + "\n" + learner_status(item))
	if item.status in ["active", "resetting"]:
		detail_note("Ibigay nang pribado ang bagong password pagkatapos ng reset.")
		detail_action("I-reset ang password · " + str(item.username), w.native_accounts.reset_student.bind(item), true)
	if item.status in ["active", "inactive"]:
		var restore: bool = item.status == "inactive"
		if not restore:
			w._teacher_home_divider(w.body)
		var change_access := func():
			var title := ("Ibalik ang account ni %s?" if restore else "I-deactivate ang account ni %s?") % item.first_name
			var consequence := "Makakagamit muli si %s ng account pagkatapos mag-sign in." % item.first_name if restore else "Mawawalan muna ng access si %s. Mananatili ang kanyang mga tala." % item.first_name
			w.popup(title, consequence, func():
				w.route = "roster"
				w.lifecycle("reactivate_student" if restore else "deactivate_student", {"student_id":item.id}), "Ibalik ang account" if restore else "I-deactivate ang account")
		if restore:
			detail_action("Ibalik ang account", change_access)
		else:
			detail_risk_action("I-deactivate ang account", change_access)

func settings() -> void:
	detail_field("rename_class", "Pangalan ng klase", w.selected_class.name)
	detail_action("I-save ang pangalan", func(): w.lifecycle("rename_class", {"name":w.edit_fields.rename_class.text}))
	w._teacher_home_divider(w.body)
	detail_note("Mawawalan muna ng access ang mga mag-aaral. Mananatili ang mga ulat ng klase.")
	detail_risk_action("I-archive ang klase", func(): w.popup("I-archive ang klase?", "Hindi muna makakagamit ang mga mag-aaral ng %s. Mananatili ang mga ulat." % w.selected_class.name, func():
		w.route = "classes"
		w.lifecycle("archive_class"), "I-archive ang klase"))

func lessons() -> void:
	lesson_filter = lesson_filters.get(str(w.selected_class.get("id", "")), "all")
	if not w.selected_class.get("active", true):
		detail_card("Naka-archive ang klase", "Ibalik muna ang klase upang maghanda ng aralin. Nananatili ang mga ulat.")
		return
	var lessons_only: Array = w.data.get("drafts", []).filter(func(item): return item.content.get("kind", "lesson") != "game")
	if lessons_only.is_empty():
		detail_card("Ihanda ang unang aralin", "Magsimula sa bagong draft.")
		detail_action("Gumawa ng aralin", w.new_draft)
		lesson_shortcuts()
		return
	var create := detail_action("Gumawa ng aralin", w.new_draft)
	create.name = "TeacherCreateLesson"
	create.icon = null
	create.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	create.set_meta("wrap_text", false)
	create.autowrap_mode = TextServer.AUTOWRAP_OFF
	var results := detail_list()
	var finish := searchable("Hanapin ang aralin", "Halimbawa: pangngalan", "lessons:" + str(w.selected_class.id), results)
	filters([["all","Lahat"],["draft","Draft"],["incomplete","Kulang"],["published","Nailathala"]], lesson_filter, func(value):
		lesson_filter = value
		lesson_filters[str(w.selected_class.id)] = value)
	w.body.add_child(results)
	for item in lessons_only:
		var category := "published" if item.published else "draft"
		var detail := "Nailathala · nakikita ng klase" if item.published else "Draft · pribado sa guro"
		var missing := "" if item.published else lesson_missing_text(item)
		if not missing.is_empty():
			category = "incomplete"
			detail = "Kulang · " + missing
		var group := detail_row(results, item.content.title, detail, "lessons", func():
			w.editor = item.duplicate(true)
			w.dirty = false
			open_route("teacher_lesson"))
		group.set_meta("filter_category", category)
	var empty: Label = w.shell.home_text("", 16, Color("625842"))
	empty.name = "TeacherEmptyFilter"
	w.body.add_child(empty)
	var clear := detail_action("I-clear ang paghahanap at filter", func():
		var input: LineEdit = w.edit_fields.teacher_search
		input.clear()
		w.body.find_child("Filter_all", true, false).pressed.emit(), true)
	clear.name = "TeacherClearLessonFilters"
	lesson_shortcuts()
	finish.call()

func lesson_shortcuts() -> void:
	var shortcuts := detail_list()
	w.body.add_child(shortcuts)
	detail_row(shortcuts, "Mga laro", "Gumawa at magbahagi", "games", open_route.bind("games"))

func lesson_missing_text(item: Dictionary) -> String:
	var pages: Array = item.content.get("pages", [])
	if pages.is_empty():
		return "Magdagdag ng pahina."
	if pages.any(func(page): return str(page.get("text", "")).strip_edges().is_empty()):
		return "Lagyan ng teksto ang bawat pahina."
	return ""

func edit_revision(item: Dictionary) -> void:
	var revision := item.duplicate(true)
	revision.content = revision.get("revision_content") if revision.get("revision_content") is Dictionary else revision.content
	revision.published = false
	revision.is_revision = true
	w.edit_draft(revision)

func confirm_discard_revision(item: Dictionary) -> void:
	w.guard(func(): w.popup("Itapon ang draft ng mga pagbabago?",
		"Mananatiling nakalathala ang kasalukuyang aralin.", w.discard_revision.bind(item),
		"Itapon ang draft", "Bumalik"))

func lesson_detail() -> void:
	var is_published: bool = w.editor.get("published", false)
	var missing := "" if is_published else lesson_missing_text(w.editor)
	var status := "Naibahagi sa " + str(w.selected_class.name) if is_published else "Draft · pribado sa guro"
	if not missing.is_empty():
		status = "Draft na kulang · pribado sa guro"
	detail_card(status, missing)
	var edit := func(): w.edit_draft(w.editor)
	var review := func():
		w.publish_approved = false
		open_route("publish")
	if is_published:
		var has_revision: bool = w.editor.get("revision_content") is Dictionary
		if w.selected_class.get("active", true):
			detail_action("Ituloy ang pag-edit" if has_revision else "I-edit ang aralin", edit_revision.bind(w.editor))
		detail_action("Kopyahin sa bagong draft", func():
			w.editor = {"id":w._uuid(),"version":0,"published":false,"content":w.editor.content.duplicate(true)}
			w.dirty = true
			w.route = "editor"
			w.render(), true)
		if has_revision and w.selected_class.get("active", true):
			detail_action("Itapon ang draft ng mga pagbabago", confirm_discard_revision.bind(w.editor), true)
	elif missing.is_empty():
		detail_action("Suriin bago ibahagi", review)
		detail_action("I-edit ang draft", edit, true)
	else:
		detail_action("I-edit ang draft", edit)
		detail_action("Suriin bago ibahagi", review, true)
	var toggle := detail_action("Basahin ang nilalaman", func(): pass, true)
	UiIcon.button(toggle, UiIcon.DOWN, 20, true)
	toggle.toggle_mode = true
	var copy := VBoxContainer.new()
	copy.add_theme_constant_override("separation", 12)
	w.body.add_child(copy)
	var pages: Array = w.editor.content.get("pages", [])
	if pages.is_empty():
		detail_note("Wala pang pahina.", copy)
	for reading_page in pages:
		detail_note(str(reading_page.get("text", "")), copy)
	copy.visible = false
	toggle.toggled.connect(func(expanded):
		copy.visible = expanded
		toggle.text = "Itago ang nilalaman" if expanded else "Basahin ang nilalaman"
		toggle.icon = UiIcon.UP if expanded else UiIcon.DOWN)
	detail_action("Basahin bilang mag-aaral", func():
		w.lesson = {"id":w.editor.id,"content":w.editor.content.duplicate(true)}
		w.preview = true
		w.preview_return = "teacher_lesson"
		w.page = 0
		open_route("preview"), true)

func account_steps(step: int) -> void:
	var line := HBoxContainer.new()
	line.name = "AccountSteps"
	line.add_theme_constant_override("separation", 8)
	w.body.add_child(line)
	var names := ["Detalye", "Suriin", "Ibigay"]
	for i in range(names.size()):
		var segment := PanelContainer.new()
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segment.add_theme_stylebox_override("panel", w.shell.home_box(Color("eaf1dd") if step == i else Color.TRANSPARENT, Color.TRANSPARENT, 10, 0, 5))
		line.add_child(segment)
		var text: Label = w.shell.home_text(str(i+1) + " · " + names[i], 14, Color("2c6546") if step == i else Color("68745b"), 500)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.accessibility_name = ("Kasalukuyang hakbang. " if step == i else "") + text.text
		segment.add_child(text)

func report_meter(title: String, count: int, total: int, parent: VBoxContainer) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	parent.add_child(line)
	var label: Label = w.shell.home_text(title, 16, Color("443354"), 550)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	var tally: Label = w.shell.home_text("%d / %d" % [count, total], 16, Color("2b7047"), 600)
	tally.autowrap_mode = TextServer.AUTOWRAP_OFF
	tally.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(tally)
	var meter := ProgressBar.new()
	meter.name = "TeacherReportProgress"
	meter.max_value = maxi(1,total)
	meter.value = count
	meter.show_percentage = false
	meter.custom_minimum_size.y = 5
	meter.accessibility_name = "%s, %d sa %d mag-aaral" % [title, count, total]
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_theme_stylebox_override("background", w.shell.home_box(Color("d9e1ce"), Color.TRANSPARENT, 4, 0, 0))
	meter.add_theme_stylebox_override("fill", w.shell.home_box(Color("527d4d"), Color.TRANSPARENT, 4, 0, 0))
	parent.add_child(meter)

func published() -> void:
	detail_card(str(publication.get("title", "")), "Klase: " + str(publication.get("class_name", "")))
	detail_note("Balikan ang ulat kapag may naitala nang pagbasa o pagtataya.")
	detail_action("Tingnan ang ulat", func():
		w.report = {}
		w.report_mode = ""
		w.report_student = ""
		w.report_completion = ""
		w.tab = 3
		w.route = "reports"
		w.load_report({"id":publication.lesson_id}))
	detail_action("Bumalik sa mga aralin", func(): w.navigate(2), true)

func profile() -> void:
	var account: Dictionary = Backend.profile
	var name_value := str(account.get("display_name") if account.get("display_name") != null else "").strip_edges()
	if name_value.is_empty():
		var names := PackedStringArray()
		for key in ["first_name", "last_name"]:
			var part := str(account.get(key) if account.get(key) != null else "").strip_edges()
			if not part.is_empty():
				names.append(part)
		name_value = " ".join(names)
	var email := str(account.get("email") if account.get("email") != null else "").strip_edges()
	var identity := VBoxContainer.new()
	identity.name = "TeacherProfileIdentity"
	identity.add_theme_constant_override("separation", 4)
	w.body.add_child(identity)
	var name_label: Label = w.shell.home_text(name_value if not name_value.is_empty() else "Guro", 28, Color("443354"), 600)
	name_label.name = "TeacherProfileName"
	identity.add_child(name_label)
	if not name_value.is_empty():
		detail_note("Guro", identity)
	if not email.is_empty():
		var field_label: Label = w.shell.home_text("Email sa pag-sign in", 14, Color("625842"), 500)
		identity.add_child(field_label)
		var email_label: Label = w.shell.home_text(email, 16, Color("443354"))
		email_label.name = "TeacherProfileEmail"
		identity.add_child(email_label)

	var shortcuts := detail_list()
	shortcuts.name = "TeacherProfileShortcuts"
	w.body.add_child(shortcuts)
	detail_row(shortcuts, "Mga klase ko", "Wala pang klase" if w.classes.is_empty() else "%d klase" % w.classes.size(), "classes", w.navigate.bind(1)).name = "TeacherProfileClasses"
	detail_row(shortcuts, "Gabay sa guro", "Mula pagbuo ng klase hanggang sa ulat", "lessons", open_route.bind("teacher_guide")).name = "TeacherProfileGuide"

func workspace_settings() -> void:
	var accessibility := detail_list()
	w.body.add_child(accessibility)
	accessibility.add_child(w.shell.home_text("Accessibility", 18, Color("443354"), 600))
	Motion.toggle(accessibility, true, true)
	w._teacher_home_divider(accessibility)

	var account := detail_list()
	account.add_theme_constant_override("separation", 8)
	w.body.add_child(account)
	account.add_child(w.shell.home_text("Account", 18, Color("443354"), 600))
	var signout: Button = w.button("Mag-sign out", w.sign_out, true, account)
	signout.name = "TeacherSettingsSignOut"
	signout.custom_minimum_size.y = 48
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		signout.add_theme_color_override(state, Color("93443d"))

func guide() -> void:
	var steps := [
		["1 · Gumawa ng klase", "Piliin ang klase bago magdagdag ng account o aralin."],
		["2 · Ihanda ang mga account", "Suriin ang detalye, saka ibigay nang pribado ang pansamantalang password."],
		["3 · Suriin bago ibahagi", "Basahin ang preview at tiyaking tama ang napiling klase."],
		["4 · Balikan ang ulat", "Hiwalay ang pagbasa, pagtataya at pagsasanay. Ang walang resulta ay hindi zero."]
	]
	for item in steps:
		w._teacher_home_divider(w.body)
		var step := VBoxContainer.new()
		step.add_theme_constant_override("separation", 4)
		w.body.add_child(step)
		step.add_child(w.shell.home_text(item[0], 17, Color("443354"), 550))
		detail_note(item[1], step)
	w._teacher_home_divider(w.body)
	w.button("Bumalik sa Home", w.navigate.bind(0), true)
