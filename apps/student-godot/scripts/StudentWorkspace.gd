extends RefCounted
## Student presentation only. Writes, recovery and scoring stay in the controllers.
const UiIcon := preload("res://scripts/UiIcon.gd")
var w
var expanded: Dictionary = {}

const Progression = preload("res://scripts/StudentProgression.gd")
const EntryButton = preload("res://scripts/StudentEntryButton.gd")

func _init(workspace) -> void:
	w = workspace

func section(title: String, icon := "", parent: Node = null) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", w.shell.home_box(Color("fffdf6"),Color("e5dac6"),16,0,18))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	panel.add_child(column)
	if not title.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",10)
		if not icon.is_empty():
			row.add_child(w.shell.home_art("workspace/nav-"+icon+"-v1.webp",Vector2(32,32)))
		var words: Label = w.shell.home_text(title,18,Color("3e304c"),550)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		column.add_child(row)
	(parent if parent else w.body).add_child(panel)
	return column

func copy(parent: Node, text: String, size := 16, color := Color("726779")) -> Label:
	var words: Label = w.shell.home_text(text,size,color)
	parent.add_child(words)
	return words

func disclosure(title: String, key: String, draw: Callable, parent: VBoxContainer = null) -> VBoxContainer:
	var host: VBoxContainer = parent if parent else w.body
	var toggle: Button = w.button(title,func(): pass,true,host)
	UiIcon.button(toggle, UiIcon.EXPANDED if expanded.get(key, false) else UiIcon.COLLAPSED)
	toggle.name = key+"Toggle"
	toggle.toggle_mode = true
	toggle.set_pressed_no_signal(expanded.get(key, false))
	if key.begins_with("Reading"):
		toggle.custom_minimum_size.y = 48
		toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var contents := VBoxContainer.new()
	contents.name = key
	contents.add_theme_constant_override("separation",12)
	contents.visible = expanded.get(key,false)
	host.add_child(contents)
	var previous: VBoxContainer = w.body
	w.body = contents
	draw.call()
	w.body = previous
	toggle.toggled.connect(func(value: bool):
		expanded[key] = value
		contents.visible = value
		toggle.icon = UiIcon.EXPANDED if value else UiIcon.COLLAPSED
		if not value and key.begins_with("ReadingHelp"):
			w.read_aloud.cancel())
	return contents

func home_welcome(title: String) -> void:
	var column := VBoxContainer.new()
	column.name = "HomeWelcome"
	column.add_theme_constant_override("separation",4)
	w.body.add_child(column)
	var heading: Label = copy(column,title,29 if w.large_text else 24,Color("3e304c"))
	heading.add_theme_font_override("font",preload("res://scripts/Typography.gd").font("heading",2.0))
	if not w.selected_class.is_empty():
		copy(column,str(w.selected_class.get("name","Klase")),17 if w.large_text else 15,Color("61516d"))

func empty_home() -> void:
	var retry := home_panel("Wala pang aralin", "Dito lilitaw ang araling ibabahagi ng iyong guro.", w.refresh, "Suriin muli")
	retry.name = "EmptyHomeRetry"

func mission(title: String, description: String, action: Callable, cta: String, context: String) -> void:
	var target := home_panel(title, description, action, cta, context)
	target.name = "HomePrimaryAction"

func home_panel(title: String, description: String, action := Callable(), cta := "", context := "") -> Button:
	var panel := PanelContainer.new()
	var is_mission := not context.is_empty()
	panel.name = "HomeMission" if is_mission else "HomeStatus"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var surface: StyleBoxFlat = w.shell.home_box(Color("fffaf0"), Color("e5d8be"), 0, 0, 0)
	surface.set_border_width_all(0)
	surface.border_width_top = 1
	surface.content_margin_top = 13
	surface.content_margin_bottom = 7
	if is_mission:
		surface = w.shell.home_box(Color("ede2ff"), Color("b699e2"), 24, 5, 15)
		surface.set_border_width_all(2)
		surface.content_margin_bottom = 17
	panel.add_theme_stylebox_override("panel", surface)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	panel.add_child(column)
	w.body.add_child(panel)
	var words := column
	if is_mission:
		var banner := HBoxContainer.new()
		banner.add_theme_constant_override("separation", 5)
		column.add_child(banner)
		words = VBoxContainer.new()
		words.add_theme_constant_override("separation", 5)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		banner.add_child(words)
		var label: Label = w.shell.home_text(context,16 if w.large_text else 14,Color("654390"),550)
		words.add_child(label)
		if not w.large_text:
			var portrait := PanelContainer.new()
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			portrait.add_theme_stylebox_override("panel", w.shell.home_box(Color("fff1bc"), Color("e3b85d"), 48, 2, 0))
			portrait.add_child(w.shell.home_art("workspace/addie.png", Vector2(84,84)))
			banner.add_child(portrait)
	var heading: Label = copy(words,title,31 if w.large_text else 27,Color("3e304c"))
	heading.add_theme_font_override("font",preload("res://scripts/Typography.gd").font("heading",2.0))
	copy(words,description,19 if w.large_text else 16,Color("61516d"))
	if not action.is_valid():
		return null
	var action_margin := MarginContainer.new()
	action_margin.add_theme_constant_override("margin_top", 6)
	column.add_child(action_margin)
	var target: Button = w.button(cta,action,false,action_margin)
	EntryButton.style(target, true, false, true)
	target.add_theme_font_size_override("font_size",19 if w.large_text else 17)
	if is_mission:
		target.icon = EntryButton.FORWARD
		target.expand_icon = true
		target.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		target.add_theme_constant_override("icon_max_width",18)
	return target

