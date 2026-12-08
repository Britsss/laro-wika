extends Control
## Small deterministic ornaments and answer feedback.
const UiIcon := preload("res://scripts/UiIcon.gd")
const LEAF_OUTLINE := [
	Vector2(-8, 0), Vector2(-4, -4), Vector2(2, -5), Vector2(8, -2),
	Vector2(5, 2), Vector2(1, 4), Vector2(-4, 3),
]
const LEAF_COLORS := [Color("7b9d40"), Color("d9a545"), Color("9bb850")]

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
		_draw_leaves(unit)
	elif kind == "check":
		var point := Vector2(size.x - 20*unit, 18*unit)
		var dimensions := Vector2.ONE * 18 * unit
		draw_texture_rect(UiIcon.CHECK, Rect2(point - dimensions / 2.0, dimensions), false)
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

func _draw_leaves(unit: float) -> void:
	var lanes := [0.10, 0.61, 0.32, 0.86, 0.46, 0.19, 0.74, 0.92]
	var blade := PackedVector2Array(LEAF_OUTLINE)
	var outline := blade.duplicate()
	outline.append(blade[0])
	for i in range(lanes.size()):
		var duration := 7.0 + i % 4 * 0.9
		var progress := fposmod(elapsed / duration + float(i) / lanes.size(), 1.0)
		var flutter := progress * TAU * 2.0 + i
		var x := size.x * (float(lanes[i]) + sin(flutter) * 0.045)
		var y := lerpf(-18.0 * unit, size.y + 18.0 * unit, progress)
		var leaf_scale := unit * (1.15 + (i % 3) * 0.22)
		var leaf_color: Color = LEAF_COLORS[i % LEAF_COLORS.size()]
		leaf_color.a = 0.92
		draw_set_transform(Vector2(x, y), flutter * 0.45, Vector2(1, 0.8 + cos(flutter) * 0.2) * leaf_scale)
		draw_colored_polygon(blade, leaf_color)
		draw_polyline(outline, Color(0.25, 0.29, 0.12, 0.72), 0.8, true)
		draw_line(Vector2(-9, 1), Vector2(5, -1), Color(0.21, 0.27, 0.12, 0.65), 1.0, true)
	draw_set_transform(Vector2.ZERO)
