extends RefCounted
## Teacher presentation only. Existing workspace/account services remain authoritative.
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

func row(title: String, detail: String, action: Callable, icon := "classes") -> Button:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", w.shell.home_box(Color("fffef8"), Color("e3e2d4"), 16, 0, 12))
	w.body.add_child(panel)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(line)
	line.add_child(w.shell.home_art("workspace/teacher-nav-" + icon + "-v1.webp", Vector2(31,31)))
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_theme_constant_override("separation", 4)
	line.add_child(copy)
	copy.add_child(w.shell.home_text(title, 16, Color("354a39"), 500))
	if not detail.is_empty():
		copy.add_child(w.shell.home_text(detail, 14, Color("626953")))
	var arrow: TextureRect = w.shell.home_art("entry/back-arrow-green-v1.webp", Vector2(16,16))
	arrow.flip_h = true
	line.add_child(arrow)
	var target: Button = w.button("", action, true, panel)
	target.custom_minimum_size.y = 52
	target.accessibility_name = title + ". " + detail
	for state in ["normal", "disabled"]:
		target.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	target.add_theme_stylebox_override("hover", w.shell.home_box(Color("d7e4c633"), Color.TRANSPARENT, 16, 0, 0))
	target.add_theme_stylebox_override("pressed", w.shell.home_box(Color("c7d8b766"), Color.TRANSPARENT, 16, 0, 0))
	panel.set_meta("search_text", (title + " " + detail).to_lower())
	return target

func searchable(title: String, hint: String, key: String) -> Callable:
	var caption: Label = w.label(title, 23, Color("465b42"))
	var input := LineEdit.new()
	input.set_meta("keyboard_label", caption)
	Presentation.style_caret(input, true)
	input.name = "TeacherSearch"
	input.placeholder_text = hint
	input.accessibility_name = title
	input.text = searches.get(key, "")
	input.custom_minimum_size.y = 48
	input.add_to_group("workspace_targets")
	input.add_theme_font_size_override("font_size", 16)
	input.add_theme_color_override("font_color", Color("354237"))
	input.add_theme_color_override("font_placeholder_color", Color("66735d"))
	input.add_theme_stylebox_override("normal", w.shell.home_box(Color("fffef8"), Color("cbd3bf"), 12, 0, 12))
	input.add_theme_stylebox_override("focus", w.shell.home_box(Color("fffef8"), Color("8d6136"), 12, 0, 12))
	w.body.add_child(input)
	w.edit_fields["teacher_search"] = input
	var count: Label = w.label("", 21, Color("626953"))
	count.name = "TeacherSearchResults"
	var rows: Array[Control] = []
	var update := func(value: String):
		searches[key] = value
		var found := 0
		for panel in rows:
			var matches: bool = value.strip_edges().is_empty() or value.strip_edges().to_lower() in str(panel.get_meta("search_text", ""))
			var category: String = str(panel.get_meta("filter_category", ""))
			var selected: String = class_filter if w.route == "classes" else lesson_filter
			var in_category := category.is_empty() or selected == "all" or selected == category or (selected == "draft" and category == "incomplete")
			panel.visible = matches and in_category
			if panel.visible:
				found += 1
		count.text = ("%s resulta" % found) + (" · Subukan ang ibang pangalan o pamagat." if found == 0 else "") if not value.strip_edges().is_empty() else ""
		count.visible = not count.text.is_empty()
		var empty := w.body.get_node_or_null("TeacherEmptyFilter") as Label
		if empty:
			empty.visible = found == 0 and value.strip_edges().is_empty()
	_filter_update = func(): update.call(input.text)
	input.text_changed.connect(update)
	return func():
		for panel in w.body.get_children():
			if panel.has_meta("search_text"):
				rows.append(panel)
		update.call(input.text)

