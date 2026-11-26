extends "res://tests/learning_flow.gd"
## Reuse the real learning journey, adding both review sizes and scrolled details.
func run() -> void:
	root.get_node("Backend").base_url = "http://127.0.0.1:4281"
	await super.run()

func pair(name: String) -> void:
	var original := DisplayServer.window_get_size()
	for size in [Vector2i(480,854), Vector2i(720,1280)]:
		DisplayServer.window_set_size(size)
		await settle()
		await create_timer(0.35).timeout
		await super.capture(name + "-%sx%s" % [size.x,size.y])
	DisplayServer.window_set_size(original)
	await settle()

func capture(name: String) -> void:
	if name.ends_with("x854") or name.ends_with("x1280") or name.ends_with("x844") or name.ends_with("x500") or name.ends_with("x800"):
		await create_timer(0.35).timeout
		await super.capture(name)
		return
	var key := name.trim_suffix("-480")
	await pair(key)
	if key in ["editor", "teacher-report", "feedback", "correct-feedback", "result", "reader"]:
		ws.shell.scroll.scroll_vertical = 100000
		await pair(key + "-details")
		ws.shell.scroll.scroll_vertical = 0
	if key == "reader":
		ws.route = "overview"
		ws.render()
		await pair("lesson-overview")
		ws.route = "reader"
		ws.render()
	if key == "question":
		ws.selected_choice = 0
		ws.render()
		await pair("question-selected")
		ws.navigate(0)
		await pair("leave-answer-confirmation")
		ws.confirm.hide()
		ws.selected_choice = -1
		ws.render()
	if key == "teacher-report":
		ws.report.selected_student = ws.report.students[0]
		ws.route = "report_detail"
		ws.render()
		await pair("teacher-individual-report")
		ws.route = "reports"
		ws.render()
