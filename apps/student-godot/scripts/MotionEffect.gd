extends Control
## Small deterministic ornaments; no textures, particles, input, or service data.
var kind := "leaves"
var elapsed := 0.0
var motion: Node
var bob_offset := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	motion = get_node("/root/Motion")
	motion.preference_changed.connect(_preference)
	_preference()

func _preference() -> void:
	visible = not motion.reduced() or kind == "check"
	if kind == "bob" and motion.reduced():
		get_parent().position.y -= bob_offset
		bob_offset = 0
	queue_redraw()

func _process(delta: float) -> void:
	if not motion.active:
		return
	if motion.reduced():
		if kind in ["burst", "sparkle", "check", "logo"]:
			elapsed += delta
			if elapsed > 0.7:
				queue_free()
		return
	elapsed += delta
	if kind == "bob":
		var next: float = sin(elapsed * TAU / 6.0) * motion.units(self, 2)
		get_parent().position.y += next - bob_offset
		bob_offset = next
	if kind in ["burst", "sparkle", "check", "logo"] and elapsed > (0.7 if kind == "burst" else 0.45):
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(motion):
		return
	var unit: float = motion.units(self, 1)
	if kind == "leaves":
		for i in range(3):
			var progress := fmod(elapsed / (14.0 + i * 3) + i * 0.32, 1.0)
			# Confine motion to the outer edges, leaving central copy clear.
			var x := size.x * (0.04 if i % 2 == 0 else 0.96) + sin(progress * TAU) * 4 * unit
			var point := Vector2(x, size.y * progress)
			draw_colored_polygon(PackedVector2Array([point + Vector2(-3,-2)*unit, point + Vector2(4,-4)*unit, point + Vector2(2,3)*unit, point + Vector2(-3,4)*unit]), Color(0.48,0.65,0.25,0.42))
	elif kind == "check":
		var point := Vector2(size.x - 20*unit, 18*unit)
		draw_polyline(PackedVector2Array([point+Vector2(-7,0)*unit,point+Vector2(-2,5)*unit,point+Vector2(8,-7)*unit]), Color("39734b"), 3*unit, true)
	elif kind == "logo":
		var color := Color(1, 0.96, 0.65, sin(PI * clampf(elapsed / 0.45, 0, 1)) * 0.8)
		for origin in [Vector2(0.84,0.06), Vector2(0.96,0.13)]:
			var point: Vector2 = origin * size
			draw_line(point - Vector2(3,0)*unit, point + Vector2(3,0)*unit, color, 2*unit, true)
			draw_line(point - Vector2(0,4)*unit, point + Vector2(0,4)*unit, color, 2*unit, true)
	elif kind in ["burst", "sparkle"]:
		var count := 8 if kind == "burst" else 4
		var progress := clampf(elapsed / 0.7, 0, 1)
		for i in range(count):
			var angle := TAU*i/count
			var point := Vector2(size.x - 32*unit, 28*unit) + Vector2(cos(angle), sin(angle)) * (5 + 22*progress)*unit
			var color := Color("d9a335") if i%2 == 0 else Color("9163bd")
			color.a = 1-progress
			draw_line(point-Vector2(3,0)*unit, point+Vector2(3,0)*unit, color, 2*unit, true)
			draw_line(point-Vector2(0,3)*unit, point+Vector2(0,3)*unit, color, 2*unit, true)
