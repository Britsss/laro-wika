extends RefCounted
const GameWording := preload("res://scripts/GameWording.gd")
## Teacher presentation only. Existing workspace/account services remain authoritative.
const UiIcon := preload("res://scripts/UiIcon.gd")
const TeacherPassword := preload("res://scripts/TeacherPassword.gd")
const DETAIL_ROUTES := ["class_hub", "roster", "class_create", "student_account", "class_settings", "account_create", "account_review", "account_pending", "account_credentials", "account_history"]
const ARALIN_TASK_ROUTES := ["games", "game_create", "editor", "activity_editor", "preview", "publish", "publication_done"]
const ARALIN_FORM_ROUTES := ["editor", "activity_editor"]
const ControlStyle = preload("res://scripts/TeacherControl.gd")

class LessonActionLayout extends BoxContainer:
	const TeacherLayout := preload("res://scripts/TeacherLayout.gd")
	var frame: Control
	var side_by_side_width: float

	func reflow() -> void:
		var canvas_scale := frame.get_viewport().get_stretch_transform().get_scale().x
		var available := KeyboardLayout.area_pixels().size.x / TeacherLayout.workspace_magnification(canvas_scale)
		var stacked := available < side_by_side_width
		if vertical != stacked:
			vertical = stacked

var w
var class_filter := "active"
var home_class_filter := "active"
var class_picker_return := "home"
var searches: Dictionary = {}
var chosen_student: Dictionary = {}
var publication: Dictionary = {}
var editor_return := "lessons"
var source_lesson: Dictionary = {}
var editor_sections: Dictionary = {}
var expanded_class_tools: Dictionary = {}
var _filter_update: Callable
var _profile_audio_open := false

func _init(workspace) -> void:
	w = workspace

func clear() -> void:
	_profile_audio_open = false
	searches.clear()
	expanded_class_tools.clear()
	_filter_update = Callable()
	chosen_student = {}
	publication = {}
	editor_return = "lessons"
	source_lesson = {}
	editor_sections.clear()
	class_filter = "active"
	home_class_filter = "active"
	class_picker_return = "home"

func open_route(destination: String) -> void:
	if w.busy:
		return
	w.guard(func():
		var return_target := ""
		if destination == "profile":
			if w.route == "teacher_guide":
				return_target = "TeacherProfileGuide"
			elif w.route == TeacherPassword.ROUTE:
				return_target = "TeacherProfilePassword"
		if w.route == TeacherPassword.ROUTE:
			w.teacher_password.clear()
		if destination == "home_class_picker":
			class_picker_return = str(w.route) if w.route in ["lessons", "games"] else "home"
			home_class_filter = "active" if w.selected_class.get("active", true) else "archived"
			searches.erase("aralin_class_picker" if class_picker_return != "home" else destination)
		w.route = destination
		w.tab = 1 if destination in ["classes","class_create","class_hub","roster","student_account","class_settings"] else w.tab
		if destination in w.TEACHER_REFRESH_ROUTES:
			w._teacher_use_cached()
		w.render()
		if not return_target.is_empty():
			var previous := w.body.find_child(return_target, true, false) as Button
			if previous:
				Motion.transfer_focus.call_deferred(previous)
		if destination in w.TEACHER_REFRESH_ROUTES:
			w._teacher_revalidate_view())

func metadata(item: Dictionary) -> String:
	var parts: Array[String] = []
	if item.has("grade"):
		parts.append("Baitang " + str(item.grade))
	if item.has("school_year"):
		parts.append(str(item.school_year))
	return " · ".join(parts)

func searchable(title: String, hint: String, key: String, results: VBoxContainer = null, show_caption := true) -> Callable:
	var field_parent: VBoxContainer = w.body
	var caption: Label
	if results and show_caption:
		field_parent = VBoxContainer.new()
		field_parent.add_theme_constant_override("separation", 6)
		w.body.add_child(field_parent)
		caption = w.shell.home_text(title, 16, Color("443354"), 500)
		field_parent.add_child(caption)
	elif show_caption:
		caption = w.label(title, 23, Color("465b42"))
	var input := search_field(title, hint, key, field_parent)
	if caption:
		input.set_meta("keyboard_label", caption)
	var count: Label
	if results:
		count = w.shell.home_text("", 14, Color("625842"))
		results.add_child(count)
	else:
		count = w.label("", 21, Color("626953"))
	count.name = "TeacherSearchResults"
	var rows: Array[Control] = []
	var class_search := key in ["classes", "home_class_picker", "aralin_class_picker"]
	var update := func(value: String):
		searches[key] = value
		var query := value.strip_edges().to_lower()
		var selected := home_class_filter if key == "home_class_picker" else "active" if key == "aralin_class_picker" else class_filter
		var found := 0
		for panel in rows:
			var matches: bool = query.is_empty() or query in str(panel.get_meta("search_text", ""))
			var category: String = str(panel.get_meta("filter_category", ""))
			panel.visible = matches and (category.is_empty() or selected == category)
			if panel.visible:
				if results:
					panel.get_node("ClassRowDivider").visible = found > 0
				found += 1
		var no_match := " · Subukan ang ibang pangalan ng klase." if class_search else " · Subukan ang ibang pangalan o pamagat."
		if key.begins_with("roster:"):
			no_match = " · Subukan ang ibang pangalan o username."
		count.text = ("%s resulta" % found) + (no_match if found == 0 else "") if not query.is_empty() else ""
		count.visible = not count.text.is_empty()
		if results:
			results.visible = found > 0 or count.visible
		var roster_empty := w.body.get_node_or_null("RosterEmptyState") as Control
		if roster_empty:
			roster_empty.visible = query.is_empty()
		var empty := w.body.get_node_or_null("TeacherEmptyFilter") as Label
		if empty:
			if class_search:
				empty.text = "Walang naka-archive na klase." if selected == "archived" else "Walang aktibong klase."
			empty.visible = found == 0 and query.is_empty()
	_filter_update = func(): update.call(input.text)
	input.text_changed.connect(update)
	return func():
		var parent: Control = results if results else w.body
		for panel in parent.get_children():
			if panel.has_meta("search_text"):
				rows.append(panel)
		update.call(input.text)

