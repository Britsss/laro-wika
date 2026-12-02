extends Node
## Device-local presentation only. Never owns account or learning state.
signal preference_changed
const ENTRANCE := 0.30
const NAVIGATION := 0.18
const READER := 0.12
const GLOSSARY := 0.14
const PRESS := 0.10
const SETTINGS_PATH := "user://motion.cfg"
const TeacherButtonPress := preload("res://scripts/TeacherButtonPress.gd")
var seen: Dictionary = {}
var active := true
var transitions: Array[Tween] = []
var _menu_keyboard_focus := false
var _keyboard_focus := false

func track(tween: Tween) -> void:
	transitions = transitions.filter(func(item: Tween): return item.is_valid())
	transitions.append(tween)

func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		ProjectSettings.set_setting("accessibility/reduced_motion", bool(config.get_value("motion", "reduced", false)))
	get_tree().node_added.connect(_added)

func reduced() -> bool:
	return bool(ProjectSettings.get_setting("accessibility/reduced_motion", false))

func set_reduced(value: bool, persist := true) -> void:
	ProjectSettings.set_setting("accessibility/reduced_motion", value)
	if value:
		for tween in transitions.duplicate():
			if tween.is_valid():
				tween.custom_step(60)
	if persist:
		var config := ConfigFile.new()
		config.set_value("motion", "reduced", value)
		config.save(SETTINGS_PATH)
	preference_changed.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		active = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		active = true

func toggle(parent: Control, compact := false, teacher := false) -> CheckButton:
	var control := CheckButton.new()
	control.name = "ReducedMotion"
	control.text = "Bawasan ang galaw"
	control.accessibility_name = control.text
	control.button_pressed = reduced()
	Presentation.style_setting_switch(control, teacher)
	control.toggled.connect(func(value: bool): set_reduced(value))
	parent.add_child(control)
	var id := control.get_instance_id()
	var fit := func():
		var target := instance_from_id(id) as CheckButton
		if not is_instance_valid(target) or not target.is_inside_tree():
			return
		var unit := Presentation.display_unit(target)
		target.custom_minimum_size.y = maxf(48 * unit, 48 if compact else 72)
		target.add_theme_font_size_override("font_size", maxi(ceili(16 * unit), 19 if compact else 24))
	fit.call()
	KeyboardLayout.changed.connect(fit, CONNECT_DEFERRED)
	var sync := func(): control.set_pressed_no_signal(reduced())
	preference_changed.connect(sync)
	control.tree_exiting.connect(func():
		preference_changed.disconnect(sync)
		KeyboardLayout.changed.disconnect(fit), CONNECT_ONE_SHOT)
	return control

func _added(node: Node) -> void:
	if node is Button or node is ScrollBar or node is PopupMenu:
		var id := node.get_instance_id()
		var update_theme := _queue_without_hover.bind(id)
		if not node.theme_changed.is_connected(update_theme):
			node.theme_changed.connect(update_theme)
			if node is PopupMenu:
				node.add_to_group("native_hover_menus")
				node.about_to_popup.connect(update_theme)
				node.window_input.connect(_input)
		_without_hover.call_deferred(id)
	if node is Button:
		_bind.call_deferred(node.get_instance_id())

func _queue_without_hover(id: int) -> void:
	_without_hover.call_deferred(id)

func _input(event: InputEvent) -> void:
	note_focus_input(event)
	var keyboard := _menu_keyboard_focus
	if event is InputEventMouseMotion or event is InputEventMouseButton or event is InputEventScreenTouch:
		keyboard = false
	elif event is InputEventKey and event.pressed:
		keyboard = true
	if keyboard == _menu_keyboard_focus:
		return
	_menu_keyboard_focus = keyboard
	for menu in get_tree().get_nodes_in_group("native_hover_menus"):
		_without_hover(menu.get_instance_id())

func note_focus_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		_keyboard_focus = false
	elif (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion) and event.is_pressed():
		_keyboard_focus = true

func transfer_focus(target: Control) -> void:
	if is_instance_valid(target) and target.is_inside_tree():
		target.grab_focus(target is BaseButton and not _keyboard_focus)