func home_rewards() -> void:
	var totals := confirmed_totals()
	var ticket := PanelContainer.new()
	var face: StyleBoxFlat = w.shell.home_box(Color("fff0c7"), Color("e8cb87"), 16, 2, 10)
	ticket.add_theme_stylebox_override("panel", face)
	w.body.add_child(ticket)
	var layout := HBoxContainer.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 10)
	ticket.add_child(layout)
	layout.add_child(w.shell.home_art("workspace/nav-progress-v1.webp", Vector2(36,36)))
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(words)
	copy(words,"Mga gantimpala",17,Color("594020"))
	var detail := "Antas %d · %d XP · %d bituin" % [totals.level, totals.xp, totals.stars]
	copy(words,detail,16,Color("664d28"))
	layout.add_child(UiIcon.art(UiIcon.FORWARD))
	var target: Button = w.button("", func(): w.navigate(3), true, ticket)
	target.name = "HomeRewards"
	target.accessibility_name = "Mga gantimpala. %s. Tingnan ang progreso." % detail
	target.custom_minimum_size.y = 48
	target.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ticket.move_child(target, 0)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "disabled"]:
		target.add_theme_stylebox_override(state, empty)
	var held := face.duplicate() as StyleBoxFlat
	held.bg_color = Color("f8e6b4")
	held.border_color = Color("d6b367")
	held.shadow_size = 0
	held.set_content_margin_all(0)
	# Paint out to the ticket edge while leaving the inset hit area alone.
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		held.set_expand_margin(side, face.get_margin(side))
	for state in ["pressed", "hover_pressed"]:
		target.add_theme_stylebox_override(state, held)

func confirmed_totals() -> Dictionary:
	return w.data["_confirmed_rewards"] if w.data.has("_confirmed_rewards") else Progression.totals(w.data)

func lesson_list() -> void:
	var on_home: bool = w.route == "home"
	var lesson_section: VBoxContainer = w.body
	if on_home:
		lesson_section = VBoxContainer.new()
		lesson_section.add_theme_constant_override("separation", 2)
		w.body.add_child(lesson_section)
	var heading := HBoxContainer.new()
	var title: Label = w.shell.home_text("Landas ng mga aralin" if on_home else "Mga aralin mo",21 if on_home else 19,Color("3e304c"),550 if on_home else 450)
	heading.add_child(title)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if on_home:
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var all_lessons: Button = w.button("Tingnan lahat",func(): w.navigate(1),true,heading)
		all_lessons.name = "HomeAllLessons"
		all_lessons.custom_minimum_size.x = 105
		all_lessons.custom_minimum_size.y = 48
		all_lessons.add_theme_font_size_override("font_size",14)
		all_lessons.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
		var held: StyleBoxFlat = w.shell.home_box(Color("eee4fa"), Color.TRANSPARENT, 10, 0, 0)
		held.set_border_width_all(0)
		for state in ["pressed", "hover_pressed"]:
			all_lessons.add_theme_stylebox_override(state, held)
	lesson_section.add_child(heading)
	var trail := VBoxContainer.new()
	trail.name = "HomeLessonTrail"
	trail.add_theme_constant_override("separation",0 if on_home else 8)
	lesson_section.add_child(trail)
	if on_home:
		trail.draw.connect(func():
			if trail.get_child_count() > 1:
				trail.draw_dashed_line(Vector2(26,30), Vector2(26,trail.size.y - 30), Color("c7abde"), 2, 5))
	var index := 0
	for item in w.data.get("lessons",[]):
		if item.content.get("kind","lesson") == "game":
			continue
		index += 1
		var reading: Dictionary = w.reading_for(item.id)
		var detail := ("Natapos ang pagbasa" if reading.complete else ("May nasimulan · pahina %s" % [int(reading.page)+1] if int(reading.page)>0 else "May babasahin"))
		if w.attempt_for(item.id).get("complete",false):
			detail += " · Naitala ang laro"
		if on_home and item.get("_unavailable", false):
			detail += "\nKailangan pang i-download"
		else:
			detail += "\n%s pahina · %s" % [item.content.pages.size(),"may laro" if w.activity_ui.has_games(item.content) else "pagbasa lamang"]
			if Backend.offline_enabled():
				detail = (detail + "\n" + Backend.offline_store.status(item.id)).strip_edges()
		var prerequisite := Progression.locked_prerequisite(w.data, item.id)
		if not prerequisite.is_empty():
			detail = "Naka-lock · " + Progression.lock_text(prerequisite)
		var checkpoint := ""
		if on_home:
			checkpoint = "locked" if not prerequisite.is_empty() else ("complete" if reading.complete else "open")
		var target := row("%02d" % index,str(item.content.title),detail,func(): w.open_lesson(item),trail,not prerequisite.is_empty(),checkpoint)
		target.name = "HomeLesson"+str(index)
		if on_home:
			var divider: StyleBoxFlat = w.shell.home_box(Color.TRANSPARENT,Color.TRANSPARENT,0,0,8)
			divider.set_border_width_all(0)
			var row_panel := target.get_parent() as PanelContainer
			row_panel.add_theme_stylebox_override("panel",divider)
		var marker := Control.new()
		marker.name = "Checkpoint_"+str(item.id)
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target.add_child(marker)
		marker.add_child(w.shell.home_art("workspace/nav-lessons-v1.webp",Vector2.ZERO))
	if index == 0:
		w.card("Wala pang babasahin","Dito lilitaw ang babasahing ibabahagi ng iyong guro.")
	if on_home:
		return
	var tip := HBoxContainer.new()
	tip.name = "HomeEncouragement"
	tip.add_theme_constant_override("separation",12)
	tip.add_child(w.shell.home_art("workspace/addie.png",Vector2(44,54)))
	var encouragement: Label = copy(tip,"Isa-isang hakbang lang. Kasama mo si Addie sa pagtuklas!",14)
	encouragement.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.body.add_child(tip)