func search_field(title: String, hint: String, key: String, parent: Control) -> LineEdit:
	var input := LineEdit.new()
	Presentation.style_caret(input, true)
	input.name = "TeacherSearch"
	input.placeholder_text = hint
	input.right_icon = UiIcon.SEARCH
	input.clear_button_enabled = true
	input.accessibility_name = title
	input.text = searches.get(key, "")
	input.custom_minimum_size.y = 48
	input.add_to_group("workspace_targets")
	input.add_theme_font_size_override("font_size", 19 if w.large_text else 16)
	input.add_theme_color_override("font_color", Color("354237"))
	input.add_theme_color_override("font_placeholder_color", Color("66735d"))
	input.add_theme_stylebox_override("normal", w.shell.home_box(Color("fffef8"), Color("cbd3bf"), 12, 0, 12))
	input.add_theme_stylebox_override("focus", w.shell.home_box(Color("fffef8"), Color("8d6136"), 12, 0, 12))
	parent.add_child(input)
	w.edit_fields["teacher_search"] = input
	return input

func filters(options: Array, selected: String, action: Callable) -> void:
	var picking: bool = w.route == "home_class_picker"
	var segmented: bool = picking or w.route == "classes"
	var line: Container
	if segmented:
		line = HBoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		var track := PanelContainer.new()
		track.mouse_filter = Control.MOUSE_FILTER_PASS
		track.add_theme_stylebox_override("panel", w.shell.home_box(Color("fffef8") if picking else Color("f1eddc"), Color("e2d8bc") if picking else Color.TRANSPARENT, 14, 0, 3))
		w.body.add_child(track)
		track.add_child(line)
	else:
		line = HFlowContainer.new()
		line.add_theme_constant_override("h_separation", 8)
		line.add_theme_constant_override("v_separation", 8)
		w.body.add_child(line)
	for option in options:
		var target: Button = w.button(option[1], func():
			action.call(option[0])
			for sibling in line.get_children():
				sibling.set_pressed_no_signal(sibling.name == "Filter_" + option[0])
				style_filter(sibling, segmented)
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
		style_filter(target, segmented)

func style_filter(target: Button, segmented: bool) -> void:
	var picking: bool = w.route == "home_class_picker"
	var border := Color("d2ddc0") if picking else Color("cbd8bd")
	var radius := 13 if picking else 12
	var face: StyleBox = w.shell.home_box(Color("eaf1dd") if target.button_pressed else Color("fffef8"), border, radius, 0, 8)
	if segmented and not target.button_pressed:
		face = StyleBoxEmpty.new()
	target.add_theme_stylebox_override("normal", face)
	if segmented:
		target.add_theme_stylebox_override("hover", face)
		target.add_theme_stylebox_override("disabled", face)
		var held: StyleBox = w.shell.home_box(Color("dfebd0"), border, radius, 0, 8)
		for state in ["pressed", "hover_pressed"]:
			target.add_theme_stylebox_override(state, held)

func select_class(item: Dictionary) -> void:
	w.guard(func():
		var destination := class_picker_return if w.route == "home_class_picker" else "roster"
		w._teacher_switch_class(item)
		w.route = destination
		w._teacher_use_cached()
		w.render()
		w._teacher_revalidate_view())

func class_list() -> void:
	var picking: bool = w.route == "home_class_picker"
	var aralin_picker := picking and class_picker_return != "home"
	var create_class := open_route.bind("class_create")
	if w.classes.is_empty():
		var setup: VBoxContainer = w._teacher_mission(w.body, "Paghahanda ng klase", "classes", "Ihanda ang unang klase", "Gumawa ng klase para makapagdagdag ng mga mag-aaral at makapagbahagi ng aralin.", create_class, "Gumawa ng klase")
		setup.get_node("TeacherPrimaryAction").name = "TeacherCreateClass"
		return
	if not picking:
		var create := detail_action("Gumawa ng klase", create_class)
		create.name = "TeacherCreateClass"
		UiIcon.button(create, UiIcon.ADD, 20)
	var results := VBoxContainer.new()
	results.name = "TeacherClassResults"
	results.add_theme_constant_override("separation", 0)
	var finish: Callable
	if picking:
		finish = searchable("Hanapin ang klase", "Halimbawa: Sampaguita", "aralin_class_picker" if aralin_picker else w.route, results)
	if not aralin_picker:
		filters([["active","Aktibo"],["archived","Naka-archive"]], home_class_filter if picking else class_filter, func(value):
			if picking:
				home_class_filter = value
			else:
				class_filter = value)
	if not picking:
		finish = searchable("Hanapin ang klase", "Hanapin ang klase", w.route, results, false)
	w.body.add_child(results)
	for item in w.classes:
		var detail := metadata(item)
		var current: bool = item.id == w.selected_class.get("id", "")
		if current and picking:
			detail += (" · " if not detail.is_empty() else "") + "Kasalukuyang klase"
		var group := detail_row(results, item.name, detail, "classes", select_class.bind(item), current)
		group.set_meta("filter_category", "active" if item.get("active", true) else "archived")
	var empty: Label = w.shell.home_text("", 16, Color("625842"))
	empty.name = "TeacherEmptyFilter"
	w.body.add_child(empty)
	finish.call()

func detail_list() -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	return list

func detail_row(list: VBoxContainer, title: String, detail: String, icon: Variant, action: Callable, current := false, status := "", status_color := Color.TRANSPARENT, trailing := "") -> VBoxContainer:
	var group := detail_list()
	list.add_child(group)
	var divider: ColorRect = w._teacher_home_divider(group)
	divider.name = "ClassRowDivider"
	divider.visible = list.get_child_count() > 1
	var target: Button = w._teacher_list_row(group, title, detail, icon, action, current, status, status_color, trailing)
	target.custom_minimum_size.y = 48
	target.size_flags_vertical = Control.SIZE_FILL
	if current and w.route == "classes":
		target.get_parent().add_theme_stylebox_override("panel", w.shell.home_box(Color("eaf0db"), Color.TRANSPARENT, 12, 0, 6))
		target.accessibility_description = "Kasalukuyang klase"
	group.set_meta("search_text", (title + " " + detail + " " + status).to_lower())
	return group

func detail_card(title: String, detail: String, parent: Control = null) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", w.shell.home_box(Color("fffdf5"), Color("dfd6ba"), 16, 0, 14))
	(parent if parent else w.body).add_child(panel)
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
	input.add_theme_stylebox_override("normal", w.shell.home_box(Color("fffef8"), Color("cbd3bf"), 12, 0, 12))
	input.add_theme_stylebox_override("focus", w.shell.home_box(Color("fffef8"), Color("8d6136"), 12, 0, 12))
	return input

func detail_action(title: String, action: Callable, secondary := false, parent: Control = null) -> Button:
	var target: Button = w.button(title, action, secondary, parent)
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

func class_code(home_tools: VBoxContainer, in_roster := false) -> void:
	var code: String = w.selected_class.get("code", "")
	if code.is_empty() or not w.selected_class.get("active", true):
		return
	var inset: Container
	if in_roster:
		inset = PanelContainer.new()
		inset.add_theme_stylebox_override("panel", w.shell.home_box(Color("eaf0db"), Color.TRANSPARENT, 12, 0, 8))
	else:
		inset = MarginContainer.new()
		inset.add_theme_constant_override("margin_top", 8)
	home_tools.add_child(inset)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	inset.add_child(row)
	if in_roster:
		row.add_child(UiIcon.art(UiIcon.CLASS_CODE, 29))
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var status: Label = w.shell.home_text("Code ng klase", 13, Color("625842"))
	status.name = "TeacherClassCodeStatus"
	words.add_child(status)
	words.add_child(w.shell.home_text(code, 18, Color("365d3b"), 550))
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		var copy: Button = w.button("Kopyahin", func():
			DisplayServer.clipboard_set(code)
			status.text = "Nakopya ang code", true, row)
		copy.accessibility_name = "Kopyahin ang code ng klase"
		w._style_teacher_home_utility(copy)
	if in_roster:
		detail_note("Para sa mag-aaral na may account na.", home_tools)

func roster() -> void:
	if not w.selected_class.get("active", true):
		detail_card("Naka-archive ang klase", "Nananatili ang mga account, aralin at dating ulat.")
		detail_action("Ibalik ang klase", func(): w.popup("Ibalik ang klase?", "Makakagamit muli ang mga mag-aaral ng %s ng kanilang account at nailathalang aralin." % w.selected_class.name, func(): w.lifecycle("reactivate_class"), "Ibalik ang klase"))
		detail_action("Tingnan ang mga ulat", w.navigate.bind(3), true)
		return
	var students: Array = w.data.get("students", [])
	var add := detail_action("Magdagdag ng mag-aaral", w.native_accounts.start)
	add.name = "TeacherAddStudent"
	UiIcon.button(add, UiIcon.STUDENT_ADD, 25)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	w.body.add_child(heading)
	var title: Label = w.shell.home_text("Mga mag-aaral", 22 if w.large_text else 19, Color("443354"), 600)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var count: Label = w.shell.home_text("%s mag-aaral" % students.size(), 16 if w.large_text else 14, Color("625842"))
	count.autowrap_mode = TextServer.AUTOWRAP_OFF
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(count)
	var results := detail_list()
	var finish := searchable("Hanapin ang mag-aaral", "Hanapin ang mag-aaral", "roster:" + str(w.selected_class.id), results, false)
	w.body.add_child(results)
	for item in students:
		var status := learner_status(item)
		detail_row(results, item.first_name + " " + item.last_name, str(item.username), "profile", func():
			chosen_student = item
			open_route("student_account"), false, status, learner_status_color(status))
	if students.is_empty():
		var empty := detail_card("Wala pang mag-aaral", "Gumawa ng account para sa unang mag-aaral sa klaseng ito.")
		empty.get_parent().name = "RosterEmptyState"
	if not str(w.selected_class.get("code", "")).is_empty():
		var join := VBoxContainer.new()
		join.add_theme_constant_override("separation", 4)
		w.body.add_child(join)
		class_code(join, true)
	roster_tools()
	finish.call()

func roster_tools() -> void:
	var class_id := str(w.selected_class.id)
	w._teacher_home_divider(w.body)
	var tools := detail_list()
	var toggle: Button = w.button("Mga tool ng klase", func():
		tools.visible = not tools.visible
		if tools.visible:
			expanded_class_tools[class_id] = true
		else:
			expanded_class_tools.erase(class_id), true)
	toggle.name = "TeacherClassTools"
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.toggle_mode = true
	toggle.set_pressed_no_signal(expanded_class_tools.has(class_id))
	w._style_teacher_home_utility(toggle)
	UiIcon.button(toggle, UiIcon.CLASS_TOOLS, 26)
	var arrow := UiIcon.art(UiIcon.EXPANDED if toggle.button_pressed else UiIcon.COLLAPSED, 18)
	toggle.add_child(arrow)
	arrow.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	arrow.offset_left = -29
	arrow.offset_right = -11
	arrow.offset_top = -9
	arrow.offset_bottom = 9
	toggle.toggled.connect(func(expanded: bool): arrow.texture = UiIcon.EXPANDED if expanded else UiIcon.COLLAPSED)
	tools.visible = toggle.button_pressed
	w.body.add_child(tools)
	detail_row(tools, "Ipagpatuloy ang account request", "", UiIcon.REQUEST, w.native_accounts.history)
	detail_row(tools, "Bulk upload", "Bubukas ang portal sa browser.", UiIcon.UPLOAD, w.open_portal)
	detail_row(tools, "Pamahalaan ang klase", "Palitan ang pangalan o i-archive", "classes", open_route.bind("class_settings"))

func learner_status(item: Dictionary) -> String:
	if item.get("status", "") == "inactive":
		return "Hindi aktibo"
	if item.get("status", "") == "resetting":
		return "Nagre-reset ng password"
	if item.get("must_change_password", false):
		return "Palitan ang temporary password"
	return "Nakasali sa klase" if item.get("enrollment_confirmed", false) else "Hindi pa kumpirmado ang klase"

func learner_status_color(status: String) -> Color:
	match status:
		"Hindi aktibo":
			return Color("756e60")
		"Nakasali sa klase":
			return Color("366745")
	return Color("916017")

func status_line(parent: Control, status: String, color: Color) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(7, 7)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := StyleBoxFlat.new()
	face.bg_color = color
	face.set_corner_radius_all(4)
	dot.add_theme_stylebox_override("panel", face)
	row.add_child(dot)
	var label: Label = w.shell.home_text(status, 16 if w.large_text else 13, Color("625842"))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)

