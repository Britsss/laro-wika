extends VBoxContainer
## Native signed-in shell. Header and tabs stay stationary; paper scrolls.
var content: VBoxContainer
var scroll: ScrollContainer
var header: Control
var tabs: HBoxContainer
var safe_margin: MarginContainer
var home_mode := false
var teacher_home := false
var teacher_task := false
var student_remake := false
var proportional_student := OS.has_feature("android")
var student_task := false
var student_content_margin: MarginContainer
var student_header_rail: Control
var student_nav_style: StyleBoxFlat
static var home_textures: Dictionary = {}
var teacher_focused := false
var teacher_paper_margin: MarginContainer
var teacher_classroom_page := ""
var teacher_frame_face: StyleBoxFlat
var teacher_home_scrollbar: VScrollBar
var teacher_scroll_sheet: Control
var _teacher_field_touch_motion := Vector2.ZERO
var _teacher_field_swiping := false
var compact_header: Control
var desk_heading: Control
var keyboard_nav_allowed := true
var full_screen_student := false

func build(teacher: bool, title: String, subtitle: String, tab: int, focused: bool, navigate: Callable, student_home := false, teacher_home_mode := false, remake := false, compact_student := false) -> void:
	teacher_home = teacher
	teacher_task = teacher and not teacher_home_mode
	student_remake = remake and not teacher
	student_task = student_remake and not student_home
	if student_remake:
		home_mode = true
		layout_home()
		_build_student(title, subtitle, tab, focused, navigate, compact_student)
		return
	teacher_focused = focused
	home_mode = student_home or teacher
	if home_mode:
		_build_home(title, subtitle, navigate, tab, focused)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_constant_override("separation", 0)
	var color := Color("39734b") if teacher else Color("6741a5")
	header = Control.new()
	header.custom_minimum_size.y = 230 if focused else 292
	add_child(header)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/entry/teacher-classroom-v1.webp" if teacher else "res://assets/entry/school-courtyard-v1.webp")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(bg)
	var fade := TextureRect.new()
	var fade_texture := GradientTexture2D.new()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1,0.98,0.93,0.08),Color("fff9eb")])
	fade_texture.gradient = gradient
	fade_texture.fill_from = Vector2(0,0)
	fade_texture.fill_to = Vector2(0,1)
	fade.texture = fade_texture
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(fade)
	var logo := TextureRect.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = preload("res://assets/logo.png")
	atlas.region = Rect2(14,267,1231,632)
	logo.texture = atlas
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.position = Vector2(30,8)
	logo.size = Vector2(225,112)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(logo)
	var profile := Button.new()
	profile.set_meta("wrap_text", false)
	profile.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	profile.text = "Bumalik" if focused else ("Profile" if teacher else "Ako")
	profile.set_meta("audio_cue", "ui-back" if focused else "ui-tap")
	profile.add_to_group("workspace_targets")
	profile.icon = load("res://assets/workspace/teacher-nav-profile-v1.webp" if teacher else "res://assets/workspace/nav-profile-v1.webp")
	profile.expand_icon = true
	profile.add_theme_constant_override("icon_max_width", 38)
	profile.add_theme_font_size_override("font_size", 24)
	var profile_style := StyleBoxFlat.new()
	profile_style.bg_color = Color("fffaf0")
	profile_style.set_corner_radius_all(24)
	profile_style.content_margin_left = 16
	profile_style.content_margin_right = 16
	profile.add_theme_stylebox_override("normal", profile_style)
	profile.add_theme_stylebox_override("hover", profile_style)
	profile.add_theme_color_override("font_color", color)
	profile.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	profile.offset_left = -200
	profile.offset_right = -30
	profile.offset_top = 18
	profile.offset_bottom = 108
	profile.pressed.connect(func(): navigate.call(-1 if focused else 4))
	header.add_child(profile)
	var words := VBoxContainer.new()
	words.position = Vector2(34,128 if not focused else 120)
	words.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	words.offset_left = 34
	words.offset_right = -170 if not focused else -34
	words.offset_top = 130 if not focused else 122
	words.add_theme_constant_override("separation", 8)
	header.add_child(words)
	var heading := Label.new()
	heading.text = title
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_font_size_override("font_size", 36 if focused else 40)
	heading.add_theme_color_override("font_color", Color("3f3547"))
	var heading_font := FontVariation.new()
	heading_font.base_font = preload("res://assets/Fredoka.ttf")
	heading_font.variation_opentype = {"wght":600}
	heading_font.variation_embolden = 1.2
	heading.add_theme_font_override("font", heading_font)
	words.add_child(heading)
	var description := Label.new()
	description.text = subtitle
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 23)
	description.add_theme_color_override("font_color", color)
	words.add_child(description)
	words.resized.connect(func(): header.custom_minimum_size.y = maxf(230 if focused else 292, words.position.y + words.size.y + 16))
	if not focused:
		var mascot := TextureRect.new()
		mascot.texture = load("res://assets/entry/addie-teacher-v1.webp" if teacher else "res://assets/workspace/addie.png")
		mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mascot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		mascot.offset_left = -164
		mascot.offset_right = -25
		mascot.offset_top = 115
		mascot.offset_bottom = 288
		mascot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(mascot)
	# Let long greetings grow without overlapping the scroll pane.
	words.resized.connect(func(): header.custom_minimum_size.y = maxf(230 if focused else 292, words.position.y + words.size.y + 24))
	scroll = ScrollContainer.new()
	Presentation.style_student_scrollbar(scroll.get_v_scroll_bar())
	KeyboardLayout.register_pane(scroll)
	scroll.name = "WorkspaceScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var margin := MarginContainer.new()
	for edge in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 30)
	center.add_child(margin)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 22)
	margin.add_child(content)
	# Reserve scrollbar width. Derive width from the viewport, never this
	# container's minimum width (which would create a growing layout cycle).
	resized.connect(func(): content.custom_minimum_size.x = minf(750, maxf(200, get_viewport_rect().size.x - 78)))
	content.custom_minimum_size.x = minf(750, maxf(200, get_viewport_rect().size.x - 78))
	if focused:
		return
	tabs = HBoxContainer.new()
	tabs.name = "BottomNavigation"
	tabs.custom_minimum_size.y = 140
	tabs.add_theme_constant_override("separation", 0)
	add_child(tabs)
	var labels := ["Home", "Klase", "Aralin", "Ulat", "Profile"] if teacher else ["Home", "Aralin", "Laro", "Progreso", "Ako"]
	var icons := ["home", "classes", "lessons", "reports", "profile"] if teacher else ["home", "lessons", "games", "progress", "profile"]
	for i in range(5):
		var button := Button.new()
		button.name = "Tab" + str(i)
		button.accessibility_name = labels[i]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 140
		var style := StyleBoxFlat.new()
		style.bg_color = Color("eaf2db") if teacher else Color("eee0f8")
		style.set_corner_radius_all(22)
		button.add_theme_stylebox_override("normal", style if tab == i else StyleBoxEmpty.new())
		var column := VBoxContainer.new()
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.offset_top = 12
		column.offset_bottom = -12
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(column)
		var icon := TextureRect.new()
		icon.texture = load("res://assets/workspace/" + ("teacher-" if teacher else "") + "nav-" + icons[i] + "-v1.webp")
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size.y = 58
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(icon)
		var label := Label.new()
		label.text = labels[i]
		label.add_theme_font_override("font", preload("res://scripts/Typography.gd").font("label"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_color_override("font_color", color)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(label)
		button.pressed.connect(func(): navigate.call(i))
		tabs.add_child(button)

# Home is authored in proposal units. Teacher Home scales with the app canvas;
# student Home retains its original physical-pixel layout.
func home_box(fill: Color, border: Color, radius := 16, depth := 2, padding := 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.shadow_color = border
	box.shadow_size = 1 if depth > 0 else 0
	box.shadow_offset = Vector2(0, depth)
	box.set_content_margin_all(padding)
	return box

func home_text(value: String, font_size: int, color := Color("493553"), weight := 450) -> Label:
	var words := Label.new()
	if font_size <= 14:
		words.set_meta("text_role", "metadata")
	words.text = value
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_theme_font_size_override("font_size", font_size)
	words.add_theme_color_override("font_color", color)
	var font := FontVariation.new()
	font.base_font = preload("res://scripts/Typography.gd").base(theme.default_font)
	font.variation_opentype = {"wght": weight}
	font.variation_embolden = 0.5 if weight < 550 else 1.0
	words.add_theme_font_override("font", font)
	return words

func home_art(asset: String, dimensions: Vector2) -> TextureRect:
	var art := TextureRect.new()
	art.texture = home_texture(asset)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = dimensions
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art

func home_texture(asset: String) -> Texture2D:
	if not home_textures.has(asset):
		var original: Texture2D = load("res://assets/" + asset)
		var bitmap := original.get_image()
		bitmap.generate_mipmaps()
		home_textures[asset] = ImageTexture.create_from_image(bitmap)
	return home_textures[asset]

func home_button(value: String, action: Callable, primary := false) -> Button:
	var target := Button.new()
	if teacher_home:
		target.set_meta("teacher_workspace_press", true)
	# Let touch drags bubble to the paper pane; ordinary button presses are
	# still consumed by BaseButton and cancelled by scroll-begin notification.
	target.mouse_filter = Control.MOUSE_FILTER_PASS
	target.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	target.text = value
	target.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	target.custom_minimum_size.y = 52 if primary else 44
	target.add_to_group("workspace_targets")
	target.add_theme_font_size_override("font_size", Presentation.BODY_PX)
	var font := FontVariation.new()
	font.base_font = preload("res://scripts/Typography.gd").base(theme.default_font)
	font.variation_opentype = {"wght": 550 if primary else 500}
	font.variation_embolden = 0.65 if primary else 0.4
	target.add_theme_font_override("font", font)
	var color := Color("fffaf1") if primary else (Color("2d7049") if teacher_home else Color("654390"))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		target.add_theme_color_override(state, color)
	var normal := home_box((Color("2c6546") if teacher_home else Color("8659ba")) if primary else Color("fafbf3") if teacher_home else Color("fffaf4"), (Color("2c6546") if teacher_home else Color("65419a")) if primary else (Color("d2dfb8") if teacher_home else Color("d4bedf")), 12 if teacher_home else 16, (2 if primary else 0) if teacher_home else (5 if primary else 2), 12 if teacher_home else 10)
	if student_remake:
		normal = home_box(Color("6942a0") if primary else Color("fffdf6"), Color("6942a0") if primary else Color("d9ccb5"),13,3 if primary else 0,14)
	target.add_theme_stylebox_override("normal", normal)
	target.add_theme_stylebox_override("hover", normal)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = (Color("255d3d") if teacher_home else Color("7750ad")) if primary else (Color("edf3df") if teacher_home else Color("eee4fa"))
	pressed.shadow_offset.y = 1
	target.add_theme_stylebox_override("pressed", pressed)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = (Color("9ab39b") if teacher_home else Color("bba5d1")) if primary else Color("f4edf7")
	disabled.shadow_offset.y = 1
	target.add_theme_stylebox_override("disabled", disabled)
	target.add_theme_color_override("font_disabled_color", Color("fffaf1") if primary else Color("84738f"))
	target.add_theme_stylebox_override("focus", home_box(Color.TRANSPARENT, Color("c59130"), 16, 0, 0))
	GameAudio.tag_button(target)
	target.pressed.connect(action)
	target.focus_entered.connect(func(): call_deferred("_reveal_home_focus", target))
	return target

func _reveal_home_focus(target: Control) -> void:
	if not is_instance_valid(target) or not target.has_focus() or not is_instance_valid(scroll) or not scroll.is_ancestor_of(target):
		return
	if target.has_meta("student_tab_press") and not target.has_focus(true):
		return
	# Convert through both transforms to support either Home scaling policy.
	var rect := scroll.get_global_transform_with_canvas().affine_inverse() * target.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, target.size)
	if rect.end.y > scroll.size.y - 12:
		scroll.scroll_vertical += ceili(rect.end.y - scroll.size.y + 12)
	elif rect.position.y < 12:
		scroll.scroll_vertical += floori(rect.position.y - 12)

func _build_home(title: String, subtitle: String, navigate: Callable, selected_tab := 0, focused := false) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	theme = preload("res://assets/EntryTheme.tres").duplicate()
	theme.default_font = preload("res://scripts/Typography.gd").font("body", 2.0)
	theme.default_font_size = 14
	add_theme_constant_override("separation", 0)
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var outline := home_box(Color("fff9ec"), Color("f7e5bd"), 30, 0, 3)
	outline.set_border_width_all(3)
	if teacher_home:
		outline = home_box(Color("fbf8ed"), Color.TRANSPARENT, 0, 0, 0)
		outline.set_border_width_all(0)
		teacher_frame_face = outline
	frame.add_theme_stylebox_override("panel", outline)
	add_child(frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	frame.add_child(stack)
	header = Control.new()
	header.name = "HomeHeader"
	header.custom_minimum_size.y = (120 if teacher_task else 154) if teacher_home else 176
	header.clip_contents = true
	stack.add_child(header)
	var backdrop := home_art("entry/teacher-classroom-v1.webp" if teacher_home else "entry/school-courtyard-v1.webp", Vector2.ZERO)
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	header.add_child(backdrop)
	for horizontal in [true, false]:
		var fade := TextureRect.new()
		var texture := GradientTexture2D.new()
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color("fff9ecef"), Color("fff9ec10")]) if horizontal else PackedColorArray([Color("fff9ec00"), Color("fff9ec")])
		texture.gradient = gradient
		texture.fill_from = Vector2.ZERO
		texture.fill_to = Vector2(1,0) if horizontal else Vector2(0,1)
		fade.texture = texture
		fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(fade)
	var logo := home_art("logo.png", Vector2.ZERO)
	var crop := AtlasTexture.new()
	crop.atlas = logo.texture
	crop.region = Rect2(14,267,1231,632)
	logo.texture = crop
	logo.position = Vector2(18,14)
	logo.size = Vector2(104,54)
	header.add_child(logo)
	var account := home_button("Bumalik" if teacher_task and focused else ("Profile" if teacher_home else "Ako"), func(): navigate.call(-1 if teacher_task and teacher_focused else 4))
	account.set_meta("audio_cue", "ui-back" if teacher_task and focused else "ui-tap")
	account.name = "HomeAccount"
	account.set_meta("wrap_text", false)
	account.icon = load("res://assets/entry/back-arrow-green-v1.webp" if teacher_task and focused else ("res://assets/workspace/teacher-nav-profile-v1.webp" if teacher_home else "res://assets/workspace/nav-profile-v1.webp"))
	account.expand_icon = true
	account.add_theme_constant_override("icon_max_width", 26)
	account.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	account.offset_left = -142 if teacher_home else -98
	account.offset_right = -18
	account.offset_top = 16
	account.offset_bottom = 60
	header.add_child(account)
	var greeting := VBoxContainer.new()
	greeting.name = "HomeGreeting"
	var long_greeting := title.length() > 30
	greeting.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	greeting.offset_left = 18
	greeting.offset_right = -18 if long_greeting or teacher_task else -112
	greeting.offset_top = 74 if teacher_task else 78
	greeting.add_theme_constant_override("separation", 7)
	header.add_child(greeting)
	if teacher_home:
		var eyebrow := home_text("MAGANDANG ARAW", 13, Color("2d7049"))
		eyebrow.name = "TeacherEyebrow"
		eyebrow.visible = not teacher_task
		greeting.add_child(eyebrow)
	var heading := home_text(title, 25 if teacher_task else ((22 if title.length() > 60 else 24) if long_greeting else 30), Color("333e37") if teacher_home else Color("493553"), 500 if teacher_home else 600)
	heading.name = "WorkspaceHeading"
	greeting.add_child(heading)
	var subtitle_row := HBoxContainer.new()
	var invitation := home_text(subtitle, 13, Color("75607e"))
	invitation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle_row.add_child(invitation)
	if teacher_home or long_greeting and not teacher_task:
		subtitle_row.add_child(home_art("entry/addie-teacher-v1.webp" if teacher_home else "workspace/addie.png", Vector2(64,68)))
	subtitle_row.name = "WorkspaceSubtitle"
	subtitle_row.visible = not teacher_home or long_greeting and not teacher_task
	greeting.add_child(subtitle_row)
	greeting.resized.connect(func(): header.custom_minimum_size.y = maxf((120 if teacher_task else 154) if teacher_home else 176, greeting.position.y + greeting.size.y + 18))
	var mascot := home_art("entry/addie-teacher-v1.webp" if teacher_home else "workspace/addie.png", Vector2.ZERO)
	mascot.name = "MotionMascot"
	mascot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	mascot.offset_left = -99 if teacher_home else -117
	mascot.offset_right = -17
	mascot.offset_top = -86 if teacher_home else -111
	mascot.offset_bottom = -5
	if teacher_home or not long_greeting and not teacher_task:
		mascot.visible = not long_greeting and not teacher_task
		header.add_child(mascot)
	else:
		mascot.free()
	scroll = ScrollContainer.new()
	KeyboardLayout.register_pane(scroll)
	scroll.name = "WorkspaceScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroll)
	if teacher_home and not teacher_task:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	if teacher_home:
		_style_teacher_scrollbar(scroll.get_v_scroll_bar())
	else:
		Presentation.style_student_scrollbar(scroll.get_v_scroll_bar())
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16 if teacher_home else 9)
	margin.add_theme_constant_override("margin_bottom", 24)
	if teacher_home:
		teacher_paper_margin = margin
		resized.connect(_layout_teacher_paper)
	scroll.add_child(margin)
	if teacher_home:
		_build_teacher_home_scrollbar(stack)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12 if teacher_home else 16)
	margin.add_child(content)
	var nav_panel := PanelContainer.new()
	nav_panel.name = "HomeNavigationPanel"
	nav_panel.custom_minimum_size.y = 78 if teacher_home else 86
	var nav_style := home_box(Color("fffcf4"), Color("e3d3b8"), 0, 0, 7)
	nav_style.border_width_top = 2
	nav_panel.add_theme_stylebox_override("panel", nav_style)
	stack.add_child(nav_panel)
	tabs = HBoxContainer.new()
	tabs.name = "BottomNavigation"
	tabs.add_theme_constant_override("separation", 3)
	nav_panel.add_child(tabs)
	var names := ["Home", "Klase", "Aralin", "Ulat", "Profile"] if teacher_home else ["Home", "Aralin", "Laro", "Progreso", "Ako"]
	var icons := ["home", "classes", "lessons", "reports", "profile"] if teacher_home else ["home", "lessons", "games", "progress", "profile"]
	for i in range(5):
		var target := home_button("", func(): navigate.call(i))
		target.size_flags_vertical = Control.SIZE_EXPAND_FILL
		target.name = "Tab" + str(i)
		target.accessibility_name = names[i]
		target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		target.size_flags_stretch_ratio = 1
		target.add_theme_stylebox_override("normal", home_box(Color("eaf1dd") if teacher_home else Color("eadcf7"), Color("d2ddc0") if teacher_home else Color("c6a4df"), 13 if teacher_home else 17, 0 if teacher_home else 3, 0) if i == selected_tab else StyleBoxEmpty.new())
		target.add_theme_stylebox_override("disabled", target.get_theme_stylebox("normal"))
		var column := VBoxContainer.new()
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", 3)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(home_art("workspace/" + ("teacher-" if teacher_home else "") + "nav-" + icons[i] + "-v1.webp", Vector2(0,27 if teacher_home else 35)))
		var caption := home_text(names[i], 11, (Color("2d7049") if teacher_home else Color("654390")), 500)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(caption)
		target.add_child(column)
		tabs.add_child(target)
	if teacher_home:
		# Center the header composition and navigation on wide displays while
		# the classroom and paper continue to cover the complete viewport.
		var rail := Control.new()
		header.add_child(rail)
		for child in header.get_children():
			if child == rail or child is TextureRect and child not in [logo, mascot]:
				continue
			child.reparent(rail, false)
		header.resized.connect(func():
			rail.position.x = maxf(0, (header.size.x - 414) / 2)
			rail.size = Vector2(minf(414, header.size.x), header.size.y))
		resized.connect(func():
			var gutter := 7 + roundi(maxf(0, (size.x - 414) / 2))
			nav_style.content_margin_left = gutter
			nav_style.content_margin_right = gutter)
		return
	# Draw the student bezel over the children; avoid CanvasGroup clipping
	# inconsistencies when rebuilding with the compatibility renderer.
	var bezel := Control.new()
	bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(bezel)
	bezel.draw.connect(func():
		var dimensions := bezel.size + Vector2(6,6)
		var corner := PackedVector2Array([Vector2.ZERO, Vector2(30,0)])
		for step in range(1,17):
			var angle := -PI/2 - PI/2 * step/16.0
			corner.append(Vector2(30,30) + Vector2(cos(angle),sin(angle))*30)
		for flip in [Vector2(1,1), Vector2(-1,1), Vector2(1,-1), Vector2(-1,-1)]:
			var points := PackedVector2Array()
			for point in corner:
				points.append(point*flip + Vector2(dimensions.x if flip.x < 0 else 0, dimensions.y if flip.y < 0 else 0) - Vector2(3,3))
			bezel.draw_colored_polygon(points, Color("fff9eb"))
		var edge := outline.duplicate() as StyleBoxFlat
		edge.bg_color = Color.TRANSPARENT
		bezel.draw_style_box(edge, Rect2(Vector2(-3,-3), dimensions)))
	bezel.resized.connect(bezel.queue_redraw)

