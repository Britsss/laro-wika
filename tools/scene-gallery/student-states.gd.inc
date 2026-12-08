func gallery_need(ok: bool, message: String) -> void:
	if not ok:
		fixture_error = message

func gallery_state() -> void:
	var id: String = spec.id
	if id.begins_with("narration-"):
		await gallery_narration(id)
		return
	if id.begins_with("dictation-"):
		await gallery_dictation(id)
		return
	match id:
		"home", "lessons", "lessons-sequence", "gallery-locked":
			ws.data.reading = []
			ws.data.attempts = []
			ws.data.activity_attempts = []
			ws.render()
		"home-finished":
			ws.data.lessons = ws.data.lessons.filter(func(entry): return entry.content.get("kind", "lesson") != "game")
			ws.render()
		"home-no-class":
			ws.selected_class = {}
			ws.data = {}
			ws.render()
		"lessons-empty", "progress-empty":
			for key in ["lessons", "reading", "attempts", "activity_attempts", "achievements"]:
				ws.data[key] = []
			ws.render()
		"speech-unavailable":
			ws.read_aloud.adapter.supported = false
			ws.read_aloud.clear()
			ws.render()
			await settle()
			ws.shell.scroll.ensure_control_visible(ws.find_child("ReadAloudPractice", true, false))
		"progress-offline":
			await go_offline()
			ws.render()
		"badges", "achievement-backfill":
			var badge_name := "Badge_reading_3" if id == "badges" else "Badge_reading_1"
			var badge := ws.find_child(badge_name, true, false) as Control
			gallery_need(badge != null, "Badge is missing")
			if badge:
				await settle()
				var scroll: ScrollContainer = ws.shell.scroll
				for step in 24:
					var bounds := badge.get_global_rect()
					var pane := scroll.get_global_rect().grow(-8)
					if bounds.position.y >= pane.position.y and bounds.end.y <= pane.end.y:
						break
					var offset := bounds.position.y - pane.position.y if bounds.position.y < pane.position.y else bounds.end.y - pane.end.y
					scroll.scroll_vertical += clampi(roundi(offset), -60, 60)
					await process_frame
				var final := badge.get_global_rect()
				var visible := scroll.get_global_rect()
				gallery_need(final.position.y >= visible.position.y and final.end.y <= visible.end.y, "Badge is outside the visible pane")
		"audio-settings":
			await gallery_scroll_to("AudioSettingsToggle")
		"profile-help":
			await gallery_scroll_to("StudentHelpToggle")
		"progress-assessment-sync":
			ws.data.attempts = [{"id":"gallery-zero","lesson_id":LEGACY,"complete":true,"score":0,"total":2}]
			ws.data.activity_attempts.append({"id":"gallery-pending","lesson_id":BOOK,"mode":"matching","kind":"assessment","complete":true,"pending_sync":true})
			ws.render()
			await settle()
			for label in ws.body.find_children("*", "Label", true, false):
				if label.text.begins_with("Mga salita sa pamayanan") and "naghihintay ng sync" in label.text:
					ws.shell.scroll.ensure_control_visible(label)
					return
			gallery_need(false, "Pending assessment record not found")
		"game-answer-correct", "game-answer-wrong":
			var authored: Dictionary = activities.filter(func(item): return item.mode == "multiple_choice")[0].items[0]
			var correct := id == "game-answer-correct"
			var index: int = int(authored.solution) if correct else (int(authored.solution) + 1) % authored.choices.size()
			var choice := str(authored.choices[index])
			var selected := await press(choice)
			if not selected:
				selected = await press("○ " + choice)
			gallery_need(selected, "Choice unavailable")
			gallery_need(await press("Sagot ko na"), "Submit answer unavailable")
			var answers: Array = ws.activity_ui.record.get("answers", [])
			gallery_need(not answers.is_empty() and answers.back().get("correct") == correct and notices.has_modal(), "Expected feedback was not shown")
		"story-passage-closed":
			gallery_need(await press("Balikan ang teksto") and not ws.activity_ui.passage_open, "Passage did not collapse")
		"typed-answer-keyboard", "password-keyboard":
			var field: LineEdit = ws.edit_fields.written_response if id == "typed-answer-keyboard" else ws.edit_fields.confirm_password
			field.grab_focus()
			root.get_node("KeyboardLayout")._set_test_height(320)
			await settle()
			gallery_need(field.has_focus(), "Keyboard focus was lost")
		"time-expired":
			ws.activity_ui.timer_until += 300
			var deadline := Time.get_ticks_msec() + 24000
			while not notices.has_modal() and Time.get_ticks_msec() < deadline:
				await create_timer(0.15).timeout
			var answers: Array = ws.activity_ui.record.get("answers", [])
			gallery_need(not answers.is_empty() and answers.back().get("timeout", false) and notices.has_modal(), "Scored timer did not produce timeout feedback")
		"profile", "profile-reduced":
			root.get_node("Motion").set_reduced(id == "profile-reduced", false)
			ws.render()
			if id == "profile-reduced":
				await gallery_scroll_to("ReducedMotion")
		"profile-nickname-optional", "profile-nickname-saved":
			await press("#AkoEditProfile")
			await press("#AkoEditName")
			if id == "profile-nickname-optional":
				ws.edit_fields.nickname.clear()
				gallery_need(ws.edit_fields.nickname.is_visible_in_tree(), "Optional nickname editor is hidden")
			else:
				ws.edit_fields.nickname.text = "Maya Demo"
				await ws.native_accounts.save_nickname()
				gallery_need(backend.profile.get("nickname") == "Maya Demo" and notices.has_modal(), "Nickname was not saved")
		"profile-large":
			gallery_need(await press("#LargerLearningText") and ws.large_text, "Larger text toggle did not change")
		"profile-muted":
			root.get_node("GameAudio").set_preference("muted", true, false)
			gallery_need(button("Ibalik ang tunog") != null, "Mute control did not update")
			await gallery_scroll_to("QuickMute")
		"password-validation":
			await ws.native_accounts.change_password()
			gallery_need(notices.has_modal(), "Password validation is hidden")
		"password-saved", "password-current-incorrect":
			ws.tab = 4
			ws.route = "account_password"
			ws.render()
			ws.edit_fields.current_password.text = "FictionalStudent!2026" if id == "password-saved" else "IncorrectTemporary!2026"
			ws.edit_fields.new_password.text = "FictionalRevised!2026"
			ws.edit_fields.confirm_password.text = "FictionalRevised!2026"
			await ws.native_accounts.change_password()
			gallery_need(ws.route == spec.route and notices.has_modal(), "Password form did not show the expected result")
		"profile-signout":
			ws.sign_out()
			await settle()
			gallery_need(app.screen == "landing", "Student sign-out did not return to account entry")

