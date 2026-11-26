extends Node
## One session-scoped presenter shared by entry screens and both native roles.
signal presented(spec: Dictionary)
const Surface := preload("res://scripts/NotificationSurface.gd")

var current: Surface
var active: Dictionary = {}
var queue: Array[Dictionary] = []
var delivered: Dictionary = {}
var _focus: WeakRef
var _scroll: ScrollContainer
var _shade: CanvasLayer
var _closing := false
var _fit_revision := 0
var proportional_modals := OS.has_feature("android")

func _ready() -> void:
	KeyboardLayout.changed.connect(_resize)
	get_viewport().gui_focus_changed.connect(_contain_focus)
	_shade = CanvasLayer.new()
	_shade.layer = 100
	var dim := ColorRect.new()
	dim.color = Color(0.15, 0.10, 0.20, 0.56)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.add_child(dim)
	add_child(_shade)
	_shade.hide()

func context(owner: Node) -> String:
	if "route" in owner:
		return str(owner.route) + ":" + str(owner.lesson.get("id", "")) + (":" + str(owner.page) if owner.route == "reader" else ":" + str(owner.question_index) if owner.route == "question" else "")
	if "screen" in owner:
		return str(owner.screen) + ":" + str(owner._layout_generation)
	return ""

func show_message(owner: Node, kind: String, heading: String, message: String, options := {}) -> void:
	if not is_instance_valid(owner) or not owner.is_inside_tree():
		return
	var spec: Dictionary = options.duplicate()
	spec.merge({"owner": weakref(owner), "context": context(owner), "kind": kind, "title": heading, "message": message})
	spec["key"] = str(owner.get_instance_id()) + ":" + str(spec.get("event", spec.context + ":" + kind + ":" + heading + ":" + message))
	if spec.get("once", false) and delivered.has(spec.key):
		return
	if active.get("key", "") == spec.key:
		return
	for waiting in queue:
		if waiting.key == spec.key:
			return
	queue.append(spec)
	_present.call_deferred()

func _valid(spec: Dictionary) -> bool:
	var owner = spec.owner.get_ref()
	return is_instance_valid(owner) and owner.is_inside_tree() and (spec.get("persistent", false) or context(owner) == spec.context)

func _process(_delta: float) -> void:
	if not active.is_empty() and (not _valid(active) or not is_instance_valid(current) or not current.visible):
		_close(false, false)

func reset() -> void:
	queue.clear()
	delivered.clear()
	_close(false, false)

func has_modal() -> bool:
	return not active.is_empty() or not queue.is_empty()

func back(system_back := false) -> bool:
	if not has_modal():
		return false
	if not active.is_empty() and not active.get("required", false):
		if system_back:
			GameAudio.play_cue("ui-back")
		_close(false, active.kind == "confirmation" or active.has("dismiss"))
	return true

func _present() -> void:
	if _closing:
		return
	if not active.is_empty():
		if _valid(active):
			return
		_close(false, false)
	while not queue.is_empty():
		var candidate: Dictionary = queue.pop_front()
		if _valid(candidate):
			active = candidate
			break
	if active.is_empty():
		return
	if active.get("once", false):
		delivered[active.key] = true
	var focused := get_viewport().gui_get_focus_owner()
	_focus = weakref(focused) if focused else null
	KeyboardLayout.hide_keyboard()
	var owner = active.owner.get_ref()
	var teacher: bool = owner.teacher if "teacher" in owner else not owner.student_role if "student_role" in owner else false
	current = Surface.new()
	current.configure(active, teacher)
	_scroll = current.scroll
	_shade.add_child(current)
	current.confirmed.connect(func(): _close(true))
	current.canceled.connect(func(): _close(false))
	_shade.show()
	current.show()
	_resize()
	_default_action().grab_focus()
	if active.kind == "achievement" and not Motion.reduced():
		Motion.reveal(current.artwork if current.artwork.visible else current.indicator, 0.16)
	presented.emit(active)

