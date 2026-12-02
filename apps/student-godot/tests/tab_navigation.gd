extends SceneTree
## Fictional local state: exercise real navigation without backend requests.
class ActivityProbe extends RefCounted:
	var preview := false
	var record := {"state":"active"}
	var pauses := 0
	var pause_succeeds := true
	func voice_write_pending() -> bool:
		return false
	func control(action: String) -> void:
		if action == "pause_activity":
			pauses += 1
			if pause_succeeds:
				record.state = "paused"
	func gallery() -> void:
		pass

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for i in range(4):
		await process_frame

func full_screen(ws: Control, label: String) -> void:
	check(not ws.shell.tabs.is_visible_in_tree(), label + " hides navigation")
	check(ws.shell.compact_header.is_visible_in_tree() and not ws.shell.header.is_visible_in_tree(), label + " shows the compact header")

func student_details(ws: Control) -> void:
	var lesson := {"id": "story", "content": {"title": "Kuwento", "description": "", "pages": [{"text": "Isang kuwento."}], "questions": [], "glossary": []}}
	var game := {"id": "game", "mode": "multiple_choice", "title": "Pili-salita", "instructions": "Piliin ang sagot.", "items": [{"id": "one"}]}
	var keyboard := root.get_node("KeyboardLayout")
	var notices := root.get_node("Notifications")
	ws.open_lesson(lesson)
	await settle()
	check(ws.route == "overview", "Aralin opens the lesson overview")
	full_screen(ws, "Lesson overview")
	var back: Button = ws.shell.compact_header.find_children("*", "Button", true, false).front()
	check(back.is_visible_in_tree() and not back.disabled, "compact header has a usable Back")
	back.pressed.emit()
	await settle()
	check(ws.route == "lessons" and ws.shell.tabs.is_visible_in_tree(), "header Back restores Aralin and its navigation")

	await ws.navigate(0)
	ws.open_lesson(lesson, true)
	await settle()
	full_screen(ws, "Resumed reader")
	keyboard._set_test_height(260)
	await settle()
	full_screen(ws, "Reader with keyboard")
	keyboard._set_test_height(0)
	await settle()
	full_screen(ws, "Reader after keyboard dismissal")
	ws.system_back()
	check(ws.route == "overview", "system Back returns from reader to overview")
	await ws.navigate(-1)
	check(ws.route == "home" and ws.shell.tabs.is_visible_in_tree(), "overview returns to Home after direct resume")

	await ws.navigate(2)
	ws.data.reading = [{"lesson_id": lesson.id, "page": 0, "complete": true}]
	ws.open_lesson(lesson)
	full_screen(ws, "Completed lesson")
	ws.activity_ui.open(lesson, game)
	full_screen(ws, "Game instructions")
	await ws.navigate(-1)
	check(ws.route == "overview", "game instructions return to the lesson")
	await ws.navigate(-1)
	check(ws.route == "games" and ws.shell.tabs.is_visible_in_tree(), "lesson opened through Laro returns to Laro")

	ws.activity_ui.open(lesson, game)
	ws.pending = {"action": "start_activity", "operation_id": "fictional"}
	await ws.navigate(-1)
	check(ws.route == "activity_ready" and is_instance_valid(ws.confirm), "pending game start blocks exit")
	notices.reset()
	ws.pending = {}
	await ws.navigate(-1)
	check(ws.route == "games", "instructions opened through Laro return to Laro")
	ws.activity_ui.open(lesson, game)
	ws.activity_ui.record = {"kind": "practice", "lesson_id": lesson.id, "activity_id": game.id, "complete": true, "answers": []}
	ws.route = "activity_cards"
	ws.render()
	full_screen(ws, "Flashcard review")
	await ws.navigate(-1)
	check(ws.route == "activity_result", "flashcard review returns to the result")
	full_screen(ws, "Game result")
	await ws.navigate(3)
	check(ws.route == "progress" and ws.shell.tabs.is_visible_in_tree(), "results can open Progress and restore navigation")
	await ws.navigate(2)
	ws.activity_ui.open(lesson, game, true)
	check(ws.shell.tabs.is_visible_in_tree(), "preview keeps its existing chrome")
	ws.activity_ui.preview = false
	ws.route = "games"
	ws.render()

