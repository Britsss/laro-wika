extends RefCounted
## All activity UI uses the existing workspace controls and authenticated gateway.
const Progression := preload("res://scripts/StudentProgression.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")
const NAMES := {"multiple_choice":"Pili-salita", "matching":"Tambalang Salita", "drag_match":"Salita-sort", "flashcard":"Balik-salita", "story":"Kuwento-quest", "time_attack":"Oras-salita", "typing":"Buo-pangungusap", "typed_answer":"Isulat ang Salita", "spoken_answer":"Sabihin ang Salita"}
const SPOKEN_INSTRUCTIONS := "Sabihin ang sagot. Maaari mo ring i-type ito."
const ROUND_TIME_MS := 20000
const PLAY_HINTS := {
	"multiple_choice": "Pumili ng sagot, saka pindutin ang “Sagot ko na.”",
	"matching": "I-drag ang pahayag sa kahulugan, o pindutin ang dalawa.",
	"drag_match": "I-drag ang pahayag sa pangkat, o pindutin ang dalawa.",
	"story": "Basahin ang teksto at piliin ang sagot.",
	"time_attack": "Pumili ng sagot, saka pindutin ang “Sagot ko na.”",
	"typing": "I-drag ang mga salita para ayusin ang pangungusap. Maaari ring pindutin para idagdag o ibalik.",
}
var w
var activity: Dictionary = {}
var record: Dictionary = {}
var draft: Dictionary = {}
var item_index := 0
var response: Variant = null
var board: Dictionary = {}
var tiles: Array = []
var token_order: Array = []
var right_order: Array = []
var active_source := ""
var passage_open := true
var reveal := false
var flip_pending := false
var feedback_index := -1
var preview := false
var timer_label: Label
var timer_bar: ProgressBar
var timer_until := 0
var needs_recovery := false
var typing_answer := false
var library: Dictionary = {}
var drop_indicator: ColorRect
var board_revision := 0
var held_tile: Control
var hold_origin := Vector2.ZERO
var hold_started := 0

func _init(workspace) -> void:
	w = workspace

func has_games(content: Dictionary) -> bool:
	return not content.get("questions", []).is_empty() or not content.get("activities", []).is_empty()

func gallery() -> void:
	for lesson in w.data.get("lessons", []):
		if lesson.get("_unavailable", false) and (lesson.get("_has_games", false) or lesson.content.get("kind") == "game"):
			w.card(lesson.content.title, "Kailangan munang ma-download habang online.", func(): w.open_lesson(lesson), "Kumonekta para mag-download")
		for a in lesson.content.get("activities", []):
			var ready: bool = lesson.content.get("kind", "lesson") == "game" or w.reading_for(lesson.id).complete
			var detail := str(a.instructions)
			if Backend.offline_enabled():
				detail = (detail + "\n" + Backend.offline_store.status(lesson.id)).strip_edges()
			w.card(NAMES.get(a.mode, a.mode) + " · " + lesson.content.title, detail, func():
				if ready:
					open(lesson, a)
				else:
					w.open_lesson(lesson), "Tingnan ang laro" if ready else "Tapusin muna ang pagbasa")

func open(lesson: Dictionary, a: Dictionary, is_preview := false) -> void:
	if not is_preview and not w.allow_lesson(lesson):
		return
	if not is_preview and lesson.get("_unavailable", false):
		w.open_lesson(lesson)
		return
	if not is_preview:
		w.remember_student_game_entry()
	w.lesson = lesson
	activity = a.duplicate(true)
	preview = is_preview
	if not is_preview:
		w.tab = 2
	record = attempt_for(lesson.id, a.id)
	w.route = "activity_ready"
	w.render()

func attempt_for(lesson_id: String, activity_id: String) -> Dictionary:
	var current: Dictionary = {}
	for prior in w.data.get("activity_attempts", []):
		if prior.get("lesson_id") == lesson_id and prior.get("activity_id") == activity_id:
			if current.is_empty() or prior.get("kind") == "assessment":
				current = prior
	return current