func row(number: String, title: String, detail: String, action: Callable, parent: Node = null, locked := false, checkpoint := "", featured := false, icon := "") -> Button:
	var compact: bool = w.route in ["lessons", "games"]
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var face: StyleBoxFlat = w.shell.home_box(Color("fffdf6"),Color("e5dac6"),14,0,14)
	if compact:
		face = w.shell.home_box(Color("f0e7fb") if featured else Color.TRANSPARENT, Color("d7c4ed") if featured else Color("e5dac6"), 14 if featured else 0, 0, 12)
		if not featured:
			face.set_border_width_all(0)
			face.border_width_bottom = 1
	panel.add_theme_stylebox_override("panel", face)
	(parent if parent else w.body).add_child(panel)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation",12)
	var press_marker: Control
	if not icon.is_empty():
		var art: TextureRect = w.shell.home_art("workspace/nav-%s-v1.webp" % icon, Vector2(28, 28))
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(art)
		press_marker = art
	else:
		var marker: Label = w.shell.home_text(number,16,Color("6942a0"),500)
		marker.custom_minimum_size.x = 28
		marker.autowrap_mode = TextServer.AUTOWRAP_OFF
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if checkpoint.is_empty():
			line.add_child(marker)
			press_marker = marker
		else:
			var pin := PanelContainer.new()
			pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pin.custom_minimum_size = Vector2(36,36)
			pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var fill := Color("eee2ff") if checkpoint == "open" else Color("e0f2d9") if checkpoint == "complete" else Color("f5ece0")
			var rim := Color("ad83d4") if checkpoint == "open" else Color("8ab480") if checkpoint == "complete" else Color("cbb69c")
			pin.add_theme_stylebox_override("panel", w.shell.home_box(fill, rim, 18, 2, 0))
			if checkpoint == "complete":
				var complete := UiIcon.art(UiIcon.CHECK, 22)
				complete.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				pin.add_child(complete)
				marker.free()
			else:
				marker.text = str(int(number))
				marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				marker.add_theme_color_override("font_color", Color("795f4d") if locked else Color("6942a0"))
				pin.add_child(marker)
			line.add_child(pin)
			press_marker = pin
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation",6)
	copy(words,title,22 if compact and w.large_text else 17,Color("3e304c"))
	copy(words,detail,18 if compact and w.large_text else (15 if compact else 14), Color("51317f") if featured else Color("726779"))
	line.add_child(words)
	if not locked:
		press_marker = UiIcon.art(UiIcon.FORWARD, 18)
		line.add_child(press_marker)
	panel.add_child(line)
	var target: Button = w.button("",action,true,panel)
	target.accessibility_name = title+". "+detail
	target.size_flags_vertical = Control.SIZE_EXPAND_FILL
	target.custom_minimum_size.y = 52
	# The button owns input and focus. Its press cue paints below the content.
	panel.move_child(target, 0)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		target.add_theme_stylebox_override(state, empty)
	target.draw.connect(func():
		if target.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]:
			var center := line.position + press_marker.position + press_marker.size * 0.5 - target.position
			var radius := 21.0 if locked else 14.0
			target.draw_circle(center, radius, Color("eaddca") if locked else Color("e2d2f5"), true, -1.0, true))
	return target

