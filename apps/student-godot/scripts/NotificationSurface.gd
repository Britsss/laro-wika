extends PanelContainer
## Canvas-native modal surface. It shares the confirmation signal interface used
## by workspace controllers without opening or resizing a platform window.
signal confirmed
signal canceled
const TYPE := preload("res://scripts/Typography.gd")
const MEDAL := preload("res://scripts/AchievementMedal.gd")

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
var indicator := Indicator.new()
var artwork := TextureRect.new()
var variant := "notice"
var cue := "info"
var accent: Color
var paper := Color("fffaf0")
var edge: Color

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
	indicator.name = "ModalIndicator"
	header.add_child(indicator)
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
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

func configure(spec: Dictionary, teacher: bool) -> void:
	title = spec.title
	dialog_text = spec.message
	variant = {"confirmation":"decision", "answer_feedback":"feedback", "achievement":"milestone"}.get(spec.kind, "notice")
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
	indicator.ink = ink
	indicator.tint = paper.lerp(ink, 0.14)
	indicator.cue = cue
	var achievement_id: String = spec.get("achievement_id", "")
	if variant == "milestone" and achievement_id in MEDAL.ARTWORK_IDS:
		artwork.texture = load("res://assets/workspace/badges/%s-earned.png" % achievement_id) as Texture2D
	artwork.visible = artwork.texture != null
	indicator.visible = not artwork.visible
	indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.vertical = variant == "milestone"
	if header.vertical:
		indicator.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		artwork.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	heading.name = "ModalTitle"
	heading.text = title
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if header.vertical else HORIZONTAL_ALIGNMENT_LEFT
	_format_label(heading, "heading", Color("223f30") if teacher else Color("392647"))
	description.name = "ModalMessage"
	description.text = dialog_text
	description.horizontal_alignment = heading.horizontal_alignment
	_format_label(description, "body", Color("435047") if teacher else Color("4f4259"))
	divider.visible = variant == "decision"
	divider.color = edge
	message_panel.visible = not dialog_text.is_empty()
	message_panel.add_theme_stylebox_override("panel", _box(paper.lerp(ink, 0.07) if variant == "feedback" else Color.TRANSPARENT, Color.TRANSPARENT, 12))
	ok_button_text = spec.get("action_text", "Isara")
	cancel_button_text = spec.get("cancel_text", "Kanselahin")
	secondary.visible = spec.has("cancel_text")
	GameAudio.tag_button(primary)
	_style_action(primary, ink if spec.get("destructive", false) else accent, true)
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
	shell.set_content_margin_all(18 * unit)
	shell.set_corner_radius_all(roundi(22 * unit))
	shell.set_border_width_all(ceili(unit))
	shell.border_width_top = ceili(3 * unit)
	shell.shadow_size = roundi(8 * unit)
	shell.shadow_offset.y = 4 * unit
	heading.add_theme_font_size_override("font_size", ceili((25 if variant in ["milestone", "feedback"] else 23) * unit))
	description.add_theme_font_size_override("font_size", ceili(17 * unit))
	for container in [layout, scroll_content, content, header, actions]:
		container.add_theme_constant_override("separation", ceili(12 * unit))
	var icon_height := 62 if variant == "milestone" else (46 if variant == "feedback" else 40)
	indicator.custom_minimum_size = Vector2.ONE * icon_height * unit
	artwork.custom_minimum_size = Vector2.ONE * 72 * unit
	divider.custom_minimum_size.y = unit
	var message_style := message_panel.get_theme_stylebox("panel") as StyleBoxFlat
	message_style.set_content_margin_all(12 * unit if variant == "feedback" else 0.0)
	message_style.set_corner_radius_all(roundi(12 * unit))
	actions.vertical = width < 400 * unit or not secondary.visible
	actions.move_child(secondary, 1 if actions.vertical else 0)
	for button in [primary, secondary]:
		button.custom_minimum_size.y = touch_height
		button.add_theme_font_size_override("font_size", ceili(16 * unit))
		for state in ["normal", "hover", "pressed", "focus"]:
			var style := button.get_theme_stylebox(state) as StyleBoxFlat
			style.set_content_margin_all(9 * unit)
			style.set_corner_radius_all(roundi(13 * unit))
			style.set_border_width_all(ceili((2 if state == "focus" else 1) * unit))
			if state == "focus":
				style.set_expand_margin_all(2 * unit)

func get_ok_button() -> Button:
	return primary

func get_cancel_button() -> Button:
	return secondary

class Indicator extends Control:
	var cue := "info"
	var ink := Color.WHITE
	var tint := Color.BLACK

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var side := minf(size.x, size.y)
		draw_set_transform(size / 2.0, 0, Vector2.ONE * side / 40.0)
		draw_circle(Vector2.ZERO, 19, tint, true, -1, true)
		match cue:
			"check":
				_line([Vector2(-9, 0), Vector2(-3, 6), Vector2(9, -6)])
			"session":
				draw_arc(Vector2(-3, -4), 5, PI, TAU, 16, ink, 2, true)
				draw_rect(Rect2(-11, -4, 16, 13), ink, false, 2)
				draw_circle(Vector2(7, 6), 7, tint, true, -1, true)
				_clock(Vector2(7, 6), 6)
			"pending", "timeout":
				_clock(Vector2.ZERO, 10)
			"connection":
				for radius in [8.0, 14.0]:
					draw_arc(Vector2(0, 8), radius, -2.45, -0.69, 18, ink, 2, true)
				draw_circle(Vector2(0, 8), 2, ink, true, -1, true)
			"caution":
				_line([Vector2(-9, 7), Vector2(0, -8), Vector2(9, 7), Vector2(-9, 7)])
				_line([Vector2(0, -2), Vector2(0, 1)])
				draw_circle(Vector2(0, 4), 1, ink, true, -1, true)
			"decision":
				_line([Vector2(-8, 8), Vector2(-8, -3), Vector2(7, -3)])
				_line([Vector2(2, -8), Vector2(7, -3), Vector2(2, 2)])
			"review":
				draw_arc(Vector2.ZERO, 8, -2.75, 2.65, 24, ink, 2, true)
				_line([Vector2(-9, -9), Vector2(-9, -2), Vector2(-2, -3)])
			"practice":
				_line([Vector2(0, -5), Vector2(-9, -8), Vector2(-9, 6), Vector2(0, 9), Vector2(9, 6), Vector2(9, -8), Vector2(0, -5), Vector2(0, 9)])
			"award":
				_line([Vector2(-6, 4), Vector2(-8, 13), Vector2(0, 9), Vector2(8, 13), Vector2(6, 4)])
				draw_circle(Vector2(0, -3), 10, tint, true, -1, true)
				draw_arc(Vector2(0, -3), 10, 0, TAU, 32, ink, 2, true)
				draw_circle(Vector2(0, -3), 3, ink, true, -1, true)
			"issue":
				_line([Vector2(0, -8), Vector2(0, 2)])
				draw_circle(Vector2(0, 8), 1.5, ink, true, -1, true)
			_:
				draw_circle(Vector2(0, -7), 1.5, ink, true, -1, true)
				_line([Vector2(0, -1), Vector2(0, 8)])

	func _clock(center: Vector2, radius: float) -> void:
		draw_arc(center, radius, 0, TAU, 24, ink, 2, true)
		_line([center + Vector2(0, -radius * 0.55), center, center + Vector2(radius * 0.45, 0)])

	func _line(points: PackedVector2Array) -> void:
		draw_polyline(points, ink, 2, true)