func ready() -> void:
	var authored_title := str(activity.title)
	var game_name: String = NAMES[activity.mode]
	var heading := authored_title if authored_title != game_name else str(w.lesson.content.title)
	var instructions := str(activity.instructions)
	if w.student_game_detail():
		var publication := str(w.lesson.content.title)
		var context := game_name if heading != game_name else ""
		if publication != heading and publication != game_name:
			context = publication if context.is_empty() or publication.begins_with(game_name + " ") else context + " · " + publication
		w.student_ui.game_heading(heading, context)
		if not instructions.strip_edges().is_empty():
			w.student_ui.game_panel("Panuto", instructions)
	else:
		var description := instructions
		if w.teacher:
			heading = game_name
			description = authored_title + "\n" + description
		elif heading != str(w.lesson.content.title):
			description = str(w.lesson.content.title) + "\n" + description
		w.card(heading, description)
	if not preview and Backend.offline_enabled():
		var offline_status: String = Backend.offline_store.status(w.lesson.id)
		if not offline_status.is_empty():
			w.label(offline_status, 23)
	var timed: bool = activity.mode == "time_attack"
	var offline_timed: bool = timed and not preview and Backend.offline_enabled() and Backend.offline_store.offline
	var practice: bool = preview or Progression.practice_only(activity)
	# Historical practice can remain in the workspace after a scored revision is published.
	if not practice and record.get("kind") == "practice":
		record = {}
	w.label("%s gawain · %s" % [activity.items.size(), "Pagsasanay · Walang marka" if practice else "Unang pagtataya"], 25)
	if preview:
		w.label("SILIP LAMANG · Walang isusulat sa tala ng mag-aaral.", 23)
	if timed:
		const TIMED_RULES := "20 segundo bawat tanong sa pagtataya. Walang dagdag-puntos sa bilis."
		w.label(TIMED_RULES, 25)
		instructions += "\n" + TIMED_RULES
	if not w.teacher and not preview:
		w.narration_control("Pakinggan ang panuto", instructions)
	if activity.get("legacy", false):
		w.button("Magsanay muli · walang bagong marka", func(): start(true))
	elif record.get("complete", false) and not preview:
		var caption := "Balikan ang pagsasanay" if practice else "Tingnan ang unang resulta"
		if record.get("pending_sync", false):
			caption = "Tingnan ang katayuan ng pag-sync"
		w.button(caption, func():
			w.route = "activity_result"
			w.render())
		if not record.get("pending_sync", false):
			w.button("Magsanay offline" if offline_timed else "Magsanay muli · walang bagong marka", func(): start(true), true)
	elif offline_timed:
		w.label("Kumonekta sa internet para masagutan ang unang pagtataya.", 25)
	elif practice:
		w.button("Magsimula" if preview or record.is_empty() else "Ituloy ang pagsasanay", func(): start(true))
	else:
		w.button("Magsimula ng pagtataya" if record.is_empty() else "Ituloy ang pagtataya", func(): start(false))


func legacy_practice(lesson: Dictionary) -> void:
	var items: Array = []
	for q in lesson.content.questions:
		items.append({"id":"item-"+str(items.size()+1),"prompt":q.prompt,"choices":q.choices})
	open(lesson,{"id":"legacy-pili","legacy":true,"mode":"multiple_choice","title":"Pili-salita","instructions":"Magsanay muli. Hindi nito babaguhin ang unang resulta.","items":items})

func start(practice: bool) -> void:
	if voice_write_pending():
		w.route = "activity_play"
		w.render()
		return
	if not preview:
		Narration.stop()
	if preview:
		record = {"id":"preview", "answers":[], "state":"active", "kind":"practice", "complete":false, "total":activity.items.size()}
		feedback_index = -1
		timer_until = 0
	else:
		var result: Dictionary = await w.write({"action":"start_activity", "lesson_id":w.lesson.id, "activity_id":activity.id, "practice":practice})
		if result.has("error"):
			return
		accept(result)
	reset_response()
	w.route = "activity_result" if record.get("complete", false) else "activity_play"
	if record.state == "feedback" and voice_accepted():
		await next_item()
	else:
		w.render()

func accept(result: Dictionary) -> void:
	record = result.activity_attempt
	needs_recovery = false
	feedback_index = record.answers.size()-1 if record.state == "feedback" or record.complete else -1
	if record.get("deadline") != null and not str(result.get("server_time", "")).is_empty():
		var deadline: float = Time.get_unix_time_from_datetime_string(str(record.deadline).replace(" ", "T"))
		var server: float = Time.get_unix_time_from_datetime_string(str(result.server_time).replace(" ", "T"))
		timer_until = Time.get_ticks_msec() + maxi(0, int((deadline-server)*1000))
	elif record.get("deadline") == null:
		timer_until = 0
	if record.get("pending_sync", false) and activity.mode == "time_attack" and record.kind == "practice" and record.state == "active":
		timer_until = Time.get_ticks_msec() + ROUND_TIME_MS
	var found := false
	var entries: Array = w.data.get("activity_attempts", [])
	for i in range(entries.size()):
		if entries[i].id == record.id:
			entries[i] = record
			found = true
	if not found:
		entries.append(record)
	w.data.activity_attempts = entries

func reset_response() -> void:
	response = null
	typing_answer = false
	board = {}
	tiles = []
	token_order = []
	right_order = []
	active_source = ""
	passage_open = true
	reveal = false
	flip_pending = false

func tick() -> void:
	update_drag_feedback()
	if w.route == "activity_play" and is_instance_valid(timer_label) and timer_until > 0:
		update_timer()
		if timer_bar.value == 0 and not w.busy and w.pending.is_empty() and record.get("state") == "active":
			response = null
			timer_until = 0
			submit()

func update_timer() -> void:
	var remaining := maxi(0, timer_until - Time.get_ticks_msec())
	var seconds := ceili(remaining / 1000.0)
	var caption := "Natitirang oras: %s segundo" % seconds
	if timer_label.text != caption:
		timer_label.text = caption
	timer_bar.value = remaining

func countdown(parent: Control) -> void:
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 4)
	parent.add_child(panel)
	timer_label = w.text_label("", 27)
	panel.add_child(timer_label)
	timer_bar = ProgressBar.new()
	timer_bar.name = "ActivityCountdown"
	timer_bar.max_value = ROUND_TIME_MS
	timer_bar.show_percentage = false
	timer_bar.custom_minimum_size.y = 6
	timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_bar.accessibility_name = "Natitirang oras"
	var student_game: bool = w.student_gameplay()
	timer_bar.add_theme_stylebox_override("background", w.shell.home_box(Color("e6d8f3") if student_game else Color("e9dfd2"), Color.TRANSPARENT, 4, 0, 0))
	timer_bar.add_theme_stylebox_override("fill", w.shell.home_box(Color("7644c6") if student_game else Color("8d6aaf"), Color.TRANSPARENT, 4, 0, 0))
	panel.add_child(timer_bar)
	update_timer()

