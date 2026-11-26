extends RefCounted
## Role weights live in EntryTheme; callers share variations, never stack them.
const THEME = preload("res://assets/EntryTheme.tres")
static var _oversampled: Dictionary = {}

static func base(font: Font) -> Font:
	while font is FontVariation:
		font = font.base_font
	return font

static func font(role := "body", oversampling := 0.0) -> FontVariation:
	var original := THEME.get_font(role, "Typography") as FontVariation
	if oversampling <= 0:
		return original
	var key := role + ":" + str(oversampling)
	if not _oversampled.has(key):
		var variation := original.duplicate() as FontVariation
		var typeface := base(original).duplicate() as FontFile
		typeface.oversampling = oversampling
		variation.base_font = typeface
		_oversampled[key] = variation
	return _oversampled[key]
