extends Control
## Pending feedback lives outside the scrollable content.
const REVEAL_AFTER := 0.20
const PAPER := Color("fff8e7")
const Typography := preload("res://scripts/Typography.gd")
var accent: Color
var entry := false
var _message := ""
var _blocking := false
var _elapsed := 0.0
var _center: CenterContainer
var _status: PanelContainer
var _status_unit := 0.0


class StatusMark extends Control:
	var tint: Color
	var phase := 0.0

	func _ready() -> void:
		name = "ProgressMark"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		Motion.preference_changed.connect(_update_motion)
		_update_motion()

	func _update_motion() -> void:
		set_process(not Motion.reduced())
		queue_redraw()

	func _process(delta: float) -> void:
		if is_visible_in_tree() and Motion.active and not Motion.reduced():
			phase = fposmod(phase + delta * TAU, TAU)
			queue_redraw()

	func _draw() -> void:
		var radius := size.x * 0.37
		var thickness := size.x * 0.12
		var start := -PI / 2 if Motion.reduced() else phase - PI / 2
		draw_arc(size / 2, radius, 0, TAU, 48, tint.lerp(PAPER, 0.76), thickness, true)
		draw_arc(size / 2, radius, start, start + TAU * 0.68, 32, tint, thickness, true)


static func status_panel(message: String, tint: Color, unit := 1.0, announce := true) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.border_color = tint.lerp(PAPER, 0.65)
	style.set_border_width_all(maxi(1, roundi(unit)))
	style.set_corner_radius_all(roundi(18 * unit))
	style.set_content_margin_all(16 * unit)
	style.shadow_color = tint.lerp(PAPER, 0.82)
	style.shadow_size = maxi(1, roundi(2 * unit))
	style.shadow_offset.y = 2 * unit
	panel.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", roundi(12 * unit))
	panel.add_child(row)
	var mark := StatusMark.new()
	mark.tint = tint
	mark.custom_minimum_size = Vector2.ONE * 24 * unit
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)

	var words := Label.new()
	words.name = "ProgressMessage"
	words.text = message
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_color_override("font_color", tint.darkened(0.28))
	words.add_theme_font_size_override("font_size", roundi(16 * unit))
	words.add_theme_font_override("font", Typography.font("button", 2.0))
	row.add_child(words)
	if announce:
		words.accessibility_live = AccessibilityServer.LIVE_POLITE
	return panel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	accessibility_live = AccessibilityServer.LIVE_POLITE
	z_index = 5
	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(refresh_layout, CONNECT_DEFERRED)
	Motion.preference_changed.connect(_update_motion)
	hide()
	set_process(false)


func present(message: String, blocking: bool) -> void:
	if message == _message and blocking == _blocking:
		return
	_message = message
	_blocking = blocking
	_elapsed = 0.0
	accessibility_name = ""
	hide()
	_center.hide()
	if is_instance_valid(_status):
		_status.free()
	set_process(not message.is_empty())


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < REVEAL_AFTER:
		return
	if not visible:
		show()
		accessibility_name = _message
		refresh_layout()
	else:
		queue_redraw()
	if _blocking or Motion.reduced():
		set_process(false)


func _update_motion() -> void:
	if visible:
		queue_redraw()
		set_process(not _blocking and not Motion.reduced())


func _unit() -> float:
	var physical_scale := get_global_transform_with_canvas().get_scale().x * get_viewport().get_stretch_transform().get_scale().x
	return 1.0 / maxf(physical_scale, 0.01)


func refresh_layout() -> void:
	if visible and _blocking:
		_layout_status()
	queue_redraw()


func _layout_status() -> void:
	var unit := _unit()
	if not is_instance_valid(_status) or not is_equal_approx(unit, _status_unit):
		if is_instance_valid(_status):
			_status.free()
		_status = status_panel(_message, accent, unit, false)
		_status_unit = unit
		_center.add_child(_status)
	_status.custom_minimum_size.x = minf(size.x * 0.88, 320 * unit)
	if entry:
		var area := get_global_transform_with_canvas().affine_inverse() * KeyboardLayout.area_in(get_viewport())
		_center.offset_left = area.position.x
		_center.offset_top = area.position.y
		_center.offset_right = area.end.x - size.x
		_center.offset_bottom = area.end.y - size.y
	_center.show()


func _draw() -> void:
	if _blocking:
		draw_rect(Rect2(Vector2.ZERO, size), Color("30283a37"))
		return

	var unit := _unit()
	var stationary: bool = Motion.reduced() or not Motion.active
	var phase := 0.0 if stationary else fposmod(_elapsed - REVEAL_AFTER, 1.15) / 1.15
	var height := 3 * unit
	var segment := size.x * 0.28
	var left := (size.x - segment) * (0.5 if stationary else 0.5 - cos(phase * TAU) * 0.5)
	draw_rect(Rect2(0, 0, size.x, height), accent.lerp(PAPER, 0.78))
	draw_rect(Rect2(left, 0, segment, height), accent)
