extends Control
## Text-paired badge artwork with a category-matched fallback.
const ARTWORK_IDS := ["reading_1", "reading_3", "reading_5", "activity_1", "activity_3", "activity_5"]

const GAME_ARTWORK_IDS := ["flashcard_1", "flashcard_3", "timed_1", "story_1", "matching_1", "sentence_1"]
const MILESTONE_ATLAS_PATH := "res://assets/workspace/badges/milestone-medals.png"
const GAME_ATLAS_PATH := "res://assets/workspace/badges/game-medals.png"
const COLLECTION_ATLAS_PATH := "res://assets/workspace/badges/collection-medals.png"
const COLLECTION_FAMILIES := ["written", "spoken", "variety", "lesson_pair", "activity", "flashcard"]
const EXTENDED_TIERS := {
	"reading":[10, 15, 20], "activity":[10, 15], "flashcard":[5, 10],
	"timed":[3, 5], "story":[3, 5], "matching":[3, 5], "sentence":[3, 5],
	"written":[1, 3], "spoken":[1, 3], "variety":[3, 5, 7], "lesson_pair":[3, 8],
}
const EXTENDED_BASES := {
	"reading":"reading_5", "timed":"timed_1", "story":"story_1",
	"matching":"matching_1", "sentence":"sentence_1",
}
const CELL_SIZE := 512

var achievement_id := ""
var earned := false
var reading := true
var tier := 1
var icon_size := 78
var artwork: Texture2D

func _ready() -> void:
	custom_minimum_size = Vector2(icon_size, icon_size + 14)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork = badge_texture(achievement_id)
	if artwork == null:
		var threshold: int = [1, 3, 5][clampi(tier, 1, 3) - 1]
		var fallback := "%s_%d" % ["reading" if reading else "activity", threshold]
		artwork = badge_texture(fallback)
	resized.connect(queue_redraw)

static func badge_texture(id: String) -> Texture2D:
	var index := ARTWORK_IDS.find(id)
	var atlas_path := MILESTONE_ATLAS_PATH
	if index < 0:
		index = GAME_ARTWORK_IDS.find(id)
		atlas_path = GAME_ATLAS_PATH
	if index < 0 and milestone_number(id) > 0:
		var family := id.rsplit("_", true, 1)[0]
		if EXTENDED_BASES.has(family):
			return badge_texture(EXTENDED_BASES[family])
		index = COLLECTION_FAMILIES.find(family)
		atlas_path = COLLECTION_ATLAS_PATH
	if index < 0:
		return null
	var atlas := load(atlas_path) as Texture2D
	if atlas == null:
		return null
	var tile := AtlasTexture.new()
	tile.atlas = atlas
	tile.region = Rect2(index % 3 * CELL_SIZE, floori(index / 3.0) * CELL_SIZE, CELL_SIZE, CELL_SIZE)
	tile.filter_clip = true
	return tile

static func milestone_number(id: String) -> int:
	var parts := id.rsplit("_", true, 1)
	if parts.size() < 2 or not parts[1].is_valid_int():
		return 0
	var threshold := parts[1].to_int()
	return threshold if threshold in EXTENDED_TIERS.get(parts[0], []) else 0

func _draw() -> void:
	if not artwork:
		return
	var side := minf(custom_minimum_size.x, size.x)
	var dimensions := Vector2.ONE * side
	var tint := Color.WHITE if earned else Color(1, 1, 1, 0.36)
	draw_texture_rect(artwork, Rect2((size - dimensions) / 2.0, dimensions), false, tint)
	var milestone := milestone_number(achievement_id)
	if milestone > 0:
		var center := size / 2.0 + Vector2(side * 0.29, side * 0.30)
		var radius := side * 0.17
		var opacity := 1.0 if earned else 0.58
		draw_circle(center, radius + 2.0, Color(0.98, 0.79, 0.36, opacity), true, -1.0, true)
		draw_circle(center, radius, Color(0.26, 0.10, 0.31, opacity), true, -1.0, true)
		var caption := str(milestone)
		var font := ThemeDB.fallback_font
		var font_size := roundi(side * 0.21)
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
		draw_string(font, center + Vector2(-width / 2.0, baseline), caption,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 0.90, 0.64, opacity))
