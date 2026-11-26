extends "res://scripts/LearningWorkspace.gd"
## Source-only hosted acceptance journal. Never logs payloads, profiles or credentials.
var journal := ""
var drop_reply_action := ""

func request(payload: Dictionary, accounts := false) -> Dictionary:
	if journal.is_empty():
		var response := await super.request(payload, accounts)
		if Backend.fixture_mode and payload.get("action", "") == drop_reply_action:
			drop_reply_action = ""
			return {"error":{"code":"unconfirmed", "message":"Fictional lost reply."}}
		return response
	var entry: Dictionary = {"action":payload.get("action", ""), "state":"pending"}
	for key in ["operation_id", "class_id", "lesson_id", "student_id", "attempt_id"]:
		if payload.has(key):
			entry[key] = payload[key]
	var file := FileAccess.open(journal, FileAccess.READ_WRITE)
	if file == null:
		return {"error":{"code":"journal", "message":"Private journal unavailable; no request sent."}}
	file.seek_end()
	file.store_line(JSON.stringify(entry))
	file.flush()
	var result := await super.request(payload, accounts)
	entry.state = "unconfirmed" if result.has("error") else "confirmed"
	file.store_line(JSON.stringify(entry))
	file.flush()
	return result
