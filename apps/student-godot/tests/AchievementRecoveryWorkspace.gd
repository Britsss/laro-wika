extends "res://scripts/LearningWorkspace.gd"
## Source-only request adapter for deterministic unknown-outcome recovery tests.
var replies: Array = []
var requests: Array = []

func request(payload: Dictionary, _accounts := false) -> Dictionary:
	requests.append(payload.duplicate(true))
	return replies.pop_front()

func refresh(_retry_parked := false) -> void:
	render()
