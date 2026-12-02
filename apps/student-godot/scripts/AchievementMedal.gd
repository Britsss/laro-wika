extends Control
## Text-paired badge artwork with a category-matched fallback.
const ARTWORK_IDS := ["reading_1", "reading_3", "reading_5", "activity_1", "activity_3", "activity_5"]

var achievement_id := ""
var earned := false
var reading := true
var tier := 1
var artwork: Texture2D

func _ready() -> void:
	custom_minimum_size = Vector2(78, 92)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art_id := achievement_id
	if art_id not in ARTWORK_IDS:
		var threshold: int = [1, 3, 5][clampi(tier, 1, 3) - 1]
		art_id = "%s_%d" % ["reading" if reading else "activity", threshold]
	var state := "earned" if earned else "locked"
	artwork = load("res://assets/workspace/badges/%s-%s.png" % [art_id, state]) as Texture2D
	resized.connect(queue_redraw)

func _draw() -> void:
	if not artwork:
		return
	var side := minf(custom_minimum_size.x, size.x)
	var dimensions := Vector2.ONE * side
	draw_texture_rect(artwork, Rect2((size - dimensions) / 2.0, dimensions), false)
