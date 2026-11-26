extends "res://scripts/LearningWorkspace.gd"
## Delay an empty class list so the first-load screen can be inspected.
func _teacher_transport(_payload: Dictionary) -> Dictionary:
	await get_tree().create_timer(0.3).timeout
	return {"classes":[]}
