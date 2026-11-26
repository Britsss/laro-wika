extends Control
## Text-paired badge artwork with a procedural fallback for other definitions.
const ARTWORK_IDS := ["reading_1", "reading_3", "reading_5", "activity_1", "activity_3", "activity_5"]

var achievement_id := ""
var earned := false
var reading := true
var tier := 1
var artwork: Texture2D

func _ready() -> void:
	custom_minimum_size = Vector2(78, 92)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if achievement_id in ARTWORK_IDS:
		var state := "earned" if earned else "locked"
		var path := "res://assets/workspace/badges/%s-%s.png" % [achievement_id, state]
		artwork = load(path) as Texture2D
	resized.connect(queue_redraw)

func _draw() -> void:
	if artwork:
		var side := minf(custom_minimum_size.x, size.x)
		var dimensions := Vector2.ONE * side
		draw_texture_rect(artwork, Rect2((size - dimensions) / 2.0, dimensions), false)
		return
	var center := Vector2(size.x / 2, 36)
	var edge := Color("6741a5") if earned else Color("a69baf")
	var fill := Color("ffe3a0") if earned else Color("eee8ee")
	draw_colored_polygon(PackedVector2Array([center+Vector2(-23,18),center+Vector2(-7,16),center+Vector2(-4,51),center+Vector2(-16,44),center+Vector2(-27,49)]), edge)
	draw_colored_polygon(PackedVector2Array([center+Vector2(7,16),center+Vector2(23,18),center+Vector2(27,49),center+Vector2(16,44),center+Vector2(4,51)]), edge)
	draw_circle(center, 32, fill)
	draw_arc(center, 32, 0, TAU, 48, edge, 3, true)
	if reading:
		for direction in [-1,1]:
			var points := PackedVector2Array([center+Vector2(0,-9),center+Vector2(19*direction,-14),center+Vector2(19*direction,10),center+Vector2(0,15)])
			draw_colored_polygon(points, edge)
		draw_line(center+Vector2(0,-8),center+Vector2(0,14),fill,2,true)
	else:
		var star := PackedVector2Array()
		for i in range(10):
			var angle := -PI/2 + i*PI/5
			star.append(center+Vector2(cos(angle),sin(angle))*(19 if i%2==0 else 9))
		draw_colored_polygon(star,edge)
	for i in range(tier):
		draw_circle(center+Vector2((i-(tier-1)/2.0)*9,24),2,edge)
