extends SceneTree

var failed := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, detail: String) -> void:
	if not ok:
		failed = true
		push_error(detail)

func run() -> void:
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://content/filipino6.json"))
	var lesson: Dictionary = catalog.filter(func(p): return p.id == "bentahan-ng-punla")[0]
	var game: Dictionary = lesson.content.activities.filter(func(a): return a.id == "tinig-sa-bentahan")[0]
	var ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	ws.loading = false
	ws.selected_class = {"id":"fictional-class", "name":"Filipino 6"}
	var session = ws.read_aloud
	session.adapter.queue_free()
	await process_frame
	var speech := preload("res://tests/fake_speech.gd").new()
	session.adapter = speech
	session.add_child(speech)
	speech.state_changed.connect(session._on_state)
	speech.final_transcript.connect(session._on_result)
	speech.error.connect(session._on_error)
	ws.activity_ui.open(lesson, game)
	ws.activity_ui.record = {"id":"fixture-attempt", "state":"active", "kind":"assessment", "answers":[]}
	ws.route = "activity_play"
	for item in game.items:
		ws.render()
		var input: LineEdit = ws.edit_fields.written_response
		var buttons = ws.target_buttons.filter(func(b): return b.text.ends_with("Sabihin ang sagot"))
		check(buttons.size() == 1, "Missing microphone button for " + item.id)
		if buttons.size() != 1:
			break
		buttons[0].pressed.emit()
		if not session.disclosed:
			check(speech.started == -1, "Microphone must wait for disclosure")
			ws.confirm.confirmed.emit()
			ws.confirm.hide()
		var request: int = session.request_id
		speech.final_transcript.emit(request, item.accepted[0])
		check(input.text == item.accepted[0] and ws.activity_ui.response == input.text, "Transcript missing for " + item.id)
		check(ws.route == "activity_play" and ws.pending.is_empty(), "Recognition must wait for confirmation")
		# Advance the fictional attempt locally, without submitting to a class.
		ws.activity_ui.record.answers.append({})
		ws.activity_ui.reset_response()
	speech.supported = false
	ws.activity_ui.record.answers.clear()
	ws.render()
	check(ws.edit_fields.has("written_response"), "Keyboard fallback must remain available")
	check(ws.target_buttons.all(func(b): return not b.text.ends_with("Sabihin ang sagot")), "Unsupported microphone must stay hidden")
	ws.queue_free()
	await process_frame
	print("Tinig sa Bentahan: ", game.items.size(), " speech rounds checked")
	quit(1 if failed else 0)
