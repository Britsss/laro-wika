extends SceneTree

const Progression = preload("res://scripts/StudentProgression.gd")
var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var assessment := {"id":"grade", "lesson_id":"a", "activity_id":"game", "complete":true,
		"score":7, "answers":[{"total":10}]}
	var replay := {"id":"retry", "lesson_id":"a", "activity_id":"game", "kind":"practice",
		"complete":true, "score":null, "answers":[{"correct_count":9, "total":10}], "pending_sync":true}
	var data := {"reading":[], "lessons":[], "activity_attempts":[assessment, replay],
		"attempts":[{"id":"grade", "lesson_id":"a", "complete":true, "score":7, "total":10}]}
	for id in ["a", "b", "c", "d"]:
		data.lessons.append({"id":id,"content":{}})
		data.reading.append({"lesson_id":id,"complete":true,"pending_sync":id == "d"})
	data.activity_attempts.append({"id":"unbound", "complete":false})
	var before := Progression.totals(data)
	check(before.stars == 2 and before.xp == 40 and before.level == 1 and before.xp_remaining == 10, "Pending work and mirrored assessment")
	replay.pending_sync = false
	data.reading[3].pending_sync = false
	var later := replay.duplicate(true)
	later.id = "retry-again"
	later.answers = [{"correct":false}]
	data.activity_attempts.append(later)
	var practice_only := replay.duplicate(true)
	practice_only.activity_id = "other"
	data.activity_attempts.append(practice_only)
	var restored: Dictionary = JSON.parse_string(JSON.stringify(data))
	var after := Progression.totals(restored)
	check(after.stars == 3 and after.xp == 50 and after.level == 2 and after.xp_remaining == 50, "Restored best and level boundary")
	check(Progression.best_stars(restored.attempts[0], after) == 3 and restored.activity_attempts[0].score == 7, "Legacy display and original grade")
	check(Progression.best_stars(practice_only, after) == 0, "Practice without assessment")
	check(Progression.stars_for({"complete":true,"kind":"practice","activity_id":"cards","answers":[{"rating":"review"}]}) == 0, "Unscored feedback")
	if failures == 0:
		print("Student reward checks passed")
	quit(int(failures > 0))