func student_account() -> void:
	var item := chosen_student
	var status := learner_status(item)
	status_line(w.body, status, learner_status_color(status))
	if item.status in ["active", "resetting"]:
		detail_action("I-reset ang password", w.native_accounts.reset_student.bind(item))
		detail_note("Ibigay nang pribado ang bagong password pagkatapos ng reset.")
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
			detail_note("Mawawalan muna ng access ang mag-aaral. Mananatili ang kanyang mga tala.")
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
	if not w.selected_class.get("active", true):
		detail_card("Naka-archive ang klase", "Ibalik muna ang klase upang maghanda ng aralin. Nananatili ang mga ulat.")
		return
	var lessons_only: Array = w.data.get("drafts", []).filter(func(item): return item.content.get("kind", "lesson") != "game")
	var tools := lesson_action_layout(w.body, 370)
	var search_key := "lessons:" + str(w.selected_class.id)
	var search: LineEdit
	if not lessons_only.is_empty():
		search = search_field("Hanapin ang aralin", "Hanapin ang aralin", search_key, tools)
		search.custom_minimum_size.x = 218 if w.large_text else 180
		search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		search.size_flags_stretch_ratio = 3.0
		if w.large_text:
			search.add_theme_font_size_override("font_size", 20)
	var create := detail_action("Gumawa ng aralin", w.new_draft, false, tools)
	create.name = "TeacherCreateLesson"
	create.icon = null
	create.set_meta("wrap_text", false)
	create.autowrap_mode = TextServer.AUTOWRAP_OFF
	if w.large_text:
		create.add_theme_font_size_override("font_size", 20)
	create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var games := detail_list()
	w.body.add_child(games)
	detail_row(games, "Mga laro", "", "games", open_route.bind("games"))
	if lessons_only.is_empty():
		detail_note("Wala pang aralin sa klaseng ito.")
		return
	w._teacher_home_divider(w.body)
	var drafts := lesson_section("Mga draft", "TeacherLessonDrafts")
	drafts.add_theme_constant_override("separation", 10)
	var shared := lesson_section("Naibahagi sa " + str(w.selected_class.name), "TeacherLessonShared")
	var sections := [drafts, shared]
	var archived_lessons: VBoxContainer
	if w.data.get("supports_lesson_archive", false):
		archived_lessons = lesson_section("Naka-archive", "TeacherLessonArchived")
		sections.append(archived_lessons)
	var unfinished: Array[Dictionary] = []
	for item in lessons_only:
		if item.get("published", false):
			var section := archived_lessons if archived_lessons != null and item.get("archived_at") != null else shared
			var row := detail_row(section, GameWording.publication_title(item.content), "", "", open_lesson.bind(item, {}))
			row.set_meta("search_text", lesson_search_text(item))
		else:
			var issue := lesson_issue(item)
			if issue.is_empty():
				draft_row(drafts, item, issue)
			else:
				unfinished.append(item)
	for item in unfinished:
		draft_row(drafts, item, lesson_issue(item))
	var empty: Label = w.shell.home_text("Walang araling tumutugma sa paghahanap.", 16, Color("625842"))
	empty.name = "TeacherLessonNoResults"
	w.body.add_child(empty)
	var update := func(value: String):
		searches[search_key] = value
		var query := value.strip_edges().to_lower()
		var found := 0
		for section in sections:
			var section_matches := 0
			for row in section.get_children():
				row.visible = query.is_empty() or query in str(row.get_meta("search_text"))
				if row.visible:
					row.get_node("LessonDivider" if section == drafts else "ClassRowDivider").visible = section_matches > 0
					section_matches += 1
			section.get_parent().visible = section_matches > 0
			found += section_matches
		empty.visible = found == 0
	search.text_changed.connect(update)
	update.call(search.text)