func layout_home() -> void:
	const Layout = preload("res://scripts/TeacherLayout.gd")
	if teacher_home or (student_remake and proportional_student):
		Layout.apply(self)
		if teacher_home:
			_layout_teacher_paper()
	else:
		var canvas := get_viewport().get_stretch_transform().get_scale()
		var area := KeyboardLayout.area_pixels()
		var dimensions := area.size if student_remake or OS.has_feature("android") else area.size.min(Vector2(414, 800))
		set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		scale = Vector2.ONE / canvas
		size = dimensions
		position = KeyboardLayout.area_in(get_viewport()).position + (area.size - dimensions) / (2 * canvas)
	layout_keyboard()
	if student_remake:
		_layout_student_rails()

func _layout_teacher_paper() -> void:
	var illustrated := not teacher_task or teacher_classroom_page == "classes"
	var compact_home := illustrated and size.x < 710
	var rail_width := (520.0 if compact_home else 916.0) if illustrated else 414.0
	if teacher_classroom_page in ["detail", "home_class_picker"]:
		rail_width = 560.0
	var gutter := roundi(maxf(0, (size.x - rail_width) / 2))
	var inset_task := teacher_task and teacher_classroom_page in ["", "detail", "home_class_picker"]
	if inset_task:
		gutter += 15 if size.x <= 340 else 18
	for edge in ["left", "right"]:
		teacher_paper_margin.add_theme_constant_override("margin_" + edge, gutter)
		if is_instance_valid(teacher_editor_actions):
			teacher_editor_actions.add_theme_constant_override("margin_" + edge, gutter)
	teacher_paper_margin.add_theme_constant_override("margin_top", 16 if inset_task else 0)
	teacher_paper_margin.add_theme_constant_override("margin_bottom", 24 if inset_task else 0)
	teacher_frame_face.bg_color = Color("fff9eb") if compact_home or teacher_classroom_page in ["detail", "home_class_picker"] else Color("fbf8ed")

