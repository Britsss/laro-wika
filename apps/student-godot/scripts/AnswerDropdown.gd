extends VBoxContainer
## Keep the answer rows in the same canvas and scroll area as the lesson form.

signal opened
signal item_selected(index: int)

const EntryTheme := preload("res://assets/EntryTheme.tres")
const Typography := preload("res://scripts/Typography.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")

var selected := -1
var trigger := Button.new()
var _panel := PanelContainer.new()
var _rows: Array[Button] = []
var _scroll: ScrollContainer
var _label: String


func _ready() -> void:
	_set_expanded(false)


func setup(label: String, index: int, scroll: ScrollContainer, font_size: int, ink: Color) -> void:
	_label = label
	_scroll = scroll
	add_theme_constant_override("separation", 0)
	trigger.name = "Trigger"
	trigger.toggle_mode = true
	trigger.add_to_group("workspace_targets")
	_style_text(trigger, font_size, ink)
	UiIcon.button(trigger, UiIcon.EXPANDED, 22, true)
	trigger.toggled.connect(_set_expanded)
	trigger.gui_input.connect(_on_trigger_input)
	add_child(trigger)

	_panel.name = "Choices"
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.add_theme_stylebox_override("panel", EntryTheme.get_stylebox("panel", "PopupMenu"))
	_panel.hide()
	add_child(_panel)
	var list := VBoxContainer.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_theme_constant_override("separation", 0)
	_panel.add_child(list)
	var row_surface := StyleBoxEmpty.new()
	for i in range(3):
		var row := Button.new()
		row.text = "Pagpipilian " + str(i + 1)
		row.toggle_mode = true
		_style_text(row, font_size, ink)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			row.add_theme_stylebox_override(state, row_surface)
		row.add_theme_stylebox_override("focus", EntryTheme.get_stylebox("hover", "PopupMenu"))
		row.pressed.connect(_choose.bind(i))
		row.gui_input.connect(_on_row_input.bind(i))
		list.add_child(row)
		_rows.append(row)
	_select(index)


func dismiss(restore_focus := false) -> bool:
	if not _panel.visible:
		return false
	trigger.set_pressed_no_signal(false)
	_set_expanded(false)
	if restore_focus:
		Motion.transfer_focus(trigger)
	return true


func _style_text(button: Button, font_size: int, ink: Color) -> void:
	button.custom_minimum_size.y = 48
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.set_meta("wrap_text", false)
	button.add_theme_font_override("font", Typography.font("body", 2.0))
	button.add_theme_font_size_override("font_size", font_size)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, ink)


func _select(index: int) -> void:
	selected = index if index >= 0 and index < _rows.size() else -1
	trigger.text = _rows[selected].text if selected >= 0 else ""
	trigger.accessibility_name = "%s, %s" % [_label, trigger.text] if selected >= 0 else _label
	for i in range(_rows.size()):
		_rows[i].set_pressed_no_signal(i == selected)
		UiIcon.button(_rows[i], UiIcon.CHECK if i == selected else UiIcon.UNSELECTED, 22)


func _choose(index: int) -> void:
	var changed := selected != index
	_select(index)
	dismiss(true)
	if changed:
		item_selected.emit(index)


func _set_expanded(expanded: bool) -> void:
	_panel.visible = expanded
	trigger.accessibility_description = "Nakabukas" if expanded else "Nakatiklop"
	set_process_input(expanded)
	if expanded:
		opened.emit()
		var row := _rows[maxi(selected, 0)]
		Motion.transfer_focus(row)
		_reveal_choice(row, true)


func _reveal_choice(row: Button, include_panel := false) -> void:
	await get_tree().process_frame
	if _panel.is_visible_in_tree() and row.has_focus():
		_scroll.ensure_control_visible(self if include_panel and size.y <= _scroll.size.y else row)


func _on_trigger_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		trigger.accept_event()
		trigger.button_pressed = true


func _on_row_input(event: InputEvent, index: int) -> void:
	if event.is_action_pressed("ui_cancel"):
		_rows[index].accept_event()
		dismiss(true)
		return
	var direction := int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true))
	if direction != 0:
		_rows[index].accept_event()
		var next := _rows[posmod(index + direction, _rows.size())]
		next.grab_focus()
		_reveal_choice(next)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		_close_after_focus_change.call_deferred()
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch:
		if not event.pressed:
			var local := get_global_transform_with_canvas().affine_inverse() * Vector2(event.position)
			if not Rect2(Vector2.ZERO, size).has_point(local):
				dismiss.call_deferred()


func _close_after_focus_change() -> void:
	if not is_inside_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not _panel.is_ancestor_of(focused):
		dismiss()
