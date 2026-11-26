extends SceneTree
var checks := 0
var failures: Array[String] = []
var cues: Array[String] = []
var audio

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func expect_press(button: Button, cue: String, message: String) -> void:
	cues.clear()
	button.pressed.emit()
	check(cues == [cue], message)

func run() -> void:
	audio = root.get_node("GameAudio")
	var startup_config := ConfigFile.new()
	startup_config.load(audio.preferences_path)
	check(audio.music_enabled == bool(startup_config.get_value("audio", "music", true)), "startup enables music by default and honors saved choices")
	audio.set_preference("effects", true, false)
	audio.set_preference("muted", false, false)
	audio.set_preference("effects_volume", 0.8, false)
	audio.set_preference("music", false, false)
	audio.foreground = true
	audio.set_context("")
	audio.cue_started.connect(func(cue: String): cues.append(cue))
	var app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	root.get_node("Motion").set_reduced(true, false)
	app.show_landing()
	check(audio.context == "entry" and audio._music_context.is_empty(), "entry respects disabled music")
	audio.set_preference("music", true, false)
	var entry_player: AudioStreamPlayer = audio.players[audio._music_player]
	check(entry_player.playing and entry_player.stream == audio._stream("bgm-account-entry"), "landing starts account music")
	expect_press(app.buttons[0], "ui-tap", "landing role activation plays once across transition")
	check(app.screen == "student_login" and audio.ui_player.playing, "entry transition retains UI playback")
	expect_press(app.find_child("StudentBack", true, false), "ui-back", "student entry back has distinct cue")
	app.show_login(false)
	expect_press(app.find_child("TeacherBack", true, false), "ui-back", "teacher role-return arrow uses back cue")
	app.show_login(true)
	var before: String = app.screen
	cues.clear()
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(cues == ["ui-back"] and app.screen != before, "system back navigates entry with one cue")
	cues.clear()
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(cues.is_empty(), "system back at landing is silent")
	var normal := Button.new()
	normal.text = "Continue"
	normal.pressed.connect(func(): normal.disabled = true)
	root.add_child(normal)
	expect_press(normal, "ui-tap", "audio precedes handlers that disable buttons")
	cues.clear()
	normal.pressed.emit()
	check(cues.is_empty(), "disabled activation stays silent")
	normal.disabled = false
	for key in ["muted", "effects", "effects_volume"]:
		audio.set_preference(key, true if key == "muted" else false if key == "effects" else 0.0, false)
		cues.clear()
		normal.pressed.emit()
		check(cues.is_empty(), key + " suppresses UI audio")
		normal.disabled = false
		audio.set_preference(key, false if key == "muted" else true if key == "effects" else 0.8, false)
	for state in ["microphone", "background"]:
		if state == "microphone": audio.set_microphone(true)
		else: audio._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		cues.clear()
		audio.play_cue("ui-tap")
		check(cues.is_empty() and not audio.ui_player.playing, state + " suppresses and stops UI audio")
		if state == "microphone": audio.set_microphone(false)
		else: audio._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	var back := Button.new()
	back.text = "← Bumalik"
	root.add_child(back)
	expect_press(back, "ui-back", "arrow-prefixed return is tagged")
	back.set_meta("audio_cue", "ui-tap")
	back.text = "Ako"
	expect_press(back, "ui-tap", "reused control changes semantic cue")
	back.set_meta("audio_silent", true)
	cues.clear()
	back.pressed.emit()
	check(cues.is_empty(), "silent controls stay silent")
	cues.clear()
	audio.play_cue("word-reveal")
	audio.play_cue("answer-correct")
	check(cues.is_empty(), "entry context suppresses learning cues")
	check(audio.players[audio._music_player] == entry_player and entry_player.playing, "entry navigation keeps its player")
	audio.set_context("home")
	var workspace_player: AudioStreamPlayer = audio.players[audio._music_player]
	check(workspace_player.playing and workspace_player.stream == audio._stream("bgm-student-workspace"), "workspace starts its theme")
	audio.set_context("reading")
	check(audio.players[audio._music_player] == workspace_player, "reading keeps workspace theme")
	audio.set_context("game")
	var game_player: AudioStreamPlayer = audio.players[audio._music_player]
	check(game_player.playing and game_player.stream == audio._stream("bgm-games"), "game starts its theme")
	for track in ["bgm-account-entry", "bgm-student-workspace", "bgm-games"]:
		var stream: AudioStreamWAV = audio._stream(track)
		check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_end > 0, track + " loops")
	audio.set_microphone(true)
	check(game_player.stream_paused, "capture pauses game music")
	audio.set_microphone(false)
	check(game_player.playing and not game_player.stream_paused, "game music resumes after capture")
	audio.set_preference("music", false, false)
	audio.set_context("home")
	audio.play_cue("word-reveal")
	check(cues == ["word-reveal"], "special learning cue remains available")
	audio.play_cue("ui-back")
	audio.set_context("")
	check(audio.ui_player.playing and audio.effects.all(func(player): return not player.playing), "context exit preserves only UI sound")
	var notices = root.get_node("Notifications")
	notices.show_message(app, "information", "Audio test", "Fictional test notice")
	await process_frame
	expect_press(notices.current.get_ok_button(), "ui-back", "modal close has one back sound")
	notices.show_message(app, "confirmation", "Audio test", "Fictional test notice", {"action_text":"Continue", "cancel_text":"Bumalik"})
	await process_frame
	expect_press(notices.current.get_cancel_button(), "ui-back", "modal cancellation has one back sound")
	notices.show_message(app, "information", "Audio test", "Fictional test notice")
	await process_frame
	cues.clear()
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(cues == ["ui-back"], "system modal dismissal plays once")
	notices.show_message(app, "information", "Audio test", "Fictional required notice", {"required":true})
	await process_frame
	cues.clear()
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(cues.is_empty() and notices.has_modal(), "required modal blocks back silently")
	notices.reset()
	# Use native workspace shells to cover both roles and their return controls.
	for teacher in [false, true]:
		var shell = load("res://scripts/WorkspaceFrame.gd").new()
		root.add_child(shell)
		shell.build(teacher, "Audio test", "", 0, true, func(_destination): pass, false, false, not teacher)
		var returns := 0
		for button in shell.find_children("*", "Button", true, false):
			if button.get_meta("audio_cue", "") == "ui-back":
				expect_press(button, "ui-back", "native role return cue: " + str(teacher))
				returns += 1
		check(returns > 0, "native role exposes tagged back action: " + str(teacher))
		if teacher:
			shell.update_teacher("Audio test", 0, false, true)
			expect_press(shell.header.find_child("HomeAccount", true, false), "ui-tap", "reused teacher header restores profile tap")
			shell.update_teacher("Audio test", 0, true, false)
			expect_press(shell.header.find_child("HomeAccount", true, false), "ui-back", "reused teacher header restores return cue")
		shell.queue_free()
	# Keyboard and pointer activate the same pressed path, once each.
	normal.queue_free()
	back.queue_free()
	app.queue_free()
	await process_frame
	var input_button := Button.new()
	input_button.text = "Input test"
	input_button.position = Vector2(40, 40)
	input_button.size = Vector2(240, 100)
	root.add_child(input_button)
	await process_frame
	input_button.grab_focus()
	cues.clear()
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = "ui_accept"
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	check(cues == ["ui-tap"], "keyboard activation produces one tap")
	cues.clear()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = Vector2(80, 80)
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	check(cues == ["ui-tap"], "pointer activation produces one tap")
	cues.clear()
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = Vector2(80, 80)
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	check(cues == ["ui-tap"], "touch activation produces one tap")
	check(audio._stream("ui-tap") != audio._stream("ui-back"), "tap and back load distinct streams")
	input_button.queue_free()
	for player in audio.players:
		player.stream_paused = false
		player.stop()
	await create_timer(0.6).timeout
	print(JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
