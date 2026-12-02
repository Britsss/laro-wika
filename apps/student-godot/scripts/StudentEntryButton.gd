extends RefCounted
## The student form is authored on a 720-unit canvas. Dialogs use viewport units.
const FORWARD := preload("res://assets/entry/role-arrow-v1.webp")
const BACK := preload("res://assets/entry/back-arrow-v1.webp")

static func style(button: Button, primary: bool, compact := false, dialog := false, outlined := false, unit := 1.0, destructive := false) -> void:
	# This control supplies its own press states; skip the generic Motion binding.
	button.set_meta("motion_bound", true)
	var factor := unit if dialog else 2.0
	var radius := (13 if compact else 17) * factor
	var depth := (3 if compact else (5 if primary else 3)) * factor
	var face := StyleBoxFlat.new()
	face.bg_color = Color("7644c6") if primary else Color("f1e8fc")
	face.border_color = Color("9566d5") if primary else Color("cbb1eb")
	var base_color := Color("512c91") if primary else Color("ad90cc")
	if destructive:
		face.bg_color = Color("a0333d")
		face.border_color = Color("ba555e")
		base_color = Color("72252e")
	face.set_corner_radius_all(roundi(radius))
	face.set_border_width_all(ceili(2 * factor))
	face.set_content_margin_all((5 if compact else 10) * factor)
	face.content_margin_left = (10 if compact else 14) * factor
	face.content_margin_right = face.content_margin_left
	if outlined:
		face.bg_color = Color("fffcf2")
		base_color = Color("cbbadc")
	var rim := 2.0 if outlined else depth
	var base_style := StyleBoxFlat.new()
	base_style.bg_color = base_color
	base_style.set_corner_radius_all(roundi(radius))
	base_style.set_content_margin_all(0)
	var base := button.get_node_or_null("ButtonBase") as Panel
	if base == null:
		base = Panel.new()
		base.name = "ButtonBase"
		base.mouse_filter = Control.MOUSE_FILTER_IGNORE
		base.show_behind_parent = true
		button.add_child(base)
		base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.button_down.connect(func(): base.get_meta("refresh_press").call())
	base.add_theme_stylebox_override("panel", base_style)
	base.offset_top = rim
	base.offset_bottom = rim
	for state in ["normal", "hover"]:
		button.add_theme_stylebox_override(state, face)
	var pressed := face.duplicate() as StyleBoxFlat
	var travel := rim - (1.0 if outlined else factor)
	pressed.bg_color = face.bg_color.darkened(0.07)
	var refresh_press := func():
		var reduced := Motion.reduced()
		var shift := 0.0 if reduced else travel
		pressed.border_width_top = face.border_width_top + (ceili(factor) if reduced else 0)
		pressed.border_color = base_color if reduced else face.border_color
		pressed.expand_margin_top = -shift
		pressed.expand_margin_bottom = shift
		pressed.content_margin_top = face.content_margin_top + shift
		pressed.content_margin_bottom = face.content_margin_bottom - shift
	refresh_press.call()
	base.set_meta("refresh_press", refresh_press)
	for state in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, pressed)
	var disabled := face.duplicate() as StyleBoxFlat
	disabled.bg_color = Color("e4d9ef")
	button.add_theme_stylebox_override("disabled", disabled)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(roundi(radius + 2 * factor) if dialog else roundi(radius + 2))
	focus.set_expand_margin_all(2 * factor)
	focus.set_border_width_all(ceili(2 * factor))
	focus.border_color = Color("956513")
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color("fffdf8") if primary else Color("513379"))
	button.add_theme_color_override("font_disabled_color", Color("655476"))
