extends RefCounted
const GameWording := preload("res://scripts/GameWording.gd")
## Presentation for the native teacher workspace.
const TITLES := {"home":"", "classes":"Mga klase ko", "lessons":"Mga aralin", "reports":"Mga ulat ng klase", "profile":"Account ng guro"}
const ICONS := {"classes":"classes","lessons":"lessons","reports":"reports","profile":"profile"}
const UiIcon := preload("res://scripts/UiIcon.gd")

static func apply(w) -> void:
	var bar: HBoxContainer = w._teacher_toolbar
	var paper := w.shell.teacher_paper_margin.get_child(0) as VBoxContainer
	# The Home sheet holds persistent controls. Move them out before replacing it.
	if bar.get_parent() != paper:
		bar.reparent(paper, false)
	if w.body.get_parent() != paper:
		w.body.reparent(paper, false)
	if w._teacher_read_status.get_parent() != bar:
		w._teacher_read_status.reparent(bar, false)
		bar.move_child(w._teacher_read_status, 0)
		w._teacher_read_status.show()
	var previous := paper.get_node_or_null("TeacherHomePage")
	if previous == null:
		previous = paper.get_node_or_null("DeskHeading")
	if previous:
		paper.remove_child(previous)
		previous.queue_free()
	var landing: bool = w.route in TITLES
	w.shell.header.hide()
	var section_icon: String = ["home","classes","lessons","reports","profile"][w.tab]
	var title: String = TITLES.get(w.route, "")
	if not landing:
		title = w.shell.header.find_child("WorkspaceHeading", true, false).text
	if w.route == "activity_editor":
		title = str(w.activity_editor.NAMES.get(w.activity_editor.activity.get("mode", ""), title))
	elif w.activity_ui.preview and w.route.begins_with("activity_"):
		title = GameWording.display_title(str(w.activity_ui.activity.get("mode", "")), str(w.activity_ui.activity.get("title", title)))
	if w.route == "home":
		home(w, paper, bar)
		return
	if w.route == "home_class_picker":
		home_class_picker(w, paper, bar, title)
		return
	if w.route == "classes":
		classes(w, paper, bar, title)
		return
	if w.route in w.teacher_ui.DETAIL_ROUTES:
		class_detail(w, paper, bar, title)
		return
	var aralin_task: bool = w.route in w.teacher_ui.ARALIN_TASK_ROUTES or (w.activity_ui.preview and w.route.begins_with("activity_"))
	if aralin_task or w.route == "teacher_lesson":
		aralin_subpage(w, paper, bar, title)
		return
	if w.route in ["reports", "report_detail"]:
		report_page(w, paper, bar)
		return
	if w.route == "lessons":
		compact_page(w, paper, bar)
		return
	if w.route in ["profile", "teacher_guide", w.teacher_password.ROUTE]:
		profile_heading(w, paper, title)
		return
	paper.move_child(bar, 0)
	var heading := PanelContainer.new()
	heading.name = "DeskHeading"
	heading.add_theme_stylebox_override("panel",w.shell.home_box(Color("254d3b"),Color("315940"),16,0,0))
	heading.clip_contents = true
	paper.add_child(heading)
	paper.move_child(heading,0)
	w.shell.desk_heading = heading
	heading.visible = KeyboardLayout.height == 0
	var inset := MarginContainer.new()
	for edge in ["top","bottom","left","right"]:
		inset.add_theme_constant_override("margin_"+edge,14)
	heading.add_child(inset)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",8)
	inset.add_child(stack)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",12)
	stack.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(w.shell.home_art("workspace/teacher-nav-%s-v1.webp" % ICONS.get(w.route, section_icon),Vector2(36,40)))
	line.add_child(words)
	if not landing:
		var parent_name: String = ["Home", "Klase", "Aralin", "Ulat", "Profile"][w.tab]
		words.add_child(w.shell.home_text(parent_name,14,Color("f3dfaa")))
	var title_column := words if landing else stack
	title_column.add_child(w.shell.home_text(title,26 if landing else 22,Color.WHITE,600))
	if not landing:
		var back: Button = w.button("Bumalik", func(): w.navigate(-1), true, line)
		UiIcon.button(back, UiIcon.BACK, 18)
		back.size_flags_horizontal = Control.SIZE_SHRINK_END
		back.name = "TeacherDeskBack"
		back.set_meta("wrap_text", false)
		back.autowrap_mode = TextServer.AUTOWRAP_OFF
		back.custom_minimum_size = Vector2(92,48)
		back.accessibility_name = "Bumalik sa nakaraang pahina"

	w._teacher_read_status.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if w._teacher_read_status.text.is_empty() else Control.SIZE_EXPAND_FILL
	var selector = w.body.get_node_or_null("TeacherClassSelector")
	if not selector:
		selector = w.body.find_child("TeacherClassSelector",true,false)
	if selector:
		var panel: Control = selector.get_parent()
		if bar.visible and panel.get_parent() == w.body and w._teacher_read_status.text.is_empty() and DisplayServer.window_get_size().x >= 375:
			# The toolbar persists across renders; the workspace replaces this selector with its content.
			panel.name = "TeacherClassContext"
			panel.get_child(0).hide()
			selector.text = str(w.selected_class.get("name","Klase"))+("" if selector.disabled else " · Palitan")
			selector.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			panel.reparent(bar,false)
			bar.move_child(panel,0)
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

