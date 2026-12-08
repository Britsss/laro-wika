extends Button
## Proposal interaction feedback without changing container geometry or hover.
var password_field: LineEdit
var _restore_password_focus := false
var _resting: StyleBoxFlat
var _keyboard_focus := false
var _style_unit := 1.0

const UiIcon := preload("res://scripts/UiIcon.gd")

static func forward_icon(button: Button) -> void:
	UiIcon.button(button, UiIcon.FORWARD, 24, true)

static func raised(button: Button, primary: bool, compact := false, unit := 1.0, destructive := false) -> void:
	var face := StyleBoxFlat.new()
	face.bg_color = Color("2b7047") if primary else Color("eaf6cc")
	face.border_color = Color("4d895d") if primary else Color("b7d688")
	face.shadow_color = Color("18482e") if primary else Color("91b76b")
	if destructive:
		face.bg_color = Color("a0333d")
		face.border_color = Color("ba555e")
		face.shadow_color = Color("72252e")
	face.set_border_width_all(ceili(2 * unit))
	face.set_corner_radius_all(roundi((15 if compact else 20) * unit))
	face.set_content_margin_all((8 if compact else 12) * unit)
	face.content_margin_left = (12 if compact else 16) * unit
	face.content_margin_right = face.content_margin_left
	face.shadow_size = ceili(unit)
	face.shadow_offset.y = (3 if compact else 5) * unit
	for state in ["normal", "hover"]:
		button.add_theme_stylebox_override(state, face)
	var pressed := face.duplicate() as StyleBoxFlat
	pressed.bg_color = face.bg_color.darkened(0.06)
	pressed.shadow_offset.y = unit
	for state in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, pressed)
	var disabled_face := face.duplicate() as StyleBoxFlat
	disabled_face.bg_color = Color("536d59") if primary else Color("e8ebde")
	disabled_face.border_color = Color("859484")
	disabled_face.shadow_offset.y = unit
	button.add_theme_stylebox_override("disabled", disabled_face)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("956513")
	focus.set_border_width_all(ceili(2 * unit))
	focus.set_corner_radius_all(roundi((17 if compact else 22) * unit))
	focus.set_expand_margin_all(2 * unit)
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		button.add_theme_color_override(state, Color("fffdf4") if primary else Color("345637"))

func style_dialog(primary: bool, unit: float, destructive: bool) -> void:
	_style_unit = unit
	set_meta("teacher_motion", "primary" if primary else "secondary")
	raised(self, primary, true, unit, destructive)
	_resting = get_theme_stylebox("normal") as StyleBoxFlat
	_refresh_feedback()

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

static func offset_face(face: StyleBoxFlat, resting: StyleBox, distance: float) -> void:
	var resting_face := resting as StyleBoxFlat
	face.expand_margin_top = (resting_face.expand_margin_top if resting_face else 0.0) - distance
	face.expand_margin_bottom = (resting_face.expand_margin_bottom if resting_face else 0.0) + distance
	face.content_margin_top = resting.get_margin(SIDE_TOP) + distance
	face.content_margin_bottom = resting.get_margin(SIDE_BOTTOM) - distance

func _refresh_feedback() -> void:
	if _resting == null or get_meta("teacher_motion", "none") == "none":
		return
	var reduced := bool(ProjectSettings.get_setting("accessibility/reduced_motion", false))
	var lift := has_focus() and _keyboard_focus
	var idle := _resting.duplicate() as StyleBoxFlat
	offset_face(idle, _resting, -2 * _style_unit if lift and not reduced else 0)
	if lift:
		idle.shadow_offset.y += 2 * _style_unit
	for state in ["normal", "hover"]:
		add_theme_stylebox_override(state, idle)
	var primary: bool = get_meta("teacher_motion") == "primary"
	var pressed := _resting.duplicate() as StyleBoxFlat
	offset_face(pressed, _resting, 0 if reduced else (3 if primary else 2) * _style_unit)
	pressed.bg_color = _resting.bg_color.darkened(0.04)
	pressed.shadow_offset.y = _style_unit if primary else 0
	add_theme_stylebox_override("pressed", pressed)
	add_theme_stylebox_override("hover_pressed", pressed)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _restore_password_focus:
		_restore_password_focus = false
		call_deferred("_restore_editing_focus")

func _restore_editing_focus() -> void:
	if is_instance_valid(password_field) and password_field.editable:
		password_field.grab_focus()