func suspend() -> void:
	if w.route == "activity_play" and not preview and record.get("state") == "active":
		if voice_write_pending():
			return
		needs_recovery = true
		if not w.busy and w.pending.is_empty():
			control("pause_activity")

func play() -> void:
	board_revision += 1
	held_tile = null
	timer_label = null
	timer_bar = null
	if record.is_empty():
		ready()
		return
	if voice_write_pending():
		_round_notice("Sinusuri ang sagot…", "Kumonekta sa internet upang makumpirma ang sagot.")
		w.button("Suriin muli", w.check_pending if not w.pending.is_empty() else w.refresh)
		return
	if needs_recovery:
		_round_notice("Suriin ang parehong gawain", "Nagbago ang koneksiyon o bumalik ang app. Hindi magsisimula ng bagong pagtataya.")
		w.button("Suriin at ituloy", func(): start(record.get("kind") == "practice"))
		return
	if record.state == "paused":
		_round_notice("Naka-pause", "Nananatili ang iyong naitalang sagot at natitirang oras.")
		w.button("Ituloy", func(): control("resume_activity"))
		return
	if feedback_index >= 0:
		var publication := str(w.lesson.get("content", {}).get("title", ""))
		if w.student_game_detail() and not publication.is_empty():
			w.student_ui.game_heading(publication)
		if not voice_accepted():
			present_feedback()
		w.button("Tingnan ang resulta" if record.complete else "Susunod na gawain", next_item)
		return
	var index: int = record.answers.size()
	var item: Dictionary = activity.items[index]
	var kind := "pagsasanay" if record.kind == "practice" else "pagtataya"
	var position := "Gawain %s sa %s · %s" % [index+1, activity.items.size(), kind.capitalize() if w.student_game_detail() else kind]
	var round_header: Control = w.body
	if w.student_game_detail():
		round_header = w.student_ui.game_round(str(w.lesson.content.title), position, index, activity.items.size())
	else:
		w.label(NAMES[activity.mode] if w.teacher else str(w.lesson.content.title), 29, w.accent())
		w.label(position, 24)
		w.activity_progress(index, activity.items.size())
	if activity.mode == "time_attack" and timer_until > 0:
		countdown(round_header)
	var flip_card_round: bool = activity.mode == "flashcard" and record.kind == "practice"
	if not flip_card_round:
		var hint: String = "Piliin ang tamang kahulugan." if activity.mode == "flashcard" else PLAY_HINTS.get(activity.mode, "")
		if w.student_game_detail():
			w.student_ui.game_prompt(item.prompt, hint)
		else:
			w.card(item.prompt, hint)
	if item.has("passage") and not str(item.passage).is_empty():
		passage_panel(str(item.passage))
	var written_input: LineEdit
	match activity.mode:
		"multiple_choice", "story", "time_attack":
			choices(item)
		"matching", "drag_match":
			placement_board(item)
		"flashcard":
			if flip_card_round:
				flashcard(item)
				return
			choices(item)
		"typing":
			sentence_board(item)
		"typed_answer", "spoken_answer":
			if not str(item.get("hint", "")).is_empty():
				w.label(item.hint, 25)
			var input: LineEdit = w.field("written_response", "Isulat ang salita", str(response) if response != null else "", false, null, false)
			written_input = input
			for state in ["normal", "focus"]:
				var paper := input.get_theme_stylebox(state).duplicate() as StyleBoxFlat
				paper.border_width_bottom = 3
				input.add_theme_stylebox_override(state, paper)
			if not w.teacher and w.large_text:
				input.add_theme_font_size_override("font_size", 20)
			input.text_changed.connect(func(value):
				response = value
				if not preview:
					w.dirty = not value.strip_edges().is_empty())
	var submit_button: Button = w.button("Sagot ko na", submit)
	submit_button.name = "AnswerSubmit"
	submit_button.set_meta("activity_focus", "submit")
	update_submit(submit_button)
	if written_input:
		written_input.text_changed.connect(func(_value): update_submit(submit_button))
		if voice_available() and not typing_answer:
			var voice := preload("res://scripts/AnswerDictation.gd").new()
			w.body.add_child(voice)
			var retry_index: Variant = record.get("voice_retry_index")
			voice.build(w, written_input, submit_button, voice_context(), retry_index != null and int(retry_index) == index)
	if not preview:
		w.button("I-pause", func(): control("pause_activity"), true)

func _round_notice(title: String, detail: String) -> void:
	if w.student_game_detail():
		w.student_ui.game_heading(str(w.lesson.content.title))
		w.student_ui.game_panel(title, detail)
	else:
		w.card(title, detail)

func update_submit(button: Button) -> void:
	var valid: bool = response != null
	match activity.mode:
		"matching", "drag_match":
			var item: Dictionary = activity.items[record.answers.size()]
			valid = board.size() == item.left.size()
		"typing":
			valid = tiles.size() == token_order.size()
		"typed_answer", "spoken_answer":
			valid = response != null and not str(response).strip_edges().is_empty()
	button.set_meta("blocked", not valid)
	button.disabled = not valid or w.busy

func paper_panel(parent: Control, workspace := false) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	if w.student_gameplay():
		var fill := Color("f1e8fa") if workspace else Color("fffdf7")
		var edge := Color("d2bce9") if workspace else Color("e5dac6")
		panel.add_theme_stylebox_override("panel", w.shell.home_box(fill, edge, 16, 0, 12))
	else:
		panel.add_theme_stylebox_override("panel", w.style(Color("fffdf6"), Color("e5dac6")))
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	return column

