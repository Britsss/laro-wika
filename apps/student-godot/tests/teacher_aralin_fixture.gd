extends "res://scripts/LearningWorkspace.gd"
## Substitute responses while exercising the real workspace UI and write workflow.
var snapshots: Dictionary = {}
var last_publish: Dictionary = {}
var last_report: Dictionary = {}
var delayed_venus := false
var lose_publish_response := true
var venus_reads_waiting := 0
signal release_venus

func _teacher_read(payload: Dictionary, _force := false) -> Dictionary:
	match payload.action:
		"classes":
			return {"classes":classes}
		"workspace":
			var snapshot: Dictionary = snapshots[payload.class_id].duplicate(true)
			if delayed_venus and payload.class_id == "venus":
				venus_reads_waiting += 1
				await release_venus
				venus_reads_waiting -= 1
			return snapshot
		"report":
			last_report = payload.duplicate(true)
			var drafts: Array = snapshots[payload.class_id].drafts
			for item in drafts:
				if item.id == payload.lesson_id:
					return {"lesson":item, "students":[]}
	return {}

func request(payload: Dictionary, _accounts := false) -> Dictionary:
	if payload.action == "save_revision":
		return {"error":{"code":"not_allowed"}}
	if payload.action == "save_draft":
		var draft := {"id":payload.lesson_id, "version":payload.version + 1, "published":false, "content":payload.content.duplicate(true)}
		teacher_data.update_draft(snapshots[payload.class_id], draft)
		return {"draft":draft}
	if payload.action == "publish":
		last_publish = payload.duplicate(true)
		for draft in snapshots[payload.class_id].drafts:
			if draft.id == payload.lesson_id:
				draft.published = true
		return {"error":{"code":"unconfirmed"}} if lose_publish_response else {"lesson_id":payload.lesson_id, "published":true}
	if payload.action == "operation_status":
		return {"confirmed":true, "result":{"lesson_id":last_publish.lesson_id, "published":true}}
	return {"error":{"code":"unexpected_fixture_request"}}
