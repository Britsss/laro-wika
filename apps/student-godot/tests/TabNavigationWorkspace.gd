extends "res://scripts/LearningWorkspace.gd"
## Count refreshes without accessing a backend.
var refresh_count := 0

func refresh() -> void:
	refresh_count += 1