func gallery_scroll_to(node_name: String) -> void:
	var target := ws.find_child(node_name, true, false) as Control
	gallery_need(target != null and target.is_visible_in_tree(), "Missing scroll target " + node_name)
	if not target:
		return
	await settle()
	var scroll: ScrollContainer = ws.shell.scroll
	scroll.scroll_vertical += maxi(0, roundi(target.global_position.y - scroll.global_position.y - 16))
	await settle()

func gallery_narration(id: String) -> void:
	var playback = root.get_node("Narration")
	var audio = root.get_node("GameAudio")
	playback.stop()
	var voice := preload("res://tests/narration.gd").FakeVoice.new()
	playback._voice.playback_event.disconnect(playback._on_event)
	playback._voice = voice
	voice.playback_event.connect(playback._on_event)
	audio.foreground = true
	if id == "narration-muted":
		audio.set_preference("muted", true, false)
	if id == "narration-microphone":
		audio.set_microphone(true)
	gallery_need(await press("#NarrationToggle"), "Narration control unavailable")
	if not fixture_error.is_empty():
		return
	match id:
		"narration-speaking", "narration-instructions":
			voice.report("started")
		"narration-unavailable":
			voice.report("unavailable")
		"narration-failed":
			voice.report("failed")
	var status := ws.find_child("NarrationStatus", true, false) as Label
	gallery_need(status != null and status.visible and not status.text.is_empty(), "Narration status unavailable")
	if status:
		ws.shell.scroll.ensure_control_visible(status)

func gallery_dictation(id: String) -> void:
	var session = ws.read_aloud
	session.clear()
	session.adapter.free()
	var adapter := preload("res://tests/fake_speech.gd").new()
	adapter.supported = id != "dictation-unavailable"
	session.adapter = adapter
	session.add_child(adapter)
	adapter.state_changed.connect(session._on_state)
	adapter.final_transcript.connect(session._on_result)
	adapter.error.connect(session._on_error)
	ws.render()
	await settle()
	if not adapter.supported:
		gallery_need(button("Sabihin ang sagot") == null, "Unsupported microphone is still available")
		return
	session.disclosed = id != "dictation-consent"
	var trigger := button("Sabihin ang sagot") as Button
	gallery_need(trigger != null, "Dictation control unavailable")
	if not trigger:
		return
	var panel := trigger.get_parent() as Control
	trigger.pressed.emit()
	await settle()
	match id:
		"dictation-consent":
			gallery_need(notices.has_modal(), "Microphone consent is missing")
		"dictation-preparing", "dictation-listening", "dictation-processing":
			adapter.state_changed.emit(session.request_id, id.trim_prefix("dictation-"))
		"dictation-transcript":
			adapter.final_transcript.emit(session.request_id, "hinuha")
			gallery_need(ws.edit_fields.written_response.text == "hinuha" and ws.activity_ui.record.answers.is_empty(), "Transcript was not left for review")
		"dictation-denied":
			adapter.error.emit(session.request_id, "permission")
			gallery_need(notices.has_modal(), "Permission error notice is missing")
	ws.shell.scroll.ensure_control_visible(panel)
