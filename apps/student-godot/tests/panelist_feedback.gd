extends SceneTree
var checks := 0
var failures: Array[String] = []
var cues: Array[String] = []
var audio
var presentation
var ws
var output := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	await create_timer(0.3).timeout
	await process_frame
	await process_frame

func capture(name: String) -> void:
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(name + ".png"))

func emitted(cue: String) -> int:
	return cues.count(cue)

func run() -> void:
	audio = root.get_node("GameAudio")
	presentation = root.get_node("Presentation")
	output = ProjectSettings.globalize_path("res://../../output/panelist-feedback")
	DirAccess.make_dir_recursive_absolute(output)
	# Only the test's output file is written, never a person's audio preferences.
	audio.preferences_path = output.path_join("test-audio-preferences.cfg")
	audio.set_preference("effects", true, false)
	audio.set_preference("music", false, false)
	audio.set_preference("muted", false, false)
	audio.foreground = true
	audio.set_context("game")
	audio.cue_started.connect(func(cue: String): cues.append(cue))
	var payload := {"action":"submit_activity", "operation_id":"first", "index":0}
	var response := {"activity_attempt":{"id":"sample", "answers":[{"correct":true}], "complete":false}}
	await audio.confirmed(payload, response)
	await audio.confirmed(payload, response)
	check(emitted("answer-correct") == 1, "confirmed receipt is audible once")
	await audio.confirmed({"action":"start_activity"}, response)
	check(emitted("answer-correct") == 1, "loading an existing attempt stays silent")
	await audio.confirmed(payload, {"error":{"code":"unconfirmed"}})
	check(emitted("answer-correct") == 1, "unconfirmed requests never play success")
	response.activity_attempt.id = "zero"
	response.activity_attempt.answers = [{"correct":false}]
	response.activity_attempt.complete = true
	await audio.confirmed(payload, response)
	check(emitted("answer-reflect") == 1 and emitted("activity-complete") == 1, "zero score gets gentle review and the same completion cue")
	response.activity_attempt.id = "practice"
	response.activity_attempt.answers = [{"practice":true}]
	await audio.confirmed(payload, response)
	check(emitted("answer-correct") == 1 and emitted("activity-complete") == 2, "ungraded practice has completion without correctness")
	response.activity_attempt.id = "timeout"
	response.activity_attempt.answers = [{"timeout":true}]
	await audio.confirmed(payload, response)
	check(emitted("answer-reflect") == 2, "timeout gets review rather than success")
	await audio.confirmed({"action":"reading", "lesson_id":"already-read"}, {"reading":{"complete":true}}, true)
	check(emitted("reading-complete") == 0, "rereading a completed lesson never repeats its completion sound")
	await audio.confirmed({"action":"reading", "lesson_id":"new-reading"}, {"reading":{"complete":true}})
	await audio.confirmed({"action":"reading", "lesson_id":"new-reading"}, {"reading":{"complete":true}})
	check(emitted("reading-complete") == 1, "reading receipt is confirmed and deduplicated")
	audio.set_context("home")
	check(audio.effects.any(func(player): return player.playing), "confirmed completion can finish during the result-screen transition")
	var before := cues.size()
	audio.set_microphone(true)
	audio.play_cue("ui-tap")
	response.activity_attempt.id = "silent-capture"
	await audio.confirmed(payload, response)
	check(cues.size() == before and audio.effects.all(func(player): return not player.playing), "capture silences effects and consumes events")
	audio.set_microphone(false)
	await audio.confirmed(payload, response)
	check(cues.size() == before, "ending capture never replays feedback")
	audio.set_context("home")
	audio.set_preference("music", true, false)
	check(audio.players.any(func(player): return player.playing), "optional music starts in the learner context")
	audio.set_microphone(true)
	check(audio.players.all(func(player): return not player.playing or player.stream_paused), "capture pauses background music")
	audio.set_microphone(false)
	audio._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(not audio.audible(), "backgrounding silences game audio")
	audio._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(audio.audible(), "foreground restores the current enabled context")
	audio.set_context("")
	check(not audio.audible() and audio.players.all(func(player): return not player.playing or player.stream_paused), "teacher/auth context keeps learning audio and music quiet")
	audio.set_context("game")
	response.activity_attempt.id = "cancelled-completion"
	response.activity_attempt.answers = [{"correct":true}]
	audio.confirmed(payload, response)
	audio.set_preference("muted", true, false)
	audio.set_preference("muted", false, false)
	before = emitted("activity-complete")
	await create_timer(1.2).timeout
	check(emitted("activity-complete") == before, "mute cancels queued completion even if immediately unmuted")
	audio.set_preference("music_volume", 0.35)
	audio.set_preference("effects_volume", 0.65)
	audio.set_preference("muted", true)
	var restored = load("res://scripts/GameAudio.gd").new()
	restored.preferences_path = audio.preferences_path
	root.add_child(restored)
	check(restored.muted and is_equal_approx(restored.music_volume, 0.35) and is_equal_approx(restored.effects_volume, 0.65), "device audio preferences survive service recreation")
	root.remove_child(restored)
	restored.queue_free()
	audio.set_preference("music", false)
	audio.set_preference("effects", true)
	audio.set_preference("muted", false)
	audio.end_session()
	check(presentation.feedback_kind({"correct":true}) == "correct", "correct uses semantic green")
	check(presentation.feedback_kind({"correct":false}) == "review", "incorrect uses gentle amber")
	check(presentation.feedback_kind({"practice":true}) == "neutral", "ungraded practice stays neutral")
	check(presentation.feedback_title({"timeout":true}).contains("oras"), "timeout explicitly explains the outcome")
	check(presentation.score_text(0, 5) == "Iskor: 0 sa 5 (0%)", "a graded zero earns zero percent")
	check(presentation.score_text(2, 3) == "Iskor: 2 sa 3 (67%)", "partial credit rounds to the nearest percent")
	check(presentation.score_text(5, 5) == "Iskor: 5 sa 5 (100%)", "full credit earns one hundred percent")
	check(presentation.score_text(0, 0) == "Iskor: 0 sa 0", "an empty total has no percentage")
	ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	ws.teacher = false
	ws.loading = false
	ws.selected_class = {"id":"fictional-class", "name":"Kathang-isip na klase"}
	ws.lesson = {"id":"fictional-lesson", "content":{"title":"Bayanihan sa paaralan", "questions":[]}}
	ws.activity_ui.activity = {"id":"fictional-game", "mode":"multiple_choice", "title":"Pili-salita", "items":[{"id":"q1", "prompt":"Ano ang ibig sabihin ng maayos sa talata?", "choices":["Malinis at organisado", "Magulo", "Mabagal"]}]}
	ws.activity_ui.record = {"kind":"assessment", "complete":true, "score":0, "answers":[{"correct":false, "response":1, "solution":0, "explanation":"Ang maayos ay malinis at organisado. Balikan ang paliwanag at ihambing ito sa iyong sagot."}]}
	ws.route = "activity_result"
	for dimensions in [Vector2i(320,500), Vector2i(390,844), Vector2i(480,854), Vector2i(720,1280), Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		ws.render()
		await settle()
		for target in get_nodes_in_group("readable_text"):
			if target is Control and target.is_visible_in_tree() and ws.is_ancestor_of(target):
				var minimum := 14 if target.get_meta("text_role", "body") == "metadata" else 16
				var physical_size: float = target.get_theme_font_size("font_size") * absf(target.get_global_transform_with_canvas().get_scale().y) * root.size.y / root.get_visible_rect().size.y
				check(physical_size >= minimum - 0.1, "readable text at %s: %s (%s px)" % [dimensions, target.get_class(), physical_size])
		check(ws.shell.size.x <= root.get_visible_rect().size.x+1, "result fits " + str(dimensions))
		await capture("result-%sx%s" % [dimensions.x, dimensions.y])
	ws.route = "profile"
	DisplayServer.window_set_size(Vector2i(480,854))
	ws.render()
	await settle()
	var quick_mute := ws.body.find_child("QuickMute", true, false) as Button
	check(quick_mute.get_theme_font("font") == preload("res://scripts/Typography.gd").font("button", 2.0), "quick mute uses the oversampled button font")
	ws.shell.scroll.scroll_vertical = int(ws.shell.scroll.get_v_scroll_bar().max_value)
	await capture("audio-settings")
	check(ws.body.find_child("Audio_music", true, false) != null and quick_mute.is_visible_in_tree(), "settings and quick mute are reachable")
	var music_switch: Button = ws.body.find_child("Audio_music", true, false)
	music_switch.button_pressed = true
	check(audio.music_enabled and music_switch.text.contains("naka-on"), "music control updates state and its visible label")
	quick_mute.pressed.emit()
	check(audio.muted and ws.body.find_child("Audio_muted", true, false).button_pressed, "quick mute synchronizes with settings")
	check(quick_mute.text == "Ibalik ang tunog" and quick_mute.accessibility_name == quick_mute.text, "muted quick action shows and announces how to restore sound")
	await capture("audio-settings-muted")
	quick_mute.pressed.emit()
	check(not audio.muted and quick_mute.text == "I-mute ang lahat" and quick_mute.accessibility_name == quick_mute.text, "quick action restores sound and its original label")
	audio.set_preference("music", false)
	ws.route = "activity_play"
	ws.activity_ui.record = {"id":"fictional-attempt", "kind":"assessment", "state":"active", "answers":[]}
	ws.activity_ui.feedback_index = -1
	ws.activity_ui.response = 1
	ws.render()
	await settle()
	var selected: Button
	for target in ws.target_buttons:
		if target.text == "✓ Magulo":
			selected = target
	check(selected != null and selected.button_pressed, "selected answer exposes its pressed state")
	check(ws.body.find_child("ActivityProgress", true, false).value == 0, "unsubmitted choices never advance progress")
	await capture("selected-answer")
	ws.route = "home"
	ws.data = {"lessons":[], "reading":[], "attempts":[]}
	DisplayServer.window_set_size(Vector2i(320,700))
	ws.render()
	await capture("home-320")
	ws.teacher = true
	ws.route = "profile"
	ws.render()
	await capture("teacher-profile-320")
	check(audio.context.is_empty(), "teacher profile cannot play learner music")
	ws.queue_free()
	await process_frame
	check(audio.context.is_empty(), "workspace teardown stops its audio context")
	var app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	app.show_login(true)
	await capture("student-login-320")
	app.queue_free()
	await process_frame
	await process_frame
	var summary := {"checks":checks, "failures":failures, "fixture_only":true, "physical_device":false}
	var file := FileAccess.open(output.path_join("report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "\t"))
	print(JSON.stringify(summary))
	quit(0 if failures.is_empty() else 1)