func _build_teacher_home_scrollbar(stack: VBoxContainer) -> void:
	# Keep the visible rail outside the scroll container's content sizing.
	var overlay := Node2D.new()
	stack.add_child(overlay)
	teacher_home_scrollbar = VScrollBar.new()
	teacher_home_scrollbar.name = "TeacherHomeScrollbar"
	teacher_home_scrollbar.hide()
	overlay.add_child(teacher_home_scrollbar)
	_style_teacher_scrollbar(teacher_home_scrollbar)
	var native := scroll.get_v_scroll_bar()
	native.share(teacher_home_scrollbar)
	native.changed.connect(_layout_teacher_home_scrollbar, CONNECT_DEFERRED)
	teacher_paper_margin.resized.connect(_layout_teacher_home_scrollbar, CONNECT_DEFERRED)
	scroll.resized.connect(_layout_teacher_home_scrollbar, CONNECT_DEFERRED)

func set_teacher_scroll_sheet(sheet: Control) -> void:
	teacher_scroll_sheet = sheet
	sheet.item_rect_changed.connect(_layout_teacher_home_scrollbar, CONNECT_DEFERRED)
	_layout_teacher_home_scrollbar.call_deferred()

func _layout_teacher_home_scrollbar() -> void:
	var bar := teacher_home_scrollbar
	var show_bar := not teacher_task and is_instance_valid(teacher_scroll_sheet) and bar.max_value - bar.min_value > bar.page + 0.5
	if not show_bar:
		bar.hide()
		return
	var pane_rect := scroll.get_rect()
	# The paper margin moves with scrolling. Measure the sheet inside that margin.
	var sheet_rect := teacher_paper_margin.get_global_transform().affine_inverse() * teacher_scroll_sheet.get_global_rect()
	var sheet_corner := teacher_scroll_sheet.get_theme_stylebox("panel") as StyleBoxFlat
	var track_top := minf(pane_rect.position.y + sheet_rect.position.y + sheet_corner.corner_radius_top_right, pane_rect.end.y)
	var track_width := bar.get_combined_minimum_size().x
	bar.position = Vector2(minf(pane_rect.position.x + sheet_rect.end.x, pane_rect.end.x) - track_width, track_top)
	bar.size = Vector2(track_width, pane_rect.end.y - track_top)
	bar.visible = bar.size.y > 0 and track_top < pane_rect.end.y