func _modal_unit_scale(canvas_scale: float) -> float:
	# The overlay lives in its own CanvasLayer, so apply the same Android
	# magnification as the workspace to all dialogs, including account entry.
	if proportional_modals:
		return 1.0 / preload("res://scripts/TeacherLayout.gd").workspace_magnification(canvas_scale)
	return canvas_scale

func _resize() -> void:
	if not is_instance_valid(current) or active.is_empty():
		return
	var canvas_scale := maxf(get_viewport().get_stretch_transform().get_scale().y, 0.01)
	var available := KeyboardLayout.area_in(get_viewport())
	var unit := 1.0 / _modal_unit_scale(canvas_scale)
	var margin := (Vector2(32, 32) * unit).min(available.size / 4)
	var max_size := (available.size - margin).min(Vector2(520, 480) * unit)
	var touch_height := ceilf(48.0 * maxf(unit, 1.0 / canvas_scale))
	current.apply_sizes(unit, touch_height, max_size.x)
	current.size = max_size
	current.position = available.position + (available.size - current.size) / 2
	_fit_revision += 1
	_fit_after_layout.call_deferred(current.get_instance_id(), _fit_revision, available, max_size, unit)

func _fit_after_layout(id: int, revision: int, available: Rect2, max_size: Vector2, unit: float) -> void:
	# Wrapped labels and buttons report their actual minimums after the width is set.
	for _pass in range(2):
		await get_tree().process_frame
		if not is_instance_valid(current) or current.get_instance_id() != id or revision != _fit_revision:
			return
		var padding: float = current.get_theme_stylebox("panel").get_minimum_size().y
		var gap: float = current.layout.get_theme_constant("separation")
		var actions_height: float = current.actions.get_combined_minimum_size().y
		var actions_parent: Control = current.scroll_content if max_size.y < padding + actions_height + 72 * unit else current.layout
		if current.actions.get_parent() != actions_parent:
			var focused := get_viewport().gui_get_focus_owner()
			current.actions.reparent(actions_parent, false)
			if focused == current.get_ok_button() or focused == current.get_cancel_button():
				focused.grab_focus()
		var content_height: float = current.content.get_combined_minimum_size().y
		current.size.y = minf(max_size.y, ceilf(padding + gap + content_height + actions_height + 2))
		current.position = available.position + (available.size - current.size) / 2

func _default_action() -> Button:
	if active.has("cancel_text") and not active.get("required", false):
		return current.get_cancel_button()
	return current.get_ok_button()


func _contain_focus(control: Control) -> void:
	if not _closing and not active.is_empty() and is_instance_valid(current) and is_instance_valid(control) and not current.is_ancestor_of(control):
		_default_action().grab_focus.call_deferred()

func _input(event: InputEvent) -> void:
	if active.is_empty():
		return
	if event.is_action_pressed("ui_cancel"):
		if not KeyboardLayout.dismiss():
			back(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		var focused := get_viewport().gui_get_focus_owner()
		if current.get_cancel_button().visible and focused == current.get_ok_button():
			current.get_cancel_button().grab_focus()
		else:
			current.get_ok_button().grab_focus()
		KeyboardLayout.reveal_control(_scroll, get_viewport().gui_get_focus_owner())
		get_viewport().set_input_as_handled()

func _close(accepted: bool, invoke := true) -> void:
	if active.is_empty() or _closing:
		return
	_closing = true
	var closing := active
	active = {}
	if is_instance_valid(current):
		current.hide()
		current.queue_free()
	current = null
	if is_instance_valid(_shade):
		_shade.hide()
	var focus_target = _focus.get_ref() if _focus else null
	if is_instance_valid(focus_target) and focus_target.is_inside_tree() and focus_target.is_visible_in_tree():
		focus_target.grab_focus()
	var callback: Callable = closing.get("action" if accepted else "cancel", closing.get("dismiss", Callable()))
	if invoke and _valid(closing) and callback.is_valid():
		callback.call()
	_closing = false
	_present.call_deferred()
