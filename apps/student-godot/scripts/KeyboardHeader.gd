extends PanelContainer
## A compact screen title and route action shared by both native roles.
const UiIcon := preload("res://scripts/UiIcon.gd")
const StudentEntryButton := preload("res://scripts/StudentEntryButton.gd")
const TeacherLayout := preload("res://scripts/TeacherLayout.gd")
const Typography := preload("res://scripts/Typography.gd")

var match_form_scale := false
var gameplay := false:
	set(value):
		if gameplay != value:
			gameplay = value
			_styled_unit = 0.0
var _row := HBoxContainer.new()
var _format_icon := TextureRect.new()
var _title := Label.new()
var _back := Button.new()
var _action: Callable
var _teacher := false
var _styled_unit := 0.0

func _ready() -> void:
	name = "KeyboardHeader"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 12)
	add_child(_row)
	_back.set_meta("wrap_text", false)
	_back.set_meta("audio_cue", "ui-back")
	_back.add_theme_font_override("font", Typography.font("button", 2.0))
	GameAudio.tag_button(_back)
	_row.add_child(_back)
	_format_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_format_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_format_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_format_icon)
	_row.add_child(_title)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.add_theme_font_override("font", Typography.font("heading", 2.0))
	_back.pressed.connect(func():
		if _action.is_valid():
			_action.call())
	hide()

func update(title: String, back: Callable, caption: String, teacher: bool) -> void:
	_title.text = title
	_title.accessibility_name = title
	_back.text = caption
	_back.visible = back.is_valid()
	_action = back
	if teacher != _teacher:
		_styled_unit = 0.0
	_teacher = teacher
	if not teacher:
		# Use the authored held state instead of the generic release tween.
		_back.set_meta("student_tab_press", true)
	else:
		_back.remove_meta("student_tab_press")
	refresh_style()

func set_format_icon(texture: Texture2D) -> void:
	_format_icon.texture = texture
	_format_icon.visible = texture != null

func refresh_style() -> void:
	var canvas := get_viewport().get_stretch_transform().get_scale()
	var pixel_scale := maxf(0.01, get_global_transform_with_canvas().get_scale().y * canvas.y)
	var unit := 1.0 / pixel_scale
	var android_sizing := Presentation.uses_android_sizing()
	if android_sizing:
		unit = TeacherLayout.workspace_magnification(canvas.x) / pixel_scale
	elif match_form_scale:
		unit = maxf(1.0, unit)
	var back_height := (48 if gameplay and not android_sizing else 44) * unit
	if gameplay and android_sizing:
		back_height = maxf(back_height, 48 * Presentation.display_unit(self))
	_back.custom_minimum_size.y = back_height
	if is_equal_approx(unit, _styled_unit):
		return
	_styled_unit = unit
	if android_sizing:
		_row.custom_minimum_size.y = 44 * unit
		_row.add_theme_constant_override("separation", roundi(12 * unit))
	var tint := Color("315a3c") if _teacher else Color("503473")
	var fill := Color("f3f5e6") if _teacher else Color("f5edf9")
	var paper := StyleBoxFlat.new()
	paper.bg_color = fill
	paper.set_content_margin_all(6 * unit)
	add_theme_stylebox_override("panel", paper)
	var button := StyleBoxFlat.new()
	button.bg_color = fill.darkened(0.045)
	button.border_color = tint
	button.set_border_width_all(1)
	button.set_corner_radius_all(roundi(8 * unit))
	button.content_margin_left = 9 * unit
	button.content_margin_right = 9 * unit
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		_back.add_theme_stylebox_override(state, button)
	if not _teacher:
		var held := button.duplicate() as StyleBoxFlat
		held.bg_color = Color("e6d8f3")
		for state in ["pressed", "hover_pressed"]:
			_back.add_theme_stylebox_override(state, held)
	var focus := button.duplicate() as StyleBoxFlat
	focus.border_color = Color("a67220")
	focus.set_border_width_all(2)
	_back.add_theme_stylebox_override("focus", focus)
	_back.add_theme_color_override("font_color", tint)
	if not _teacher:
		focus.draw_center = false
		for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			_back.add_theme_color_override(state, tint)
	_back.add_theme_font_size_override("font_size", ceili(14 * unit))
	UiIcon.button(_back, UiIcon.BACK if _teacher else StudentEntryButton.BACK, ceili(18 * unit))
	_title.add_theme_font_size_override("font_size", ceili(18 * unit))
	_title.add_theme_color_override("font_color", tint)
	_format_icon.custom_minimum_size.x = ceilf(26 * unit)