func configure_teacher_form_field(field: Control) -> void:
	if field is TextEdit:
		var bar: VScrollBar = field.get_v_scroll_bar()
		_style_teacher_scrollbar(bar)
		# TextEdit reapplies its own scrollbar bounds when its layout updates.
		bar.item_rect_changed.connect(_layout_teacher_field_scrollbar.bind(field), CONNECT_DEFERRED)
	field.gui_input.connect(_teacher_form_field_input.bind(field))

func _layout_teacher_field_scrollbar(field: TextEdit) -> void:
	if not is_instance_valid(field) or not field.is_inside_tree():
		return
	var outline := field.get_theme_stylebox("normal") as StyleBoxFlat
	var bar := field.get_v_scroll_bar()
	bar.offset_top = outline.corner_radius_top_right
	bar.offset_bottom = field.size.y - outline.corner_radius_bottom_right

func _teacher_form_field_input(event: InputEvent, field: Control) -> void:
	# Godot 4.7 sends touch input to the text controls as emulated mouse events.
	if event.device != InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_teacher_field_touch_motion = Vector2.ZERO
			_teacher_field_swiping = false
		elif _teacher_field_swiping:
			_teacher_field_swiping = false
			scroll.scroll_ended.emit()
			# Let the field clear its pointer state without opening the keyboard.
			if field.virtual_keyboard_enabled:
				field.virtual_keyboard_enabled = false
				field.set_deferred("virtual_keyboard_enabled", true)
		return
	if not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	var distance: float = -event.relative.y
	if not _teacher_field_swiping:
		_teacher_field_touch_motion += event.relative
		if absf(_teacher_field_touch_motion.y) < 8 or absf(_teacher_field_touch_motion.y) <= absf(_teacher_field_touch_motion.x):
			return
		_teacher_field_swiping = true
		distance = -_teacher_field_touch_motion.y
		scroll.scroll_started.emit()
	field.accept_event()
	if field is TextEdit:
		var inner: VScrollBar = field.get_v_scroll_bar()
		if inner.visible:
			var previous := inner.value
			var line_height: int = field.get_line_height()
			inner.value += distance / line_height
			distance -= (inner.value - previous) * line_height
	scroll.get_v_scroll_bar().value += distance