func lesson_section(title: String, id: String) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.name = id
	section.add_theme_constant_override("separation", 6)
	w.body.add_child(section)
	section.add_child(w.shell.home_text(title, 26 if w.large_text else 23, Color("443354"), 650))
	var list := detail_list()
	section.add_child(list)
	return list

func lesson_action_layout(parent: Control, side_by_side_width: float) -> BoxContainer:
	var layout := LessonActionLayout.new()
	layout.frame = w.shell
	layout.side_by_side_width = side_by_side_width + (58 if w.large_text else 0)
	layout.add_theme_constant_override("separation", 8)
	layout.reflow()
	layout.frame.resized.connect(layout.reflow, CONNECT_DEFERRED)
	parent.add_child(layout)
	return layout

func lesson_search_text(item: Dictionary) -> String:
	return (GameWording.publication_title(item.content) + " " + str(item.content.get("topic", ""))).to_lower()

func draft_row(list: VBoxContainer, item: Dictionary, issue: Dictionary) -> void:
	var row := VBoxContainer.new()
	row.set_meta("search_text", lesson_search_text(item))
	row.add_theme_constant_override("separation", 8)
	list.add_child(row)
	var divider: ColorRect = w._teacher_home_divider(row)
	divider.name = "LessonDivider"
	var title := GameWording.publication_title(item.content)
	if title.strip_edges().is_empty():
		title = "Walang pamagat"
	row.add_child(w.shell.home_text(title, 22 if w.large_text else 20, Color("443354"), 550))
	var actions := lesson_action_layout(row, 325)
	var ready := issue.is_empty()
	var status: Label = w.shell.home_text("Handa nang suriin" if ready else issue.message, 18 if w.large_text else 15, Color("2d7049") if ready else Color("854e29"))
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.custom_minimum_size.x = 145
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	actions.add_child(status)
	var target := detail_action("Suriin" if ready else "Ituloy ang draft", open_lesson.bind(item, issue), not ready, actions)
	target.name = "TeacherReviewDraft" if ready else "TeacherContinueDraft"
	target.accessibility_name = target.text + ": " + title
	target.accessibility_description = status.text
	target.set_meta("wrap_text", false)
	target.autowrap_mode = TextServer.AUTOWRAP_OFF
	target.size_flags_horizontal = Control.SIZE_SHRINK_END
	if w.large_text:
		target.add_theme_font_size_override("font_size", 20)

