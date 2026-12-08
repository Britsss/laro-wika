extends Node
## Software-keyboard geometry is sampled once and shared by the active surfaces.
signal changed

var height := 0
var _window_area := Rect2()
var _available := Rect2()
var _revision := 0
var _test_height := -1
var _android_window_size := Vector2.ZERO
var _android_screen_size := Vector2.ZERO
var _android_window_manager: JavaObject
var _android_decor: JavaObject

func _ready() -> void:
	if OS.has_feature("android") and Engine.has_singleton("AndroidRuntime"):
		var version := JavaClassWrapper.wrap("android.os.Build$VERSION")
		var activity = Engine.get_singleton("AndroidRuntime").getActivity()
		if version.SDK_INT >= 30 and activity:
			_android_window_manager = activity.getWindowManager()
			_android_decor = activity.getWindow().getDecorView()
	get_viewport().size_changed.connect(_sample)
	get_viewport().gui_focus_changed.connect(_focus_changed)
	_sample()

func _process(_delta: float) -> void:
	_sample()

func _sample() -> void:
	var keyboard := _test_height
	if keyboard < 0:
		keyboard = DisplayServer.virtual_keyboard_get_height() if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0
	var window := Rect2(Vector2.ZERO, Vector2(get_tree().root.size if DisplayServer.get_name() == "headless" else DisplayServer.window_get_size()))
	var screen := window
	var safe := window
	if OS.has_feature("android"):
		screen.size = Vector2(DisplayServer.screen_get_size())
		safe = Rect2(DisplayServer.get_display_safe_area())
		# Godot's Android screen and window size can both describe the render
		# surface. Take the keyboard edge from the full Android window instead.
		if window.size != _android_window_size or (keyboard > 0) != (height > 0):
			if _android_window_manager and _android_decor:
				var bounds = _android_window_manager.getCurrentWindowMetrics().getBounds()
				# Godot's reported keyboard height already excludes decor padding.
				_android_screen_size = Vector2(
					bounds.width() - _android_decor.getPaddingLeft() - _android_decor.getPaddingRight(),
					bounds.height() - _android_decor.getPaddingTop() - _android_decor.getPaddingBottom())
			elif keyboard == 0 or _android_screen_size.x != window.size.x:
				_android_screen_size = screen.size
			_android_window_size = window.size
		screen.size = screen.size.max(_android_screen_size)
	var full := usable_area(window, screen, safe, 0)
	var available := usable_area(window, screen, safe, keyboard)
	if keyboard == height and full == _window_area and available == _available:
		return
	height = keyboard
	_window_area = full
	_available = available
	changed.emit()
	request_reveal()

static func usable_area(window: Rect2, screen: Rect2, safe: Rect2, keyboard: int) -> Rect2:
	var area := window.intersection(safe) if safe.has_area() else window
	if not area.has_area():
		area = window
	if keyboard > 0:
		# Intersect with the keyboard's screen-space edge. A window already
		# shortened by Android ends at or above this edge.
		area.size.y = maxf(1, minf(area.end.y, screen.end.y - keyboard) - area.position.y)
	area.position -= window.position
	return area

func area_pixels(include_keyboard := true) -> Rect2:
	return _available if include_keyboard else _window_area

func area_in(viewport: Viewport, include_keyboard := true) -> Rect2:
	return viewport.get_stretch_transform().affine_inverse() * area_pixels(include_keyboard)

func dismiss() -> bool:
	if height == 0:
		return false
	if _test_height >= 0:
		_set_test_height(0)
	else:
		hide_keyboard()
	return true

func hide_keyboard() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()

func _set_test_height(value: int) -> void:
	_test_height = value
	_sample()

func _focus_changed(control: Control) -> void:
	if control is TextEdit and not control.caret_changed.is_connected(_caret_changed):
		control.caret_changed.connect(_caret_changed)
	if height == 0 and (control is LineEdit or control is TextEdit) and _pane_for(control):
		_reveal_desktop_focus.call_deferred(control.get_instance_id())
	request_reveal()

func _reveal_desktop_focus(field_id: int) -> void:
	var field := instance_from_id(field_id) as Control
	if height == 0 and is_instance_valid(field) and field.has_focus():
		reveal_control(_pane_for(field), field)

func _caret_changed() -> void:
	var field := get_viewport().gui_get_focus_owner() as TextEdit
	var scroll := _pane_for(field)
	if height > 0 and scroll and _field_rect(scroll, field).size.y > scroll.size.y:
		request_reveal()