func configure_keyboard_header(title: String, back: Callable, nav_allowed: bool, full_screen := false, back_caption := "Bumalik") -> void:
	compact_header = KeyboardLayout.compact_header(header, compact_header, title, back, back_caption, teacher_home)
	keyboard_nav_allowed = nav_allowed
	full_screen_student = full_screen

var teacher_editor_footer: PanelContainer
var teacher_editor_actions: MarginContainer
var student_footer: PanelContainer
var student_footer_margin: MarginContainer

func build_student_reader_footer() -> HBoxContainer:
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_build_student_footer("StudentReaderFooter", actions)
	return actions

func build_student_game_footer() -> VBoxContainer:
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	_build_student_footer("StudentGameFooter", actions)
	return actions

func _build_student_footer(footer_name: String, actions: BoxContainer) -> void:
	var navigation := tabs.get_parent()
	var stack := navigation.get_parent()
	student_footer = PanelContainer.new()
	student_footer.name = footer_name
	var surface := home_box(Color("fffaf0"), Color("e5dac6"), 0, 0, 0)
	surface.set_border_width_all(0)
	surface.border_width_top = 1
	student_footer.add_theme_stylebox_override("panel", surface)
	stack.add_child(student_footer)
	stack.move_child(student_footer, navigation.get_index())
	student_footer_margin = MarginContainer.new()
	student_footer_margin.add_theme_constant_override("margin_top", 8)
	student_footer_margin.add_theme_constant_override("margin_bottom", 10)
	student_footer.add_child(student_footer_margin)
	student_footer_margin.add_child(actions)
	_layout_student_rails()