func compact_heading(title: String, portrait: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	w.body.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(words)
	_compact_title(words, title)
	if not w.selected_class.is_empty():
		copy(words, str(w.selected_class.get("name", "Klase")), 19 if w.large_text else 16, Color("61516d"))
	if not w.large_text:
		line.add_child(w.shell.home_art("workspace/classmates/%s.webp" % portrait, Vector2(58, 64)))

func _compact_title(parent: Node, title: String) -> Label:
	var heading := copy(parent, title, 34 if w.large_text else 29, Color("3e304c"))
	heading.add_theme_font_override("font", preload("res://scripts/Typography.gd").font("heading", 2.0))
	return heading

func _entry_action(parent: Node, title: String, action: Callable) -> Button:
	var target: Button = w.button(title, action, false, parent)
	EntryButton.style(target, true, false, true)
	target.icon = EntryButton.FORWARD
	target.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	target.expand_icon = true
	target.add_theme_constant_override("icon_max_width", 18)
	target.add_theme_font_size_override("font_size", 20 if w.large_text else 17)
	return target

func aralin_list() -> void:
	var lessons: Array = w.data.get("lessons", []).filter(func(item): return item.content.get("kind", "lesson") != "game")
	if lessons.is_empty():
		var empty := section("Wala pang aralin")
		copy(empty, "Dito lilitaw ang mga araling ibabahagi ng iyong guro.")
		return
	var bookmark: Dictionary = {}
	for item in lessons:
		var reading: Dictionary = w.reading_for(item.id)
		if not reading.complete and int(reading.page) > 0 and not item.get("_unavailable", false) and Progression.locked_prerequisite(w.data, item.id).is_empty():
			bookmark = item
			break
	if not bookmark.is_empty():
		var saved := section(str(bookmark.content.title))
		var page_count: int = bookmark.content.pages.size()
		var saved_page := clampi(int(w.reading_for(bookmark.id).page) + 1, 1, page_count)
		var position := "Pahina %s sa %s" % [saved_page, page_count]
		copy(saved, position, 18 if w.large_text else 15)
		var resume := _entry_action(saved, "Ituloy ang pagbasa", func(): w.open_lesson(bookmark, true))
		resume.name = "AralinResume"
		resume.accessibility_name = "Ituloy ang pagbasa. %s. %s." % [bookmark.content.title, position]
		copy(w.body, "Lahat ng aralin", 21 if w.large_text else 17, Color("3e304c"))
	var list := VBoxContainer.new()
	list.name = "AralinLessonList"
	list.add_theme_constant_override("separation", 0)
	w.body.add_child(list)
	var find_featured := bookmark.is_empty()
	for index in lessons.size():
		var item: Dictionary = lessons[index]
		var reading: Dictionary = w.reading_for(item.id)
		var prerequisite := Progression.locked_prerequisite(w.data, item.id)
		var locked := not prerequisite.is_empty()
		var unavailable: bool = item.get("_unavailable", false)
		var featured: bool = find_featured and not locked and not unavailable and not reading.complete
		if featured:
			find_featured = false
		var detail := "Handa nang basahin"
		if locked:
			detail = Progression.lock_text(prerequisite)
		elif unavailable:
			detail = "Kumonekta sa internet para ma-download."
		else:
			var page_count: int = item.content.pages.size()
			if reading.complete:
				detail = "Tapos nang basahin"
			elif int(reading.page) > 0:
				detail = "Nasimulan na · Pahina %s sa %s" % [clampi(int(reading.page) + 1, 1, page_count), page_count]
			else:
				detail += " · %s pahina" % page_count
			if Backend.offline_enabled():
				var status: String = Backend.offline_store.status(item.id)
				if not status.is_empty():
					detail += "\n" + status.get_slice(" · ", 1)
		var checkpoint := "locked" if locked or unavailable else ("complete" if reading.complete else "open")
		var target := row(str(index + 1), str(item.content.title), detail, func(): w.open_lesson(item), list, locked, checkpoint, featured)
		target.name = "HomeLesson" + str(index + 1)

func overview() -> void:
	var item: Dictionary = w.lesson
	var story := section("")
	var book: TextureRect = w.shell.home_art("workspace/nav-lessons-v1.webp", Vector2(38, 36))
	book.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	story.add_child(book)
	_compact_title(story, str(item.content.title))
	var description := str(item.content.get("description", "")).strip_edges()
	if not description.is_empty():
		copy(story, description, 20 if w.large_text else 17)
	var page_count: int = item.content.pages.size()
	var has_games: bool = w.activity_ui.has_games(item.content)
	copy(story, "%s pahina · %s" % [page_count, "May laro" if has_games else "Pagbasa lamang"], 18 if w.large_text else 15)
	var reading: Dictionary = w.reading_for(item.id)
	var bookmarked := clampi(int(reading.page), 0, page_count - 1)
	var action := "Basahin muli" if reading.complete else ("Ituloy ang pagbasa" if bookmarked > 0 else "Simulan ang pagbasa")
	var read := _entry_action(w.body, action, func():
		w.begin_lesson_reading(0 if reading.complete else bookmarked))
	read.name = "AralinRead"
	var activities: Array = item.content.get("activities", [])
	if reading.complete and (not item.content.questions.is_empty() or not activities.is_empty()):
		var games := section("Mga gawain")
		if not item.content.questions.is_empty():
			var legacy: Button = w.button("Balikan ang resulta" if w.attempt_for(item.id).get("complete", false) else "Pili-salita", func(): w.start_game(item), true, games)
			legacy.custom_minimum_size.y = 48
		for activity in activities:
			var game: Button = w.button(str(w.activity_ui.NAMES[activity.mode]), func(): w.activity_ui.open(item, activity), true, games)
			game.custom_minimum_size.y = 48

func reader() -> void:
	var item: Dictionary = w.lesson
	var page_count: int = item.content.pages.size()
	var page_text: String = item.content.pages[w.page].text
	_compact_title(w.body, str(item.content.title))
	var tools := HBoxContainer.new()
	tools.name = "ReadingTools"
	tools.add_theme_constant_override("separation", 12)
	w.body.add_child(tools)
	var progress := VBoxContainer.new()
	progress.alignment = BoxContainer.ALIGNMENT_CENTER
	progress.add_theme_constant_override("separation", 8)
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(progress)
	var page_position := "Pahina %s sa %s" % [w.page + 1, page_count]
	var position := copy(progress, page_position, 17 if w.large_text else 15, Color("61516d"))
	position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var meter := ProgressBar.new()
	meter.max_value = page_count
	meter.value = w.page + 1
	meter.show_percentage = false
	meter.accessibility_name = page_position
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.custom_minimum_size.y = 6
	meter.add_theme_stylebox_override("background", w.shell.home_box(Color("e9dfd2"), Color.TRANSPARENT, 4, 0, 0))
	meter.add_theme_stylebox_override("fill", w.shell.home_box(Color("7644c6"), Color.TRANSPARENT, 4, 0, 0))
	progress.add_child(meter)
	var text_size: Button = w.button("Teksto",func():
		w.large_text = not w.large_text
		w.render()
		w.body.get_node("ReadingTools/ReaderTextSize").grab_focus(), true, tools)
	UiIcon.button(text_size, UiIcon.MINUS if w.large_text else UiIcon.ADD, 18)
	text_size.name = "ReaderTextSize"
	text_size.accessibility_name = "Karaniwang laki ng teksto" if w.large_text else "Palakihin ang teksto"
	text_size.custom_minimum_size = Vector2(110, 48)
	text_size.set_meta("wrap_text", false)

	var paper := section("")
	w.narration_control("Pakinggan ang pahina", page_text, paper)
	var passage := copy(paper, page_text, 25 if w.large_text else 20, Color("3e304c"))
	passage.name = "ReadingPassage"
	passage.add_theme_constant_override("line_spacing", 10 if w.large_text else 8)

	if w.page < page_count - 1:
		_entry_action(w.body, "Susunod na pahina", func(): w.turn_page(w.page + 1)).set_meta("audio_silent", true)
	else:
		_entry_action(w.body, "Tapos ko nang basahin", w.complete_reading)
	if w.page > 0:
		var previous: Button = w.button("Nakaraang pahina", func(): w.turn_page(w.page - 1), true)
		UiIcon.button(previous, UiIcon.BACK)
		previous.custom_minimum_size.y = 48
		previous.set_meta("audio_silent", true)

	var help := VBoxContainer.new()
	help.add_theme_constant_override("separation", 8)
	w.body.add_child(help)
	copy(help, "Tulong sa pagbasa", 21 if w.large_text else 17, Color("3e304c"))
	if not item.content.glossary.is_empty():
		disclosure("Kahulugan ng mga salita", "ReadingGlossary", func():
			var words := section("", "", w.body)
			for word in item.content.glossary:
				var definition: Button = w.button(word.word, func(): w.notify(word.meaning, "information", word.word), true, words)
				definition.accessibility_name = word.word + " · kahulugan"
				definition.alignment = HORIZONTAL_ALIGNMENT_LEFT
				definition.custom_minimum_size.y = 48
				definition.set_meta("audio_cue", "word-reveal"), help)
	w.read_aloud.configure(str(item.id) + ":" + str(w.page), page_text)
	disclosure("Magsanay bumasa · opsyonal", "ReadingHelp", func():
		var practice := preload("res://scripts/ReadAloudPanel.gd").new()
		w.body.add_child(practice)
		practice.build(w, w.read_aloud), help)

func score_bar(parent: VBoxContainer, title: String, score: int, total: int) -> void:
	if total <= 0:
		return
	var bar := ProgressBar.new()
	bar.max_value = 100.0
	bar.step = 0.0
	bar.value = 100.0 * score / total
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	bar.accessibility_name = title + " · " + Presentation.score_text(score, total)
	bar.add_theme_stylebox_override("background", w.shell.home_box(Color("e7dfeb"), Color.TRANSPARENT, 6, 0, 0))
	bar.add_theme_stylebox_override("fill", w.shell.home_box(Color("78519c"), Color.TRANSPARENT, 6, 0, 0))
	parent.add_child(bar)

func progress() -> void:
	var publications: Array = w.data.get("lessons", [])
	var confirmed_reading: Dictionary = w.data.get("_confirmed_reading", {})
	var legacy_attempts := {}
	for record in w.data.get("attempts", []):
		legacy_attempts[record.lesson_id] = record
	var reading_rows: Array[Dictionary] = []
	var assessment_rows: Array[Dictionary] = []
	var practice_rows: Array[Dictionary] = []
	var publications_by_id := {}
	var assessment_indexes := {}
	var authored_results := {}
	var reading_count := 0
	var has_games := false
	for item in publications:
		var content: Dictionary = item.content
		var title := str(content.title)
		var is_game: bool = content.get("kind", "lesson") == "game"
		var legacy: Dictionary = legacy_attempts.get(item.id, {})
		publications_by_id[item.id] = item
		has_games = has_games or is_game or item.get("_has_games", false) or not content.get("activities", []).is_empty()
		if not is_game:
			var reading: Dictionary = w.reading_for(item.id)
			var pending: bool = reading.get("pending_sync", false)
			var confirmed: bool = confirmed_reading.has(item.id) or (reading.complete and not pending)
			var detail := "Natapos ang pagbasa" if confirmed else "Hindi pa nasisimulan"
			if not confirmed and reading.has("lesson_id") and not reading.complete:
				var page := int(reading.page) + 1
				var pages: int = content.get("pages", []).size()
				detail = "Naka-save sa pahina %d" % page
				if pages > 0:
					detail += " sa %d" % pages
			if pending:
				detail = detail + " · Naghihintay ng sync" if confirmed or not reading.complete else "Natapos sa device · Naghihintay ng sync"
			reading_count += int(confirmed)
			reading_rows.append({"title":title, "detail":detail})
		if not legacy.is_empty() or not content.get("questions", []).is_empty():
			has_games = true
			var id := str(legacy.get("id", ""))
			if not id.is_empty():
				assessment_indexes[id] = assessment_rows.size()
			assessment_rows.append(_progress_assessment("Pili-salita · " + title, legacy))

	for record in w.data.get("activity_attempts", []):
		var item: Dictionary = publications_by_id.get(record.get("lesson_id"), {})
		if item.is_empty():
			continue
		has_games = true
		var mode := str(record.get("mode", ""))
		var game_title: String = w.activity_ui.NAMES.get(mode, "Laro")
		var title := _progress_game_title(game_title, str(item.content.title))
		if record.get("kind") == "practice":
			var detail := "Natapos ang pagsasanay · Walang marka" if record.get("complete", false) else "Hindi pa natapos · Walang marka"
			if record.get("pending_sync", false):
				detail += " · Naghihintay ng sync"
			if mode == "flashcard":
				detail += "\nSariling pagtataya · Walang pagsusulit"
			practice_rows.append({"title":title, "detail":detail})
			continue
		var row := _progress_assessment(title, record)
		var activity_id := str(record.get("activity_id", ""))
		if activity_id.is_empty():
			var matching: Array = item.content.get("activities", []).filter(func(activity): return activity.get("mode") == mode)
			if matching.size() == 1:
				activity_id = str(matching[0].id)
		if not activity_id.is_empty():
			authored_results[[record.lesson_id, activity_id]] = true
		var id := str(record.get("id", ""))
		if not id.is_empty() and assessment_indexes.has(id):
			var index: int = assessment_indexes[id]
			if row.confirmed and not assessment_rows[index].confirmed:
				assessment_rows[index] = row
			continue
		if not id.is_empty():
			assessment_indexes[id] = assessment_rows.size()
		assessment_rows.append(row)

	for item in publications:
		for activity in item.content.get("activities", []):
			var mode := str(activity.get("mode", ""))
			if Progression.practice_only(activity) or authored_results.has([item.id, activity.id]):
				continue
			var game_title: String = w.activity_ui.NAMES.get(mode, "Laro")
			assessment_rows.append(_progress_assessment(_progress_game_title(game_title, str(item.content.title)), {}))

	var assessment_count := 0
	for row in assessment_rows:
		assessment_count += int(row.confirmed)
	if publications.is_empty():
		var empty := section("")
		_progress_section_title(empty, "Wala pang ibinahaging gawain")
		copy(empty, "Dito lilitaw ang mga tala kapag nagbahagi ang guro ng gawain.", _progress_size())
	else:
		_progress_summary(reading_count, assessment_count)
	_progress_connection()

	var readings := _progress_section("Pagbasa", "ProgressReading")
	_progress_rows(readings, reading_rows, "Wala pang babasahing ibinahagi.")
	if not reading_rows.is_empty():
		copy(readings, "Tala ito ng pagbasa. Walang marka para rito.", _progress_size())

	var assessments := _progress_section("Unang pagtataya", "ProgressAssessments")
	# Recorded and pending results appear together, ahead of activities with no result yet.
	var displayed := assessment_rows.filter(func(row): return row.started)
	displayed.append_array(assessment_rows.filter(func(row): return not row.started))
	_progress_rows(assessments, displayed, "Wala pang resulta ng unang pagtataya.")

	var practices := _progress_section("Pagsasanay", "ProgressPractice")
	_progress_rows(practices, practice_rows, "Wala pang naitalang pagsasanay.")
	if has_games:
		_entry_action(w.body, "Pumunta sa Larô", func(): w.navigate(2)).name = "ProgressGoToGames"

	var rewards := _progress_section("Mga bituin at XP", "ProgressRewards")
	var totals := confirmed_totals()
	copy(rewards, "Antas %d · %d XP · %d bituin" % [totals.level, totals.xp, totals.stars], 23 if w.large_text else 20, Color("3e304c"))
	@warning_ignore("integer_division")
	var remaining: int = int(totals.xp_remaining) / Progression.XP_PER_COMPLETION
	copy(rewards, "%d pang pagbasa o pagtataya para maabot ang Antas %d." % [remaining, totals.level + 1], _progress_size())
	disclosure("Paano nakukuha ang mga gantimpala?", "ProgressRewardRules", func():
		copy(w.body, "Sa unang pagtataya nakukuha ang mga bituin. Makakakuha ng 3 bituin sa %d%% pataas, 2 mula %d%% hanggang bago %d%%, at 1 sa mas mababa sa %d%%." % [
			Progression.THREE_STAR_PERCENT, Progression.TWO_STAR_PERCENT, Progression.THREE_STAR_PERCENT, Progression.TWO_STAR_PERCENT], _progress_size())
		copy(w.body, "%d XP sa unang pagkumpleto ng bawat pagbasa at bawat may-markang pagtataya. Madaragdag ang gantimpala kapag nakumpirma ang tala." % Progression.XP_PER_COMPLETION, _progress_size())
	, rewards)
	w.show_achievements()


func _progress_assessment(title: String, record: Dictionary) -> Dictionary:
	var pending: bool = record.get("pending_sync", false)
	var total := Progression.points_possible(record)
	var confirmed: bool = not pending and record.get("complete", false) and record.get("score") != null and total > 0
	var detail := "Hindi pa naitala"
	if pending:
		detail = "Naka-save sa device · Naghihintay ng sync"
	elif confirmed:
		detail = Presentation.score_text(int(record.score), total)
	elif not record.is_empty() and not record.get("complete", false):
		detail = "Hindi pa natapos"
	return {"title":title, "detail":detail, "started":not record.is_empty(), "confirmed":confirmed,
		"score":int(record.score) if confirmed else 0, "total":total}


func _progress_game_title(game: String, publication: String) -> String:
	return game if game == publication else game + " · " + publication


func _progress_summary(reading_count: int, assessment_count: int) -> void:
	var summary := section("")
	summary.get_parent().name = "ProgressSummary"
	var grid := GridContainer.new()
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	summary.add_child(grid)
	for metric in [[reading_count, "Natapos na pagbasa", "ProgressReadingCount"],
			[assessment_count, "Kumpirmadong unang pagtataya", "ProgressAssessmentCount"]]:
		var column := VBoxContainer.new()
		column.name = metric[2]
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 3)
		grid.add_child(column)
		_compact_title(column, str(metric[0]))
		copy(column, metric[1], _progress_size(), Color("61516d"))
	var fit := func(): grid.columns = 2 if not w.large_text and grid.size.x >= 290 else 1
	grid.resized.connect(fit)
	fit.call()