func lesson_issue(item: Dictionary) -> Dictionary:
	var content: Dictionary = item.content
	if str(content.get("title", "")).strip_edges().is_empty():
		return {"field":"title", "message":"Maglagay ng pamagat."}
	var pages: Array = content.get("pages", [])
	if pages.is_empty():
		return {"field":"TeacherAddReadingPage", "message":"Magdagdag ng pahina."}
	for index in pages.size():
		if str(pages[index].get("text", "")).strip_edges().is_empty():
			return {"field":"page_%d" % index, "message":"May pahinang walang teksto."}
	return {}

func open_lesson(item: Dictionary, issue: Dictionary) -> void:
	if w.busy:
		return
	if not issue.is_empty():
		w.edit_draft(item, issue.field)
		return
	w.editor = item.duplicate(true)
	w.dirty = false
	w.publish_approved = false
	w.publish_return = "lessons"
	open_route("teacher_lesson" if item.get("published", false) else "publish")

func aralin_parent() -> String:
	match w.route:
		"editor": return editor_return
		"activity_editor": return "editor"
		"preview": return str(w.preview_return) if w.preview_return != "" else "lessons"
		"activity_ready", "activity_play", "activity_cards", "activity_result":
			return str(w.preview_return) if w.preview_return != "" else "editor"
		"publish": return w.publish_return
		"game_create": return "games"
		"publication_done": return str(publication.get("return_to", "lessons"))
	return "lessons"

