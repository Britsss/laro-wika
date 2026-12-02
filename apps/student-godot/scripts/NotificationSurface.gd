extends PanelContainer
## Canvas-native modal surface. It shares the confirmation signal interface used
## by workspace controllers without opening or resizing a platform window.
const UiIcon := preload("res://scripts/UiIcon.gd")
signal confirmed
signal canceled
const TYPE := preload("res://scripts/Typography.gd")
const TEACHER_CONTROL := preload("res://scripts/TeacherControl.gd")
const STUDENT_BUTTON := preload("res://scripts/StudentEntryButton.gd")
const MEDAL := preload("res://scripts/AchievementMedal.gd")
const CUE_ICONS := {
	"issue": "warning",
	"check": "success",
	"session": "session",
	"pending": "pending",
	"timeout": "timeout",
	"connection": "connection",
	"decision": "confirmation",
	"caution": "destructive",
	"review": "review",
	"practice": "practice",
	"award": "achievement",
}

var title := ""
var dialog_text := ""
var ok_button_text: String:
	set(value):
		primary.text = value
	get:
		return primary.text
var cancel_button_text: String:
	set(value):
		secondary.text = value
	get:
		return secondary.text
var primary := Button.new()
var secondary := Button.new()
var layout := VBoxContainer.new()
var actions := BoxContainer.new()
var scroll := ScrollContainer.new()
var scroll_content := VBoxContainer.new()
var content := VBoxContainer.new()
var header := BoxContainer.new()
var heading := Label.new()
var description := Label.new()
var message_panel := PanelContainer.new()
var divider := ColorRect.new()
var artwork := TextureRect.new()
var variant := "notice"
var cue := "info"
var accent: Color
var paper := Color("fffaf0")
var edge: Color
var _entry_actions := false
var _teacher_actions := false
var _destructive_action := false
var _earned_badge := false
var _game_feedback := false
var _game_large_text := false
var _action_unit := -1.0

func _init() -> void:
	secondary.set_meta("audio_cue", "ui-back")
	name = "NotificationModal"
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = preload("res://assets/EntryTheme.tres").duplicate()
	add_child(layout)
	scroll.name = "ModalScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	scroll.add_child(scroll_content)
	scroll_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_content.add_child(content)
	content.add_child(header)
	artwork.name = "ModalArtwork"
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(artwork)
	header.add_child(heading)
	content.add_child(message_panel)
	message_panel.add_child(description)
	content.add_child(divider)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(actions)
	actions.add_child(primary)
	actions.add_child(secondary)
	primary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	secondary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	primary.pressed.connect(func(): confirmed.emit())
	secondary.pressed.connect(func(): canceled.emit())

func configure(spec: Dictionary, teacher: bool, entry := false) -> void:
	_entry_actions = entry
	_teacher_actions = teacher
	if not teacher:
		Presentation.style_student_scrollbar(scroll.get_v_scroll_bar())
	_destructive_action = spec.get("destructive", false)
	title = spec.title
	dialog_text = spec.message
	variant = {"confirmation":"decision", "answer_feedback":"feedback", "achievement":"milestone"}.get(spec.kind, "notice")
	_game_feedback = variant == "feedback" and not teacher and spec.get("student_game_feedback", false)
	_game_large_text = _game_feedback and spec.get("large_text", false)
	cue = spec.get("cue", {"error":"issue", "warning":"issue", "success":"check", "confirmation":"decision", "achievement":"award"}.get(spec.kind, "info"))
	if variant == "decision" and spec.get("destructive", false):
		cue = "caution"
	if variant == "feedback":
		cue = "timeout" if spec.get("timeout", false) else {"correct":"check", "review":"review"}.get(spec.get("feedback_kind", ""), "practice")
	accent = Color("286346") if teacher else Color("693ab1")
	edge = Color("c6d5be") if teacher else Color("d9c5eb")
	var ink: Color = {
		"issue": Color("885b14"), "session": Color("885b14"), "connection": Color("885b14"),
		"pending": Color("885b14"), "timeout": Color("885b14"), "review": Color("885b14"),
		"check": Color("326742"), "award": Color("855419")
	}.get(cue, accent)
	if spec.get("destructive", false) or spec.kind == "error":
		ink = Color("a0333d")
	if _game_feedback and cue == "review":
		ink = Color("654487")
	var achievement_id: String = spec.get("achievement_id", "")
	var badge: Texture2D
	if variant == "milestone" and achievement_id in MEDAL.ARTWORK_IDS:
		badge = load("res://assets/workspace/badges/%s-earned.png" % achievement_id) as Texture2D
	_earned_badge = badge != null
	if _earned_badge:
		artwork.texture = badge
	else:
		var icon: String = "error" if cue == "issue" and spec.kind == "error" else CUE_ICONS.get(cue, "information")
		artwork.texture = load("res://assets/workspace/notification-icons/%s.png" % icon) as Texture2D
	header.vertical = variant == "milestone"
	artwork.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if header.vertical else Control.SIZE_FILL
	heading.name = "ModalTitle"
	heading.text = title
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if header.vertical else HORIZONTAL_ALIGNMENT_LEFT
	_format_label(heading, "heading", ink if _game_feedback else (Color("223f30") if teacher else Color("392647")))
	description.name = "ModalMessage"
	description.text = dialog_text
	description.horizontal_alignment = heading.horizontal_alignment
	_format_label(description, "body", Color("435047") if teacher else Color("4f4259"))
	divider.visible = variant == "decision"
	divider.color = edge
	message_panel.visible = not dialog_text.is_empty()
	var message_fill := paper.lerp(ink, 0.07) if variant == "feedback" else Color.TRANSPARENT
	if _game_feedback:
		message_fill = Color("f3ebfb") if cue in ["review", "practice"] else message_fill
	message_panel.add_theme_stylebox_override("panel", _box(message_fill, Color.TRANSPARENT, 12))
	ok_button_text = spec.get("action_text", "Isara")
	UiIcon.button(primary, UiIcon.CLOSE if ok_button_text == "Isara" else null)
	if _game_feedback:
		primary.icon = STUDENT_BUTTON.FORWARD
		primary.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		primary.expand_icon = true
	cancel_button_text = spec.get("cancel_text", "Kanselahin")
	secondary.visible = spec.has("cancel_text")
	GameAudio.tag_button(primary)
	if _entry_actions:
		for button in [primary, secondary]:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_font_override("font", TYPE.font("button", 2.0))
			button.set_meta("motion_bound", true)
			if _teacher_actions:
				button.set_script(TEACHER_CONTROL)
	else:
		_style_action(primary, ink if _destructive_action else accent, true)
		_style_action(secondary, accent, false)
	var shell := _box(paper, edge, 22)
	shell.border_width_top = 4
	shell.border_color = ink.lerp(paper, 0.55)
	shell.shadow_color = Color(0.12, 0.08, 0.17, 0.24)
	shell.shadow_size = 8
	shell.shadow_offset = Vector2(0, 5)
	add_theme_stylebox_override("panel", shell)