func _progress_connection() -> void:
	if Backend.offline_enabled():
		var store = Backend.offline_store
		if store.offline:
			copy(w.body, "Offline · Mula sa na-save na tala ng klase", _progress_size()).name = "ProgressOffline"
		if store.waiting_count() > 0:
			copy(w.body, "%d kahilingan ang naka-save sa device at naghihintay ng sync." % store.waiting_count(), _progress_size())
		for conflict in store.state.get("conflicts", []):
			copy(w.body, str(conflict), _progress_size())
		var error: String = store.storage_error if not store.storage_error.is_empty() else store.download_error
		if not error.is_empty():
			copy(w.body, error, _progress_size())
		w.button("Suriin at mag-sync muli", w.retry_sync, true).name = "ProgressSync"
	if Backend.fixture_mode:
		w.label("LOCAL FIXTURE · FICTIONAL CONTENT", 18, w.accent())


func _progress_size() -> int:
	return 19 if w.large_text else 15


func _progress_section(title: String, node_name: String) -> VBoxContainer:
	var contents := section("")
	contents.get_parent().name = node_name
	_progress_section_title(contents, title)
	return contents


func _progress_section_title(parent: Node, title: String) -> void:
	var heading := copy(parent, title, 23 if w.large_text else 19, Color("3e304c"))
	heading.add_theme_font_override("font", preload("res://scripts/Typography.gd").font("heading", 2.0))