func aralin_parent_label() -> String:
	return {"lessons":"Mga aralin", "games":"Mga laro", "editor":"Draft", "teacher_lesson":"Detalye ng aralin"}.get(aralin_parent(), "Mga aralin")

func back_from_editor() -> void:
	w.guard(func():
		if editor_return == "teacher_lesson":
			w.editor = source_lesson
			source_lesson = {}
		open_route(editor_return))

func copy_to_draft(item: Dictionary, destination: String) -> void:
	editor_return = destination
	source_lesson = item.duplicate(true) if destination == "teacher_lesson" else {}
	w.publish_approved = false
	w.preview_return = ""
	w.editor = {"id":w._uuid(),"version":0,"published":false,"content":item.content.duplicate(true)}
	w.dirty = true
	w.route = "editor"
	w.render()

func edit_revision(item: Dictionary) -> void:
	var revision := item.duplicate(true)
	revision.content = revision.get("revision_content") if revision.get("revision_content") is Dictionary else revision.content
	revision.published = false
	revision.is_revision = true
	w.edit_draft(revision)
	source_lesson = item.duplicate(true)

func confirm_discard_revision(item: Dictionary) -> void:
	w.guard(func(): w.popup("Itapon ang draft ng mga pagbabago?",
		"Mananatiling nakalathala ang kasalukuyang aralin.", w.discard_revision.bind(item),
		"Itapon ang draft", "Bumalik"))

func confirm_lesson_archive(item: Dictionary, archived: bool) -> void:
	var label := "I-archive ang aralin" if archived else "Ibalik ang aralin"
	var message := "Mawawala ito at ang mga laro nito sa listahan ng mga mag-aaral kapag nag-sync sila. Mananatili ang kanilang progreso at mga ulat."
	if not archived:
		message = "Makikita muli ng klase ang aralin at ang mga laro nito. Magagamit pa rin ang naunang progreso."
	w.guard(func(): w.popup(label + "?", message, w.set_lesson_archived.bind(item, archived), label))

func editor_section(title: String, key: String, open_by_default: bool, divider := true) -> VBoxContainer:
	if divider:
		w._teacher_home_divider(w.body)
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 8)
	var section_key := str(w.editor.id) + ":" + key
	var toggle: Button = w.button(title, func(): pass, true)
	w._style_teacher_home_utility(toggle)
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.toggle_mode = true
	toggle.set_pressed_no_signal(editor_sections.get(section_key, open_by_default))
	UiIcon.button(toggle, UiIcon.UP if toggle.button_pressed else UiIcon.DOWN, 18, true)
	section.visible = toggle.button_pressed
	w.body.add_child(section)
	toggle.toggled.connect(func(expanded):
		editor_sections[section_key] = expanded
		section.visible = expanded
		toggle.icon = UiIcon.UP if expanded else UiIcon.DOWN)
	return section

func lesson_detail() -> void:
	var supports_archive: bool = w.data.get("supports_lesson_archive", false)
	if supports_archive:
		for item in w.data.get("drafts", []):
			if item.id == w.editor.id:
				w.editor = item.duplicate(true)
				break
	var is_published: bool = w.editor.get("published", false)
	var archived: bool = w.editor.get("archived_at") != null
	var issue := {} if is_published else lesson_issue(w.editor)
	var missing := str(issue.get("message", ""))
	var status := "Naibahagi sa " + str(w.selected_class.name) if is_published else "Draft · pribado sa guro"
	if archived:
		status = "Naka-archive"
	if not missing.is_empty():
		status = "Draft na kulang · pribado sa guro"
	w.body.add_child(w.shell.home_text(status, 16, Color("2d7049") if is_published else Color("625842"), 550))
	if not missing.is_empty():
		detail_note(missing)
	w._teacher_home_divider(w.body)
	var edit := func(): w.edit_draft(w.editor, str(issue.get("field", "")))
	var review := func():
		w.publish_approved = false
		w.publish_return = "editor"
		open_route("publish")
	if is_published:
		if archived:
			if w.selected_class.get("active", true):
				detail_action("Ibalik ang aralin", confirm_lesson_archive.bind(w.editor, false))
			detail_action("Tingnan ang ulat", open_lesson_report.bind(w.editor.id), true)
			return
		var has_revision: bool = w.editor.get("revision_content") is Dictionary
		if w.selected_class.get("active", true):
			detail_action("Ituloy ang pag-edit" if has_revision else "I-edit ang aralin", edit_revision.bind(w.editor))
		detail_action("Silipin bilang mag-aaral", preview_lesson)
		detail_action("Tingnan ang ulat", open_lesson_report.bind(w.editor.id), true)
		detail_action("Kopyahin sa bagong draft", copy_to_draft.bind(w.editor, "teacher_lesson"), true)
		if has_revision and w.selected_class.get("active", true):
			detail_action("Itapon ang draft ng mga pagbabago", confirm_discard_revision.bind(w.editor), true)
		if w.selected_class.get("active", true):
			var archive_action := detail_action("I-archive ang aralin", confirm_lesson_archive.bind(w.editor, true), true)
			if not supports_archive:
				archive_action.set_meta("blocked", true)
				archive_action.disabled = true
				detail_note("Hindi pa available ang pag-archive ng aralin sa server na ito.")
		return
	elif missing.is_empty():
		detail_action("Suriin bago ibahagi", review)
		detail_action("I-edit ang draft", edit, true)
	else:
		detail_action("I-edit ang draft", edit)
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
	if not pages.is_empty():
		detail_action("Silipin bilang mag-aaral", preview_lesson, true)

