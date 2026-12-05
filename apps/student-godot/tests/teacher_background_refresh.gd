extends SceneTree
## Delays real local HTTP requests to exercise the teacher refresh UI.

const CLASSROOM := {"id":"fixture-class", "name":"Sampaguita", "active":true}
const CLASSES := {"classes":[CLASSROOM]}
const SNAPSHOT := {"students":[], "drafts":[], "lessons":[]}
const OVERVIEW := {"publications":[]}
var _server := TCPServer.new()
var _failures := 0
var _clock := [1000]

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _run() -> void:
	var port := 0
	for candidate in range(34740, 34760):
		if _server.listen(candidate, "127.0.0.1") == OK:
			port = candidate
			break
	if port == 0:
		push_error("Could not start teacher refresh fixture.")
		quit(1)
		return
	var backend = root.get_node("Backend")
	backend.base_url = "http://127.0.0.1:%d" % port
	backend.publishable_key = "local-fixture"
	backend.role = "teacher"
	var workspace = load("res://scripts/LearningWorkspace.gd").new()
	workspace.teacher = true
	root.add_child(workspace)
	workspace.loading = false
	workspace.classes = CLASSES.classes.duplicate(true)
	workspace.selected_class = CLASSROOM.duplicate(true)
	workspace.data = SNAPSHOT.duplicate(true)
	workspace.teacher_data.clock = func(): return _clock[0]
	var classes_query: Dictionary = workspace._teacher_classes_payload()
	var workspace_query := {"action":"workspace", "class_id":CLASSROOM.id}
	_seed(workspace.teacher_data, classes_query, CLASSES)
	_seed(workspace.teacher_data, workspace_query, SNAPSHOT)
	workspace.render()

	_resume(workspace)
	_clock[0] += 31000
	await create_timer(0.25).timeout
	_check(not _server.is_connection_available(), "Fresh resume and cache expiration alone stay idle.")
	_resume(workspace)
	var classes := await _take('"action":"classes"')
	_resume(workspace)
	await create_timer(0.25).timeout
	_check(not workspace.workspace_progress.visible and not workspace.busy, "Slow automatic refresh stays silent and leaves controls active.")
	_check(not _server.is_connection_available(), "Repeated resume coalesces while a refresh is active.")
	_reply(classes, CLASSES)
	var snapshot := await _take('"action":"workspace"')
	var updated := SNAPSHOT.merged({"refreshed":true})
	workspace.dirty = true
	_reply(snapshot, updated)
	await create_timer(0.25).timeout
	_check(workspace.data == SNAPSHOT, "Automatic refresh defers applying data during edits.")
	workspace.dirty = false
	await create_timer(0.15).timeout
	_check(workspace.data == updated, "The new snapshot applies when the view is safe.")
	_check(not _server.is_connection_available(), "One refresh finishes without a duplicate request.")

	_clock[0] += 31000
	_resume(workspace)
	_reply(await _take('"action":"classes"'), {"message":"Fixture unavailable"}, 503)
	await create_timer(0.25).timeout
	_check(workspace.data == updated and not workspace.workspace_progress.visible, "A failed automatic refresh keeps the cached view.")
	_check(workspace._teacher_refresh_button.text == "Subukan muli", "The toolbar offers a small retry action.")
	workspace._teacher_manual_refresh()
	var manual := await _take('"action":"classes"')
	await create_timer(0.25).timeout
	_check(workspace.workspace_progress.visible, "A manual refresh still shows progress when data is cached.")
	_reply(manual, CLASSES)
	_reply(await _take('"action":"workspace"'), updated)
	await create_timer(0.25).timeout
	_check(not workspace.workspace_progress.visible and workspace._teacher_refresh_button.text == "I-refresh", "A successful manual retry clears progress and the retry status.")

	_clock[0] += 31000
	_resume(workspace)
	var automatic := await _take('"action":"classes"')
	workspace._teacher_manual_refresh()
	await create_timer(0.25).timeout
	_check(workspace.workspace_progress.visible and not _server.is_connection_available(), "A manual refresh shows progress and waits for the active automatic read.")
	_reply(automatic, CLASSES)
	_reply(await _take('"action":"classes"'), CLASSES)
	_reply(await _take('"action":"workspace"'), updated)
	await create_timer(0.25).timeout
	_check(not workspace.workspace_progress.visible and not _server.is_connection_available(), "The manual refresh takes over without continuing the old refresh.")

	workspace._navigate_now(3)
	var initial_report := await _take('"action":"report"')
	_check(is_instance_valid(workspace.body.find_child("WorkspaceLoading", true, false)), "An uncached report shows inline loading.")
	_reply(initial_report, OVERVIEW)
	await create_timer(0.25).timeout
	_check(workspace.report == OVERVIEW, "The report loads after its first request.")

	_clock[0] += 31000
	_resume(workspace)
	_reply(await _take('"action":"classes"'), CLASSES)
	_reply(await _take('"action":"workspace"'), updated)
	var old_report := await _take('"action":"report"')
	await create_timer(0.25).timeout
	_check(workspace.report == OVERVIEW and not workspace.workspace_progress.visible, "A cached report stays visible during automatic refresh.")
	var filters := workspace.body.get_node_or_null("ReportFilters") as Control
	_check(is_instance_valid(filters), "The cached report includes its filter controls.")
	if is_instance_valid(filters):
		filters.show()
		_check(not workspace._teacher_can_refresh_view(), "An open filter form defers automatic view updates.")
		filters.hide()
	workspace.report_topic = "new-filter"
	workspace._teacher_load_report(workspace._teacher_report_payload({}))
	var filtered_request := await _take('"topic":"new-filter"')
	var filtered := OVERVIEW.merged({"fixture":"filtered"})
	_reply(filtered_request, filtered)
	await create_timer(0.15).timeout
	_reply(old_report, OVERVIEW.merged({"fixture":"old filters"}))
	await create_timer(0.25).timeout
	_check(workspace.report == filtered, "The old response cannot overwrite a report after its filters change.")

	var second_class := {"id":"other-class", "name":"Venus", "active":true}
	var both_classes := {"classes":[CLASSROOM, second_class]}
	var second_snapshot := SNAPSHOT.merged({"fixture":"Venus roster"})
	workspace._teacher_load_report(workspace._teacher_report_payload({}), true)
	var late_class_report := await _take('"class_id":"fixture-class"')
	workspace._teacher_switch_class(second_class)
	var second_report := OVERVIEW.merged({"fixture":"Venus report"})
	_seed(workspace.teacher_data, workspace._teacher_report_payload({}), second_report)
	workspace._show_report_picker()
	workspace.render()
	_reply(late_class_report, OVERVIEW.merged({"fixture":"late Sampaguita report"}))
	await create_timer(0.2).timeout
	_check(workspace.selected_class == second_class and workspace.report == second_report, "A late response for the previous class cannot overwrite the open report.")
	workspace._teacher_switch_class(CLASSROOM)
	workspace._show_report_picker()
	workspace.render()

	_clock[0] += 31000
	_seed(workspace.teacher_data, {"action":"workspace", "class_id":second_class.id}, second_snapshot)
	workspace.teacher_ui.select_class(CLASSROOM)
	_reply(await _take('"action":"classes"'), both_classes)
	var first_roster := await _take('"class_id":"fixture-class"')
	workspace.navigate(-1)
	workspace.teacher_ui.select_class(second_class)
	_check(workspace.route == "roster" and workspace.selected_class == second_class and workspace.data == second_snapshot, "A class switch immediately uses the selected class's cached roster.")
	_reply(first_roster, SNAPSHOT.merged({"fixture":"late Sampaguita roster"}))
	await create_timer(0.25).timeout
	_check(workspace.selected_class == second_class and workspace.data == second_snapshot, "A late response for the previous class cannot overwrite the open roster.")

	var new_class := {"id":"new-class", "name":"Earth", "active":true}
	workspace.teacher_ui.open_route("class_create")
	workspace.edit_fields.class_name.text = new_class.name
	workspace.create_class()
	_reply(await _take('"action":"create_class"'), {"class":new_class})
	_reply(await _take('"action":"classes"'), {"classes":[CLASSROOM, second_class, new_class]})
	_reply(await _take('"class_id":"new-class"'), SNAPSHOT)
	await create_timer(0.25).timeout
	_check(workspace.route == "roster" and workspace.selected_class == new_class and workspace.body.has_node("RosterEmptyState"), "Creating a class opens its own empty roster.")

	workspace.native_accounts.history()
	_reply(await _take('"action":"roster_history"'), {"batches":[]})
	await create_timer(0.2).timeout
	var history_refresh := workspace.find_child("TeacherAccountHistoryRefresh", true, false) as Button
	_check(workspace.route == "account_history" and is_instance_valid(history_refresh), "Account history uses its own list refresh action.")
	if is_instance_valid(history_refresh):
		history_refresh.pressed.emit()
		var batch := {"id":"pending-batch", "state":"pending", "created_at":"2026-12-03T09:00:00"}
		_reply(await _take('"action":"roster_history"'), {"batches":[batch]})
		await create_timer(0.2).timeout
		_check(workspace.native_accounts.batches == [batch] and workspace.route == "account_history", "Refreshing loads the updated account request list for the same class.")

	workspace.queue_free()
	_server.stop()
	await process_frame
	await process_frame
	if _failures == 0:
		print("Teacher background refresh checks passed")
	quit(int(_failures > 0))

func _seed(cache: RefCounted, payload: Dictionary, value: Dictionary) -> void:
	cache.entries[cache.key(payload)] = {"payload":payload, "value":value, "time":_clock[0], "used":_clock[0]}

func _resume(workspace: Control) -> void:
	workspace.notification(Node.NOTIFICATION_APPLICATION_RESUMED)

func _take(expected: String) -> StreamPeerTCP:
	var deadline := Time.get_ticks_msec() + 1800
	while not _server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _server.is_connection_available():
		_check(false, "Missing fixture request for " + expected)
		return null
	var peer := _server.take_connection()
	var raw := ""
	while not expected in raw and Time.get_ticks_msec() < deadline:
		peer.poll()
		raw += peer.get_utf8_string(peer.get_available_bytes())
		await process_frame
	_check(expected in raw, "Unexpected fixture request. Expected " + expected)
	return peer

func _reply(peer: StreamPeerTCP, payload: Dictionary, status := 200) -> void:
	if peer == null:
		return
	var body := JSON.stringify(payload).to_utf8_buffer()
	var headers := "HTTP/1.1 %d Fixture\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [status, body.size()]
	peer.put_data(headers.to_utf8_buffer() + body)
	peer.disconnect_from_host()