func _progress_rows(parent: VBoxContainer, rows: Array, empty_message: String) -> void:
	if rows.is_empty():
		copy(parent, empty_message, _progress_size())
		return
	for index in rows.size():
		var row: Dictionary = rows[index]
		if index > 0:
			var divider := ColorRect.new()
			divider.color = Color("e5dac6")
			divider.custom_minimum_size.y = 1
			divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
			parent.add_child(divider)
		var entry := VBoxContainer.new()
		entry.add_theme_constant_override("separation", 4)
		parent.add_child(entry)
		copy(entry, row.title, 21 if w.large_text else 17, Color("3e304c"))
		copy(entry, row.detail, _progress_size())
		if row.get("confirmed", false):
			score_bar(entry, row.title, row.score, row.total)

func game_heading(title: String, context := "") -> VBoxContainer:
	var group := VBoxContainer.new()
	group.name = "GameHeading"
	group.add_theme_constant_override("separation", 4)
	w.body.add_child(group)
	_compact_title(group, title)
	if not context.is_empty() and context != title:
		copy(group, context, 19 if w.large_text else 16, Color("61516d"))
	return group

func game_round(publication: String, position: String, completed: int, total: int) -> VBoxContainer:
	var group := VBoxContainer.new()
	group.name = "GameHeading"
	group.add_theme_constant_override("separation", 7)
	w.body.add_child(group)
	var lesson_title := _compact_title(group, publication)
	lesson_title.add_theme_font_size_override("font_size", 27 if w.large_text else 22)
	copy(group, position, 19 if w.large_text else 16, Color("583b79"))
	w.activity_progress(completed, total, group)
	return group