func clear_teacher_editor_footer() -> void:
	if is_instance_valid(teacher_editor_footer):
		teacher_editor_footer.get_parent().remove_child(teacher_editor_footer)
		teacher_editor_footer.queue_free()
		teacher_editor_footer = null
		teacher_editor_actions = null

func build_teacher_editor_footer() -> HBoxContainer:
	var navigation := tabs.get_parent() as Control
	var stack := navigation.get_parent()
	teacher_editor_footer = PanelContainer.new()
	teacher_editor_footer.name = "TeacherEditorFooter"
	var surface := home_box(Color("fff9eb"), Color("e3d3b8"), 0, 0, 0)
	surface.set_border_width_all(0)
	surface.border_width_top = 1
	teacher_editor_footer.add_theme_stylebox_override("panel", surface)
	stack.add_child(teacher_editor_footer)
	stack.move_child(teacher_editor_footer, navigation.get_index())
	teacher_editor_actions = MarginContainer.new()
	for edge in ["left", "right"]:
		teacher_editor_actions.add_theme_constant_override("margin_" + edge, teacher_paper_margin.get_theme_constant("margin_" + edge))
	teacher_editor_actions.add_theme_constant_override("margin_top", 5)
	teacher_editor_actions.add_theme_constant_override("margin_bottom", 6)
	teacher_editor_footer.add_child(teacher_editor_actions)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	teacher_editor_actions.add_child(row)
	teacher_editor_footer.visible = KeyboardLayout.height == 0
	return row

func layout_keyboard() -> void:
	var editing := KeyboardLayout.height > 0
	if is_instance_valid(teacher_editor_footer):
		teacher_editor_footer.visible = not editing
	if is_instance_valid(compact_header):
		compact_header.match_form_scale = editing and (teacher_home or proportional_student)
	KeyboardLayout.set_compact(desk_heading if is_instance_valid(desk_heading) else header, compact_header, full_screen_student)
	if is_instance_valid(tabs) and is_instance_valid(compact_header):
		var navigation: Control = tabs if tabs.get_parent() == self else tabs.get_parent()
		navigation.visible = keyboard_nav_allowed and not full_screen_student and not editing

