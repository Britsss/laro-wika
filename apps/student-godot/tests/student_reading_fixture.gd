extends "res://scripts/LearningWorkspace.gd"
## Exercise the real reading UI and write workflow with local responses.

var fail_reading_save := false
var fail_avatar_save := false
var avatar_requests: Array[Dictionary] = []

func request(payload: Dictionary, _accounts := false) -> Dictionary:
	match payload.action:
		"workspace":
			return data.duplicate(true)
		"reading":
			if fail_reading_save:
				return {"error": {"code": "lesson_locked"}}
			return {"reading": {"lesson_id": payload.lesson_id, "page": payload.page, "complete": payload.complete}}
		"update_student_profile":
			return {"display_name": payload.display_name}
		"update_student_avatar":
			avatar_requests.append(payload.duplicate())
			if fail_avatar_save:
				return {"error": {"code": "network"}}
			return {"avatar_id": payload.avatar_id}
		"start_activity":
			for attempt in data.get("activity_attempts", []):
				if attempt.lesson_id == payload.lesson_id and attempt.activity_id == payload.activity_id:
					return {"activity_attempt": attempt.duplicate(true)}
		"pause_activity", "resume_activity":
			var attempt: Dictionary = activity_ui.record.duplicate(true)
			attempt.state = "paused" if payload.action == "pause_activity" else "active"
			attempt.deadline = null if attempt.state == "paused" else "2026-12-03T12:00:14Z"
			return {"activity_attempt": attempt, "server_time": "2026-12-03T12:00:00Z"}
	return {"error": {"code": "unexpected_fixture_request"}}