func game_panel(title: String, detail: String) -> VBoxContainer:
	var panel := section("")
	copy(panel, title, 24 if w.large_text else 20, Color("3e304c"))
	if not detail.strip_edges().is_empty():
		copy(panel, detail, 19 if w.large_text else 16)
	return panel

func game_prompt(prompt: String, instructions: String) -> void:
	var panel := section("")
	var face: StyleBoxFlat = w.shell.home_box(Color("f2e9fc"), Color("d2bce9"), 18, 0, 16)
	face.border_width_left = 4
	(panel.get_parent() as PanelContainer).add_theme_stylebox_override("panel", face)
	panel.add_theme_constant_override("separation", 7)
	var question := _compact_title(panel, prompt)
	question.add_theme_font_size_override("font_size", 26 if w.large_text else 22)
	if not instructions.is_empty():
		copy(panel, instructions, 19 if w.large_text else 16, Color("584864"))

func game_tile(control: Button, selected: bool, destination := false) -> void:
	# These tiles provide their own press states.
	control.set_meta("motion_bound", true)
	var face := Color("fffdf7")
	var edge := Color("d5c1e9")
	if destination:
		face = Color("f3edf9")
	if selected:
		face = Color("e7d6fa")
		edge = Color("7442b7")
	var normal: StyleBoxFlat = w.shell.home_box(face, edge, 13, 3, 12)
	var hover: StyleBoxFlat = w.shell.home_box(face.lerp(Color("e7d6fa"), 0.25), edge, 13, 3, 12)
	var pressed: StyleBoxFlat = w.shell.home_box(face, Color("7442b7"), 13, 0, 12)
	pressed.set_border_width_all(2)
	control.add_theme_stylebox_override("normal", normal)
	control.add_theme_stylebox_override("hover", hover)
	for state in ["pressed", "hover_pressed"]:
		control.add_theme_stylebox_override(state, pressed)
	if destination:
		control.add_theme_stylebox_override("disabled", w.shell.home_box(face, edge, 13, 0, 12))
		control.add_theme_color_override("font_disabled_color", Color("584864"))

func game_saved_panel() -> void:
	game_panel("Naka-save sa device", "Makukuha ang resulta pagkatapos mag-sync.")

func result_heading(detail: String) -> void:
	var panel := section("")
	var face: StyleBoxFlat = w.shell.home_box(Color("f8efff"), Color("dbc8ef"), 18, 0, 16)
	(panel.get_parent() as PanelContainer).add_theme_stylebox_override("panel", face)
	var courtyard: TextureRect = w.shell.home_art("entry/school-courtyard-v1.webp", Vector2(0, 96))
	courtyard.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	courtyard.clip_contents = true
	panel.add_child(courtyard)
	var addie: TextureRect = w.shell.home_art("workspace/addie.png", Vector2(84, 84))
	addie.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	addie.offset_left = -42
	addie.offset_top = -42
	addie.offset_right = 42
	addie.offset_bottom = 42
	courtyard.add_child(addie)
	_compact_title(panel, "Natapos mo ang laro!")
	var publication := str(w.lesson.get("content", {}).get("title", ""))
	if not publication.is_empty():
		copy(panel, publication, 19 if w.large_text else 16, Color("584864"))
	copy(panel, detail, 22 if w.large_text else 18, Color("51317f"))

func gallery() -> void:
	var groups := [[], []]
	var missing: Array[Dictionary] = []
	var featured: Dictionary = {}
	var offline: bool = Backend.offline_enabled() and Backend.offline_store.offline
	for item in w.data.get("lessons", []):
		if item.get("_unavailable", false):
			if item.get("_has_games", false) or item.content.get("kind") == "game":
				missing.append(item)
			continue
		var entries: Array[Dictionary] = []
		var prerequisite := Progression.locked_prerequisite(w.data, item.id)
		var read: bool = item.content.get("kind", "lesson") == "game" or w.reading_for(item.id).complete
		if not item.content.questions.is_empty():
			entries.append(_game_entry(item, {}, prerequisite, read, offline))
		for activity in item.content.get("activities", []):
			entries.append(_game_entry(item, activity, prerequisite, read, offline))
		for entry in entries:
			groups[1 if entry.practice else 0].append(entry)
			if featured.is_empty() and entry.playable and not entry.complete:
				featured = entry

	if not featured.is_empty():
		var panel := section("")
		copy(panel, "Susunod na laro", 18 if w.large_text else 15, Color("61516d"))
		_compact_title(panel, featured.title)
		copy(panel, featured.publication, 19 if w.large_text else 16)
		if featured.offline_timed:
			copy(panel, "Kailangan ng internet sa unang pagtataya.", 18 if w.large_text else 15)
		var target := _entry_action(panel, featured.caption, featured.action)
		target.name = "LaroFeatured"
		target.accessibility_name = "%s. %s. %s." % [featured.caption, featured.title, featured.publication]
		if featured.offline_timed:
			target.accessibility_name += " Kailangan ng internet sa unang pagtataya."

	for item in missing:
		var caption := "Kumonekta para mag-download"
		var target := row("", str(item.content.title), caption, w.show_missing_download, w.body, false, "", false, "games")
		target.name = "LaroDownload"
		target.accessibility_name = "%s. %s." % [caption, item.content.title]

	for index in groups.size():
		var entries: Array = groups[index]
		if entries.is_empty():
			continue
		copy(w.body, "Subukan ang natutuhan" if index == 0 else "Magsanay sa sarili mong bilis", 21 if w.large_text else 18, Color("3e304c"))
		var list := VBoxContainer.new()
		list.name = "AssessmentGames" if index == 0 else "PracticeGames"
		list.add_theme_constant_override("separation", 0)
		w.body.add_child(list)
		for playable in [true, false]:
			for entry in entries:
				if entry.playable == playable:
					var target := row("", entry.title, entry.publication + "\n" + entry.status, entry.action, list, entry.locked, "", false, "games")
					target.name = "LaroGame%d" % (list.get_child_count())

	if groups[0].is_empty() and groups[1].is_empty() and missing.is_empty():
		var empty := section("Wala pang larong ibinahagi")
		copy(empty, "Dito lilitaw ang mga larong ibabahagi ng iyong guro.", 19 if w.large_text else 16)

