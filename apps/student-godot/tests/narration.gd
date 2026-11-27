extends SceneTree

const Voice := preload("res://scripts/NarrationVoice.gd")
const PAGE := "Ang araw ay sumisikat. Masayang naglalakad si Niña."
const INSTRUCTIONS := "Pumili ng sagot bago pindutin ang kumpirmasyon."

var checks := 0
var failures := 0
var workspace: Control
var narration: Node


class FakeVoice extends RefCounted:
	signal playback_event(id: int, event: String)
	var requests: Array[Dictionary] = []
	var stops := 0

	func speak(id: int, text: String) -> void:
		requests.append({"id": id, "text": text})

	func stop() -> void:
		stops += 1

	func report(event: String) -> void:
		playback_event.emit(requests.back().id, event)


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)


func toggle() -> Button:
	return workspace.find_child("NarrationToggle", true, false) as Button


func run() -> void:
	var playback := load("res://scripts/Narration.gd")
	var long_text := PAGE + " " + "Mahabang pangungusap ito na walang tuldok ".repeat(23).strip_edges()
	var chunks: PackedStringArray = playback.split_text(long_text)
	check(chunks.size() > 2 and chunks[0] == PAGE, "Long narration prefers sentence breaks.")
	check(" ".join(chunks) == long_text, "Chunking preserves words and punctuation in order.")
	check("".join(playback.split_text("ñ".repeat(800))) == "ñ".repeat(800), "A long unbroken word preserves Unicode.")
	check(Voice._filipino_voice([{"language":"en-PH", "id":"english"}]).is_empty(), "No unrelated voice is selected.")
	check(Voice._filipino_voice([{"language":"tl", "id":"tagalog"}, {"language":"FIL_ph", "id":"filipino"}]) == "filipino", "Prefer the Filipino locale to the Tagalog fallback.")
	narration = root.get_node("Narration")
	if "--system-voice" in OS.get_cmdline_user_args():
		var system_voice: RefCounted = narration._voice
		var events: Array[String] = []
		system_voice.playback_event.connect(func(_id: int, event: String): events.append(event))
		system_voice.speak(20, PAGE)
		var deadline := Time.get_ticks_msec() + 15000
		while not events.has("finished") and not events.has("unavailable") and not events.has("failed") and Time.get_ticks_msec() < deadline:
			await process_frame
		print("System narration events: ", events)
		check(events.has("unavailable") or events.has("finished"), "The system voice plays or reports cleanly that it is unavailable.")
		system_voice.stop()
		quit(1 if failures else 0)
		return
	var fake := FakeVoice.new()
	narration._voice.playback_event.disconnect(narration._on_event)
	narration._voice = fake
	fake.playback_event.connect(narration._on_event)
	var audio := root.get_node("GameAudio")
	audio.set_preference("muted", false, false)
	root.size = Vector2i(320, 640)
	workspace = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(workspace)
	workspace.loading = false
	workspace.selected_class = {"id":"class", "name":"Kathang-isip"}
	workspace.lesson = {"id":"lesson", "content":{
		"title":"Pagsubok", "pages":[{"text":long_text}, {"text":"Ikalawang pahina."}],
		"questions":[{"prompt":"Ano ang nakita mo?", "choices":["Araw", "Buwan", "Ulap"]}], "glossary":[],
	}}
	workspace.route = "reader"
	workspace.render()
	await process_frame
	await process_frame
	check(toggle() != null and fake.requests.is_empty(), "The reader opens without autoplay.")
	check(workspace.find_child("ReadingPassage", true, false).text == long_text, "The original lesson remains visible.")
	var limits: Rect2 = workspace.shell.scroll.get_global_rect()
	var bounds := toggle().get_global_rect()
	check(bounds.position.x >= limits.position.x and bounds.end.x <= limits.end.x, "The control fits inside the narrow reader.")
	toggle().grab_focus()
	check(toggle().has_focus(), "The narration control can receive keyboard focus.")
	audio.foreground = true
	var accept := InputEventKey.new()
	accept.keycode = KEY_ENTER
	accept.physical_keycode = KEY_ENTER
	accept.pressed = true
	root.push_input(accept, true)
	accept = accept.duplicate()
	accept.pressed = false
	root.push_input(accept, true)
	await process_frame
	check(fake.requests.size() == 1 and toggle().text == "Itigil ang pakikinig" and audio.narrating, "Tap starts narration and ducks music.")
	if fake.requests.is_empty():
		printerr("Keyboard activation did not reach narration.")
		quit(1)
		return
	fake.report("started")
	var requests_before_reading: Dictionary = workspace.pending.duplicate(true)
	var initial_id: int = fake.requests.front().id
	for chunk in chunks:
		check(fake.requests.back().text == chunk, "The next utterance matches the next visible chunk.")
		fake.report("finished")
	check(not narration.active() and not audio.narrating, "Completion restores the play button and background music.")
	check(workspace.pending == requests_before_reading and workspace.data.get("reading", []).is_empty(), "Listening does not record reading.")
	if DisplayServer.get_name() == "headless":
		toggle().pressed.emit()
	else:
		var touch := InputEventScreenTouch.new()
		touch.position = root.get_screen_transform() * toggle().get_global_rect().get_center()
		touch.pressed = true
		Input.parse_input_event(touch)
		await process_frame
		touch = touch.duplicate()
		touch.pressed = false
		Input.parse_input_event(touch)
		await process_frame
		check(narration.active(), "A touch tap starts narration in the narrow reader.")
	fake.playback_event.emit(initial_id, "failed")
	check(narration.active() and fake.requests.back().text == PAGE, "Replay starts from the beginning and ignores stale callbacks.")
	workspace.large_text = true
	workspace.render()
	check(narration.active() and toggle().text == "Itigil ang pakikinig", "Text resizing keeps the same narration and updated control.")
	toggle().pressed.emit()
	check(not narration.active() and fake.stops > 0 and not audio.narrating, "The same focused control stops playback.")
	toggle().pressed.emit()
	workspace.page = 1
	workspace.render()
	fake.report("started")
	check(not narration.active() and narration.message().is_empty(), "Page changes cancel narration and ignore late callbacks.")
	toggle().pressed.emit()
	audio.set_microphone(true)
	check(not narration.active(), "Microphone handoff stops narration.")
	toggle().pressed.emit()
	check(narration.message().contains("mikropono") and not narration.active(), "Playback stays off during microphone use.")
	audio.set_microphone(false)
	toggle().pressed.emit()
	audio.set_preference("muted", true, false)
	check(not narration.active() and narration.message().contains("mute"), "Muting stops playback and shows a status.")
	audio.set_preference("muted", false, false)
	toggle().pressed.emit()
	narration.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(not narration.active(), "Backgrounding stops playback.")
	toggle().pressed.emit()
	fake.report("unavailable")
	check(narration.message().contains("Walang naka-install") and not narration.active(), "Missing Filipino voice leaves readable content and a retry control.")
	toggle().pressed.emit()
	fake.report("failed")
	check(narration.message().contains("Subukan muli"), "Playback failure explains how to retry.")
	workspace.activity_ui.open(workspace.lesson, {"id":"timer", "title":"Oras", "mode":"time_attack", "instructions":INSTRUCTIONS, "items":[{}]})
	check(toggle() != null and toggle().text == "Pakinggan ang panuto", "Timed games offer narration before starting.")
	toggle().pressed.emit()
	check(fake.requests.back().text.begins_with(INSTRUCTIONS + "\n20 segundo bawat tanong.") and workspace.activity_ui.timer_until == 0,
		"Narration includes the displayed timed rules and leaves the timer idle.")
	workspace.route = "question"
	workspace.render()
	check(not narration.active() and toggle() != null, "Leaving game setup stops playback and legacy Pili-salita has an instruction control.")
	toggle().pressed.emit()
	check(fake.requests.back().text == "Piliin ang sagot, saka pindutin ang “Sagot ko na.”", "Legacy narration reads the instructions on screen.")
	workspace.queue_free()
	await process_frame
	check(not narration.active(), "Closing the workspace stops playback.")
	print("Narration checks: %s, failures: %s" % [checks, failures])
	quit(1 if failures else 0)
