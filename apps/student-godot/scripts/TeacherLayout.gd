extends RefCounted
## Keep the 414-unit teacher artwork proportional to the 720-unit app canvas.
## A physical scale floor preserves 44px touch targets on narrow windows.
static func apply(frame: Control) -> void:
	var canvas := frame.get_viewport().get_stretch_transform().get_scale()
	var area := KeyboardLayout.area_pixels()
	var magnification := workspace_magnification(canvas.x)
	frame.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	frame.scale = Vector2.ONE * magnification / canvas
	frame.size = area.size / magnification
	frame.position = KeyboardLayout.area_in(frame.get_viewport()).position

static func workspace_magnification(canvas_scale: float) -> float:
	return maxf(1.0, canvas_scale * 720.0 / 414.0)
