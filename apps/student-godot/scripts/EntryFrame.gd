extends VBoxContainer
## Shared illustrated entry surface; only the paper pane scrolls.
var content: VBoxContainer
var scroll: ScrollContainer
var illustrated_header: Control
var compact_header: Control
var title_label: Label
var _typing_details: Array[Node] = []
var _compact_form := false
var _teacher_paper: StyleBoxFlat
var _student_form_margin: MarginContainer

const STUDENT_TOP_PADDING := 36

func build(teacher: bool, landing: bool, back_action: Callable, student_help := false, student_exit := false, restoring := false) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_constant_override("separation", 0)
	if landing:
		_build_landing(restoring)
		return
	if not teacher:
		_build_student(back_action, student_help, student_exit)
		return
	_build_teacher(back_action)

func _build_teacher(back_action: Callable) -> void:
	add_theme_constant_override("separation", -9)
	var header := Control.new()
	illustrated_header = header
	header.name = "TeacherHeader"
	header.custom_minimum_size.y = 220
	add_child(header)
	var backdrop := _art(header, "teacher-classroom-v1.webp", Rect2())
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var logo := TextureRect.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = preload("res://assets/logo.png")
	atlas.region = Rect2(14,267,1231,632)
	logo.texture = atlas
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(logo)
	var art := _art(header, "addie-teacher-v1.webp", Rect2())
	var back := Button.new()
	back.set_meta("wrap_text", false)
	back.set_script(preload("res://scripts/TeacherControl.gd"))
	back.set_meta("teacher_motion", "back")
	back.set_meta("audio_cue", "ui-back")
	back.name = "TeacherBack"
	back.add_theme_font_override("font", preload("res://scripts/Typography.gd").font("label", 2.0))
	back.text = "Mga papel"
	back.icon = preload("res://assets/entry/back-arrow-green-v1.webp")
	back.expand_icon = true
	back.add_theme_constant_override("icon_max_width", 24)
	back.add_theme_constant_override("h_separation", 7)
	back.add_theme_font_size_override("font_size", 14)
	preload("res://scripts/TeacherControl.gd").raised(back, false, true)
	back.custom_minimum_size = Vector2(0,44)
	back.add_to_group("entry_targets")
	back.pressed.connect(back_action)
	header.add_child(back)
	var layout := func():
		var width := minf(414, header.size.x)
		var left := (header.size.x - width) / 2
		var narrow := width <= 390
		var inset := 18.0 if narrow else 24.0
		var bird_width := 108.0 if narrow else 124.0
		back.position = Vector2(left + 14,14)
		back.size = Vector2(122,44)
		var brand_width := minf(178, width - inset * 2 - bird_width - (12 if narrow else 18))
		logo.position = Vector2(left + inset, 87)
		logo.size = Vector2(brand_width, 110)
		art.position = Vector2(left + width - inset - bird_width, 48 if narrow else 40)
		art.size = Vector2(bird_width, 162 if narrow else 172)
	header.resized.connect(layout)
	layout.call()
	scroll = ScrollContainer.new()
	scroll.name = "PageScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	KeyboardLayout.register_pane(scroll)
	var paper := StyleBoxFlat.new()
	_teacher_paper = paper
	paper.bg_color = Color("fff9eb")
	paper.corner_radius_top_left = 27
	paper.corner_radius_top_right = 27
	backdrop.offset_bottom = paper.corner_radius_top_left + get_theme_constant("separation")
	_add_scroll_paper(paper, false)
	var margin := MarginContainer.new()
	margin.name = "TeacherMargin"
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_top", 0)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 0)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(content)
	resized.connect(func():
		var inset := 18 if size.x <= 390 else 24
		var gutter := roundi(maxf(0, (size.x - 414) / 2)) + inset
		margin.add_theme_constant_override("margin_left", gutter)
		margin.add_theme_constant_override("margin_right", gutter))