static func profile_heading(w, paper: VBoxContainer, title: String) -> void:
	var heading := VBoxContainer.new()
	heading.name = "DeskHeading"
	heading.add_theme_constant_override("separation", 4)
	paper.add_child(heading)
	paper.move_child(heading, 0)
	w.shell.desk_heading = heading
	heading.visible = KeyboardLayout.height == 0
	if w.route != "profile":
		subpage_back(w, heading, "Profile")
		heading.add_child(subpage_title(w, title))
	else:
		heading.add_child(w.shell.home_text(title, 27 if w.large_text else 24, Color("443354"), 600))

static func subpage_back(w, header: VBoxContainer, parent_label: String) -> void:
	var back: Button = w.button(parent_label, w.navigate.bind(-1), true, header)
	back.name = "TeacherDeskBack"
	back.accessibility_name = "Bumalik sa " + parent_label
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	w._style_teacher_home_utility(back)
	UiIcon.button(back, UiIcon.BACK, 18)

static func subpage_title(w, title: String) -> Label:
	return w.shell.home_text(title, 31 if w.large_text else 28, Color("443354"), 600)

static func aralin_subpage(w, paper: VBoxContainer, bar: HBoxContainer, task_title: String) -> void:
	var page := VBoxContainer.new()
	page.name = "TeacherHomePage"
	page.add_theme_constant_override("separation", 12)
	paper.add_child(page)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	page.add_child(header)
	subpage_back(w, header, w.teacher_ui.aralin_parent_label())
	var class_label := str(w.selected_class.get("name", ""))
	var editor_title := GameWording.publication_title(w.editor.get("content", {}))
	var title := task_title
	var context := class_label
	match w.route:
		"teacher_lesson":
			title = editor_title if not editor_title.is_empty() else "Detalye ng aralin"
			if w.editor.get("published", false):
				context = ""
		"editor":
			if w.editor.get("is_revision", false):
				title = "I-edit ang aralin"
			else:
				title = "Ihanda ang laro" if w.editor.content.get("kind", "lesson") == "game" else task_title
			context = ""
		"activity_editor":
			if not editor_title.strip_edges().is_empty():
				context += " · " + editor_title
		"publish":
			title = editor_title if not editor_title.is_empty() else task_title
			context = ("Ilathala ang mga pagbabago sa " if w.editor.get("is_revision", false) else "Ibahagi sa ") + class_label
		"publication_done":
			title = "Nailathala ang mga pagbabago" if w.teacher_ui.publication.get("is_revision", false) else "Naibahagi sa " + str(w.teacher_ui.publication.get("class_name", class_label))
			context = ""
		"games":
			title = "Mga laro"
			context = ""
		"game_create":
			title = "Gumawa ng laro"
	if w.activity_ui.preview and w.route.begins_with("activity_"):
		title = "Silip ng mag-aaral"
	header.add_child(subpage_title(w, title))
	if w.route == "editor" and is_instance_valid(w.shell.teacher_editor_footer):
		var save_status: Label = w.shell.home_text(w._aralin_draft_context(), 17 if w.large_text else 16, Color("625842"), 500)
		save_status.name = "TeacherDraftSaveStatus"
		header.add_child(save_status)
		w.aralin_save_status = save_status
	if not context.is_empty():
		header.add_child(w.shell.home_text(context, 18 if w.large_text else 16, Color("625842"), 500))
	var status: Label = w._teacher_read_status
	status.reparent(header, false)
	status.visible = bar.visible and not status.text.is_empty()
	w.shell.desk_heading = header
	header.visible = KeyboardLayout.height == 0
	w.body.reparent(page, false)
	bar.reparent(page, false)
	if w.route == "games" and not class_label.is_empty():
		var picker: Button = w.button(class_label, w.choose_class, true, header)
		picker.name = "TeacherAralinChangeClass"
		picker.accessibility_name = "Palitan ang klase. Kasalukuyang klase: " + class_label
		UiIcon.button(picker, UiIcon.EXPANDED, 16, true)