func run() -> void:
	root.get_node("GameAudio").set_preference("muted", true, false)
	root.get_node("Motion").set_reduced(true, false)
	var backend := root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	backend.fixture_mode = false
	backend.profile = {"display_name":"Demo"}
	var ws = load("res://tests/TabNavigationWorkspace.gd").new()
	root.add_child(ws)
	ws.set_process(false)
	ws.selected_class = {"id":"demo", "name":"Sampaguita", "active":true}
	ws.classes = [ws.selected_class]
	ws.data = {"students":[], "drafts":[], "lessons":[], "reading":[], "attempts":[]}
	for teacher in [true, false]:
		ws.teacher = teacher
		var routes: Array = ["home", "classes", "lessons", "reports", "profile"] if teacher else ["home", "lessons", "games", "progress", "profile"]
		for destination in range(5):
			for loading in [false, true]:
				ws.tab = destination
				ws.route = routes[destination]
				ws.loading = loading
				ws.render()
				var input: Control = ws.field("probe", "Draft", "Preserve me")
				var spacer := Control.new()
				spacer.custom_minimum_size.y = 2000
				ws.body.add_child(spacer)
				await settle()
				ws.shell.scroll.scroll_vertical = 100
				var frame: Node = ws.shell
				var scroll: int = ws.shell.scroll.scroll_vertical
				var refreshes: int = ws.refresh_count
				var target: Button = ws.shell.tabs.get_child(destination)
				check(not target.disabled, "current tab remains enabled")
				for click in range(10):
					target.pressed.emit()
				await settle()
				var context := "%s %s loading=%s" % ["teacher" if teacher else "student", routes[destination], loading]
				check(ws.shell == frame and ws.route == routes[destination], "preserves screen " + context)
				check(scroll > 0 and ws.shell.scroll.scroll_vertical == scroll, "preserves scroll " + context)
				check(is_instance_valid(input) and ws.edit_fields.probe == input and input.text == "Preserve me", "preserves input " + context)
				check(ws.refresh_count == refreshes, "no duplicate refresh " + context)
			ws.loading = false
			var next := (destination + 1) % 5
			var before: int = ws.refresh_count
			await ws.navigate(next)
			check(ws.route == routes[next] and ws.refresh_count == before + 1, "other tab navigates and refreshes")
		var motion := root.get_node("Motion")
		var buttons: Array = ws.shell.tabs.get_children()
		motion.set_reduced(false, false)
		for destination in [1, 2, 3, 4, 0]:
			var icon: Control = buttons[destination].get_child(0).get_child(0)
			await ws.navigate(destination)
			await settle()
			check(icon.scale.x > 1.0, "selected icon pops for tab " + str(destination))
			ws.render()
			await settle()
			check(ws.shell.tabs.get_children() == buttons, "tab buttons persist through navigation and refresh")
			for i in buttons.size():
				check((buttons[i].get_theme_stylebox("normal") is StyleBoxFlat) == (i == destination), "only the active tab is highlighted")
		await create_timer(0.3).timeout
		var home_icon: Control = buttons[0].get_child(0).get_child(0)
		await ws.navigate(0)
		await settle()
		check(home_icon.scale.is_equal_approx(Vector2.ONE), "reselecting Home leaves its icon at rest")
		motion.set_reduced(true, false)
		await ws.navigate(1)
		await settle()
		check(buttons[1].get_child(0).get_child(0).scale == Vector2.ONE, "reduced motion skips the icon pop")
		# A highlighted tab must still leave its detail routes.
		for detail in (["class_hub", "roster", "teacher_lesson", "teacher_guide"] if teacher else ["overview", "reader", "activity_ready", "activity_result"]):
			ws.tab = (2 if detail == "teacher_lesson" else (4 if detail == "teacher_guide" else 1)) if teacher else (2 if detail.begins_with("activity_") else 1)
			ws.route = detail
			await ws.navigate(ws.tab)
			check(ws.route == routes[ws.tab], "selected tab leaves " + detail)
		ws.route = "editor" if teacher else "question"
		ws.dirty = teacher
		ws.selected_choice = -1 if teacher else 0
		var before: int = ws.refresh_count
		await ws.navigate(0)
		check(ws.route == ("editor" if teacher else "question") and ws.refresh_count == before and is_instance_valid(ws.confirm), "unsaved changes remain guarded")
		root.get_node("Notifications").reset()
		ws.dirty = false
		ws.selected_choice = -1
	# Preserve the navigation contract with active games.
	backend.classroom = ws.selected_class.duplicate(true)
	ws._student_fresh_until = Time.get_ticks_msec() + 30000
	ws.route = "home"
	var reads: int = ws.refresh_count
	for destination in [1, 2, 3, 4, 0]:
		await ws.navigate(destination)
		check(ws.tab == destination and ws.refresh_count == reads, "student switches tabs using the fresh workspace")
	ws._student_fresh_until = 0
	await ws.navigate(1)
	check(ws.refresh_count == reads + 1, "student refreshes an expired workspace")
	await student_details(ws)
	var original_activity = ws.activity_ui
	var activity := ActivityProbe.new()
	ws.activity_ui = activity
	ws.route = "activity_play"
	ws.tab = 2
	ws.dirty = true
	await ws.navigate(-1)
	check(activity.pauses == 0 and ws.route == "activity_play" and is_instance_valid(ws.confirm), "unsubmitted work is guarded before pausing")
	root.get_node("Notifications").reset()
	ws.dirty = false
	activity.pause_succeeds = false
	await ws.navigate(-1)
	check(activity.pauses == 1 and ws.route == "activity_play", "failed pause keeps the game open")
	activity.pause_succeeds = true
	await ws.navigate(-1)
	check(activity.pauses == 2 and ws.route == "games", "active game pauses before returning to Laro")
	ws.activity_ui = original_activity
	ws.teacher = true
	ws.route = "account_credentials"
	ws.native_accounts.credentials = [{"username":"demo"}]
	await ws.navigate(1)
	check(ws.route == "account_credentials" and not ws.native_accounts.credentials.is_empty() and is_instance_valid(ws.confirm), "private handoff remains guarded")
	root.get_node("Notifications").reset()
	ws.native_accounts.credentials = []
	ws.route = "roster"
	ws.pending = {"operation_id":"fictional"}
	await ws.navigate(1)
	check(ws.route == "roster" and is_instance_valid(ws.confirm), "pending operation remains guarded")
	root.get_node("Notifications").reset()
	ws.pending = {}
	ws.free()
	await settle()
	print(JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