func _add_scroll_paper(paper: StyleBoxFlat, student: bool) -> void:
	paper.set_content_margin_all(0)
	paper.content_margin_top = paper.corner_radius_top_right
	var form := PanelContainer.new()
	form.name = "StudentHelpPaper" if student else "TeacherPaper"
	form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	form.add_theme_stylebox_override("panel", paper)
	add_child(form)
	scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	form.add_child(scroll)
	if not student:
		var width := 7
		var radius := 4
		var rail := StyleBoxFlat.new()
		rail.bg_color = Color("edf0dd")
		rail.set_corner_radius_all(radius)
		var thumb := StyleBoxFlat.new()
		thumb.bg_color = Color("9caa79")
		thumb.set_corner_radius_all(radius)
		scroll.get_v_scroll_bar().add_theme_stylebox_override("scroll", rail)
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			scroll.get_v_scroll_bar().add_theme_stylebox_override(state, thumb)
		scroll.get_v_scroll_bar().custom_minimum_size.x = width

func _build_student(back_action: Callable, student_help: bool, student_exit: bool) -> void:
	add_theme_constant_override("separation", -16)
	var header := Control.new()
	illustrated_header = header
	header.custom_minimum_size.y = 383
	add_child(header)
	var backdrop := _art(header, "school-courtyard-v1.webp", Rect2())
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var cast := _art(header, "welcome-group-v1.webp", Rect2())
	var logo := TextureRect.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = preload("res://assets/logo.png")
	atlas.region = Rect2(14,267,1231,632)
	logo.texture = atlas
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(logo)
	var back := Button.new()
	back.set_meta("wrap_text", false)
	back.set_meta("audio_cue", "ui-back")
	back.name = "StudentBack"
	back.add_theme_font_override("font", preload("res://scripts/Typography.gd").font("label"))
	back.text = "Lumabas" if student_exit else "Bumalik"
	back.icon = preload("res://assets/entry/back-arrow-v1.webp")
	back.expand_icon = true
	back.add_theme_constant_override("icon_max_width", 45)
	back.add_theme_font_size_override("font_size", 24)
	preload("res://scripts/StudentEntryButton.gd").style(back, false, true, false, student_exit)
	back.custom_minimum_size = Vector2(0, 77)
	back.add_to_group("entry_targets")
	back.pressed.connect(back_action)
	header.add_child(back)
	var layout := func():
		var width := minf(720, header.size.x)
		var left := (header.size.x - width) / 2
		back.position = Vector2(left + 24, 24)
		back.size = Vector2(202, 77)
		logo.position = Vector2(left + width - 196, 24)
		logo.size = Vector2(172, 89)
		cast.position = Vector2((header.size.x - 445) / 2, 122)
		cast.size = Vector2(445, 244)
	header.resized.connect(layout)
	layout.call()
	scroll = ScrollContainer.new()
	# Entry uses the 720-unit artwork canvas.
	Presentation.style_student_scrollbar(scroll.get_v_scroll_bar(), 12)
	scroll.name = "PageScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	KeyboardLayout.register_pane(scroll)
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("fff9eb")
	paper.corner_radius_top_left = 47
	paper.corner_radius_top_right = 47
	backdrop.offset_bottom = paper.corner_radius_top_left + get_theme_constant("separation")
	if student_help:
		_add_scroll_paper(paper, true)
	else:
		scroll.add_theme_stylebox_override("panel", paper)
		add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_bottom", 42)
	margin.add_theme_constant_override("margin_top", 0 if student_help else STUDENT_TOP_PADDING)
	if not student_help:
		_student_form_margin = margin
	var fit_gutters := func():
		if not is_inside_tree():
			return
		var width := get_viewport_rect().size.x
		var bar := scroll.get_v_scroll_bar()
		if bar.visible:
			width -= bar.size.x
		var gutter := maxi(42, floori((width - 636) / 2))
		margin.add_theme_constant_override("margin_left", gutter)
		margin.add_theme_constant_override("margin_right", gutter)
	get_viewport().size_changed.connect(fit_gutters)
	scroll.get_v_scroll_bar().visibility_changed.connect(fit_gutters)
	fit_gutters.call()
	scroll.add_child(margin)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 0)
	margin.add_child(content)

func hide_while_typing(details: Array[Node]) -> void:
	_typing_details.append_array(details)
	for detail in details:
		detail.visible = KeyboardLayout.height == 0