static func compact_page(w, paper: VBoxContainer, bar: HBoxContainer) -> void:
	var page := VBoxContainer.new()
	page.name = "TeacherHomePage"
	page.add_theme_constant_override("separation", 8)
	paper.add_child(page)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	page.add_child(header)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	header.add_child(top)
	var icon: TextureRect = w.shell.home_art("workspace/teacher-nav-lessons-v1.webp", Vector2(25, 28))
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(icon)
	var heading: Label = w.shell.home_text("Mga aralin", 27 if w.large_text else 24, Color("443354"), 600)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(heading)
	if not w.selected_class.is_empty():
		var section_name := str(w.selected_class.name)
		var picker: Button = w.button(section_name, w.choose_class, true, top)
		picker.name = "TeacherClassSelector"
		picker.accessibility_name = "Palitan ang klase. Kasalukuyang klase: " + section_name
		picker.custom_minimum_size = Vector2(112, 48)
		UiIcon.button(picker, UiIcon.EXPANDED, 16, true)
		if w.large_text:
			picker.add_theme_font_size_override("font_size", 19)
		var font := picker.get_theme_font("font")
		var font_size := picker.get_theme_font_size("font_size")
		if font.get_string_size(section_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > 105:
			picker.reparent(header, false)
		else:
			picker.set_meta("wrap_text", false)
			picker.autowrap_mode = TextServer.AUTOWRAP_OFF
	var status: Label = w._teacher_read_status
	status.reparent(header, false)
	status.visible = bar.visible and not status.text.is_empty()
	w.shell.desk_heading = header
	header.visible = KeyboardLayout.height == 0
	w.body.reparent(page, false)
	bar.reparent(page, false)

static func report_page(w, paper: VBoxContainer, bar: HBoxContainer) -> void:
	var student_report: bool = w.route == "report_detail"
	var activity_report: bool = w._report_is_activity()
	var learner_report: bool = w._report_is_learner()
	var topic_report: bool = not activity_report and not learner_report and not w._report_topic_focus.is_empty()
	var overview := not (student_report or activity_report or topic_report or learner_report)
	var page := VBoxContainer.new()
	page.name = "TeacherHomePage"
	page.add_theme_constant_override("separation", 8)
	paper.add_child(page)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	page.add_child(header)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	header.add_child(top)
	var title := "Mga ulat ng klase"
	if overview:
		var icon: TextureRect = w.shell.home_art("workspace/teacher-nav-reports-v1.webp", Vector2(25, 28))
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(icon)
	else:
		var parent_title := "Mga ulat ng klase"
		if student_report:
			title = w._report_student_name(w.report.get("selected_student", {}))
			if title.is_empty():
				title = "Tala ng mag-aaral"
			if not w._report_learner_return.is_empty():
				parent_title = title
				title = w._report_activity_title()
			else:
				parent_title = w._report_activity_title()
		elif learner_report:
			parent_title = "Mga mag-aaral"
			title = w._report_student_name(w.report.get("learner", {}))
			if title.is_empty():
				title = "Ulat ng mag-aaral"
		elif topic_report:
			title = w._report_topic_title()
		else:
			title = w._report_activity_title()
			if not w._report_learner_return.is_empty():
				parent_title = "Ulat ng mag-aaral"
			elif not w._report_topic_focus.is_empty():
				parent_title = w._report_topic_title()
		var back: Button = w.button(parent_title, w.navigate.bind(-1), true, top)
		back.name = "TeacherDeskBack"
		back.accessibility_name = "Bumalik sa " + parent_title
		w._style_teacher_home_utility(back)
		UiIcon.button(back, UiIcon.BACK, 18)
		back.alignment = HORIZONTAL_ALIGNMENT_LEFT
		back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		back.set_meta("wrap_text", true)
		back.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var title_size := 24 if overview else (28 if student_report else 26)
	var heading: Label = w.shell.home_text(title, title_size + (3 if w.large_text else 0), Color("443354"), 600)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	(top if overview else header).add_child(heading)
	var context := HFlowContainer.new()
	context.add_theme_constant_override("h_separation", 8)
	context.add_theme_constant_override("v_separation", 4)
	header.add_child(context)
	if not w.selected_class.is_empty():
		var class_name_text := str(w.selected_class.name)
		if not w.selected_class.get("active", true):
			class_name_text += " · Naka-archive"
		if overview:
			_report_overview_controls(w, header, context, class_name_text)
		else:
			var scope: Label = w.shell.home_text(class_name_text + " · " + w._report_date_context(true), 17 if w.large_text else 15, Color("625842"), 500)
			scope.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			context.add_child(scope)
	var arrange_refresh := func():
		if not is_instance_valid(header) or not header.is_inside_tree():
			return
		var host: Control = context if overview and header.size.x < 310 else top
		if bar.get_parent() != host:
			bar.reparent(host, false)
	header.resized.connect(arrange_refresh)
	arrange_refresh.call()
	var status: Label = w._teacher_read_status
	status.reparent(header, false)
	status.visible = bar.visible and not status.text.is_empty()
	w.shell.desk_heading = header
	header.visible = KeyboardLayout.height == 0
	w.body.reparent(page, false)

static func _report_overview_controls(w, header: VBoxContainer, context: HFlowContainer, class_name_text: String) -> void:
	var picker: Button = w.button(class_name_text, w.choose_class, true, context)
	picker.name = "TeacherClassSelector"
	picker.accessibility_name = "Palitan ang klase. Kasalukuyang klase: " + class_name_text
	picker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	picker.custom_minimum_size.y = 48
	UiIcon.button(picker, UiIcon.EXPANDED, 16, true)
	if w.large_text:
		picker.add_theme_font_size_override("font_size", 18)
	var name_width := picker.get_theme_font("font").get_string_size(class_name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, picker.get_theme_font_size("font_size")).x
	if name_width > 168:
		picker.reparent(header, false)
		header.move_child(picker, context.get_index())
		picker.size_flags_horizontal = Control.SIZE_FILL
	else:
		picker.set_meta("wrap_text", false)
		picker.autowrap_mode = TextServer.AUTOWRAP_OFF
	var date_toggle := w.body.get_node_or_null("ReportFilterToggle") as Button
	if date_toggle:
		date_toggle.reparent(context, false)
		date_toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

static func classroom(w, paper: VBoxContainer, class_list := false) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "TeacherHomePage"
	page.add_theme_constant_override("separation", 0)
	paper.add_child(page)

	var artwork := Control.new()
	artwork.clip_contents = true
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(artwork)
	w.shell.desk_heading = artwork
	artwork.visible = KeyboardLayout.height == 0
	var room: TextureRect = w.shell.home_art("entry/teacher-classroom-v1.webp", Vector2.ZERO)
	room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	artwork.add_child(room)
	var logo: TextureRect = w.shell.home_art("logo.png", Vector2.ZERO)
	var crop := AtlasTexture.new()
	crop.atlas = logo.texture
	crop.region = Rect2(14, 267, 1231, 632)
	logo.texture = crop
	artwork.add_child(logo)
	var addie: TextureRect = w.shell.home_art("entry/addie-teacher-v1.webp", Vector2.ZERO)
	artwork.add_child(addie)
	addie.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	var layout_art := func():
		var short_list: bool = class_list and w.shell.size.y < 550
		var banner_height := 56.0 if short_list else 70.0
		var bird_width := 52.0 if short_list else 65.0
		var inset := 18.0
		artwork.custom_minimum_size.y = banner_height
		logo.size = Vector2(92, 46) if short_list else Vector2(112, 58)
		logo.position = Vector2(inset, 5)
		addie.offset_right = -inset
		addie.offset_top = 2
		addie.offset_left = -inset - bird_width
		addie.offset_bottom = banner_height
	artwork.resized.connect(layout_art)
	w.shell.resized.connect(layout_art)
	artwork.tree_exiting.connect(func(): w.shell.resized.disconnect(layout_art), CONNECT_ONE_SHOT)
	layout_art.call()

	var sheet := PanelContainer.new()
	sheet.mouse_filter = Control.MOUSE_FILTER_PASS
	var face := StyleBoxFlat.new()
	face.bg_color = Color("fff9eb")
	face.set_content_margin_all(20)
	sheet.add_theme_stylebox_override("panel", face)
	page.add_child(sheet)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	sheet.add_child(content)
	sheet.resized.connect(func():
		var inset := 28.0 if sheet.size.x >= 690 else (15.0 if sheet.size.x <= 340 else 20.0)
		if class_list:
			inset = maxf(inset, (sheet.size.x - 560.0) / 2.0)
		if face.content_margin_left != inset:
			face.content_margin_left = inset
			face.content_margin_right = inset)
	if class_list:
		var layout_sheet := func():
			var short_view: bool = w.shell.size.y < 550
			var padding := 14.0 if short_view else 20.0
			face.content_margin_top = padding
			face.content_margin_bottom = padding
			content.add_theme_constant_override("separation", 10 if short_view else 14)
		w.shell.resized.connect(layout_sheet)
		content.tree_exiting.connect(func(): w.shell.resized.disconnect(layout_sheet), CONNECT_ONE_SHOT)
		layout_sheet.call()
	return content

static func classes(w, paper: VBoxContainer, bar: HBoxContainer, title: String) -> void:
	var content := classroom(w, paper, true)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	content.add_child(heading)
	var artwork: Control = w.shell.desk_heading
	heading.visible = artwork.visible
	artwork.visibility_changed.connect(func(): heading.visible = artwork.visible)
	var label: Label = w.shell.home_text(title, 29, Color("443354"), 600)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(label)
	var status: Label = w._teacher_read_status
	status.reparent(content, false)
	status.visible = bar.visible and not status.text.is_empty()
	bar.reparent(heading, false)
	w.body.reparent(content, false)

static func home_class_picker(w, paper: VBoxContainer, bar: HBoxContainer, title: String) -> void:
	var page := VBoxContainer.new()
	page.name = "TeacherHomePage"
	page.add_theme_constant_override("separation", 14)
	paper.add_child(page)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	page.add_child(header)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	header.add_child(top)
	var aralin: bool = w.teacher_ui.class_picker_return != "home"
	var icon_path := "workspace/teacher-nav-lessons-v1.webp" if aralin else "workspace/teacher-nav-home-v1.webp"
	var icon: TextureRect = w.shell.home_art(icon_path, Vector2(26, 28))
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(icon)
	var parent_tab: Label = w.shell.home_text("Aralin" if aralin else "Home", 15, Color("2d7049"), 500)
	parent_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent_tab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(parent_tab)
	var back: Button = w.button("Bumalik", w.navigate.bind(-1), true, top)
	UiIcon.button(back, UiIcon.BACK, 18)
	back.name = "TeacherDeskBack"
	back.accessibility_name = "Bumalik sa " + ("Mga laro" if w.teacher_ui.class_picker_return == "games" else ("Aralin" if aralin else "Home"))
	w._style_teacher_home_utility(back)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	header.add_child(title_row)
	var heading: Label = w.shell.home_text(title, 24, Color("294936"), 650)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(heading)
	bar.reparent(title_row, false)
	var status: Label = w._teacher_read_status
	status.reparent(header, false)
	status.visible = bar.visible and not status.text.is_empty()
	w.shell.desk_heading = header
	header.visible = KeyboardLayout.height == 0
	w.body.reparent(page, false)

static func home(w, paper: VBoxContainer, bar: HBoxContainer) -> void:
	var content := classroom(w, paper)
	w.shell.set_teacher_scroll_sheet(content.get_parent())

	if not w.error_message.is_empty() and w.data.is_empty():
		bar.hide()
	var compact_controls := HBoxContainer.new()
	compact_controls.add_theme_constant_override("separation", 6)
	compact_controls.hide()
	content.add_child(compact_controls)
	var context := HBoxContainer.new()
	context.add_theme_constant_override("separation", 10)
	content.add_child(context)
	var status: Label = w._teacher_read_status
	status.reparent(content, false)
	status.visible = bar.visible and not status.text.is_empty()
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 2)
	context.add_child(words)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.reparent(context, false)
	if w.selected_class.is_empty():
		words.add_child(w.shell.home_text("Home", 28, Color("294936"), 600))
	else:
		var eyebrow: Label = w.shell.home_text("Kasalukuyang klase", 14, Color("625842"), 500)
		eyebrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eyebrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		words.add_child(eyebrow)
		var name_text := str(w.selected_class.get("name", "Klase"))
		var class_title: Label = w.shell.home_text(name_text, 28, Color("294936"), 650)
		class_title.name = "TeacherHomeClass"
		words.add_child(class_title)
		var metadata: String = w.teacher_ui.metadata(w.selected_class)
		if not metadata.is_empty():
			words.add_child(w.shell.home_text(metadata, 14, Color("625842")))
		var change: Button = w.button("Palitan", w.choose_class, true, context)
		context.move_child(bar, -1)
		change.name = "TeacherClassSelector"
		change.accessibility_name = "Palitan ang klase: " + name_text
		change.size_flags_horizontal = Control.SIZE_SHRINK_END
		change.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		change.set_meta("wrap_text", false)
		change.autowrap_mode = TextServer.AUTOWRAP_OFF
		change.custom_minimum_size = Vector2(72,48)
		var outline: StyleBoxFlat = w.shell.home_box(Color("fff9eb"), Color("52714e"), 12, 0, 8)
		change.add_theme_stylebox_override("normal", outline)
		change.add_theme_stylebox_override("hover", outline)
		var held := outline.duplicate() as StyleBoxFlat
		held.bg_color = Color("e6edd6")
		change.add_theme_stylebox_override("pressed", held)
		change.add_theme_stylebox_override("hover_pressed", held)
		var layout_context := func():
			if not context.is_inside_tree():
				return
			var stack_controls := content.size.x < 345 or (name_text.length() > 24 and content.size.x < 520)
			var actions_parent: Control = compact_controls if stack_controls else context
			if change.get_parent() == actions_parent:
				return
			eyebrow.reparent(compact_controls if stack_controls else words, false)
			eyebrow.get_parent().move_child(eyebrow, 0)
			change.reparent(actions_parent, false)
			bar.reparent(actions_parent, false)
			compact_controls.visible = stack_controls
		content.resized.connect(layout_context)
		layout_context.call_deferred()
	w.body.reparent(content, false)

