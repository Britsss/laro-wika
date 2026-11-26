extends RefCounted
## Presentation for the native teacher workspace.
const TITLES := {"home":"", "classes":"Mga klase ko", "lessons":"Mga aralin", "reports":"Mga ulat ng klase", "profile":"Profile"}
const ICONS := {"classes":"classes","lessons":"lessons","reports":"reports","profile":"profile"}

static func apply(w) -> void:
	var bar: HBoxContainer = w._teacher_toolbar
	var paper := bar.get_parent()
	var previous := paper.get_node_or_null("DeskHeading")
	if previous:
		paper.remove_child(previous)
		previous.queue_free()
	var landing: bool = w.route in TITLES and (w.route != "reports" or w.report.is_empty())
	w.shell.header.hide()
	var loaded_report: bool = w.route == "reports" and not w.report.is_empty()
	var section_icon: String = ["home","classes","lessons","reports","profile"][w.tab]
	var title: String = TITLES.get(w.route, "")
	if not landing:
		title = w.shell.header.find_child("WorkspaceHeading", true, false).text
	if loaded_report:
		title = str(w.report.lesson.content.title)
	elif w.route == "activity_editor":
		title = str(w.activity_editor.NAMES.get(w.activity_editor.activity.get("mode", ""), title))
	elif w.activity_ui.preview and w.route.begins_with("activity_"):
		title = str(w.activity_ui.activity.get("title", title))
	var heading := PanelContainer.new()
	heading.name = "DeskHeading"
	var home: bool = w.route == "home"
	heading.add_theme_stylebox_override("panel",w.shell.home_box(Color("254d3b"),Color("315940"),16,0,0))
	heading.clip_contents = true
	paper.add_child(heading)
	paper.move_child(heading,0)
	if home:
		var room: TextureRect = w.shell.home_art("entry/teacher-classroom-v1.webp",Vector2.ZERO)
		room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		heading.add_child(room)
		var veil := ColorRect.new()
		veil.color = Color("173e30d6")
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heading.add_child(veil)
	var inset := MarginContainer.new()
	for edge in ["top","bottom","left","right"]:
		inset.add_theme_constant_override("margin_"+edge,14)
	heading.add_child(inset)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",12)
	inset.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	if not home:
		line.add_child(w.shell.home_art("workspace/teacher-nav-%s-v1.webp" % ICONS.get(w.route, section_icon),Vector2(36,40)))
	line.add_child(words)
	if home:
		var logo: TextureRect = w.shell.home_art("logo.png", Vector2(84,42))
		var crop := AtlasTexture.new()
		crop.atlas = logo.texture
		crop.region = Rect2(14,267,1231,632)
		logo.texture = crop
		logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		words.add_child(logo)
		words.add_child(w.shell.home_text("Magandang araw",15,Color("f3dfaa")))
		title = str(Backend.profile.get("display_name",Backend.profile.get("first_name","Guro")))
		line.add_child(w.shell.home_art("entry/addie-teacher-v1.webp",Vector2(64,80)))
	if not landing:
		var parent_name: String = ["Home", "Klase", "Aralin", "Ulat", "Profile"][w.tab]
		if loaded_report or w.route == "report_detail":
			parent_name = "Ulat"
		words.add_child(w.shell.home_text(parent_name,14,Color("f3dfaa")))
	words.add_child(w.shell.home_text(title,26 if landing else 22,Color.WHITE,600))
	if not landing:
		var back: Button = w.button("Bumalik", func(): w.navigate(-1), true, line)
		back.size_flags_horizontal = Control.SIZE_SHRINK_END
		back.name = "TeacherDeskBack"
		back.set_meta("wrap_text", false)
		back.autowrap_mode = TextServer.AUTOWRAP_OFF
		back.custom_minimum_size = Vector2(92,44)
		back.accessibility_name = "Bumalik sa nakaraang pahina"

	w._teacher_refresh_button.custom_minimum_size = Vector2(96,44)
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
	if not landing or w.body.has_node("WorkspaceLoading"):
		return
	match w.route:
		"classes":
			for control in w.body.get_children():
				if control is Button and control.text == "Gumawa ng klase":
					w.body.move_child(control,1)
			if w.classes.is_empty():
				var empty = w.body.get_node_or_null("TeacherEmptyFilter")
				if empty: empty.text = "Wala ka pang klase. Gumawa ng klase upang makapagsimula."
		"home":
			var code_label: Label
			for control in w.body.get_children():
				if control is Label and control.text.begins_with("Code ng klase"): code_label = control
				if control is Button and control.text == "Kopyahin ang code" and code_label:
					var group: BoxContainer = HBoxContainer.new() if DisplayServer.window_get_size().x >= 450 else VBoxContainer.new()
					w.body.add_child(group)
					w.body.move_child(group,code_label.get_index())
					group.add_theme_constant_override("separation",8)
					code_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					control.custom_minimum_size.x = 156
					code_label.reparent(group,false)
					control.reparent(group,false)
					break
		"lessons":
			var search = w.body.get_node_or_null("TeacherSearch")
			if search:
				var filters = w.body.find_child("Filter_all",true,false)
				if filters:
					w.body.move_child(filters.get_parent(),search.get_index()+1)
		"reports":
			if not w.data.get("lessons",[]).is_empty():
				var prompt: Label = w.shell.home_text("Pumili ng aralin",19,Color("2c4f36"),600)
				w.body.add_child(prompt)
				for control in w.body.get_children():
					if control is Button and control.text == str(w.data.lessons[0].content.title):
						w.body.move_child(prompt,control.get_index())
						break
		"profile":
			for control in w.body.get_children():
				if control is CheckButton:
					w.body.move_child(control,-2)
					break