func _build_student(title: String, subtitle: String, selected_tab: int, focused: bool, navigate: Callable, compact: bool) -> void:
	theme = preload("res://assets/EntryTheme.tres").duplicate()
	theme.default_font = preload("res://scripts/Typography.gd").font("body", 2.0)
	theme.default_font_size = 16
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_theme_constant_override("separation", 0)
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var paper := home_box(Color("fffaf0"), Color.TRANSPARENT, 0, 0, 0)
	paper.set_border_width_all(0)
	frame.add_theme_stylebox_override("panel", paper)
	add_child(frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	frame.add_child(stack)
	var nav := PanelContainer.new()
	nav.name = "HomeNavigationPanel"
	var nav_style := home_box(Color("fffdf6"), Color("e5dac6"), 0, 0, 6)
	student_nav_style = nav_style
	nav_style.border_width_bottom = 0
	nav_style.border_width_left = 0
	nav_style.border_width_right = 0
	nav.add_theme_stylebox_override("panel", nav_style)
	stack.add_child(nav)
	tabs = HBoxContainer.new()
	tabs.name = "BottomNavigation"
	tabs.add_theme_constant_override("separation", 3)
	nav.add_child(tabs)
	var names := ["Home","Aralin","Laro","Progreso","Ako"]
	var icons := ["home","lessons","games","progress","profile"]
	for i in range(5):
		var target := home_button("",func(): navigate.call(i))
		target.name = "Tab"+str(i)
		target.accessibility_name = names[i]
		target.custom_minimum_size.y = 66
		target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var column := VBoxContainer.new()
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation",3)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(home_art("workspace/nav-"+icons[i]+"-v1.webp",Vector2(0,28)))
		var caption := home_text(names[i],14,Color("51317f"),500)
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
		target.add_child(column)
		tabs.add_child(target)
	resized.connect(_layout_student_rails)
	resized.connect(_restore_student_height, CONNECT_DEFERRED)
	minimum_size_changed.connect(layout_home, CONNECT_DEFERRED)
	update_student(title, subtitle, selected_tab, focused, navigate, not student_task, compact)

func update_student(title: String, subtitle: String, selected_tab: int, focused: bool, navigate: Callable, is_home: bool, compact := false) -> void:
	student_task = not is_home
	student_header_rail = null
	var nav := tabs.get_parent()
	var stack := nav.get_parent()
	for previous in [header, scroll, student_footer]:
		if is_instance_valid(previous):
			stack.remove_child(previous)
			previous.queue_free()
	student_footer = null
	student_footer_margin = null
	for i in tabs.get_child_count():
		var target := tabs.get_child(i) as Button
		var selected := i == selected_tab
		var normal: StyleBox = home_box(Color("efe7f8"), Color("ded0eb"), 13, 0, 0) if selected else StyleBoxEmpty.new()
		target.add_theme_stylebox_override("normal", normal)
		target.add_theme_stylebox_override("disabled", normal)
		var held := home_box(Color("e6d8f3") if selected else Color("f4ecfa"), Color("d6c3ea"), 13, 0, 0)
		held.set_border_width_all(1 if selected else 0)
		for state in ["pressed", "hover_pressed"]:
			target.add_theme_stylebox_override(state, held)
	header = Control.new()
	header.name = "HomeHeader"
	header.custom_minimum_size.y = 104 if is_home else (88 if compact else 140)
	header.clip_contents = is_home or compact
	stack.add_child(header)
	var courtyard := home_art("entry/school-courtyard-v1.webp", Vector2.ZERO)
	courtyard.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	courtyard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	header.add_child(courtyard)
	var fade := TextureRect.new()
	var texture := GradientTexture2D.new()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("fffaf000"),Color("fffaf021")]) if is_home or compact else PackedColorArray([Color("fffaf088"),Color("fffaf0")])
	texture.gradient = gradient
	texture.fill_to = Vector2(0,1)
	fade.texture = texture
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(fade)
	var logo := home_art("logo.png", Vector2.ZERO)
	var crop := AtlasTexture.new()
	crop.atlas = logo.texture
	crop.region = Rect2(14,267,1231,632)
	logo.texture = crop
	logo.position = Vector2(18,12)
	logo.size = Vector2(100,52)
	header.add_child(logo)
	if is_home:
		var cast := home_art("workspace/home/courtyard-point.png", Vector2.ZERO)
		cast.name = "HomeCast"
		header.add_child(cast)
	if is_home or compact:
		var lip := Panel.new()
		lip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var paper := home_box(Color("fffaf0"), Color("fffdf6"), 28, 0, 0)
		paper.corner_radius_bottom_left = 0
		paper.corner_radius_bottom_right = 0
		paper.set_border_width_all(0)
		paper.border_width_top = 2
		# Keep the antialiased bottom edge below the clipped header.
		paper.expand_margin_bottom = 3.0
		lip.add_theme_stylebox_override("panel", paper)
		lip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		lip.offset_top = -8 if is_home else -22
		header.add_child(lip)
	if not is_home and (focused or not compact):
		var account := home_button("Bumalik" if focused else "Ako", func(): navigate.call(-1 if focused else 4))
		account.set_meta("audio_cue", "ui-back" if focused else "ui-tap")
		account.name = "HomeAccount"
		account.set_meta("wrap_text", false)
		if focused:
			account.autowrap_mode = TextServer.AUTOWRAP_OFF
			account.icon = preload("res://scripts/StudentEntryButton.gd").BACK
			account.expand_icon = true
			account.add_theme_constant_override("icon_max_width", 24)
			account.add_theme_constant_override("h_separation", 4)
			# The workspace uses viewport-sized controls rather than the entry canvas.
			preload("res://scripts/StudentEntryButton.gd").style(account, false, true, true)
			account.custom_minimum_size.x = 114
		account.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		account.offset_left = -18 - maxf(74, account.get_combined_minimum_size().x)
		account.offset_right = -18
		account.offset_top = 16
		account.offset_bottom = 64 if compact else 60
		if compact:
			account.custom_minimum_size.y = 48
		header.add_child(account)
	if not is_home and not compact:
		var greeting := VBoxContainer.new()
		greeting.name = "HomeGreeting"
		greeting.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		greeting.offset_left = 18
		greeting.offset_right = -18
		greeting.offset_top = 75
		greeting.add_theme_constant_override("separation", 5)
		header.add_child(greeting)
		greeting.add_child(home_text(subtitle, 14, Color("6942a0")))
		greeting.add_child(home_text(title, 24, Color("3e304c"), 600))
		greeting.resized.connect(func(): header.custom_minimum_size.y = maxf(140, greeting.position.y + greeting.size.y + 16))
	scroll = ScrollContainer.new()
	Presentation.style_student_scrollbar(scroll.get_v_scroll_bar())
	KeyboardLayout.register_pane(scroll)
	scroll.name = "WorkspaceScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroll)
	var margin := MarginContainer.new()
	student_content_margin = margin
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for edge in ["left","right"]:
		margin.add_theme_constant_override("margin_"+edge, 18)
	margin.add_theme_constant_override("margin_top", 4 if is_home else 12)
	margin.add_theme_constant_override("margin_bottom", 28)
	scroll.add_child(margin)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10 if is_home else 16)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(content)
	stack.move_child(nav, -1)
	# The artwork/paper span the native window; only the controls have a rail.
	student_header_rail = Control.new()
	student_header_rail.name = "StudentHeaderRail"
	student_header_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(student_header_rail)
	for child in header.get_children():
		if child not in [courtyard, fade, student_header_rail] and not child is Panel:
			child.reparent(student_header_rail,false)
	if is_home or compact:
		header.move_child(student_header_rail, 2)
	header.resized.connect(_layout_student_rails)
	scroll.get_v_scroll_bar().visibility_changed.connect(_layout_student_rails)
	_layout_student_rails()

func _style_slim_scrollbar(scrollbar: VScrollBar, resting: Color, dragging: Color) -> void:
	var track := home_box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 0)
	track.set_border_width_all(0)
	track.content_margin_left = 3
	track.content_margin_right = 3
	var thumb := home_box(resting, Color.TRANSPARENT, 4, 0, 0)
	thumb.set_border_width_all(0)
	var active_thumb := thumb.duplicate() as StyleBoxFlat
	active_thumb.bg_color = dragging
	scrollbar.add_theme_stylebox_override("scroll", track)
	scrollbar.add_theme_stylebox_override("grabber", thumb)
	scrollbar.add_theme_stylebox_override("grabber_highlight", active_thumb)
	scrollbar.add_theme_stylebox_override("grabber_pressed", active_thumb)

