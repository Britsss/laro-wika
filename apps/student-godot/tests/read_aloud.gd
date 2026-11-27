extends SceneTree
const Text = preload("res://scripts/ReadAloudText.gd")
var failures: Array[String] = []
var checks := 0
var ws: Control
var speech: Node
var session: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func kinds(expected: String, heard: String) -> Array:
	return Text.compare(expected, heard).map(func(item): return item.kind)

func visible_text(node: Node, text: String) -> bool:
	var notices := root.get_node("Notifications")
	if node == ws and is_instance_valid(notices.current) and visible_text(notices.current, text):
		return true
	if (node is Label or node is Button) and text in node.text:
		return true
	for child in node.get_children():
		if visible_text(child, text):
			return true
	return false

func settle() -> void:
	for i in range(4):
		await process_frame

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await settle()
	await RenderingServer.frame_post_draw
	var output := ProjectSettings.globalize_path("res://").path_join("../../output/read-aloud").simplify_path()
	DirAccess.make_dir_recursive_absolute(output)
	check(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, "capture " + name)

func run() -> void:
	check(Text.passages("").is_empty(), "empty page")
	check(Text.passages("  Una.\n\tIkalawa! ") == PackedStringArray(["Una. Ikalawa!"]), "normalize whitespace")
	var words := PackedStringArray()
	for i in range(67): words.append("salita" + str(i))
	var chunks := Text.passages(" ".join(words))
	check(chunks.size() == 3, "long text splits into passages")
	check(chunks[0].split(" ").size() == 30 and chunks[2].split(" ").size() == 7, "30 word limit")
	check(" ".join(chunks) == " ".join(words), "no words lost")
	words[18] += "."
	check(Text.passages(" ".join(words))[0].split(" ").size() == 19, "prefer sentence boundary")
	check(Text.tokens("Ñora, ngiti’t áraw!") == ["ñora", "ngiti", "t", "áraw"], "preserve Filipino and accented letters")
	check(kinds("Magandang ARAW!", "magandang araw") == ["matched", "matched"], "case and punctuation ignored")
	check(kinds("ang bata ay masaya", "ang bata masaya") == ["matched", "matched", "missing", "matched"], "missing word alignment")
	check(kinds("ang bata", "ang munting bata") == ["matched", "additional", "matched"], "additional word alignment")
	check(kinds("ang bata", "ang guro") == ["matched", "different"], "substitution")
	check(kinds("bata bata", "bata").count("missing") == 1, "repeated word alignment")
	check(kinds("bata", "") == ["missing"] and kinds("", "bata") == ["additional"], "empty transcript alignment")
	ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	session = ws.read_aloud
	session.adapter.queue_free()
	await process_frame
	speech = preload("res://tests/fake_speech.gd").new()
	session.adapter = speech
	session.add_child(speech)
	speech.state_changed.connect(session._on_state)
	speech.final_transcript.connect(session._on_result)
	speech.error.connect(session._on_error)
	ws.loading = false
	ws.selected_class = {"id":"fictional-class", "name":"Kathang-isip na klase"}
	ws.route = "reader"
	ws.lesson = {"id":"fictional-lesson", "content":{"title":"Pagsasanay", "pages":[{"text":"Ang bata ay masaya."}, {"text":"Mabait ang guro."}], "glossary":[]}}
	ws.render()
	await settle()
	check(visible_text(ws, "Magsanay bumasa"), "student reader panel")
	check(not session.passages.is_empty(), "reader configures passage")
	var panel := ws.find_child("ReadAloudPractice", true, false)
	panel._start()
	check(speech.started == -1 and is_instance_valid(ws.confirm), "disclosure before permission")
	ws.confirm.confirmed.emit()
	ws.confirm.hide()
	check(session.state == "permission", "start requests permission after disclosure")
	check(root.get_node("GameAudio").microphone_active, "audio is silenced before microphone permission/capture")
	var id: int = session.request_id
	speech.error.emit(id, "permission")
	await settle()
	check(visible_text(ws, "Hindi pinayagan ang mikropono"), "permission denial feedback")
	root.get_node("Notifications").reset()
	session.start()
	id = session.request_id
	speech.state_changed.emit(id, "listening")
	await settle()
	check(visible_text(ws, "Itigil") and visible_text(ws, "Kanselahin"), "listening controls")
	await capture("listening-480")
	session.stop()
	check(speech.stopped == id and session.state == "processing", "stop requests final result")
	speech.final_transcript.emit(id, "Ang bata masaya.")
	await settle()
	check(visible_text(ws, "Hindi narinig: ay"), "comparison feedback")
	check(visible_text(ws, "Narinig: Ang bata masaya."), "transcript displayed")
	check(not root.get_node("GameAudio").microphone_active, "audio capture lock releases after the final transcript")
	await capture("comparison-480")
	ws._set_busy(true)
	var before_busy: int = session.request_id
	ws.find_child("ReadAloudPractice", true, false)._start()
	check(session.request_id == before_busy, "pending writes prevent starting capture")
	ws._set_busy(false)
	ws.large_text = true
	ws.render()
	check(session.state == "result" and not session.transcript.is_empty(), "text size rebuild preserves current practice")
	await settle()
	for width in [320, 390, 720]:
		DisplayServer.window_set_size(Vector2i(width, 854))
		await settle()
		check(ws.shell.scroll.get_h_scroll_bar().max_value <= ws.shell.scroll.size.x + 1, "no horizontal practice overflow at " + str(width))
		ws.shell.scroll.scroll_vertical = 100000
		await capture("comparison-" + str(width))
	DisplayServer.window_set_size(Vector2i(480, 854))
	session.start()
	check(session.transcript.is_empty(), "retry clears old transcript")
	id = session.request_id
	session.deadline = Time.get_ticks_msec() - 1
	session._process(0)
	check(session.error_code == "timeout" and speech.cancelled == id, "timeout cancels native capture")
	speech.final_transcript.emit(id, "late timeout result")
	check(session.transcript.is_empty(), "timeout ignores late result")
	for code in ["audio", "silence", "recognizer", "unavailable", "busy"]:
		session.start()
		speech.error.emit(session.request_id, code)
		check(session.state == "error" and session.error_code == code, "error mapping: " + code)
	session.start()
	speech.final_transcript.emit(session.request_id, "... !")
	check(session.error_code == "silence", "empty recognized words treated as silence")
	session.start()
	id = session.request_id
	session.cancel()
	speech.final_transcript.emit(id, "late cancelled result")
	speech.state_changed.emit(id, "listening")
	check(session.state == "idle" and session.transcript.is_empty(), "cancel discards stale state and results")
	session.start()
	id = session.request_id
	ws.page = 1
	ws.render()
	speech.final_transcript.emit(id, "previous page")
	check(session.transcript.is_empty() and session.context.ends_with(":1"), "page change invalidates capture")
	words = PackedStringArray()
	for i in range(40): words.append("bata")
	session.configure("multi", " ".join(words))
	session.start()
	id = session.request_id
	session.select_passage(1)
	speech.final_transcript.emit(id, "previous passage")
	check(session.passage == 1 and session.transcript.is_empty(), "passage change cancels capture")
	session.start()
	id = session.request_id
	var background_notification := Node.NOTIFICATION_APPLICATION_FOCUS_OUT if OS.get_name() == "Windows" else Node.NOTIFICATION_APPLICATION_PAUSED
	session.notification(background_notification)
	check(not session.active() and speech.cancelled == id, "desktop background cancellation")
	speech.final_transcript.emit(id, "late background result")
	check(session.state == "idle" and session.transcript.is_empty(), "background cancellation drops late results")
	session.start()
	ws.route = "overview"
	ws.data = {"reading":[]}
	ws.lesson.content["description"] = ""
	ws.lesson.content["questions"] = []
	ws.render()
	check(session.context.is_empty() and not session.active(), "reader exit clears practice")
	ws.route = "reader"
	ws.preview = true
	ws.render()
	check(ws.find_child("ReadAloudPractice", true, false) == null, "teacher preview excluded")
	ws.preview = false
	speech.supported = false
	ws.render()
	await settle()
	check(visible_text(ws, "Hindi magagamit ang pagkilala"), "unavailable service keeps reader usable")
	speech.supported = true
	ws.render()
	session.start()
	ws.sign_out()
	check(session.context.is_empty() and session.transcript.is_empty(), "sign out clears practice")
	var previous_id: int = session.request_id
	session.configure("exit", "Ang bata.")
	session.start()
	var exit_id: int = session.request_id
	var cancellations: Array = speech.cancellations
	ws.queue_free()
	await settle()
	check(cancellations.has(exit_id), "workspace destruction cancels native request")
	var replacement := preload("res://scripts/ReadAloudSession.gd").new()
	root.add_child(replacement)
	replacement.configure("next-workspace", "Ang guro.")
	check(replacement.request_id > previous_id, "request ids remain unique across workspaces")
	replacement._on_result(exit_id, "old workspace result")
	check(replacement.transcript.is_empty(), "old workspace result cannot populate new session")
	replacement.queue_free()
	await settle()
	print("Read-aloud: %s checks; %s failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
