extends Node
## Shared, device-local presentation. Never interprets scores as performance bands.
const BODY_PX := 16
const META_PX := 14
const CORRECT := Color("28613f")
const CORRECT_FILL := Color("edf6ec")
const REVIEW := Color("79521b")
const REVIEW_FILL := Color("fff2d9")
const NEUTRAL := Color("554c60")
const NEUTRAL_FILL := Color("f2eef5")
const CORRECT_TITLE := "Tamang sagot"
const REVIEW_TITLE := "Balikan natin ang paliwanag"
const PRACTICE_TITLE := "Pagsasanay · walang marka"
const TIMEOUT_TITLE := "Naubos ang oras bago maipasa ang sagot"
var _elapsed := 0.0
var _test_display_density := 0.0

func uses_android_sizing() -> bool:
	return OS.has_feature("android") or _test_display_density > 0.0

func display_density() -> float:
	if _test_display_density > 0.0:
		return _test_display_density
	if not OS.has_feature("android"):
		return 1.0
	if Engine.has_singleton("AndroidRuntime"):
		var activity = Engine.get_singleton("AndroidRuntime").getActivity()
		if activity:
			var typed_value := JavaClassWrapper.wrap("android.util.TypedValue")
			var metrics = activity.getResources().getDisplayMetrics()
			return maxf(float(typed_value.applyDimension(typed_value.COMPLEX_UNIT_DIP, 1.0, metrics)), 0.75)
	return maxf(DisplayServer.screen_get_dpi() / 160.0, 0.75)

func display_unit(target: Control) -> float:
	var transform := target.get_viewport().get_stretch_transform() * target.get_global_transform_with_canvas()
	return display_density() / maxf(absf(transform.get_scale().y), 0.01)

func style_caret(field: Control, teacher: bool) -> void:
	var accent := Color("39734b") if teacher else Color("6741a5")
	field.add_theme_color_override("caret_color", accent)
	field.add_theme_color_override("selection_color", accent)
	field.add_theme_color_override("font_selected_color", Color.WHITE)
	field.add_theme_constant_override("caret_width", 3)
	if field is LineEdit:
		field.caret_blink = true
		field.caret_blink_interval = 0.65
	elif field is TextEdit:
		field.caret_blink = true
		field.caret_blink_interval = 0.65

func busy_appearance(control: Control, pending: bool) -> void:
	# A pending request is temporary, unlike an unavailable action. Keep the
	# authored surface and readable ink while the controller locks interaction.
	if not pending:
		if not control.has_meta("busy_theme"):
			return
		var saved: Dictionary = control.get_meta("busy_theme")
		for key in saved.styles:
			if saved.styles[key] == null:
				control.remove_theme_stylebox_override(key)
			else:
				control.add_theme_stylebox_override(key, saved.styles[key])
		for key in saved.colors:
			if saved.colors[key] == null:
				control.remove_theme_color_override(key)
			else:
				control.add_theme_color_override(key, saved.colors[key])
		control.remove_meta("busy_theme")
		return
	if control.has_meta("busy_theme"):
		return
	var style_key := "disabled" if control is BaseButton else "read_only"
	var colors := {"font_disabled_color":"font_color", "icon_disabled_color":"icon_normal_color"} if control is BaseButton else {}
	if not control is BaseButton:
		colors["font_uneditable_color" if control is LineEdit else "font_readonly_color"] = "font_color"
	var saved := {"styles":{}, "colors":{}}
	saved.styles[style_key] = control.get_theme_stylebox(style_key) if control.has_theme_stylebox_override(style_key) else null
	control.add_theme_stylebox_override(style_key, control.get_theme_stylebox("normal"))
	for key in colors:
		saved.colors[key] = control.get_theme_color(key) if control.has_theme_color_override(key) else null
		control.add_theme_color_override(key, control.get_theme_color(colors[key]))
	control.set_meta("busy_theme", saved)

func _ready() -> void:
	get_tree().node_added.connect(_added)

func _added(node: Node) -> void:
	if node is Label or node is Button or node is LineEdit or node is TextEdit or node is RichTextLabel or node is PopupMenu:
		node.add_to_group("readable_text")
		_apply.call_deferred(node.get_instance_id())

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 0.12:
		return
	_elapsed = 0
	# Recheck transforms after responsive layout and window/keyboard changes.
	for target in get_tree().get_nodes_in_group("readable_text"):
		_apply(target.get_instance_id())