func filters(options: Array, selected: String, action: Callable) -> void:
	var line := HFlowContainer.new()
	line.add_theme_constant_override("h_separation", 8)
	line.add_theme_constant_override("v_separation", 8)
	w.body.add_child(line)
	for option in options:
		var target: Button = w.button(option[1], func():
			action.call(option[0])
			for sibling in line.get_children():
				sibling.set_pressed_no_signal(sibling.name == "Filter_" + option[0])
				sibling.add_theme_stylebox_override("normal", w.shell.home_box(Color("eaf1dd") if sibling.button_pressed else Color("fffef8"), Color("cbd8bd"), 12, 0, 8))
			if _filter_update.is_valid():
				_filter_update.call(), true, line)
		target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		target.toggle_mode = true
		target.set_meta("wrap_text", false)
		target.autowrap_mode = TextServer.AUTOWRAP_OFF
		target.custom_minimum_size.y = 48
		target.set_pressed_no_signal(selected == option[0])
		target.name = "Filter_" + option[0]
		target.add_theme_font_size_override("font_size", 14)
		target.add_theme_stylebox_override("normal", w.shell.home_box(Color("eaf1dd") if selected == option[0] else Color("fffef8"), Color("cbd8bd"), 12, 0, 8))

func select_class(item: Dictionary) -> void:
	w.guard(func():
		w._teacher_switch_class(item)
		w.tab = 1
		w.route = "class_hub"
		w.refresh())

func class_list() -> void:
	var finish := searchable("Hanapin ang klase", "Halimbawa: Sampaguita", "classes")
	filters([["active","Aktibo"],["archived","Naka-archive"]], class_filter, func(value): class_filter = value)
	for item in w.classes:
		var detail := metadata(item)
		if item.id == w.selected_class.get("id", ""):
			detail += (" · " if not detail.is_empty() else "") + "Kasalukuyan"
		var target := row(item.name, detail, func(): select_class(item))
		target.get_parent().set_meta("filter_category", "active" if item.get("active", true) else "archived")
	var empty: Label = w.label("Walang klase sa napiling katayuan.", 25)
	empty.name = "TeacherEmptyFilter"
	w.button("Gumawa ng klase", func(): open_route("class_create"), true)
	finish.call()

func class_code() -> void:
	var code: String = w.selected_class.get("code", "")
	if code.is_empty() or not w.selected_class.get("active", true):
		return
	var caption: Label = w.label("Code ng klase: " + code, 25, Color("365d3b"))
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		w.button("Kopyahin ang code", func():
			DisplayServer.clipboard_set(code)
			caption.text = "Nakopya ang code: " + code, true)

func hub() -> void:
	if not w.selected_class.get("active", true):
		w.card("Naka-archive ang klase", "Nananatili ang mga account, aralin at dating ulat.")
		w.button("Ibalik ang klase", func(): w.popup("Ibalik ang klase?", "Makakagamit muli ang mga mag-aaral ng %s ng kanilang account at nailathalang aralin." % w.selected_class.name, func(): w.lifecycle("reactivate_class"), "Ibalik ang klase"))
		w.button("Tingnan ang mga ulat", func(): w.navigate(3), true)
		return
	class_code()
	w.label("Para sa mag-aaral na may account na ginawa mo. Hindi gumagawa ng account ang code.", 23, Color("626953"))
	row("Mga mag-aaral", "%s account sa klase" % w.data.get("students", []).size(), func(): open_route("roster"))
	row("Mga aralin", "Mga draft at nailathalang babasahin", func(): w.navigate(2), "lessons")
	row("Ulat ng klase", "Naitalang pagbasa at pagtataya", func(): w.navigate(3), "reports")
	w.button("Pamahalaan ang klase", func(): open_route("class_settings"), true)

func roster() -> void:
	if not w.selected_class.get("active", true):
		hub()
		return
	w.label("%s mag-aaral sa klaseng ito." % w.data.get("students", []).size(), 25, Color("626953"))
	w.button("Magdagdag ng mag-aaral", w.native_accounts.start)
	var finish := searchable("Hanapin ang mag-aaral", "Pangalan o username, halimbawa: Maya", "roster:" + str(w.selected_class.id))
	for item in w.data.get("students", []):
		var detail: String = item.username
		detail += " · " + ("Hindi aktibo" if item.status == "inactive" else ("Palitan ang temporary password" if item.must_change_password else ("Nakasali sa klase" if item.enrollment_confirmed else "Hindi pa kumpirmado ang klase")))
		row(item.first_name + " " + item.last_name, detail, func():
			chosen_student = item
			open_route("student_account"))
	if w.data.get("students", []).is_empty():
		w.label("Wala pang student account. Idagdag ang unang mag-aaral.", 25)
	w.button("Ipagpatuloy ang account request", w.native_accounts.history, true)
	w.button("Bulk upload · CSV/DOCX portal  ↗", w.open_portal, true)
	finish.call()