func passage_panel(passage: String) -> void:
	var column := paper_panel(w.body)
	var excerpt: Label = w.text_label(passage, 29)
	var toggle: Button = w.button("", func():
		passage_open = not passage_open
		excerpt.visible = passage_open
		update_passage_toggle(column.get_child(0), passage_open), true, column)
	toggle.custom_minimum_size.y = 48
	update_passage_toggle(toggle, passage_open)
	excerpt.visible = passage_open
	column.add_child(excerpt)

func update_passage_toggle(toggle: Button, expanded: bool) -> void:
	toggle.text = "Balikan ang teksto"
	UiIcon.button(toggle, UiIcon.EXPANDED if expanded else UiIcon.COLLAPSED)
	toggle.accessibility_name = "Balikan ang teksto"
	toggle.accessibility_description = "Nakabukas" if expanded else "Nakatiklop"

func choices(item: Dictionary) -> void:
	var cards: Array[Button] = []
	for i in range(item.choices.size()):
		var card: Button = w.button("", func():
			response = i
			mark_draft()
			for n in range(cards.size()):
				w.choice_card(cards[n], str(item.choices[n]), n == i)
			update_submit(w.body.get_node("AnswerSubmit"))
			Motion.pop(cards[i]), true)
		w.choice_card(card, str(item.choices[i]), response != null and int(response) == i)
		cards.append(card)

func mark_draft() -> void:
	if not preview:
		w.dirty = response != null

func board_button(parent: Control, caption: String, key: String, action: Callable, selected := false, blocked := false) -> Button:
	var control: Button = w.button(caption, action, true, parent)
	control.custom_minimum_size.y = 48
	control.set_meta("activity_focus", key)
	control.set_meta("blocked", blocked)
	control.disabled = w.busy or blocked
	control.accessibility_name = caption
	w.select_button(control, selected)
	return control

func placement_board(item: Dictionary) -> void:
	var matching: bool = activity.mode == "matching"
	if right_order.is_empty():
		right_order = item.right.duplicate(true)
		if matching:
			right_order.shuffle()
	var source := paper_panel(w.body)
	var status := "%s sa %s ang naipares" % [board.size(), item.left.size()]
	if not matching:
		var remaining: int = item.left.size() - board.size()
		status = "%s pang pahayag ang ilalagay" % remaining if remaining else "Napangkat na ang lahat ng pahayag"
	source.add_child(w.text_label(status, 24))
	for entry in item.left:
		var id := str(entry.id)
		if matching or not board.has(id):
			var caption := str(entry.text)
			if board.has(id):
				for target in right_order:
					if target.id == board[id]:
						caption += "\n→ " + str(target.text)
						break
			source_button(source, caption, id)
	if matching:
		var meanings := paper_panel(w.body)
		var heading := "Mga kahulugan"
		for entry in item.left:
			if entry.id == active_source:
				heading = "Hanapin ang kahulugan: " + str(entry.text)
				break
		meanings.add_child(w.text_label(heading, 27))
		for target in right_order:
			var paired: bool = board.values().has(target.id)
			var caption := str(target.text) + (" · May kapareha" if paired else "")
			destination_button(meanings, caption, str(target.id), item)
	else:
		var groups := GridContainer.new()
		groups.add_theme_constant_override("h_separation", 12)
		groups.add_theme_constant_override("v_separation", 12)
		groups.resized.connect(func(): groups.columns = 2 if groups.size.x >= 560 else 1)
		w.body.add_child(groups)
		for target in right_order:
			var category := paper_panel(groups, true)
			destination_button(category, str(target.text), str(target.id), item)
			for entry in item.left:
				if board.get(entry.id) == target.id:
					source_button(category, str(entry.text), str(entry.id))
					placement_drop(category.get_child(-1), str(target.id), item)
			placement_drop(category.get_parent(), str(target.id), item)
			placement_drop(category, str(target.id), item)

func source_button(parent: Control, caption: String, id: String) -> void:
	var control := board_button(parent, caption, "source:" + id, func():
		active_source = id
		redraw_board("destination:" + str(board.get(id, ""))), active_source == id)
	if active_source == id:
		UiIcon.button(control, UiIcon.CHECK)
	if w.student_gameplay():
		w.student_ui.game_tile(control, active_source == id)
	control.alignment = HORIZONTAL_ALIGNMENT_LEFT
	drag_source(control, "statement", id, caption)

func destination_button(parent: Control, caption: String, id: String, item: Dictionary) -> void:
	var selected: bool = not active_source.is_empty() and board.get(active_source) == id
	var control := board_button(parent, caption, "destination:" + id, func():
		place_statement(active_source, id, item), selected, active_source.is_empty())
	if selected:
		UiIcon.button(control, UiIcon.CHECK)
	control.alignment = HORIZONTAL_ALIGNMENT_LEFT
	control.add_theme_stylebox_override("disabled", w.style(Color("fffdf6"), Color("e5dac6")))
	control.add_theme_color_override("font_disabled_color", Color("746b79"))
	if w.student_gameplay():
		w.student_ui.game_tile(control, selected, true)
	placement_drop(control, id, item)

func placement_drop(control: Control, id: String, item: Dictionary) -> void:
	drop_target(control, "statement", func(_position: Vector2, source: String):
		place_statement(source, id, item))

