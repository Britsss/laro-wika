extends RefCounted
## Presentation for the native teacher workspace.
const TITLES := {"home":"", "classes":"Mga klase ko", "lessons":"Mga aralin", "reports":"Mga ulat ng klase", "profile":"Profile", "workspace_settings":"Profile"}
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
		title = str(w.activity_ui.activity.get("title", title))
	if w.route == "home":
		home(w, paper, bar)
		return
	if w.route in ["classes", "class_create"]:
		classes(w, paper, bar, title)
		return
	if w.route in w.teacher_ui.DETAIL_ROUTES:
		class_detail(w, paper, bar, title)
		return
	var aralin_task: bool = w.route in w.teacher_ui.ARALIN_TASK_ROUTES or (w.activity_ui.preview and w.route.begins_with("activity_"))
	if aralin_task or w.route in ["lessons", "teacher_lesson", "reports", "report_detail"]:
		compact_page(w, paper, bar, title, aralin_task)
		return
	if w.route in ["profile", "workspace_settings", "teacher_guide"]:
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
	var heading := HBoxContainer.new()
	heading.name = "DeskHeading"
	heading.add_theme_constant_override("separation", 8)
	paper.add_child(heading)
	paper.move_child(heading, 0)
	w.shell.desk_heading = heading
	heading.visible = KeyboardLayout.height == 0
	var icon: TextureRect = w.shell.home_art("workspace/teacher-nav-profile-v1.webp", Vector2(25, 28))
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(icon)
	var label: Label = w.shell.home_text(title, 24, Color("443354"), 600)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(label)
	if w.route == "teacher_guide":
		var back: Button = w.button("Bumalik", w.navigate.bind(-1), true, heading)
		UiIcon.button(back, UiIcon.BACK, 18)
		back.name = "TeacherDeskBack"
		back.size_flags_horizontal = Control.SIZE_SHRINK_END
		back.accessibility_name = "Bumalik sa Profile"
		w._style_teacher_home_utility(back)

static func compact_page(w, paper: VBoxContainer, bar: HBoxContainer, task_title: String, aralin_task: bool) -> void:
	var reporting: bool = w.route in ["reports", "report_detail"]
	var student_record: bool = w.route == "report_detail"
	var detail: bool = aralin_task or w.route == "teacher_lesson" or (reporting and (student_record or w._report_is_activity()))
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
	var icon: TextureRect = w.shell.home_art("workspace/teacher-nav-%s-v1.webp" % ("reports" if reporting else "lessons"), Vector2(25, 28))
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(icon)
	var heading_text := ("Ulat" if detail else "Mga ulat ng klase") if reporting else ("Aralin" if detail else "Mga aralin")
	var heading: Label = w.shell.home_text(heading_text, 16 if detail else 24, Color("443354"), 600)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(heading)
	if detail:
		var back: Button = w.button("Bumalik", w.navigate.bind(-1), true, top)
		UiIcon.button(back, UiIcon.BACK, 18)
		back.name = "TeacherDeskBack"
		back.accessibility_name = ("Bumalik sa ulat ng aralin o laro" if student_record else "Bumalik sa mga ulat ng klase") if reporting else "Bumalik sa nakaraang pahina"
		w._style_teacher_home_utility(back)
		if reporting:
			preload("res://scripts/TeacherControl.gd").raised(back, false, true)
		var title := task_title if aralin_task else str(w.editor.get("content", {}).get("title", "Detalye ng aralin"))
		if w.route == "games":
			title = "Mga laro"
		elif w.route == "editor" and w.editor.get("content", {}).get("kind") == "game":
			title = "Ihanda ang laro"
		if reporting:
			title = w._report_activity_title()
			if student_record:
				var student: Dictionary = w.report.get("selected_student", {})
				var student_name: String = w._report_student_name(student)
				header.add_child(w.shell.home_text(student_name if not student_name.is_empty() else "Tala ng mag-aaral", 28, Color("443354"), 600))
		header.add_child(w.shell.home_text(title, 15 if student_record else (24 if reporting else 28), Color("443354"), 500 if student_record else 600))
	elif not reporting:
		var create := w.body.get_node_or_null("TeacherCreateLesson") as Button
		if create and DisplayServer.window_get_size().x >= 375:
			create.reparent(top, false)
	var context := HFlowContainer.new()
	context.add_theme_constant_override("h_separation", 8)
	context.add_theme_constant_override("v_separation", 4)
	header.add_child(context)
	var show_class: bool = not aralin_task or w.route in ["games", "editor", "activity_editor"]
	if show_class and not w.selected_class.is_empty():
		var class_name_text := str(w.selected_class.name)
		if reporting and not w.selected_class.get("active", true):
			class_name_text += " · Naka-archive"
		var class_name_label: Label = w.shell.home_text(class_name_text, 15, Color("625842"), 500)
		class_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		class_name_label.custom_minimum_size.x = 120
		class_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		context.add_child(class_name_label)
		if not student_record and (not aralin_task or w.route == "games"):
			var change: Button = w.button("Palitan", w.choose_class, true, context)
			UiIcon.button(change, UiIcon.EXPANDED, 16, true)
			change.name = "TeacherClassSelector"
			change.accessibility_name = "Palitan ang klase"
			w._style_teacher_home_utility(change)
	bar.reparent(context, false)
	var status: Label = w._teacher_read_status
	status.reparent(header, false)
	status.visible = bar.visible and not status.text.is_empty()
	w.shell.desk_heading = header
	header.visible = KeyboardLayout.height == 0
	w.body.reparent(page, false)