func student_account() -> void:
	var item := chosen_student
	w.card(str(item.first_name) + " " + str(item.last_name), "Username: " + str(item.username))
	w.label("Ibigay nang pribado ang bagong password pagkatapos ng reset.", 25, Color("626953"))
	if item.status in ["active", "resetting"]:
		w.button("I-reset ang password · " + str(item.username), func(): w.native_accounts.reset_student(item), true)
	if item.status in ["active", "inactive"]:
		var restore: bool = item.status == "inactive"
		w.button("Ibalik ang account" if restore else "I-deactivate ang account", func():
			var title := ("Ibalik ang account ni %s?" if restore else "I-deactivate ang account ni %s?") % item.first_name
			var consequence := "Makakagamit muli si %s ng account pagkatapos mag-sign in." % item.first_name if restore else "Mawawalan muna ng access si %s. Mananatili ang kanyang mga tala." % item.first_name
			w.popup(title, consequence, func():
				w.route = "roster"
				w.lifecycle("reactivate_student" if restore else "deactivate_student", {"student_id":item.id}), "Ibalik ang account" if restore else "I-deactivate ang account"), true)

func settings() -> void:
	w.field("rename_class", "Pangalan ng klase", w.selected_class.name)
	w.button("I-save ang pangalan", func(): w.lifecycle("rename_class", {"name":w.edit_fields.rename_class.text}))
	w.button("I-archive ang klase", func(): w.popup("I-archive ang klase?", "Hindi muna makakagamit ang mga mag-aaral ng %s. Mananatili ang mga ulat." % w.selected_class.name, func():
		w.route = "classes"
		w.lifecycle("archive_class"), "I-archive ang klase"), true)

func lessons() -> void:
	lesson_filter = lesson_filters.get(str(w.selected_class.get("id", "")), "all")
	if not w.selected_class.get("active", true):
		w.card("Naka-archive ang klase", "Ibalik muna ang klase upang maghanda ng aralin. Nananatili ang mga ulat.")
		return
	w.button("Gumawa ng aralin  +", w.new_draft)
	w.button("Panimulang aralin · Filipino 6", func(): open_route("starter_library"), true)
	filters([["all","Lahat"],["draft","Draft"],["incomplete","Kulang"],["published","Nailathala"]], lesson_filter, func(value):
		lesson_filter = value
		lesson_filters[str(w.selected_class.id)] = value)
	var finish := searchable("Hanapin ang aralin", "Halimbawa: pangngalan", "lessons:" + str(w.selected_class.id))
	for item in w.data.get("drafts", []):
		if item.content.get("kind", "lesson") == "game":
			continue
		var category := "published" if item.published else "draft"
		var detail := "Nailathala · nakikita ng klase" if item.published else "Draft · pribado sa guro"
		if not item.published:
			var pages: Array = item.content.get("pages", [])
			if pages.is_empty() or pages.any(func(page): return str(page.get("text", "")).strip_edges().is_empty()):
				category = "incomplete"
				detail = "Kulang · lagyan ng teksto ang bawat pahina." if not pages.is_empty() else "Kulang · magdagdag ng pahina."
		var target := row(item.content.title, detail, func():
			w.editor = item.duplicate(true)
			w.dirty = false
			open_route("teacher_lesson"), "lessons")
		target.get_parent().set_meta("filter_category", category)
	var empty: Label = w.label("Walang aralin sa napiling katayuan.", 25, Color("626953"))
	empty.name = "TeacherEmptyFilter"
	w.button("Mga laro · gumawa at magbahagi", func(): open_route("games"), true)
	finish.call()