func place_statement(source: String, destination: String, item: Dictionary) -> void:
	if source.is_empty() or w.busy:
		return
	if activity.mode == "matching":
		for source_id in board.keys():
			if board[source_id] == destination:
				board.erase(source_id)
	board[source] = destination
	response = board.duplicate()
	active_source = ""
	mark_draft()
	for entry in item.left:
		if not board.has(entry.id):
			redraw_board("source:" + str(entry.id))
			return
	redraw_board("submit")

func drag_source(control: Control, kind: String, id: String, caption: String) -> void:
	var get_drag := func(_position: Vector2):
		if w.busy:
			return null
		return {"kind": kind, "id": id, "board": board_revision}
	var get_preview := func():
		var ghost := Label.new()
		ghost.text = caption
		ghost.custom_minimum_size.x = minf(control.size.x, 240.0)
		ghost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ghost.add_theme_stylebox_override("normal", w.style(Color("fffdf6"), Color("7560a8")))
		return ghost
	var begin_drag := func(position: Vector2):
		var data: Variant = get_drag.call(position)
		if data != null:
			control.set_drag_preview(get_preview.call())
		return data
	control.set_meta("board_drag", begin_drag)
	control.set_drag_forwarding(begin_drag, Callable(), Callable())
	if DisplayServer.is_touchscreen_available():
		control.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				held_tile = control if event.pressed else null
				hold_origin = control.get_global_mouse_position()
				hold_started = Time.get_ticks_msec())
		control.set_meta("touch_drag", func():
			var data: Variant = get_drag.call(Vector2.ZERO)
			if data != null:
				control.force_drag(data, get_preview.call()))

func drop_target(control: Control, kind: String, action: Callable) -> void:
	var can_drop := func(_position: Vector2, data: Variant) -> bool:
		return not w.busy and data is Dictionary and data.get("kind") == kind and data.get("board") == board_revision
	var drop := func(position: Vector2, data: Variant) -> void:
		apply_board_drop.call_deferred(int(data.board), action, position, str(data.id))
	control.set_meta("board_drop", [can_drop, drop])
	control.set_drag_forwarding(control.get_meta("board_drag", Callable()), can_drop, drop)

func apply_board_drop(board_id: int, action: Callable, position: Vector2, id: String) -> void:
	if w.route == "activity_play" and board_revision == board_id:
		action.call(position, id)

func update_drag_feedback() -> void:
	if is_instance_valid(held_tile):
		if (w.route != "activity_play" or w.get_viewport().gui_is_dragging()
				or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
				or held_tile.get_global_mouse_position().distance_to(hold_origin) > 8.0):
			held_tile = null
		elif Time.get_ticks_msec() - hold_started >= 350:
			var start_drag: Callable = held_tile.get_meta("touch_drag")
			held_tile = null
			start_drag.call()
	if is_instance_valid(drop_indicator):
		drop_indicator.hide()
	if w.route != "activity_play" or not w.get_viewport().gui_is_dragging():
		return
	var viewport: Viewport = w.get_viewport()
	var data: Variant = viewport.gui_get_drag_data()
	if not data is Dictionary or data.get("board") != board_revision:
		return
	var scroll: ScrollContainer = w.shell.scroll
	var pointer: Vector2 = scroll.get_global_mouse_position()
	var bounds := scroll.get_global_rect()
	if not bounds.has_point(pointer):
		return
	var edge := 36.0
	if pointer.y < bounds.position.y + edge:
		scroll.scroll_vertical -= 6
	elif pointer.y > bounds.end.y - edge:
		scroll.scroll_vertical += 6
	var target: Control = viewport.gui_get_hovered_control()
	while is_instance_valid(target) and not target.has_meta("board_drop"):
		target = target.get_parent_control()
	if not is_instance_valid(target):
		return
	var callbacks: Array = target.get_meta("board_drop")
	var position := target.get_local_mouse_position()
	if not callbacks[0].call(position, data):
		return
	if not is_instance_valid(drop_indicator):
		drop_indicator = ColorRect.new()
		drop_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		drop_indicator.color = Color("7560a8")
		drop_indicator.z_index = 10
		w.add_child(drop_indicator)
	var rect := target.get_global_rect()
	if str(target.get_meta("activity_focus", "")).begins_with("placed:"):
		var x := rect.position.x if position.x < target.size.x * 0.5 else rect.end.x - 3.0
		rect = Rect2(x, rect.position.y, 3.0, rect.size.y)
	else:
		rect.size.y = 3.0
	rect = rect.intersection(bounds)
	drop_indicator.global_position = rect.position
	drop_indicator.size = rect.size
	drop_indicator.visible = rect.has_area()

func sentence_board(item: Dictionary) -> void:
	if token_order.is_empty():
		token_order = item.tokens.duplicate(true)
		token_order.shuffle()
	var strip := paper_panel(w.body, true)
	strip.add_child(w.text_label("Ang binubuo mong pangungusap", 27))
	var placed := tile_row(strip)
	drop_target(strip, "word", func(_position: Vector2, id: String): move_word(id, tiles.size()))
	drop_target(placed, "word", func(_position: Vector2, id: String): move_word(id, tiles.size()))
	for id in tiles:
		for token in item.tokens:
			if token.id == id:
				word_tile(placed, token, true)
				break
	if tiles.is_empty():
		strip.add_child(w.text_label("Dito lalabas ang mga pinili mong salita.", 25))
	var bank := paper_panel(w.body)
	bank.add_child(w.text_label("Mga salitang pagpipilian", 27))
	var available := tile_row(bank)
	drop_target(bank, "word", func(_position: Vector2, id: String): move_word(id, -1))
	drop_target(available, "word", func(_position: Vector2, id: String): move_word(id, -1))
	for token in token_order:
		if token.id not in tiles:
			word_tile(available, token, false)
	board_button(bank, "Ibalik lahat ng salita", "reset", func():
		tiles.clear()
		response = null
		mark_draft()
		redraw_board("word:"), false, tiles.is_empty())

