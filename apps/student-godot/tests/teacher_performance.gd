extends SceneTree
var checks := 0
var failures: Array[String] = []
var ws
var collected: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for i in 4:
		await process_frame

func visible_frame() -> void:
	for i in 10:
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
		else:
			await process_frame
		if ws.body.modulate.a >= 0.15:
			return
	check(false, "navigated content becomes visible")

func collect(store, payload: Dictionary, transport: Callable, force := false) -> void:
	collected.append(await store.read(payload, transport, force))

func run() -> void:
	root.get_node("Motion").set_reduced(false, false)
	var backend := root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	backend.fixture_mode = false
	backend.profile = {"display_name":"Guro Demo"}
	ws = load("res://tests/TeacherPerformanceWorkspace.gd").new()
	root.add_child(ws)
	await ws.open(true)
	await settle()
	check(ws.calls.size() == 2, "initial workspace uses one classes and one workspace read")
	check(not ws.loading and ws.data.fixture_class == "c1", "initial data becomes visible")
	var shell: Node = ws.shell
	var header: Node = ws.shell.header
	var navigation: Node = ws.shell.tabs
	await ws.navigate(3)
	await ws.navigate(0)
	var reads: int = ws.calls.size()
	var samples: Array[float] = []
	ws.delay = 2.0
	for i in 40:
		var started := Time.get_ticks_usec()
		ws.navigate(i % 5)
		await visible_frame()
		samples.append((Time.get_ticks_usec() - started) / 1000.0)
		check(ws.shell == shell and ws.shell.header == header and ws.shell.tabs == navigation, "persistent chrome on tab switch %s" % i)
	check(ws.calls.size() == reads, "fresh cached tabs make zero network requests with two-second transport")
	samples.sort()
	var p95: float = samples[ceili(samples.size() * 0.95)-1]
	check(p95 < 100.0, "warm cached navigation p95 under 100ms")
	await ws.navigate(1)
	var original_search: LineEdit = ws.edit_fields.teacher_search
	var archived_filter := ws.find_child("Filter_archived", true, false) as Button
	archived_filter.pressed.emit()
	check(ws.edit_fields.teacher_search == original_search and ws.teacher_ui.class_filter == "archived", "class filter updates in place")
	ws.find_child("Filter_active", true, false).pressed.emit()
	ws.delay = 0.0
	await ws.navigate(0)
	await ws.load_report(ws.data.lessons[0])
	check(ws.report.has("students") and ws.route == "reports", "explicit report load from Home opens the selected report")
	await ws.navigate(3)
	var lesson_item: Dictionary = ws.data.lessons[0]
	await ws.load_report(lesson_item)
	reads = ws.calls.size()
	await ws.load_report(lesson_item)
	check(ws.calls.size() == reads, "fresh reports do not fetch again")
	ws.report_completion = "complete"
	await ws.load_report(lesson_item)
	check(ws.calls.size() == reads + 1, "report filters have distinct cache keys")
	ws.report_completion = ""
	await ws.load_report(lesson_item)
	check(ws.calls.size() == reads + 1, "returning to a report filter reuses its snapshot")
	ws.delay = 2.0
	# Background refresh leaves navigation and existing fields usable.
	await ws.navigate(1)
	var search: LineEdit = ws.edit_fields.teacher_search
	search.grab_focus()
	search.text = "Sampaguita"
	search.text_changed.emit(search.text)
	ws.teacher_data.invalidate("", true)
	reads = ws.calls.size()
	ws.refresh()
	await settle()
	check(not ws.busy and not ws.shell.tabs.get_child(2).disabled, "delayed reads do not lock navigation")
	check(is_instance_valid(search) and search.has_focus() and search.editable, "background read preserves focused search")
	ws.navigate(4)
	check(ws.route == "profile", "navigation works during a delayed read")
	var background_samples: Array[float] = []
	for i in 20:
		var started := Time.get_ticks_usec()
		ws.navigate(i % 5)
		await visible_frame()
		background_samples.append((Time.get_ticks_usec() - started) / 1000.0)
	background_samples.sort()
	var background_p95: float = background_samples[ceili(background_samples.size() * 0.95)-1]
	check(background_p95 < 100.0, "cached navigation stays under 100ms p95 during a two-second refresh")
	await create_timer(2.1).timeout
	check(ws.route == "profile", "late list response does not change destination")
	check(ws.calls.size() == reads + 1, "rapid tabs share one stale class-list refresh")
	# Deduplicate concurrent cache misses, reject invalidated responses.
	ws.delay = 0.05
	var store = load("res://scripts/TeacherData.gd").new()
	var payload := {"action":"workspace", "class_id":"c1"}
	reads = ws.calls.size()
	collect(store, payload, ws._teacher_transport)
	collect(store, payload, ws._teacher_transport)
	await create_timer(0.1).timeout
	check(ws.calls.size() == reads + 1 and collected.size() == 2, "concurrent identical reads share a request")
	check(store.fresh(payload), "successful read is fresh")
	var cached_time: int = store.entries[store.key(payload)].time
	store.clock = func(): return cached_time + 29999
	check(store.fresh(payload), "cache stays fresh before thirty seconds")
	store.clock = func(): return cached_time + 30000
	check(not store.fresh(payload) and not store.peek(payload).is_empty(), "thirty-second expiry retains displayable stale data")
	store.clock = func(): return Time.get_ticks_msec()
	var old: Dictionary = store.peek(payload)
	old.fixture_version = 999
	check(store.peek(payload).fixture_version != 999, "cache snapshots cannot be mutated by consumers")
	collected.clear()
	collect(store, payload, ws._teacher_transport, true)
	store.invalidate("c1")
	ws.roster_version = 1
	collect(store, payload, ws._teacher_transport, true)
	await create_timer(0.1).timeout
	check(collected.size() == 2 and collected[0].get("error", {}).get("code") == "cancelled", "mutation invalidation fences older read")
	check(store.peek(payload).fixture_version == 1, "newer confirmed state wins")
	collected.clear()
	collect(store, payload, ws._teacher_transport, true)
	store.clear()
	await create_timer(0.1).timeout
	check(store.entries.is_empty() and collected[0].error.code == "cancelled", "session cleanup prevents late cache repopulation")
	ws.delay = 0.0
	for i in 7:
		await store.read({"action":"workspace", "class_id":str(i)}, ws._teacher_transport)
	check(store.entries.size() == 5, "workspace cache is bounded to five classes")
	for i in 12:
		await store.read({"action":"report", "class_id":"c1", "lesson_id":str(i)}, ws._teacher_transport)
	check(store.entries.size() == 15, "reports are bounded to ten queries")
	# Reverse class response order through the actual workspace controller.
	ws.delays = {"c1":0.15, "c2":0.02}
	ws.teacher_data.invalidate("c1")
	ws.teacher_data.invalidate("c2")
	ws.teacher_ui.select_class(ws.fake_classes[0])
	ws.teacher_ui.select_class(ws.fake_classes[1])
	await create_timer(0.25).timeout
	check(ws.selected_class.id == "c2" and ws.data.fixture_class == "c2", "late class A response never replaces class B")
	ws.report_mode = "practice"
	ws.report_completion = "complete"
	ws.report_topic = "pangngalan"
	ws.report_date_from = "2026-11-01"
	ws.teacher_ui.searches["lessons:c2"] = "Pangngalan"
	ws._teacher_switch_class(ws.fake_classes[0])
	check(ws.report_mode.is_empty() and ws.report_topic.is_empty() and ws.report_date_from.is_empty(), "another class has independent report filters")
	ws._teacher_switch_class(ws.fake_classes[1])
	check(ws.report_mode == "practice" and ws.report_completion == "complete" and ws.teacher_ui.searches["lessons:c2"] == "Pangngalan", "class switch restores report filters and search")
	await ws.refresh()
	check(ws.report_topic == "pangngalan" and ws.report_date_from == "2026-11-01", "class switch restores topic and date")
	ws.report_mode = ""
	ws.report_completion = ""
	ws.report_topic = ""
	ws.report_date_from = ""
	# Returning to a long roster restores its own scroll, including rapid switches.
	for i in 35:
		ws.fake_students.append({"id":"s%s" % i, "first_name":"Demo", "last_name":str(i), "username":"demo.%s" % i, "status":"active", "must_change_password":false, "enrollment_confirmed":true})
	ws.teacher_data.invalidate("c2")
	ws.teacher_ui.open_route("roster")
	await create_timer(0.1).timeout
	await settle()
	ws.shell.scroll.scroll_vertical = 200
	var roster_scroll: int = ws.shell.scroll.scroll_vertical
	ws.navigate(4)
	ws.teacher_ui.open_route("roster")
	await settle()
	check(roster_scroll > 0 and ws.shell.scroll.scroll_vertical == roster_scroll, "rapid navigation restores roster scroll")
	var roster_button: Button = ws.target_buttons[-1]
	roster_button.grab_focus()
	ws.roster_version += 1
	ws.teacher_data.invalidate("c2")
	await ws.refresh()
	check(is_instance_valid(roster_button) and roster_button.has_focus(), "background refresh preserves keyboard button focus")
	roster_button.release_focus()
	await settle()
	# Stale-read errors retain existing content and offer retry.
	ws.delays.clear()
	ws.fail = "network"
	ws.teacher_data.invalidate("c2")
	await ws.refresh()
	check(ws.data.fixture_class == "c2" and not ws._teacher_refresh_error.is_empty(), "refresh failure retains cached content")
	ws.fail = ""
	await ws.refresh()
	check(ws._teacher_refresh_error.is_empty(), "retry clears refresh error")
	# Report failures remain retryable even before the first successful result.
	await ws.navigate(3)
	ws.fail = "network"
	ws.report_completion = "unfinished"
	await ws.load_report(ws.data.lessons[0])
	check(ws.report.is_empty() and not ws._teacher_refresh_error.is_empty(), "uncached report failure has retry feedback")
	ws.fail = ""
	await ws._teacher_manual_refresh()
	check(not ws.report.is_empty() and ws._teacher_refresh_error.is_empty(), "manual refresh retries failed report selection")
	# Empty and failed initial accounts must not remain skeletons or imply no classes.
	var empty = load("res://tests/TeacherPerformanceWorkspace.gd").new()
	root.add_child(empty)
	empty.fake_classes = []
	await empty.open(true)
	check(not empty.loading and empty.classes.is_empty(), "confirmed empty class list leaves loading state")
	empty.queue_free()
	await process_frame
	var failed = load("res://tests/TeacherPerformanceWorkspace.gd").new()
	root.add_child(failed)
	failed.fail = "network"
	await failed.open(true)
	check(not failed.loading and not failed.error_message.is_empty(), "initial failure shows an error rather than onboarding")
	failed.queue_free()
	await process_frame
	# Background results do not replace an editor or a private handoff.
	ws.editor = {"id":"draft", "version":1, "published":false, "content":ws.fake_content.duplicate(true)}
	ws.route = "editor"
	ws.render()
	var title: LineEdit = ws.edit_fields.title
	title.text = "Hindi pa nai-save"
	title.grab_focus()
	ws.teacher_data.invalidate("c2")
	ws.roster_version += 1
	await ws.refresh()
	check(is_instance_valid(title) and title.text == "Hindi pa nai-save" and title.has_focus(), "refresh preserves editor controls and input")
	ws.native_accounts.credentials = [{"username":"fictional", "temporary_password":"test-only-never-captured"}]
	ws.route = "account_credentials"
	ws.render()
	check(not ws.shell.tabs.get_parent().visible and not ws._teacher_toolbar.visible, "private handoff hides navigation and refresh")
	ws._notification(Control.NOTIFICATION_APPLICATION_PAUSED)
	check(ws.native_accounts.credentials.is_empty(), "pause clears private passwords")
	ws.delay = 0.05
	ws._teacher_manual_refresh()
	backend.expired.emit()
	await create_timer(0.1).timeout
	check(ws.teacher_data.entries.is_empty() and ws._teacher_scroll.is_empty() and ws.classes.is_empty() and ws.data.is_empty(), "session invalidation clears cache and rejects in-flight UI results")
	var report := {"checks":checks, "failures":failures, "warm_navigation_p95_ms":p95, "background_refresh_navigation_p95_ms":background_p95, "warm_navigation_requests":0, "configured_transport_delay_ms":2000, "reduced_motion":false, "visibility_alpha_threshold":0.15, "baseline_requests_per_data_tab_from_source":2, "baseline_latency_measured":false, "fictional_local_data_only":true}
	var output := ProjectSettings.globalize_path("res://../../output/teacher-performance")
	DirAccess.make_dir_recursive_absolute(output)
	FileAccess.open(output.path_join("report.json"), FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print(JSON.stringify(report, "", false))
	ws.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