static func classroom(w, paper: VBoxContainer, compact: bool, class_list := false) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "TeacherHomePage"
	page.add_theme_constant_override("separation", -18)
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
		var inset := 20.0
		var logo_top := 29.0
		var bird_width := 101.0
		var bird_top := 14.0
		var bird_bottom_inset := 22.0
		var banner_height := 168.0
		logo.size = Vector2(164, 95)
		if artwork.size.x >= 690:
			inset = 36.0
			logo_top = 39.0
			logo.size = Vector2(188, 105)
			bird_width = 119.0
			banner_height = 193.0
		elif w.shell.size.y < 550:
			logo_top = 4.0
			logo.size = Vector2(105, 51)
			bird_width = 62.0
			bird_top = 2.0
			bird_bottom_inset = 17.0
			banner_height = 72.0
		elif artwork.size.x <= 340:
			logo_top = 14.0
			logo.size = Vector2(127, 69)
			bird_width = 79.0
			bird_top = 8.0
			banner_height = 108.0
		if compact:
			inset = 18.0
			logo_top = 13.0
			bird_top = 6.0
			bird_bottom_inset = 19.0
			banner_height = 106.0
			bird_width = 72.0
			logo.size = Vector2(123, 64)
			if w.shell.size.y < 550:
				logo_top = 5.0
				bird_width = 54.0
				bird_top = 3.0
				banner_height = 76.0
				logo.size = Vector2(96, 47)
		artwork.custom_minimum_size.y = banner_height
		logo.position = Vector2(inset, logo_top)
		addie.offset_right = -inset
		addie.offset_top = bird_top
		addie.offset_left = -inset - bird_width
		addie.offset_bottom = banner_height - bird_bottom_inset
	artwork.resized.connect(layout_art)
	w.shell.resized.connect(layout_art)
	artwork.tree_exiting.connect(func(): w.shell.resized.disconnect(layout_art), CONNECT_ONE_SHOT)
	layout_art.call()

	var sheet := PanelContainer.new()
	sheet.mouse_filter = Control.MOUSE_FILTER_PASS
	var face := StyleBoxFlat.new()
	face.bg_color = Color("fff9eb")
	face.corner_radius_top_left = 28
	face.corner_radius_top_right = 28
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
	if compact or class_list:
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
	var creating: bool = w.route == "class_create"
	var content := classroom(w, paper, creating, not creating)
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
	if creating:
		var back: Button = w.button("Bumalik", func(): w.navigate(-1), true, heading)
		UiIcon.button(back, UiIcon.BACK, 18)
		back.name = "TeacherDeskBack"
		back.accessibility_name = "Bumalik sa mga klase"
		back.size_flags_horizontal = Control.SIZE_SHRINK_END
		w._style_teacher_home_utility(back)
		bar.hide()
	else:
		var status: Label = w._teacher_read_status
		status.reparent(content, false)
		status.visible = bar.visible and not status.text.is_empty()
		bar.reparent(heading, false)
	w.body.reparent(content, false)