func preview_lesson() -> void:
	w.lesson = {"id":w.editor.id,"content":w.editor.content.duplicate(true)}
	w.preview = true
	w.preview_return = "teacher_lesson"
	w.page = 0
	open_route("preview")

func account_steps(step: int) -> void:
	var line := HBoxContainer.new()
	line.name = "AccountSteps"
	line.add_theme_constant_override("separation", 8)
	w.body.add_child(line)
	var names := ["Detalye", "Suriin", "Ibigay"]
	for i in range(names.size()):
		var segment := PanelContainer.new()
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var current := step == i
		segment.add_theme_stylebox_override("panel", w.shell.home_box(Color("eaf1dd") if current else Color.TRANSPARENT, Color("cbd8bd") if current else Color.TRANSPARENT, 12, 0, 6))
		line.add_child(segment)
		var text: Label = w.shell.home_text(str(i + 1) + " · " + names[i], 14, Color("2c6546") if current else Color("625842"), 600 if current else 500)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.accessibility_name = ("Kasalukuyang hakbang. " if current else "Tapos na. " if i < step else "") + text.text
		segment.add_child(text)

func report_meter(title: String, count: int, total: int, parent: VBoxContainer, height := 5) -> void:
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
	meter.custom_minimum_size.y = height
	meter.accessibility_name = "%s, %d sa %d mag-aaral" % [title, count, total]
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_theme_stylebox_override("background", w.shell.home_box(Color("d9e1ce"), Color.TRANSPARENT, 4, 0, 0))
	meter.add_theme_stylebox_override("fill", w.shell.home_box(Color("527d4d"), Color.TRANSPARENT, 4, 0, 0))
	parent.add_child(meter)

func published() -> void:
	detail_note(str(publication.get("title", "")))
	w._teacher_home_divider(w.body)
	var label := "Bumalik sa mga laro" if aralin_parent() == "games" else "Bumalik sa mga aralin"
	detail_action(label, w.navigate.bind(-1))
	detail_action("Tingnan ang ulat", open_lesson_report.bind(publication.lesson_id), true)

func open_lesson_report(lesson_id: String) -> void:
	w.report_mode = ""
	w.report_student = ""
	w.report_completion = ""
	w.report_date_from = ""
	w.report_date_to = ""
	w.load_report({"id":lesson_id})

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
	var email := Backend.teacher_sign_in_email()
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 9)
	w.body.add_child(page)
	var panel := PanelContainer.new()
	panel.name = "TeacherProfileIdentity"
	panel.add_theme_stylebox_override("panel", w.shell.home_box(Color("e7efdc"), Color("aec797"), 16, 0, 10))
	page.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var icon: TextureRect = w.shell.home_art("workspace/teacher-nav-profile-v1.webp", Vector2(34, 38))
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 2)
	row.add_child(identity)
	var name_label: Label = w.shell.home_text(name_value if not name_value.is_empty() else "Guro", 30 if w.large_text else 27, Color("443354"), 600)
	name_label.name = "TeacherProfileName"
	identity.add_child(name_label)
	if not email.is_empty():
		var field_label: Label = w.shell.home_text("Email sa pag-sign in", 16 if w.large_text else 14, Color("625842"), 500)
		identity.add_child(field_label)
		var email_label: Label = w.shell.home_text(email, 18 if w.large_text else 16, Color("443354"))
		email_label.name = "TeacherProfileEmail"
		identity.add_child(email_label)

	var access := VBoxContainer.new()
	access.add_theme_constant_override("separation", 4)
	page.add_child(access)
	var password: Button = w.button("Palitan ang password", w.teacher_password.start, false, access)
	password.name = "TeacherProfilePassword"
	w._style_teacher_home_primary(password)
	var recovery_hint := "Code ang ipapadala sa email mo." if not email.is_empty() else "Hahanapin muna ang email ng account mo."
	access.add_child(w.shell.home_text(recovery_hint, 16 if w.large_text else 14, Color("625842")))
	w._teacher_home_divider(page)

	var section_size := 22 if w.large_text else 20
	var device := detail_list()
	page.add_child(device)
	device.add_child(w.shell.home_text("Mga setting", section_size, Color("443354"), 600))
	device.add_child(w.shell.home_text("Naka-save sa device na ito.", 16 if w.large_text else 14, Color("625842")))
	var text_size := CheckButton.new()
	text_size.name = "LargerTeacherText"
	text_size.text = "Mas malaking teksto"
	text_size.accessibility_name = text_size.text
	text_size.button_pressed = w.large_text
	text_size.custom_minimum_size.y = 48
	Presentation.style_setting_switch(text_size, true)
	text_size.add_theme_font_size_override("font_size", 20 if w.large_text else 18)
	device.add_child(text_size)
	text_size.focus_entered.connect(func(): w.shell._reveal_home_focus.call_deferred(text_size))
	text_size.toggled.connect(w.set_teacher_text_size, CONNECT_DEFERRED)
	w._teacher_home_divider(device)
	var motion_switch := Motion.toggle(device, true, true)
	motion_switch.accessibility_description = "Binabawasan ang mga animation sa device na ito."
	motion_switch.focus_entered.connect(func(): w.shell._reveal_home_focus.call_deferred(motion_switch))
	w._teacher_home_divider(device)
	_profile_audio(device)

	w._teacher_home_divider(page)
	var help := detail_list()
	page.add_child(help)
	help.add_child(w.shell.home_text("Tulong", section_size, Color("443354"), 600))
	var guide_button: Button = w._teacher_list_row(help, "Gabay sa guro", "", "lessons", open_route.bind("teacher_guide"))
	guide_button.name = "TeacherProfileGuide"
	guide_button.custom_minimum_size.y = 48

	w._teacher_home_divider(page)
	var signout: Button = w.button("Mag-sign out", w.sign_out, true, page)
	signout.name = "TeacherSettingsSignOut"
	signout.alignment = HORIZONTAL_ALIGNMENT_LEFT
	w._style_teacher_home_utility(signout)
	UiIcon.button(signout, UiIcon.SIGN_OUT, 24)
	if w.large_text:
		signout.add_theme_font_size_override("font_size", 18)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		signout.add_theme_color_override(state, Color("93443d"))