func _style_teacher_scrollbar(bar: VScrollBar) -> void:
	_style_slim_scrollbar(bar, Color("bacb9c"), Color("708850"))
	bar.add_theme_stylebox_override("scroll_focus", bar.get_theme_stylebox("scroll"))

func student_gutter() -> int:
	var width := _student_available_width()
	return roundi(maxf(16 if width < 350 else 20,(width-720)/2))

func _student_available_width() -> float:
	# Use the available width, even while a child's minimum size is settling.
	var pixels_per_unit := scale.x * get_viewport().get_stretch_transform().get_scale().x
	return KeyboardLayout.area_pixels(false).size.x / pixels_per_unit

func _restore_student_height() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var pixels_per_unit := scale.y * get_viewport().get_stretch_transform().get_scale().y
	var height := KeyboardLayout.area_pixels().size.y / pixels_per_unit
	# Wrapped text can briefly enlarge the shell during a content rebuild.
	if size.y > height + 1 and get_combined_minimum_size().y <= height:
		layout_home()

func _layout_student_rails() -> void:
	if not student_remake or not is_instance_valid(student_header_rail):
		return
	var gutter := student_gutter()
	if is_instance_valid(student_footer_margin):
		for edge in ["left", "right"]:
			student_footer_margin.add_theme_constant_override("margin_" + edge, gutter)
	student_content_margin.add_theme_constant_override("margin_left",gutter)
	var bar := scroll.get_v_scroll_bar()
	var bar_width := ceili(bar.get_combined_minimum_size().x) if bar.visible else 0
	student_content_margin.add_theme_constant_override("margin_right",maxi(0,gutter-bar_width))
	var nav_gutter := roundi(maxf(6,(size.x-720)/2))
	student_nav_style.content_margin_left = nav_gutter
	student_nav_style.content_margin_right = nav_gutter
	student_header_rail.position = Vector2(maxf(0,(size.x-760)/2),0)
	student_header_rail.size = Vector2(minf(760,size.x),header.size.y)
	var inset := 16 if size.x < 350 else 20
	var logo := student_header_rail.get_child(0) as Control
	if student_task:
		logo.position.x = inset
		var greeting := student_header_rail.get_node_or_null("HomeGreeting") as VBoxContainer
		if greeting:
			greeting.offset_left = inset
			greeting.offset_right = -inset
		var account := student_header_rail.get_node_or_null("HomeAccount") as Button
		if account:
			account.offset_left = -inset - maxf(74, account.get_combined_minimum_size().x)
			account.offset_right = -inset
		return
	var pixels_per_unit := scale.y * get_viewport().get_stretch_transform().get_scale().y
	var available_height := KeyboardLayout.area_pixels().size.y / pixels_per_unit
	var hero_height := clampf(available_height * 0.135, 64, 106)
	header.custom_minimum_size.y = hero_height
	var cast := student_header_rail.get_node("HomeCast") as TextureRect
	var logo_width := 92.0 if hero_height < 80 else 116.0
	logo.size = Vector2(logo_width, logo_width * 0.51)
	logo.position = Vector2(inset, (hero_height - logo.size.y) / 2 - 3)
	var cast_height := hero_height - 8
	var cast_width := minf(student_header_rail.size.x - logo_width - inset * 2 - 12, cast_height * 2.1)
	cast.size = Vector2(maxf(0, cast_width), cast_height)
	cast.position = Vector2(student_header_rail.size.x - inset - cast.size.x, 1)


func update_teacher(title: String, selected_tab: int, focused: bool, is_home: bool) -> void:
	teacher_task = not is_home
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if is_home else ScrollContainer.SCROLL_MODE_AUTO
	teacher_scroll_sheet = null
	_layout_teacher_home_scrollbar()
	_layout_teacher_paper()
	teacher_focused = focused
	var long_greeting := title.length() > 30
	var greeting := header.find_child("HomeGreeting", true, false) as VBoxContainer
	greeting.offset_right = -18 if long_greeting or teacher_task else -112
	greeting.offset_top = 74 if teacher_task else 78
	var heading := greeting.get_node("WorkspaceHeading") as Label
	heading.text = title
	heading.add_theme_font_size_override("font_size", 25 if teacher_task else ((22 if title.length() > 60 else 24) if long_greeting else 30))
	greeting.get_node("TeacherEyebrow").visible = is_home
	greeting.get_node("WorkspaceSubtitle").visible = long_greeting and is_home
	var mascot := header.find_child("MotionMascot", true, false) as Control
	mascot.visible = not long_greeting and is_home
	header.custom_minimum_size.y = maxf(120 if teacher_task else 154, greeting.position.y + greeting.get_combined_minimum_size().y + 18)
	var account := header.find_child("HomeAccount", true, false) as Button
	account.text = "Bumalik" if teacher_task and focused else "Profile"
	account.set_meta("audio_cue", "ui-back" if teacher_task and focused else "ui-tap")
	account.icon = load("res://assets/entry/back-arrow-green-v1.webp" if teacher_task and focused else "res://assets/workspace/teacher-nav-profile-v1.webp")
	tabs.get_parent().visible = true
	for i in tabs.get_child_count():
		var target := tabs.get_child(i) as Button
		var normal: StyleBox = home_box(Color("eaf1dd"), Color("d2ddc0"), 13, 0, 0) if i == selected_tab else StyleBoxEmpty.new()
		target.add_theme_stylebox_override("normal", normal)
		target.add_theme_stylebox_override("disabled", normal)