func tile_row(parent: Control) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	parent.add_child(row)
	return row

func word_tile(row: HFlowContainer, token: Dictionary, placed: bool) -> void:
	var id := str(token.id)
	var tile: Button = board_button(row, str(token.text), ("placed:" if placed else "word:") + id, func():
		move_word(id, -1 if placed else tiles.size()), placed)
	if w.student_gameplay():
		w.student_ui.game_tile(tile, placed)
	drag_source(tile, "word", id, str(token.text))
	drop_target(tile, "word", func(position: Vector2, source: String):
		var index := tiles.find(id)
		if index >= 0 and position.x >= tile.size.x * 0.5:
			index += 1
		move_word(source, index))
	tile.accessibility_name = ("Ibalik: " if placed else "Idagdag: ") + str(token.text)
	var font := tile.get_theme_font("font")
	var width := font.get_string_size(tile.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tile.get_theme_font_size("font_size")).x
	tile.custom_minimum_size.x = clampf(width + 30, 48, 200)

func move_word(id: String, insertion: int) -> void:
	if w.busy:
		return
	var previous := tiles.find(id)
	if previous >= 0:
		tiles.remove_at(previous)
		if insertion > previous:
			insertion -= 1
	if insertion >= 0:
		tiles.insert(insertion, id)
	response = tiles.duplicate() if not tiles.is_empty() else null
	mark_draft()
	redraw_board("submit" if tiles.size() == token_order.size() else "word:" + id)

func flashcard(item: Dictionary) -> void:
	var card := paper_panel(w.body, not reveal)
	card.add_child(w.text_label("Kahulugan" if reveal else "Salitang babalikan", 24, w.accent()))
	card.add_child(w.text_label(flashcard_meaning(item) if reveal else str(item.prompt), 34))
	if reveal:
		card.add_child(w.text_label(str(item.prompt), 25, w.accent()))
		var known: Button = w.button("Naaalala ko", func():
			response = "known"
			submit())
		known.set_meta("activity_focus", "rating")
		board_button(w.body, "Balikan ko", "review", func():
			response = "review"
			submit())
		if flip_pending:
			flip_pending = false
			flip_card.call_deferred(card.get_parent().get_instance_id())
	else:
		w.button("Buksan ang kahulugan", func():
			reveal = true
			flip_pending = true
			redraw_board("rating"))

func flashcard_meaning(item: Dictionary) -> String:
	if not activity.get("scored", false):
		return str(item.get("meaning", ""))
	if preview:
		return str(item.choices[int(item.solution)]) if int(item.solution) >= 0 else ""
	var first := attempt_for(w.lesson.id, activity.id)
	for answer in first.get("answers", []):
		if answer.get("item_id") == item.id:
			return str(answer.get("meaning", ""))
	return ""