func refresh_teacher_press(button: Button) -> void:
	var feedback := button.get_node_or_null("TeacherButtonPress") as TeacherButtonPress
	if feedback:
		feedback.refresh()

func _without_hover(id: int) -> void:
	var target = instance_from_id(id)
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	if target is PopupMenu:
		# PopupMenu shares its hover surface with keyboard selection. Retain
		# that indicator for keyboard input while suppressing pointer feedback.
		if not target.has_meta("no_hover_empty"):
			target.set_meta("no_hover_empty", StyleBoxEmpty.new())
		var empty: StyleBox = target.get_meta("no_hover_empty")
		var current: StyleBox = target.get_theme_stylebox("hover")
		if current != empty:
			target.set_meta("no_hover_keyboard", current)
		var desired: StyleBox = target.get_meta("no_hover_keyboard") if _menu_keyboard_focus else empty
		if current != desired:
			target.add_theme_stylebox_override("hover", desired)
		for state in ["font_hover_color", "font_accelerator_color"]:
			if target.get_theme_color(state) != target.get_theme_color("font_color"):
				target.add_theme_color_override(state, target.get_theme_color("font_color"))
		return
	# Match both resting and held states, including controls using Godot's
	# default theme. Reapply when a screen changes its local styling.
	var styles := {"hover": "normal", "hover_pressed": "pressed"} if target is Button else {"grabber_highlight": "grabber"}
	for state in styles:
		var resting: StyleBox = target.get_theme_stylebox(styles[state])
		if target.get_theme_stylebox(state) != resting:
			target.add_theme_stylebox_override(state, resting)
	if target is ScrollBar:
		for part in ["increment", "decrement"]:
			var resting: Texture2D = target.get_theme_icon(part)
			if target.get_theme_icon(part + "_highlight") != resting:
				target.add_theme_icon_override(part + "_highlight", resting)
	if target is Button:
		# Godot calls the idle icon color icon_normal_color, not icon_color.
		# Focus colors otherwise take precedence only while the pointer is out;
		# keep the focus outline, with stable text and icon colors underneath.
		var colors := {
			"font_hover_color": "font_color", "font_focus_color": "font_color",
			"font_hover_pressed_color": "font_pressed_color",
			"icon_hover_color": "icon_normal_color", "icon_focus_color": "icon_normal_color",
			"icon_hover_pressed_color": "icon_pressed_color",
		}
		for state in colors:
			var resting: Color = target.get_theme_color(colors[state])
			if target.get_theme_color(state) != resting:
				target.add_theme_color_override(state, resting)

func _bind(id: int) -> void:
	var target := instance_from_id(id) as Button
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	if target.has_meta("teacher_workspace_press"):
		# Toggle buttons own their selected styles. Retain native draw states.
		var has_content := not target.text.is_empty() or target.icon != null
		if not target.toggle_mode and has_content and not target.has_node("TeacherButtonPress"):
			var feedback := TeacherButtonPress.new()
			feedback.name = "TeacherButtonPress"
			target.add_child(feedback, false, Node.INTERNAL_MODE_BACK)
		return
	if target.has_meta("motion_bound") or target.has_meta("student_tab_press"):
		return
	# Existing custom controls already supply fixed-target press feedback.
	if target.get_script() != null or target.get_parent() is LineEdit or target.text.is_empty():
		return
	target.set_meta("motion_bound", true)
	var normal := target.get_theme_stylebox("normal") as StyleBoxFlat
	if normal == null:
		return
	var pressed := normal.duplicate() as StyleBoxFlat
	var resting := normal.duplicate() as StyleBoxFlat
	var settle := func():
		if reduced():
			for surface in [resting, pressed]:
				surface.content_margin_top = normal.content_margin_top
				surface.content_margin_bottom = normal.content_margin_bottom
				surface.expand_margin_top = normal.expand_margin_top
				surface.expand_margin_bottom = normal.expand_margin_bottom
	preference_changed.connect(settle)
	target.tree_exiting.connect(func(): preference_changed.disconnect(settle), CONNECT_ONE_SHOT)
	target.add_theme_stylebox_override("normal", resting)
	target.add_theme_stylebox_override("hover", resting)
	target.add_theme_stylebox_override("pressed", pressed)
	target.button_down.connect(func():
		if target.has_meta("motion_press"):
			var previous: Tween = target.get_meta("motion_press")
			if previous.is_valid():
				previous.kill()
		if not reduced():
			pressed.content_margin_top = normal.content_margin_top + units(target, 2)
			pressed.content_margin_bottom = normal.content_margin_bottom - units(target, 2)
			resting.content_margin_top = pressed.content_margin_top
			resting.content_margin_bottom = pressed.content_margin_bottom
			resting.expand_margin_top = -units(target, 2)
			resting.expand_margin_bottom = units(target, 2)
			pressed.expand_margin_top = resting.expand_margin_top
			pressed.expand_margin_bottom = resting.expand_margin_bottom
		pressed.bg_color = normal.bg_color.darkened(0.04))
	target.button_up.connect(func():
		var tween := target.create_tween().set_parallel()
		target.set_meta("motion_press", tween)
		track(tween)
		tween.tween_property(pressed, "content_margin_top", normal.content_margin_top, PRESS)
		tween.tween_property(pressed, "content_margin_bottom", normal.content_margin_bottom, PRESS)
		tween.tween_property(resting, "content_margin_top", normal.content_margin_top, PRESS)
		tween.tween_property(resting, "content_margin_bottom", normal.content_margin_bottom, PRESS)
		for surface in [resting, pressed]:
			tween.tween_property(surface, "expand_margin_top", normal.expand_margin_top, PRESS)
			tween.tween_property(surface, "expand_margin_bottom", normal.expand_margin_bottom, PRESS))