static func class_detail(w, paper: VBoxContainer, bar: HBoxContainer, title: String) -> void:
	var roster: bool = w.route in ["roster", "class_hub"]
	var class_name_text: String = str(w.selected_class.get("name", "Mga mag-aaral"))
	var parent_title := class_name_text
	var context := ""
	match w.route:
		"roster", "class_hub", "class_create":
			parent_title = "Mga klase ko"
		"account_create":
			parent_title = "Mga mag-aaral"
			context = class_name_text
		"account_review":
			parent_title = "Detalye ng account"
			context = class_name_text
		"account_pending", "account_credentials":
			parent_title = ""
			context = class_name_text
	if roster:
		context = w.teacher_ui.metadata(w.selected_class)
	elif w.route == "student_account":
		context = str(w.teacher_ui.chosen_student.get("username", ""))
	var content := VBoxContainer.new()
	content.name = "TeacherHomePage"
	content.add_theme_constant_override("separation", 12)
	paper.add_child(content)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 2)
	content.add_child(header)
	w.shell.desk_heading = header
	header.visible = KeyboardLayout.height == 0
	if not parent_title.is_empty():
		var navigation := HBoxContainer.new()
		navigation.add_theme_constant_override("separation", 8)
		header.add_child(navigation)
		var back: Button = w.button(parent_title, w.navigate.bind(-1), true, navigation)
		UiIcon.button(back, UiIcon.BACK, 18)
		back.name = "TeacherDeskBack"
		back.accessibility_name = "Bumalik sa " + parent_title
		back.alignment = HORIZONTAL_ALIGNMENT_LEFT
		back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		back.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		w._style_teacher_home_utility(back)
		if roster:
			bar.reparent(navigation, false)
		elif w.route == "account_history":
			var refresh: Button = w.button("I-refresh", w.native_accounts.history, true, navigation)
			UiIcon.button(refresh, UiIcon.RETRY, 18)
			refresh.name = "TeacherAccountHistoryRefresh"
			refresh.accessibility_name = "I-refresh ang mga account request"
			w._style_teacher_home_utility(refresh)
	header.add_child(w.shell.home_text(title, 34 if w.large_text else 31, Color("443354"), 600))
	if not context.is_empty():
		header.add_child(w.shell.home_text(context, 16 if w.large_text else 14, Color("625842")))
	if roster:
		var status: Label = w._teacher_read_status
		status.reparent(header, false)
		status.visible = bar.visible and not status.text.is_empty()
	w.body.reparent(content, false)
