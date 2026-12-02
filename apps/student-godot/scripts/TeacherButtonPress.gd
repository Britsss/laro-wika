extends Node
## Prepare the held style once per layout or preference change. Button owns the draw state.

const TeacherControl := preload("res://scripts/TeacherControl.gd")

var _button: Button


func _ready() -> void:
	_button = get_parent() as Button
	Motion.preference_changed.connect(refresh)
	get_viewport().size_changed.connect(refresh, CONNECT_DEFERRED)
	refresh()


func refresh() -> void:
	if not is_inside_tree():
		return
	var normal := _button.get_theme_stylebox("normal")
	var pressed := _button.get_theme_stylebox("pressed") as StyleBoxFlat
	if pressed == null:
		return
	var held := pressed.duplicate() as StyleBoxFlat
	var face := normal as StyleBoxFlat
	var depth := maxf(0.0, face.shadow_offset.y) if face and face.shadow_size > 0 else 0.0
	var travel := minf(depth, Motion.units(_button, 4.0)) if depth > 0.0 else Motion.units(_button, 2.0)
	var distance := 0.0 if Motion.reduced() else minf(travel, normal.get_margin(SIDE_BOTTOM))
	TeacherControl.offset_face(held, normal, distance)
	if depth > 0.0:
		held.shadow_color = face.shadow_color
		held.shadow_size = face.shadow_size
		held.shadow_offset = Vector2(face.shadow_offset.x, maxf(0.0, depth - travel))
	_button.begin_bulk_theme_override()
	_button.add_theme_stylebox_override("pressed", held)
	_button.add_theme_stylebox_override("hover_pressed", held)
	_button.end_bulk_theme_override()
