extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	ws.teacher = false
	ws.loading = false
	ws.route = "progress"
	ws.selected_class = {"id":"demo","name":"Demo"}
	var activity := {"id":"matching","lesson_id":"a","mode":"matching","kind":"assessment",
		"complete":true,"score":1,"answers":[{"total":4}]}
	var activities := [activity]
	for changes in [{"id":"quiz","mode":"multiple_choice"},{"id":"practice","kind":"practice"},
			{"id":"unfinished","complete":false},{"id":"offline","pending_sync":true},
			{"id":"other","lesson_id":"other"},{"id":"empty","answers":[]}]:
		activities.append(activity.merged(changes,true))
	ws.data = {"lessons":[{"id":"a","content":{"title":"Bayanihan","questions":[{}],"pages":[{}]}}],
		"attempts":[{"id":"quiz","lesson_id":"a","complete":true,"score":0,"total":2}],
		"activity_attempts":activities}
	ws.render()
	var bars: Array = ws.body.find_children("*","ProgressBar",true,false)
	var valid := bars.size() == 2
	if valid:
		valid = bars[0].value == 0 and bars[1].value == 25 and bars[1].accessibility_name.contains("Bayanihan")
	if not valid:
		push_error("Expected one confirmed zero and one 25% matching result for Bayanihan.")
	ws.queue_free()
	await process_frame
	quit(0 if valid else 1)
