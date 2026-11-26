extends Button
## Proposal interaction feedback without changing container geometry or hover.
var password_field: LineEdit
var _restore_password_focus := false
var _resting: StyleBoxFlat
var _keyboard_focus := false

const FORWARD_ARROW := preload("res://assets/entry/role-arrow-green-v1.webp")

static func forward_icon(button: Button) -> void:
	button.icon = FORWARD_ARROW
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 24)
	button.add_theme_constant_override("h_separation", 9)

static func raised(button: Button, primary: bool, compact := false) -> void:
	var face := StyleBoxFlat.new()
	face.bg_color = Color("2b7047") if primary else Color("eaf6cc")
	face.border_color = Color("4d895d") if primary else Color("b7d688")
	face.shadow_color = Color("18482e") if primary else Color("91b76b")
	face.set_border_width_all(2)
	face.set_corner_radius_all(15 if compact else 20)
	face.set_content_margin_all(8 if compact else 12)
	face.content_margin_left = 12 if compact else 16
	face.content_margin_right = face.content_margin_left
	face.shadow_size = 1
	face.shadow_offset.y = 3 if compact else 5
	for state in ["normal", "hover"]:
		button.add_theme_stylebox_override(state, face)
	var disabled_face := face.duplicate() as StyleBoxFlat
	disabled_face.bg_color = Color("536d59") if primary else Color("e8ebde")
	disabled_face.border_color = Color("859484")
	disabled_face.shadow_offset.y = 1
	button.add_theme_stylebox_override("disabled", disabled_face)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("956513")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(17 if compact else 22)
	focus.set_expand_margin_all(2)
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		button.add_theme_color_override(state, Color("fffdf4") if primary else Color("345637"))

func _ready() -> void:
	_resting = get_theme_stylebox("normal") as StyleBoxFlat
	focus_entered.connect(_refresh_feedback)
	focus_exited.connect(_refresh_feedback)
	_refresh_feedback()

func _input(event: InputEvent) -> void:
	# Keep a pointer-operated password eye from dismissing the editing keyboard.
	# Keyboard activation retains normal Tab focus on the eye itself.
	if is_instance_valid(password_field) and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_restore_password_focus = not disabled and password_field.has_focus() and get_global_rect().has_point(event.position)
	if event is InputEventKey and event.pressed:
		_keyboard_focus = true
	elif event is InputEventMouseButton or event is InputEventScreenTouch:
		_keyboard_focus = false
	else:
		return
	_refresh_feedback()

func _shifted(style: StyleBoxFlat, distance: float) -> StyleBoxFlat:
	var result := style.duplicate() as StyleBoxFlat
	result.expand_margin_top = -distance
	result.expand_margin_bottom = distance
	result.content_margin_top += distance
	result.content_margin_bottom -= distance
	return result

func _refresh_feedback() -> void:
	if _resting == null or get_meta("teacher_motion", "none") == "none":
		return
	var reduced := bool(ProjectSettings.get_setting("accessibility/reduced_motion", false))
	var lift := has_focus() and _keyboard_focus
	var idle := _shifted(_resting, -2 if lift and not reduced else 0)
	if lift:
		idle.shadow_offset.y += 2
	for state in ["normal", "hover"]:
		add_theme_stylebox_override(state, idle)
	var primary: bool = get_meta("teacher_motion") == "primary"
	var pressed := _shifted(_resting, 0 if reduced else (3 if primary else 2))
	pressed.bg_color = _resting.bg_color.darkened(0.04)
	pressed.shadow_offset.y = 1 if primary else 0
	add_theme_stylebox_override("pressed", pressed)
	add_theme_stylebox_override("hover_pressed", pressed)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _restore_password_focus:
		_restore_password_focus = false
		call_deferred("_restore_editing_focus")

func _restore_editing_focus() -> void:
	if is_instance_valid(password_field) and password_field.editable:
		password_field.grab_focus()
