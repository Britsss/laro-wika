extends "res://scripts/LearningWorkspace.gd"
## Fictional transport with controllable delays; exercises the real read/navigation path.
var calls: Array[Dictionary] = []
var delay := 0.0
var delays: Dictionary = {}
var fail := ""
var roster_version := 0
var fake_students: Array = []
var fake_classes: Array = [
	{"id":"c1", "name":"Sampaguita", "active":true, "code":"SAMP23"},
	{"id":"c2", "name":"Ilang-ilang", "active":true, "code":"ILAN23"}]
var fake_content := {"title":"Pangngalan", "description":"Kathang-isip na aralin", "pages":[{"text":"Ang pangngalan."}], "glossary":[], "questions":[], "activities":[]}

func _teacher_transport(payload: Dictionary) -> Dictionary:
	calls.append(payload.duplicate(true))
	var version := roster_version
	var failure := fail
	var pause: float = delays.get(payload.get("class_id", payload.action), delay)
	if pause > 0:
		await get_tree().create_timer(pause).timeout
	if not failure.is_empty():
		return {"error":{"code":"network", "message":"Kathang-isip na connection failure."}}
	if payload.action == "classes":
		return {"classes":fake_classes.duplicate(true)}
	var lesson_item := {"id":"lesson-" + str(payload.class_id), "version":1, "published":true, "content":fake_content.duplicate(true)}
	if payload.action == "report":
		if not payload.has("lesson_id"):
			return {"topics":[], "publications":[], "topic_summaries":[]}
		return {"lesson":lesson_item, "students":[]}
	return {"students":fake_students.duplicate(true), "lessons":[lesson_item], "drafts":[lesson_item], "fixture_version":version, "fixture_class":payload.class_id}