func configure_keyboard_header(title: String, back: Callable, teacher: bool, compact_form := false) -> void:
	if not illustrated_header:
		return
	_compact_form = compact_form
	var back_button := find_child("TeacherBack" if teacher else "StudentBack", true, false) as Button
	compact_header = KeyboardLayout.compact_header(illustrated_header, compact_header, title, back, back_button.text, teacher)
	compact_header.match_form_scale = compact_form

func layout_keyboard(teacher: bool) -> void:
	KeyboardLayout.set_compact(illustrated_header, compact_header)
	if compact_header:
		var editing := KeyboardLayout.height > 0
		add_theme_constant_override("separation", 0 if editing else (-9 if teacher else -16))
		scroll.follow_focus = not editing
		if is_instance_valid(title_label):
			title_label.visible = not editing
		if _compact_form:
			if _teacher_paper:
				var top_margin := 12.0 if editing else float(_teacher_paper.corner_radius_top_right)
				if _teacher_paper.content_margin_top != top_margin:
					_teacher_paper.content_margin_top = top_margin
			elif _student_form_margin:
				_student_form_margin.add_theme_constant_override("margin_top", 20 if editing else STUDENT_TOP_PADDING)
			for detail in _typing_details:
				detail.visible = not editing

func _build_landing(restoring: bool) -> void:
	# The complete welcome page scrolls on short displays, including the artwork.
	scroll = ScrollContainer.new()
	scroll.name = "PageScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(scroll)
	var center := HBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	page.add_theme_constant_override("separation", -24)
	center.add_child(page)
	var hero := Control.new()
	page.add_child(hero)
	var backdrop := _art(hero, "school-courtyard-v1.webp", Rect2())
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var foreground := Control.new()
	foreground.clip_contents = true
	foreground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.add_child(foreground)
	foreground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Keep the entrance offset independent of the artwork's responsive positions.
	var artwork := Control.new()
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foreground.add_child(artwork)
	artwork.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var logo := TextureRect.new()
	logo.name = "WelcomeLogo"
	var atlas := AtlasTexture.new()
	atlas.atlas = preload("res://assets/logo.png")
	atlas.region = Rect2(14,267,1231,632)
	logo.texture = atlas
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.z_index = 1
	artwork.add_child(logo)
	Motion.effect(logo, "logo")
	var cast := _art(artwork, "welcome-group-v1.webp", Rect2())
	cast.name = "WelcomeCast"
	Motion.deferred_reveal.call_deferred(artwork.get_instance_id(), Motion.ENTRANCE, 8.0)
	if not restoring:
		Motion.effect(foreground, "leaves")
	var paper := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("fff8e7")
	style.border_color = Color("fffdf3")
	style.border_width_top = 5
	style.corner_radius_top_left = 66
	style.corner_radius_top_right = 66
	backdrop.offset_bottom = style.corner_radius_top_left + page.get_theme_constant("separation")
	style.content_margin_left = 36
	style.content_margin_right = 36
	style.content_margin_top = 36
	style.content_margin_bottom = 38
	paper.add_theme_stylebox_override("panel", style)
	page.add_child(paper)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 0)
	paper.add_child(content)
	var layout := func():
		var width := minf(720, size.x)
		page.custom_minimum_size.x = width
		var height := clampf(size.y - 560, 680, 760)
		if restoring:
			height = minf(height, size.y * 0.62)
		hero.custom_minimum_size.y = height
		var art_scale := minf(width / 720.0, height / 760.0)
		logo.position = Vector2((width - 400 * art_scale) / 2, 40 * art_scale)
		logo.size = Vector2(400, 205) * art_scale
		# Leave room for the paper overlap below every character's feet.
		cast.position = Vector2((width - 620 * art_scale) / 2, height - 507 * art_scale)
		cast.size = Vector2(620, 465) * art_scale
	resized.connect(layout)
	layout.call()

func _art(parent: Node, file: String, rect: Rect2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = load("res://assets/entry/" + file)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.position = rect.position
	image.size = rect.size
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image