func flip_card(id: int) -> void:
	var card := instance_from_id(id) as Control
	if not is_instance_valid(card) or not card.is_inside_tree() or Motion.reduced():
		return
	card.pivot_offset = card.size / 2
	card.scale.x = 0.10
	var turn := card.create_tween()
	Motion.track(turn)
	turn.tween_property(card, "scale:x", 1.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	turn.finished.connect(func(): card.scale.x = 1.0)

func redraw_board(focus_key: String) -> void:
	var scroll: int = w.shell.scroll.scroll_vertical
	w.render()
	for target in w.target_buttons:
		var key := str(target.get_meta("activity_focus", ""))
		if key == focus_key or (focus_key.ends_with(":") and key.begins_with(focus_key)):
			restore_board_focus(target, scroll)
			return

func restore_board_focus(target: Control, scroll: int) -> void:
	var tree: SceneTree = w.get_tree()
	await tree.process_frame
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	w.shell.scroll.scroll_vertical = scroll
	Motion.transfer_focus(target)
	# The shell can recover from a transient content height on the next frame.
	await tree.process_frame
	if is_instance_valid(target) and target.has_focus():
		w.shell.scroll.ensure_control_visible(target)

func submit() -> void:
	if w.busy or not w.pending.is_empty() or voice_write_pending():
		return
	if w.read_aloud.active():
		w.read_aloud.cancel()
	var index: int = record.answers.size()
	if preview:
		var item: Dictionary = activity.items[index]
		var feedback: Dictionary = {"item_id":item.id,"response":response,"explanation":item.explanation,"practice":true}
		for key in ["solution", "accepted", "example", "meaning"]:
			if item.has(key):
				feedback[key] = item[key]
		if activity.mode == "flashcard":
			feedback.erase("solution")
			feedback.meaning = flashcard_meaning(item)
			feedback.rating = response
		record.answers.append(feedback)
		record.complete = record.answers.size() == activity.items.size()
		record.state = "feedback"
		feedback_index = index
	else:
		var result: Dictionary = await w.write({"action":"submit_activity","lesson_id":w.lesson.id,"activity_id":activity.id,"attempt_id":record.id,"index":index,"response":response})
		if result.has("error"):
			needs_recovery = true
			return
		accept(result)
		feedback_index = index
		w.dirty = false
	w.render()

func voice_available() -> bool:
	return not preview and not w.teacher and w.data.get("voice_answers", false) and w.read_aloud.adapter.available() and (not Backend.offline_enabled() or not Backend.offline_store.offline)

func voice_context() -> String:
	if w.route != "activity_play" or needs_recovery or typing_answer or record.get("state") != "active" or activity.get("mode") not in ["typed_answer", "spoken_answer"]:
		return ""
	return "answer/%s/%s/%s" % [activity.id, record.id, record.answers.size()]


func voice_accepted() -> bool:
	if feedback_index < 0:
		return false
	var answer: Dictionary = record.answers[feedback_index]
	return answer.get("input_method") == "voice" and answer.get("correct", false)

func voice_write_pending() -> bool:
	if activity.get("mode") not in ["typed_answer", "spoken_answer"] or record.is_empty():
		return false
	return w.pending.get("input_method") == "voice" or (Backend.offline_enabled() and Backend.offline_store.has_pending_voice(record.id))

func submit_voice(transcript: String) -> void:
	var session = w.read_aloud
	if w.route != "activity_play" or w.busy or not w.pending.is_empty() or record.get("state") != "active" or voice_write_pending():
		session.finish_answer_check("answer_check")
		return
	var answer := transcript.strip_edges().left(300)
	if answer.is_empty():
		session.finish_answer_check("silence")
		return
	var request_id: int = session.request_id
	var debug_timing: bool = activity.mode == "spoken_answer" and OS.is_debug_build()
	var started := Time.get_ticks_msec()
	var result: Dictionary = await w.write({"action":"submit_activity", "input_method":"voice", "lesson_id":w.lesson.id, "activity_id":activity.id, "attempt_id":record.id, "index":record.answers.size(), "response":answer})
	if debug_timing:
		var now := Time.get_ticks_msec()
		print("SPOKEN_ANSWER id=%d graded_at_ms=%d grading_ms=%d" % [request_id, now, now - started])
	if result.get("error", {}).get("code") == "cancelled":
		return
	if session.request_id == request_id:
		session.finish_answer_check("answer_check" if result.has("error") else "")
	if result.has("error") or result.get("voice_pending", false):
		w.render()
		return
	var answers: Array = result.activity_attempt.answers
	var auto_advance: bool = not result.get("voice_retry", false) and not answers.is_empty() and answers.back().get("correct", false)
	var advance := Time.get_ticks_msec()
	await accept_voice(result)
	if debug_timing and auto_advance and (w.route == "activity_result" or (w.route == "activity_play" and record.state == "active")):
		var now := Time.get_ticks_msec()
		print("SPOKEN_ANSWER id=%d displayed_at_ms=%d advance_ms=%d" % [request_id, now, now - advance])

func accept_voice(result: Dictionary) -> void:
	accept(result)
	if result.get("voice_retry", false):
		reset_response()
		w.render()
		return
	w.dirty = false
	if voice_accepted():
		await next_item()
	else:
		w.render()

func next_item() -> void:
	if record.complete:
		w.route = "activity_result"
		w.render()
		return
	if preview:
		record.state = "active"
		feedback_index = -1
		reset_response()
		w.render()
	elif record.state == "feedback":
		await control("advance_activity")

func control(action: String) -> void:
	if voice_write_pending():
		return
	if w.read_aloud.active():
		w.read_aloud.cancel()
	var result: Dictionary = await w.write({"action":action,"lesson_id":w.lesson.id,"activity_id":activity.id,"attempt_id":record.id})
	if not result.has("error"):
		accept(result)
		if action == "advance_activity":
			reset_response()
	w.render()

func present_feedback() -> void:
	var answer: Dictionary = record.answers[feedback_index]
	if answer.get("pending_sync", false):
		const WAITING := preload("res://scripts/OfflineLearning.gd").WAITING
		if w.student_game_detail():
			w.student_ui.game_saved_panel()
		else:
			w.card("Naka-save sa device", WAITING)
		return
	var item: Dictionary = activity.items[mini(feedback_index, activity.items.size()-1)]
	var lines: Array[String] = [str(item.prompt)]
	if answer.get("response") != null and answer.get("input_method") != "voice":
		lines.append("Ipinasa mo: " + readable_response(item, answer.response))
	var explanation := str(answer.get("explanation", ""))
	if not explanation.is_empty():
		lines.append(explanation)
	if answer.has("solution") and (answer.solution is float or answer.solution is int):
		lines.append("Tamang sagot: " + str(item.choices[int(answer.solution)]))
	if answer.has("accepted"):
		lines.append("Tinatanggap na sagot: " + ", ".join(answer.accepted))
	for verdict in answer.get("verdicts", []):
		var left_text := ""
		var right_text := ""
		for left in item.left:
			if left.id == verdict.id:
				left_text = left.text
		for right in item.right:
			if right.id == verdict.solution:
				right_text = right.text
		lines.append(("Tamang pares: " if verdict.correct else "Balikan ang pares: ") + left_text + " → " + right_text + "\n" + str(verdict.get("explanation", "")))
	if answer.has("example"):
		lines.append("Halimbawa: " + str(answer.example))
	var key := "activity:" + str(record.id) + ":" + str(feedback_index)
	if preview:
		key += ":" + str(record.get("answers", []).hash())
	w.notify("\n\n".join(lines), "answer_feedback", Presentation.feedback_title(answer, false), {"feedback_kind":Presentation.feedback_kind(answer), "timeout":answer.get("timeout", false), "event":key, "once":true, "required":true, "action_text":"Tingnan ang resulta" if record.complete else "Susunod na gawain", "action":next_item})

func show_feedback(answer: Dictionary, include_context := true) -> void:
	if answer.get("pending_sync", false):
		w.label(preload("res://scripts/OfflineLearning.gd").WAITING, 25)
		return
	var item: Dictionary = activity.items[mini(feedback_index if feedback_index >= 0 else 0, activity.items.size()-1)]
	if include_context:
		w.label(item.prompt, 29)
		if answer.get("response") != null:
			w.label("Ipinasa mo: " + readable_response(item, answer.response), 25)
	w.feedback_card(answer, str(answer.get("explanation", "")))
	if answer.has("solution") and answer.solution is float:
		w.label("Tamang sagot: " + str(item.choices[int(answer.solution)]), 26)
	elif answer.has("solution") and answer.solution is int:
		w.label("Tamang sagot: " + str(item.choices[int(answer.solution)]), 26)
	if answer.has("accepted"):
		w.label("Tinatanggap na sagot: " + ", ".join(answer.accepted), 26)
	for verdict in answer.get("verdicts", []):
		var left_text := ""
		var right_text := ""
		for left in item.left:
			if left.id == verdict.id:
				left_text = left.text
		for right in item.right:
			if right.id == verdict.solution:
				right_text = right.text
		w.result_card(("Tamang pares · " if verdict.correct else "Balikan ang pares · ") + left_text + " → " + right_text, str(verdict.get("explanation", "")), Presentation.feedback_kind(verdict), UiIcon.CHECK if verdict.correct else UiIcon.RETRY)
	if answer.has("example"):
		w.card("Halimbawa", str(answer.example))

func results() -> void:
	if record.get("pending_sync", false):
		const WAITING := preload("res://scripts/OfflineLearning.gd").WAITING
		if w.student_game_detail():
			w.student_ui.game_heading(str(w.lesson.content.title))
			w.student_ui.game_saved_panel()
		else:
			w.card("Naka-save sa device", WAITING)
		w.activity_progress(record.get("answers", []).size(), activity.items.size())
		if activity.mode == "flashcard" and record.answers.any(func(answer): return answer.get("rating") == "review"):
			w.button("Balikan ang mga kard", func():
				w.route = "activity_cards"
				w.render(), true)
		w.button("Tingnan ang progreso", func(): w.navigate(3))
		return
	if not w.teacher and not preview:
		w.student_ui.activity_result(self)
		return
	var total := 0
	for answer in record.get("answers", []):
		total += int(answer.get("total", 1))
	var detail := "Natapos na ang pagsasanay · walang marka"
	if record.get("kind") == "assessment":
		detail = Presentation.score_text(int(record.get("score", 0)), total) + " · unang pagtataya"
	w.result_card("Silip lamang · walang itinalang resulta" if preview else "Naitala na ang gawain", detail)
	w.activity_progress(record.get("answers", []).size(), activity.items.size())
	for i in range(record.get("answers", []).size()):
		feedback_index = i
		w.label(activity.items[i].prompt, 29)
		var answer: Dictionary = record.answers[i]
		if answer.get("response") != null:
			w.label("Ipinasa mo: " + readable_response(activity.items[i], answer.response), 24)
		show_feedback(answer, false)
	if activity.mode == "flashcard":
		var review_count := 0
		for answer in record.answers:
			if answer.get("rating") == "review":
				review_count += 1
		w.label("Mga kard na babalikan: %s" % review_count, 26)
		if review_count > 0:
			w.button("Balikan ang mga kard", func():
				w.route = "activity_cards"
				w.render(), true)
	w.button("Bumalik sa draft" if preview else "Tingnan ang progreso", func():
		if preview:
			w.route = "editor"
			preview = false
			w.render()
		else:
			w.navigate(3))

func readable_response(item: Dictionary, value: Variant) -> String:
	if activity.mode in ["multiple_choice", "story", "time_attack"] or (activity.mode == "flashcard" and (value is int or value is float)):
		return str(item.choices[int(value)])
	if activity.mode == "flashcard":
		return "Naaalala ko" if value == "known" else "Balikan ko"
	if value is Dictionary:
		var pairs: Array = []
		for left in item.left:
			for right in item.right:
				if value.get(left.id) == right.id:
					pairs.append(str(left.text) + " → " + str(right.text))
		return "; ".join(pairs)
	if value is Array:
		var words: Array = []
		for token_id in value:
			for token in item.get("tokens", []):
				if token.id == token_id:
					words.append(token.text)
		return " ".join(words)
	return str(value)

func cards() -> void:
	if w.student_game_detail():
		w.student_ui.game_heading("Mga kard na babalikan", "Pagsasanay")
	else:
		w.label("Mga kard na piniling balikan · pagsasanay", 30)
	for i in range(record.answers.size()):
		if record.answers[i].get("rating") == "review":
			var item: Dictionary = activity.items[i]
			var meaning := str(record.answers[i].get("meaning", ""))
			if meaning.is_empty():
				meaning = flashcard_meaning(item)
			var detail := meaning + "\n" + str(record.answers[i].get("example", ""))
			if w.student_game_detail():
				w.student_ui.game_panel(item.prompt, detail)
			else:
				w.card(item.prompt, detail)
	w.button("Bumalik sa resulta", func():
		w.route = "activity_result"
		w.render(), true)