static func home(w, paper: VBoxContainer, bar: HBoxContainer) -> void:
	var content := classroom(w, paper, false)
	w.shell.set_teacher_scroll_sheet(content.get_parent())

	var greeting := HBoxContainer.new()
	greeting.add_theme_constant_override("separation", 12)
	content.add_child(greeting)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	greeting.add_child(words)
	words.add_child(w.shell.home_text("Magandang araw", 15, Color("6b6049"), 500))
	var name := str(Backend.profile.get("display_name", "")).strip_edges()
	if name.is_empty():
		name = str(Backend.profile.get("first_name", "Guro"))
	words.add_child(w.shell.home_text(name if not name.is_empty() else "Guro", 29, Color("443354"), 600))

	if not w.error_message.is_empty() and w.data.is_empty():
		bar.hide()
	var status: Label = w._teacher_read_status
	status.reparent(content, false)
	status.visible = bar.visible and not status.text.is_empty()
	bar.reparent(greeting, false)
	w.body.reparent(content, false)

static func class_detail(w, paper: VBoxContainer, bar: HBoxContainer, title: String) -> void:
	var overview: bool = w.route == "class_hub"
	var content := classroom(w, paper, true) if overview else VBoxContainer.new()
	if not overview:
		content.name = "TeacherHomePage"
		content.add_theme_constant_override("separation", 12)
		paper.add_child(content)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	content.add_child(header)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	header.add_child(top)
	top.add_child(w.shell.home_art("workspace/teacher-nav-classes-v1.webp", Vector2(25, 30)))
	var section: Label = w.shell.home_text("Klase", 14, Color("365d3b"), 500)
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(section)
	var back: Button = w.button("Bumalik", w.navigate.bind(-1), true, top)
	UiIcon.button(back, UiIcon.BACK, 18)
	back.name = "TeacherDeskBack"
	back.accessibility_name = "Bumalik sa nakaraang pahina"
	w._style_teacher_home_utility(back)
	header.add_child(w.shell.home_text(str(w.selected_class.get("name", title)) if overview else title, 28, Color("443354"), 600))
	var context := HFlowContainer.new()
	context.add_theme_constant_override("h_separation", 8)
	header.add_child(context)
	if not overview and not w.selected_class.is_empty() and not w.edit_fields.has("rename_class"):
		var name_label: Label = w.shell.home_text(str(w.selected_class.name), 14, Color("625842"))
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.custom_minimum_size.x = 120
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		context.add_child(name_label)
	if not w.selected_class.is_empty() and w.route not in ["account_review", "account_pending", "account_credentials"]:
		var change: Button = w.button("Palitan", w.choose_class, true, context)
		UiIcon.button(change, UiIcon.EXPANDED, 16, true)
		change.name = "TeacherClassSelector"
		change.accessibility_name = "Palitan ang klase"
		w._style_teacher_home_utility(change)
	bar.reparent(context, false)
	context.visible = context.get_child_count() > 1 or bar.visible
	var status: Label = w._teacher_read_status
	status.reparent(content, false)
	status.visible = bar.visible and not status.text.is_empty()
	if overview:
		var artwork: Control = w.shell.desk_heading
		header.visible = artwork.visible
		artwork.visibility_changed.connect(func(): header.visible = artwork.visible)
	else:
		w.shell.desk_heading = header
		header.visible = KeyboardLayout.height == 0
	w.body.reparent(content, false)