func _input(event: InputEvent) -> void:
	if height > 0 and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_revision += 1

func request_reveal() -> void:
	_revision += 1
	var field := get_viewport().gui_get_focus_owner()
	if height > 0 and (field is LineEdit or field is TextEdit) and _pane_for(field):
		_reveal_after_layout(_revision, field.get_instance_id())

func register_pane(scroll: ScrollContainer) -> void:
	scroll.set_meta("keyboard_pane", true)
	scroll.scroll_started.connect(_cancel_reveal)
	scroll.get_v_scroll_bar().gui_input.connect(_scrollbar_input)

func _scrollbar_input(event: InputEvent) -> void:
	if height > 0 and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_cancel_reveal()

func _cancel_reveal() -> void:
	_revision += 1

func _pane_for(field: Control) -> ScrollContainer:
	var parent := field.get_parent() if is_instance_valid(field) else null
	while parent:
		if parent is ScrollContainer and parent.has_meta("keyboard_pane"):
			return parent
		parent = parent.get_parent()
	return null

func _reveal_after_layout(revision: int, field_id: int) -> void:
	# The frame and its nested containers settle on separate layout passes.
	await get_tree().process_frame
	await get_tree().process_frame
	var field := get_viewport().gui_get_focus_owner()
	if revision != _revision or height == 0 or not is_instance_valid(field) or field.get_instance_id() != field_id or not field.is_visible_in_tree():
		return
	var pane := _pane_for(field)
	if not pane:
		return
	var parent := field.get_parent()
	while parent and parent != pane:
		if parent is ScrollContainer:
			reveal_control(parent, field, true)
			await get_tree().process_frame
			if revision != _revision or not is_instance_valid(pane) or not is_instance_valid(field) or not is_instance_valid(parent):
				return
		parent = parent.get_parent()
	reveal_control(pane, field, true)

func _field_rect(scroll: ScrollContainer, control: Control) -> Rect2:
	var transform := scroll.get_global_transform_with_canvas().affine_inverse() * control.get_global_transform_with_canvas()
	return transform * Rect2(Vector2.ZERO, control.size)

func reveal_control(scroll: ScrollContainer, control: Control, editing := false) -> void:
	if not is_instance_valid(scroll) or not is_instance_valid(control) or not scroll.is_ancestor_of(control):
		return
	var target := _field_rect(scroll, control)
	var padding := minf(8, maxf(0, (scroll.size.y - target.size.y) / 2))
	var room := scroll.size.y - 2 * padding
	if editing and control is TextEdit and target.size.y > room:
		var caret: Vector2 = control.get_caret_draw_pos()
		var line := Rect2(Vector2(0, maxf(0, caret.y - control.get_line_height())), Vector2(control.size.x, control.get_line_height()))
		target = scroll.get_global_transform_with_canvas().affine_inverse() * control.get_global_transform_with_canvas() * line
	elif editing:
		var label := control.get_meta("keyboard_label") as Control if control.has_meta("keyboard_label") else null
		if is_instance_valid(label) and label.is_visible_in_tree() and scroll.is_ancestor_of(label):
			var with_label := target.merge(_field_rect(scroll, label))
			if with_label.size.y <= room:
				target = with_label
		for action in get_tree().get_nodes_in_group("keyboard_primary"):
			if scroll.is_ancestor_of(action) and action.is_visible_in_tree() and action.is_greater_than(control):
				var with_action := target.merge(_field_rect(scroll, action))
				if with_action.size.y <= room:
					target = with_action
				break
	if target.size.y > room or target.position.y < padding:
		scroll.scroll_vertical += floori(target.position.y - padding)
	elif target.end.y > scroll.size.y - padding:
		scroll.scroll_vertical += ceili(target.end.y - scroll.size.y + padding)

func compact_header(illustrated: Control, compact: Control, title: String, back: Callable, caption: String, teacher: bool) -> Control:
	if not is_instance_valid(illustrated):
		return compact
	if not is_instance_valid(compact):
		compact = preload("res://scripts/KeyboardHeader.gd").new()
		illustrated.get_parent().add_child(compact)
	var next_index := illustrated.get_index() + (1 if compact.get_index() > illustrated.get_index() else 0)
	illustrated.get_parent().move_child(compact, next_index)
	compact.update(title, back, caption, teacher)
	return compact

func set_compact(illustrated: Control, compact: Control, force_compact := false) -> void:
	if is_instance_valid(compact):
		compact.visible = force_compact or height > 0
		illustrated.visible = not compact.visible
		if compact.visible:
			compact.refresh_style()