func _apply(id: int) -> void:
	var target := instance_from_id(id)
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	var font_key := "normal_font_size" if target is RichTextLabel else "font_size"
	var current: int = target.get_theme_font_size(font_key)
	var previous: int = target.get_meta("readable_applied", -1)
	if current != previous:
		target.set_meta("readable_original", current)
	var requested: int = target.get_meta("readable_original", current)
	var physical_scale := 1.0
	if target is Control:
		# canvas_items stretch is applied by the viewport after CanvasItem's
		# own screen transform. Include both, especially on 320px phones.
		physical_scale = absf(target.get_global_transform_with_canvas().get_scale().y * target.get_viewport().get_stretch_transform().get_scale().y)
	elif target is Window:
		physical_scale = target.content_scale_factor
	var minimum := META_PX if target.get_meta("text_role", "body") == "metadata" else BODY_PX
	var desired := maxi(requested, ceili(minimum / maxf(physical_scale, 0.01)))
	target.set_meta("readable_applied", desired)
	if current != desired:
		target.add_theme_font_size_override(font_key, desired)
	if target is Button and not target is OptionButton:
		target.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if target.get_meta("wrap_text", true) else TextServer.AUTOWRAP_OFF
		if not target.get_meta("wrap_text", true):
			if not target.has_meta("readable_min_width"):
				target.set_meta("readable_min_width", target.custom_minimum_size.x)
			var text_width: float = target.get_theme_font("font").get_string_size(target.text, HORIZONTAL_ALIGNMENT_LEFT, -1, desired).x
			var icon_width: float = target.get_theme_constant("icon_max_width") + target.get_theme_constant("h_separation") if target.icon != null else 0
			var minimum_width: float = maxf(target.get_meta("readable_min_width"), text_width + icon_width + target.get_theme_stylebox("normal").get_minimum_size().x)
			if not is_equal_approx(target.custom_minimum_size.x, minimum_width):
				target.custom_minimum_size.x = minimum_width

func style_student_scrollbar(bar: VScrollBar, width := 6) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color.TRANSPARENT
	track.content_margin_left = width * 0.5
	track.content_margin_right = width * 0.5
	bar.add_theme_stylebox_override("scroll", track)
	var focused_track := track.duplicate() as StyleBoxFlat
	focused_track.bg_color = Color("d9c5eb")
	focused_track.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("scroll_focus", focused_track)
	var thumb := _student_range_box(Color("8058b1"), 6)
	bar.add_theme_stylebox_override("grabber", thumb)
	bar.add_theme_stylebox_override("grabber_highlight", thumb)
	bar.add_theme_stylebox_override("grabber_pressed", _student_range_box(Color("512788"), 6))

func style_student_slider(slider: HSlider) -> void:
	style_setting_slider(slider, false)

func style_setting_slider(slider: HSlider, teacher: bool) -> void:
	var track := _student_range_box(Color("d7e4c9") if teacher else Color("d9c5eb"), 4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", _student_range_box(Color("55815a") if teacher else Color("8058b1"), 4))
	slider.add_theme_stylebox_override("grabber_area_highlight", _student_range_box(Color("285f40") if teacher else Color("693ab1"), 4))
	if teacher:
		var rim := Gradient.new()
		rim.offsets = PackedFloat32Array([0.0, 0.68, 0.78, 0.9, 1.0])
		rim.colors = PackedColorArray([Color("ffd870"), Color("eeb62d"), Color("285f40"), Color("285f40"), Color.TRANSPARENT])
		var thumb := GradientTexture2D.new()
		thumb.width = 20
		thumb.height = 20
		thumb.fill = GradientTexture2D.FILL_RADIAL
		thumb.fill_from = Vector2(0.5, 0.5)
		thumb.fill_to = Vector2(1.0, 0.5)
		thumb.gradient = rim
		for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
			slider.add_theme_icon_override(state, thumb)

func _student_range_box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	return box

func style_setting_switch(control: CheckButton, teacher: bool) -> void:
	var accent := Color("39734b") if teacher else Color("6741a5")
	var ink_color := Color("345637") if teacher else Color("44354e")
	if not teacher:
		control.add_theme_icon_override("checked", preload("res://assets/ui-icons/switch-on-student.png"))
		control.add_theme_icon_override("unchecked", preload("res://assets/ui-icons/switch-off-student.png"))
	control.add_theme_color_override("button_checked_color", Color.WHITE)
	control.add_theme_color_override("button_unchecked_color", Color.WHITE)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		control.add_theme_color_override(state, ink_color)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = accent
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(12)
	control.add_theme_stylebox_override("focus", focus)

func feedback_title(answer: Dictionary, with_symbol := true) -> String:
	var title: String
	if answer.get("timeout", false):
		title = TIMEOUT_TITLE
	elif not answer.has("correct"):
		title = PRACTICE_TITLE
	else:
		title = CORRECT_TITLE if answer.correct else REVIEW_TITLE
	if not with_symbol:
		return title
	var symbol: String = {"correct": "✓", "review": "↻", "neutral": "○"}[feedback_kind(answer)]
	return symbol + " " + title

func feedback_kind(answer: Dictionary) -> String:
	if answer.get("timeout", false):
		return "review"
	if not answer.has("correct"):
		return "neutral"
	return "correct" if answer.correct else "review"

func ink(kind: String) -> Color:
	return CORRECT if kind == "correct" else (REVIEW if kind == "review" else NEUTRAL)

func fill(kind: String) -> Color:
	return CORRECT_FILL if kind == "correct" else (REVIEW_FILL if kind == "review" else NEUTRAL_FILL)

func score_text(score: int, total: int) -> String:
	var points := "Iskor: %d sa %d" % [score, total]
	if total <= 0:
		return points
	return "%s (%d%%)" % [points, roundi(100.0 * score / total)]