func _game_entry(item: Dictionary, activity: Dictionary, prerequisite: Dictionary, read: bool, offline: bool) -> Dictionary:
	var legacy := activity.is_empty()
	var mode := str(activity.get("mode", ""))
	var practice := Progression.practice_only(activity)
	var offline_timed := offline and mode == "time_attack"
	var attempt: Dictionary = w.attempt_for(item.id) if legacy else w.activity_ui.attempt_for(item.id, activity.id)
	if not practice and attempt.get("kind") == "practice":
		attempt = {}
	var complete: bool = attempt.get("complete", false)
	var locked := not prerequisite.is_empty()
	var action: Callable
	if locked or not read:
		action = w.open_lesson.bind(item)
	elif legacy:
		action = w.start_game.bind(item)
	else:
		action = w.activity_ui.open.bind(item, activity)
	var caption := "Buksan ang laro"
	if complete:
		caption = "Balikan ang laro" if practice else "Tingnan ang unang resulta"
	elif offline_timed:
		caption = "Kumonekta para sa unang pagtataya"
	elif not attempt.is_empty():
		caption = "Ituloy ang laro" if practice else "Ituloy ang pagtataya"
	var status := caption
	if locked:
		status = Progression.lock_text(prerequisite)
	elif not read:
		status = "Basahin ang aralin"
	elif attempt.get("pending_sync", false):
		status += " · Naghihintay ng sync"
	elif mode == "time_attack" and not offline_timed:
		status += " · 20 segundo bawat tanong"
	return {
		"title": "Pili-salita" if legacy else str(w.activity_ui.NAMES.get(mode, mode)),
		"publication": str(item.content.title),
		"practice": practice,
		"offline_timed": offline_timed and not complete,
		"playable": read and not locked,
		"locked": locked,
		"complete": complete,
		"caption": caption,
		"status": status,
		"action": action,
	}

func activity_result(activity) -> void:
	var record: Dictionary = activity.record
	var detail := "Natapos ang pagsasanay · walang marka"
	if record.get("kind") == "assessment":
		detail = assessment_result(record)
	result_heading(detail)
	var best := show_personal_best(record)
	if best > 0 and best < 3 and Progression.stars_for(record) > 0:
		var missed := first_missed(record)
		if missed >= 0 and missed < activity.activity.items.size():
			activity.feedback_index = missed
			w.label(str(activity.activity.items[missed].prompt), 29)
			activity.show_feedback(record.answers[missed], false)
	w.button("Tingnan ang progreso",func(): w.navigate(3))
	disclosure("Balikan ang sagot at paliwanag","ActivityReview_"+str(record.get("id","")),func():
		for i in range(record.get("answers",[]).size()):
			activity.feedback_index = i
			w.label(str(activity.activity.items[i].prompt),29)
			var answer: Dictionary = record.answers[i]
			if answer.get("response") != null and answer.get("input_method") != "voice":
				w.label("Ipinasa mo: "+activity.readable_response(activity.activity.items[i],answer.response),24)
			activity.show_feedback(answer,false))
	if activity.activity.mode == "flashcard" and record.answers.any(func(answer): return answer.get("rating") == "review"):
		w.button("Balikan ang mga kard",func():
			w.route = "activity_cards"
			w.render(),true)
	w.button("Magsanay muli · walang bagong marka",func(): activity.start(true),true)

func first_missed(record: Dictionary) -> int:
	return record.get("answers", []).find_custom(func(answer):
		if answer.has("correct_count"):
			return int(answer.correct_count) < int(answer.get("total", 1))
		return answer.get("correct") == false)

func show_personal_best(record: Dictionary) -> int:
	var best := Progression.best_stars(record, confirmed_totals())
	if best > 0 and record.get("kind") == "practice":
		w.label("Unang pagtataya: %d sa 3 bituin" % best, 24)
	return best

func assessment_result(record: Dictionary) -> String:
	var detail := Presentation.score_text(int(record.get("score",0)),Progression.points_possible(record)) + " · unang pagtataya"
	var stars := Progression.stars_for(record)
	if stars > 0:
		detail += "\n%s sa 3 bituin" % stars
	return detail

func legacy_result() -> void:
	result_heading(assessment_result(w.attempt))
	var best := show_personal_best(w.attempt)
	var missed := first_missed(w.attempt)
	if best > 0 and best < 3 and missed >= 0 and missed < w.lesson.content.questions.size():
		w.label(str(w.lesson.content.questions[missed].prompt), 29)
		w.feedback_card(w.attempt.answers[missed], str(w.attempt.answers[missed].get("explanation", "")))
	w.button("Tingnan ang progreso",func(): w.navigate(3))
	disclosure("Balikan ang sagot at paliwanag","LegacyReview_"+str(w.attempt.get("id","")),func():
		for i in range(w.attempt.get("answers",[]).size()):
			var answer: Dictionary = w.attempt.answers[i]
			var question: Dictionary = w.lesson.content.questions[i]
			w.label("%s · %s" % [i+1,question.prompt],29)
			w.feedback_card(answer,"Sagot mo: "+str(question.choices[int(answer.choice)])+"\n"+str(answer.explanation)))
	w.button("Magsanay muli · walang bagong marka",func(): w.activity_ui.legacy_practice(w.lesson),true)