func _profile_audio(parent: VBoxContainer) -> void:
	var toggle: Button = w.button("Tunog ng app", func(): pass, true, parent)
	toggle.name = "TeacherAudioToggle"
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.toggle_mode = true
	w._style_teacher_home_utility(toggle)
	toggle.set_meta("wrap_text", true)
	toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toggle.add_theme_font_size_override("font_size", 20 if w.large_text else 18)
	var contents := VBoxContainer.new()
	contents.name = "TeacherAudioSettings"
	parent.add_child(contents)
	GameAudio.interface_controls(w, contents)
	var sync := func():
		var status := "Naka-mute" if GameAudio.muted else ("Naka-on" if GameAudio.effects_enabled and GameAudio.effects_volume > 0 else "Naka-off")
		toggle.text = "Tunog ng app · " + status
		toggle.accessibility_name = "Tunog ng app. " + status
		UiIcon.button(toggle, UiIcon.EXPANDED if _profile_audio_open else UiIcon.COLLAPSED, 18, true)
		contents.visible = _profile_audio_open
	toggle.set_pressed_no_signal(_profile_audio_open)
	toggle.toggled.connect(func(value: bool):
		_profile_audio_open = value
		sync.call())
	GameAudio.preferences_changed.connect(sync)
	toggle.tree_exiting.connect(func(): GameAudio.preferences_changed.disconnect(sync), CONNECT_ONE_SHOT)
	sync.call()

func guide() -> void:
	var topics := [
		{
			"title": "Klase",
			"icon": "classes",
			"tab": 1,
			"body": "Gumawa at pumili ng klase. Suriin ang detalye ng mag-aaral bago gumawa ng account.",
			"note": "Ibigay nang pribado ang pansamantalang password."
		},
		{
			"title": "Aralin",
			"icon": "lessons",
			"tab": 2,
			"body": "Silipin ang aralin bilang mag-aaral at tiyaking tama ang napiling klase bago ibahagi."
		},
		{
			"title": "Ulat",
			"icon": "reports",
			"tab": 3,
			"body": "Magkahiwalay ang resulta ng pagbasa, pagtataya, at pagsasanay. Ang walang resulta ay hindi zero."
		}
	]
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	w.body.add_child(page)
	var body_size := 17 if w.large_text else 15
	for topic in topics:
		w._teacher_home_divider(page)
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 6)
		page.add_child(section)
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation", 8)
		section.add_child(heading)
		var icon: TextureRect = w.shell.home_art("workspace/teacher-nav-%s-v1.webp" % topic.icon, Vector2(27, 27))
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		heading.add_child(icon)
		var label: Label = w.shell.home_text(topic.title, 22 if w.large_text else 20, Color("443354"), 600)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		heading.add_child(label)
		var guidance: Label = w.shell.home_text(topic.body, body_size, Color("625842"))
		guidance.name = "Guide%sText" % topic.title
		section.add_child(guidance)
		if topic.has("note"):
			var callout := PanelContainer.new()
			callout.name = "GuidePrivateHandoff"
			callout.add_theme_stylebox_override("panel", w.shell.home_box(Color("e7efdc"), Color("aec797"), 12, 0, 10))
			section.add_child(callout)
			callout.add_child(w.shell.home_text(topic.note, body_size, Color("345637"), 500))
		var link: Button = w.button("Buksan ang " + topic.title, w.navigate.bind(topic.tab), true, section)
		link.name = "Guide%sLink" % topic.title
		link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		w._style_teacher_home_utility(link)
		UiIcon.button(link, UiIcon.FORWARD, 18, true)
		if w.large_text:
			link.add_theme_font_size_override("font_size", 18)
