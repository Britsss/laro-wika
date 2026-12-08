extends "res://tests/student_button_feedback.gd"

func _run() -> void:
	root.get_node("GameAudio").music_enabled = false
	var motion := root.get_node("Motion")
	for dimensions in [Vector2i(320, 500), Vector2i(1200, 800)]:
		var workspace = load("res://tests/student_reading_fixture.gd").new()
		root.add_child(workspace)
		workspace.selected_class = {"id":"press-class", "name":"Venus", "grade":6, "active":true}
		workspace.classes = [workspace.selected_class]
		workspace.loading = false
		workspace.data = _fixture()
		workspace.lesson = workspace.data.lessons[0]
		var ui = workspace.activity_ui
		var meaning := "Nakadarama ng tuwa dahil sa isang magandang pangyayari o karanasang ibinahagi sa kaibigan."
		ui.activity = {"id":"cards", "mode":"flashcard", "title":"Balik-salita", "items":[
			{"id":"word", "prompt":"masaya", "meaning":meaning, "explanation":""}]}
		root.size = dimensions
		root.content_scale_size = dimensions
		workspace.large_text = dimensions.x == 320
		workspace.route = "activity_play"
		ui.feedback_index = -1
		workspace.flashcard_submissions = 0
		ui.record = {"id":"cards-attempt", "lesson_id":workspace.lesson.id, "activity_id":"cards",
			"state":"active", "kind":"practice", "complete":false, "answers":[]}
		ui.reset_response()
		workspace.render()
		await _settle()
		var card := workspace.find_child("ReviewFlashcard", true, false) as Control
		var flip := _game_detail_button(workspace, "Buksan ang kahulugan")
		var known := _game_detail_button(workspace, "Naaalala ko")
		var review := _game_detail_button(workspace, "Balikan ko")
		_check(not known.is_visible_in_tree(), "ratings start hidden")
		motion.set_reduced(false, false)
		var point := _canvas_point(card, Vector2(card.size.x / 2, 25))
		if dimensions.x == 320:
			_touch(point, true)
			_touch(point, false)
		else:
			_mouse(point, true)
			_mouse(point, false)
		await process_frame
		_check(card.has_meta("turning"), "pressing the card starts a turn at %s" % dimensions)
		flip.pressed.emit()
		await create_timer(0.35).timeout
		_check(ui.reveal and card.scale == Vector2.ONE and known.is_visible_in_tree(), "one reveal after repeated activation")
		var definition: Label = card.get_child(0).get_child(1)
		_check(definition.text == meaning and definition.get_visible_line_count() == definition.get_line_count() and definition.size.x <= card.size.x, "the entire meaning fits the card")
		flip.grab_focus()
		_key(KEY_SPACE, true)
		_key(KEY_SPACE, false)
		known.pressed.emit()
		_check(workspace.flashcard_submissions == 0, "rating during a turn is ignored")
		await create_timer(0.35).timeout
		_check(not ui.reveal and flip.has_focus() and flip.text == "Buksan ang kahulugan", "keyboard flips back and keeps focus")
		motion.set_reduced(true, false)
		flip.pressed.emit()
		_check(ui.reveal and flip.text == "Balik sa salita" and card.scale == Vector2.ONE, "reduced motion reveals instantly")
		flip.pressed.emit()
		_check(not ui.reveal and not review.is_visible_in_tree() and ui.record.answers.is_empty(), "returning to the word keeps the same unrated card")
		flip.pressed.emit()
		var rating := "review" if dimensions.x == 320 else "known"
		var choice := review if rating == "review" else known
		choice.pressed.emit()
		choice.pressed.emit()
		await _settle()
		_check(workspace.flashcard_submissions == 1 and ui.record.answers.size() == 1 and ui.record.answers[0].response == rating, "the chosen rating is recorded once")
		workspace.queue_free()
		await process_frame
		await process_frame
	print("Flashcard flips: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