func units(target: Control, pixels: float) -> float:
	return pixels / maxf(target.get_global_transform_with_canvas().get_scale().x, 0.01)

func deferred_reveal(id: int, duration := NAVIGATION, rise := 0.0) -> void:
	var target := instance_from_id(id) as Control
	if is_instance_valid(target):
		reveal(target, duration, rise)

func reveal(target: Control, duration := NAVIGATION, rise := 0.0) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	if target.has_meta("motion_reveal"):
		var previous: Tween = target.get_meta("motion_reveal")
		if previous.is_valid():
			previous.kill()
	target.modulate.a = 0
	var tween := target.create_tween().set_parallel()
	target.set_meta("motion_reveal", tween)
	track(tween)
	tween.tween_property(target, "modulate:a", 1.0, minf(duration, 0.10) if reduced() else duration)
	if rise > 0 and not reduced() and not target.get_parent() is Container:
		var origin := target.position
		target.position.y += units(target, rise)
		tween.tween_property(target, "position", origin, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func claim(key: String) -> bool:
	if key.is_empty() or seen.has(key):
		return false
	seen[key] = true
	return true

func effect(parent: Control, kind: String, key := "") -> Control:
	if not key.is_empty() and not claim(key):
		return null
	var visual := preload("res://scripts/MotionEffect.gd").new()
	visual.kind = kind
	parent.add_child(visual)
	return visual

func pop(target: Control) -> void:
	if reduced():
		return
	target.pivot_offset = target.size / 2
	var tween := target.create_tween()
	track(tween)
	tween.tween_property(target, "scale", Vector2.ONE * 1.04, 0.08)
	tween.tween_property(target, "scale", Vector2.ONE, 0.14)

func emphasize(target: Control) -> void:
	reveal(target, 0.18)
	# A short warm border, without flashing or moving the error text.
	var existing := target.get_theme_stylebox("normal") as StyleBoxFlat
	if existing == null:
		existing = StyleBoxFlat.new()
		existing.bg_color = Color("fff0df")
		existing.set_border_width_all(2)
		existing.set_corner_radius_all(10)
		existing.content_margin_left = 10
		existing.content_margin_right = 10
		existing.content_margin_top = 6
		existing.content_margin_bottom = 6
		existing.border_color = Color("ddb898")
	if existing:
		var border := existing.duplicate() as StyleBoxFlat
		target.add_theme_stylebox_override("normal", border)
		border.border_color = Color("b77e37")
		target.create_tween().tween_property(border, "border_color", existing.border_color, 0.1 if reduced() else 0.3)