func _format_label(label: Label, role: String, ink: Color) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", TYPE.font(role, 2.0))
	label.add_theme_color_override("font_color", ink)

func _style_action(button: Button, ink: Color, filled: bool) -> void:
	# The modal owns these styles so a resize can update every button state.
	button.set_meta("motion_bound", true)
	if _teacher_actions and not _entry_actions:
		button.set_meta("teacher_workspace_press", true)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_override("font", TYPE.font("button", 2.0))
	var normal := ink if filled else paper
	var hover := ink.darkened(0.09) if filled else paper.lerp(ink, 0.08)
	var pressed_style := _box(hover.lerp(ink, 0.15), ink, 13)
	button.add_theme_stylebox_override("normal", _box(normal, ink if filled else edge, 13))
	button.add_theme_stylebox_override("hover", _box(hover, ink, 13))
	button.add_theme_stylebox_override("pressed", pressed_style)
	button.add_theme_stylebox_override("hover_pressed", pressed_style)
	var focus := _box(Color.TRANSPARENT, ink, 14)
	focus.set_expand_margin_all(3)
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, paper if filled else ink)

func _box(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	return box

func apply_sizes(unit: float, touch_height: float, width: float) -> void:
	var shell := get_theme_stylebox("panel") as StyleBoxFlat
	var compact := Presentation.uses_android_sizing() and variant == "decision"
	shell.set_content_margin_all((16 if compact else 18) * unit)
	shell.set_corner_radius_all(roundi(22 * unit))
	shell.set_border_width_all(ceili(unit))
	shell.border_width_top = ceili(3 * unit)
	shell.shadow_size = roundi(8 * unit)
	shell.shadow_offset.y = 4 * unit
	var title_size := 25 if variant in ["milestone", "feedback"] else 23
	heading.add_theme_font_size_override("font_size", ceili((20 if compact else title_size + (3 if _game_large_text else 0)) * unit))
	description.add_theme_font_size_override("font_size", ceili((16 if compact else (20 if _game_large_text else 17)) * unit))
	if _game_feedback:
		description.add_theme_constant_override("line_spacing", ceili(2 * unit))
		primary.add_theme_constant_override("icon_max_width", ceili(18 * unit))
	for container in [layout, scroll_content, content, header, actions]:
		container.add_theme_constant_override("separation", ceili(12 * unit))
	var icon_height := (72 if _earned_badge else 62) if variant == "milestone" else (46 if variant == "feedback" else 40)
	artwork.custom_minimum_size = Vector2.ONE * (32 if compact else icon_height) * unit
	divider.custom_minimum_size.y = unit
	var message_style := message_panel.get_theme_stylebox("panel") as StyleBoxFlat
	message_style.set_content_margin_all(12 * unit if variant == "feedback" else 0.0)
	message_style.set_corner_radius_all(roundi(12 * unit))
	actions.vertical = width < 400 * unit or not secondary.visible
	actions.move_child(secondary, 1 if actions.vertical else 0)
	if _entry_actions and not is_equal_approx(_action_unit, unit):
		_action_unit = unit
		if _teacher_actions:
			primary.style_dialog(true, unit, _destructive_action)
			secondary.style_dialog(false, unit, false)
		else:
			STUDENT_BUTTON.style(primary, true, true, true, false, unit, _destructive_action)
			STUDENT_BUTTON.style(secondary, false, true, true, false, unit)
	elif _game_feedback and not is_equal_approx(_action_unit, unit):
		_action_unit = unit
		STUDENT_BUTTON.style(primary, true, false, true, false, unit)
	for button in [primary, secondary]:
		button.custom_minimum_size.y = touch_height
		button.add_theme_font_size_override("font_size", ceili((19 if _game_large_text else 16) * unit))
		if _entry_actions or (_game_feedback and button == primary):
			continue
		for state in ["normal", "hover", "pressed", "focus"]:
			var style := button.get_theme_stylebox(state) as StyleBoxFlat
			style.set_content_margin_all(9 * unit)
			style.set_corner_radius_all(roundi(13 * unit))
			style.set_border_width_all(ceili((2 if state == "focus" else 1) * unit))
			if state == "focus":
				style.set_expand_margin_all(2 * unit)
		if _teacher_actions:
			Motion.refresh_teacher_press(button)

func get_ok_button() -> Button:
	return primary

func get_cancel_button() -> Button:
	return secondary