func lesson_detail() -> void:
	w.card(w.editor.content.title, "Nailathala · hindi na nae-edit" if w.editor.get("published", false) else "Draft · hindi pa nakikita ng klase")
	var toggle: Button = w.button("Basahin ang nilalaman ↓", func(): pass, true)
	toggle.toggle_mode = true
	var copy := VBoxContainer.new()
	copy.add_theme_constant_override("separation", 12)
	w.body.add_child(copy)
	for reading_page in w.editor.content.pages:
		copy.add_child(w.text_label(str(reading_page.text), 26))
	copy.visible = false
	toggle.toggled.connect(func(expanded):
		copy.visible = expanded
		toggle.text = "Itago ang nilalaman ↑" if expanded else "Basahin ang nilalaman ↓")
	w.button("Basahin bilang mag-aaral", func():
		w.lesson = {"id":w.editor.id,"content":w.editor.content.duplicate(true)}
		w.preview = true
		w.preview_return = "teacher_lesson"
		w.page = 0
		open_route("preview"), true)
	if not w.editor.get("published", false):
		w.button("I-edit ang draft", func(): w.edit_draft(w.editor), true)
		w.button("Suriin bago ibahagi", func():
			w.publish_approved = false
			open_route("publish"))
	else:
		w.button("Kopyahin sa bagong draft", func():
			w.editor = {"id":w._uuid(),"version":0,"published":false,"content":w.editor.content.duplicate(true)}
			w.dirty = true
			w.route = "editor"
			w.render(), true)

func account_steps(step: int) -> void:
	var line := HBoxContainer.new()
	line.name = "AccountSteps"
	line.add_theme_constant_override("separation", 8)
	w.body.add_child(line)
	var names := ["Detalye", "Suriin", "Ibigay"]
	for i in range(names.size()):
		var text: Label = w.shell.home_text(str(i+1) + " · " + names[i], 14, Color("2c6546") if step == i else Color("68745b"), 500)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.accessibility_name = ("Kasalukuyang hakbang. " if step == i else "") + text.text
		line.add_child(text)

func report_meter(title: String, count: int, total: int) -> void:
	w.card(title, "%s / %s · may kumpirmadong tala" % [count,total])
	var panel: Control = w.body.get_child(-1)
	var meter := ProgressBar.new()
	meter.name = "TeacherReportProgress"
	meter.max_value = maxi(1,total)
	meter.value = count
	meter.show_percentage = false
	meter.custom_minimum_size.y = 8
	meter.accessibility_name = "%s: %s sa %s" % [title,count,total]
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_theme_stylebox_override("background", w.shell.home_box(Color("d9e1ce"), Color.TRANSPARENT, 4, 0, 0))
	meter.add_theme_stylebox_override("fill", w.shell.home_box(Color("527d4d"), Color.TRANSPARENT, 4, 0, 0))
	panel.get_child(0).add_child(meter)

func published() -> void:
	w.card("Naibahagi na!", str(publication.get("title", "")) + "\nKlase: " + str(publication.get("class_name", "")))
	w.label("Balikan ang ulat kapag may naitala nang pagbasa o pagtataya.", 25, Color("626953"))
	w.button("Tingnan ang ulat", func():
		w.report = {}
		w.report_mode = ""
		w.report_student = ""
		w.report_completion = ""
		w.tab = 3
		w.route = "reports"
		w.load_report({"id":publication.lesson_id}))
	w.button("Bumalik sa mga aralin", func(): w.navigate(2), true)

func guide() -> void:
	for item in [["1 · Gumawa ng klase","Piliin ang klase bago magdagdag ng account o aralin."],["2 · Ihanda ang mga account","Suriin ang detalye, saka ibigay nang pribado ang pansamantalang password."],["3 · Suriin bago ibahagi","Basahin ang preview at tiyaking tama ang napiling klase."],["4 · Balikan ang ulat","Hiwalay ang pagbasa, pagtataya at pagsasanay. Ang walang resulta ay hindi zero."]]:
		w.card(item[0], item[1])
	w.button("Bumalik sa Home", func(): w.navigate(0), true)
