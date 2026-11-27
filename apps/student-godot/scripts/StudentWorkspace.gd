extends RefCounted
## Student presentation only. Writes, recovery and scoring stay in the controllers.
var w
var expanded: Dictionary = {}

const Progression = preload("res://scripts/StudentProgression.gd")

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

func disclosure(title: String, key: String, draw: Callable) -> VBoxContainer:
	var toggle: Button = w.button(("▾ " if expanded.get(key,false) else "▸ ")+title,func(): pass,true)
	toggle.name = key+"Toggle"
	toggle.toggle_mode = true
	toggle.set_pressed_no_signal(expanded.get(key,false))
	var contents := VBoxContainer.new()
	contents.name = key
	contents.add_theme_constant_override("separation",12)
	contents.visible = expanded.get(key,false)
	w.body.add_child(contents)
	var previous: VBoxContainer = w.body
	w.body = contents
	draw.call()
	w.body = previous
	toggle.toggled.connect(func(value: bool):
		expanded[key] = value
		contents.visible = value
		toggle.text = ("▾ " if value else "▸ ")+title
		if not value and key.begins_with("ReadingHelp"):
			w.read_aloud.cancel())
	return contents

func class_badge() -> void:
	var row := HBoxContainer.new()
	row.name = "HomeClassBadge"
	row.add_theme_constant_override("separation",8)
	copy(row,"●",14,Color("819565"))
	var title: Label = copy(row,str(w.selected_class.get("name","Klase")),14,Color("6b5535"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.body.add_child(row)

func empty_home() -> void:
	var center := CenterContainer.new()
	center.name = "StudentEmptyState"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	w.body.add_child(center)
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_top",24)
	inset.add_theme_constant_override("margin_bottom",24)
	center.add_child(inset)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",20)
	inset.add_child(column)
	var art: TextureRect = w.shell.home_art("workspace/nav-lessons-v1.webp",Vector2(74,74))
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(art)
	var title: Label = copy(column,"May darating na kuwento",24,Color("3e304c"))
	title.add_theme_font_override("font",preload("res://scripts/Typography.gd").font("heading",2.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var explanation: Label = copy(column,"Dito lilitaw ang araling ibabahagi ng iyong guro.",16)
	explanation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var retry: Button = w.button("Suriin muli",w.refresh,false,column)
	retry.name = "EmptyHomeRetry"
	# Derive width from the window, never the content's own minimum width,
	# so resizing from a wide display cannot trap the empty state at 420px.
	var frame = w.shell
	var fit := func(): column.custom_minimum_size.x = minf(420,frame.student_inner_width())
	frame.scroll.resized.connect(fit)
	fit.call()

func mission(title: String, description: String, action: Callable, cta: String) -> void:
	var panel := PanelContainer.new()
	panel.name = "HomeMission"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel",w.shell.home_box(Color("efe5fa"),Color("cab5e1"),22,4,20))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",16)
	panel.add_child(column)
	var kicker := HBoxContainer.new()
	kicker.add_theme_constant_override("separation",8)
	kicker.add_child(w.shell.home_art("workspace/nav-progress-v1.webp",Vector2(24,24)))
	var words: Label = copy(kicker,"SUSUNOD MONG HAKBANG",14,Color("51317f"))
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(kicker)
	var heading: Label = copy(column,title,27,Color("3e304c"))
	heading.add_theme_font_override("font",preload("res://scripts/Typography.gd").font("heading",2.0))
	copy(column,description,16,Color("61516d"))
	var target: Button = w.button(cta+" →",action,false,column)
	target.name = "HomePrimaryAction"
	w.body.add_child(panel)

func lesson_list() -> void:
	var heading := HBoxContainer.new()
	var title: Label = copy(heading,"Mga aralin mo",19,Color("3e304c"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if w.route == "home":
		var all_lessons: Button = w.button("Tingnan lahat",func(): w.navigate(1),true,heading)
		all_lessons.name = "HomeAllLessons"
		all_lessons.custom_minimum_size.x = 105
		all_lessons.add_theme_font_size_override("font_size",14)
		all_lessons.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	w.body.add_child(heading)
	var trail := VBoxContainer.new()
	trail.name = "HomeLessonTrail"
	trail.add_theme_constant_override("separation",8)
	w.body.add_child(trail)
	var index := 0
	for item in w.data.get("lessons",[]):
		if item.content.get("kind","lesson") == "game":
			continue
		index += 1
		var reading: Dictionary = w.reading_for(item.id)
		var detail := ("✓ Natapos ang pagbasa" if reading.complete else ("May nasimulan · pahina %s" % [int(reading.page)+1] if int(reading.page)>0 else "May babasahin"))
		if w.attempt_for(item.id).get("complete",false):
			detail += " · Naitala ang laro"
		detail += "\n%s pahina · %s" % [item.content.pages.size(),"may laro" if w.activity_ui.has_games(item.content) else "pagbasa lamang"]
		if Backend.offline_enabled():
			detail = (detail + "\n" + Backend.offline_store.status(item.id)).strip_edges()
		var prerequisite := Progression.locked_prerequisite(w.data, item.id)
		if not prerequisite.is_empty():
			detail = "Naka-lock · " + Progression.lock_text(prerequisite)
		var target := row("%02d" % index,str(item.content.title),detail,func(): w.open_lesson(item),trail,not prerequisite.is_empty())
		target.name = "HomeLesson"+str(index)
		var marker := Control.new()
		marker.name = "Checkpoint_"+str(item.id)
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target.add_child(marker)
		marker.add_child(w.shell.home_art("workspace/nav-lessons-v1.webp",Vector2.ZERO))
	if index == 0:
		w.card("Wala pang babasahin","Dito lilitaw ang babasahing ibabahagi ng iyong guro.")
	var tip := HBoxContainer.new()
	tip.name = "HomeEncouragement"
	tip.add_theme_constant_override("separation",12)
	tip.add_child(w.shell.home_art("workspace/addie.png",Vector2(44,54)))
	var encouragement: Label = copy(tip,"Isa-isang hakbang lang. Kasama mo si Addie sa pagtuklas!",14)
	encouragement.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.body.add_child(tip)

func row(number: String, title: String, detail: String, action: Callable, parent: Node = null, locked := false) -> Button:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel",w.shell.home_box(Color("fffdf6"),Color("e5dac6"),14,0,14))
	(parent if parent else w.body).add_child(panel)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation",12)
	var marker: Label = w.shell.home_text(number,16,Color("6942a0"),500)
	marker.custom_minimum_size.x = 28
	marker.autowrap_mode = TextServer.AUTOWRAP_OFF
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_child(marker)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation",6)
	copy(words,title,17,Color("3e304c"))
	copy(words,detail,14)
	line.add_child(words)
	var arrow: Label = w.shell.home_text("" if locked else "→",18,Color("6942a0"))
	arrow.custom_minimum_size.x = 18
	line.add_child(arrow)
	panel.add_child(line)
	var target: Button = w.button("",action,true,panel)
	target.accessibility_name = title+". "+detail
	target.size_flags_vertical = Control.SIZE_EXPAND_FILL
	target.custom_minimum_size.y = 52
	for state in ["normal","hover","disabled"]:
		target.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	return target

func overview() -> void:
	var item: Dictionary = w.lesson
	var column := section(str(item.content.title),"lessons")
	copy(column,str(item.content.get("description","")))
	copy(column,"%s pahina · %s" % [item.content.pages.size(),"May laro" if w.activity_ui.has_games(item.content) else "Pagbasa lamang"],14)
	copy(column,"01 · Basahin ang kuwento\n02 · Subukan ang gawain" if w.activity_ui.has_games(item.content) else "01 · Basahin ang kuwento\n02 · Balikan ang iyong tala",16)
	var reading: Dictionary = w.reading_for(item.id)
	w.button("Basahin muli" if reading.complete else "Ituloy ang pagbasa",func():
		w.page = 0 if reading.complete else int(reading.page)
		w.route = "reader"
		w.render())
	if reading.complete:
		if not item.content.questions.is_empty():
			w.button("Balikan ang resulta" if w.attempt_for(item.id).get("complete",false) else "Pili-salita",func(): w.start_game(item),true)
		for a in item.content.get("activities",[]):
			w.button(str(w.activity_ui.NAMES[a.mode]),func(): w.activity_ui.open(item,a),true)

func reader() -> void:
	var item: Dictionary = w.lesson
	copy(w.body,str(item.content.title),16,Color("51317f"))
	var tools := HBoxContainer.new()
	tools.name = "ReadingTools"
	tools.add_theme_constant_override("separation",10)
	var position: Label = copy(tools,"Pahina %s sa %s" % [w.page+1,item.content.pages.size()],14)
	position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var text_size: Button = w.button("A− · Teksto" if w.large_text else "A+ · Teksto",func():
		w.large_text = not w.large_text
		w.render(),true,tools)
	text_size.custom_minimum_size.x = 116
	text_size.set_meta("wrap_text",false)
	w.body.add_child(tools)
	w.activity_progress(w.page+1,item.content.pages.size())
	w.body.get_child(w.body.get_child_count()-1).accessibility_name = "Posisyon sa babasahin: pahina %s sa %s" % [w.page+1,item.content.pages.size()]
	var page_text := str(item.content.pages[w.page].text)
	w.narration_control("Pakinggan ang pahina", page_text)
	var passage: Label = copy(w.body,page_text,24 if w.large_text else 19,Color("3e304c"))
	passage.name = "ReadingPassage"
	passage.add_theme_constant_override("line_spacing",9)
	if not item.content.glossary.is_empty():
		disclosure("Kahulugan ng mga salita","ReadingGlossary",func():
			for word in item.content.glossary:
				w.button(word.word+" · kahulugan",func(): w.notify(word.meaning,"information",word.word),true).set_meta("audio_cue","word-reveal"))
	w.read_aloud.configure(str(item.id)+":"+str(w.page),page_text)
	disclosure("Magsanay bumasa · opsyonal","ReadingHelp",func():
		var practice := preload("res://scripts/ReadAloudPanel.gd").new()
		w.body.add_child(practice)
		practice.build(w,w.read_aloud))
	if w.page < item.content.pages.size()-1:
		w.button("Susunod na pahina  →",func(): w.turn_page(w.page+1)).set_meta("audio_silent",true)
	else:
		w.button("Tapos ko nang basahin",w.complete_reading)
	if w.page > 0:
		w.button("← Nakaraang pahina",func(): w.turn_page(w.page-1),true).set_meta("audio_silent",true)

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
	var totals: Dictionary = w.data["_confirmed_rewards"] if w.data.has("_confirmed_rewards") else Progression.totals(w.data)
	var rewards := section("Mga bituin at XP","progress")
	copy(rewards,"%s bituin · %s XP" % [totals.stars,totals.xp],22,Color("3e304c"))
	copy(rewards,"Sa unang pagtataya, 3 bituin sa %s%% pataas, 2 mula %s%% hanggang mas mababa sa %s%%, at 1 sa mas mababa sa %s%%." % [
		Progression.THREE_STAR_PERCENT, Progression.TWO_STAR_PERCENT, Progression.THREE_STAR_PERCENT, Progression.TWO_STAR_PERCENT],16)
	copy(rewards,"%s XP sa unang pagkumpleto ng bawat pagbasa at bawat may-markang pagtataya. Madaragdag ang gantimpala kapag nakumpirma ang tala." % Progression.XP_PER_COMPLETION,16)
	var readings := section("Pagbasa","lessons")
	var assessments := section("Unang pagtataya","progress")
	var practices := section("Pagsasanay","games")
	var read_count := 0
	var assessment_count := 0
	var charted_ids := {}
	var lesson_titles := {}
	var practice_count := 0
	for item in w.data.get("lessons",[]):
		lesson_titles[item.id] = item.content.title
		if item.content.get("kind","lesson") != "game":
			var reading: Dictionary = w.reading_for(item.id)
			copy(readings,str(item.content.title),16,Color("3e304c"))
			copy(readings,"✓ Natapos ang pagbasa" if reading.complete else "Hindi pa natapos · pahina %s sa %s" % [int(reading.page)+1,item.content.pages.size()],14)
			read_count += 1
		if not item.content.questions.is_empty():
			var result: Dictionary = w.attempt_for(item.id)
			var detail := "Hindi pa naitala"
			if result.get("pending_sync",false):
				detail = preload("res://scripts/OfflineLearning.gd").WAITING
			elif result.get("complete",false) and result.get("score") != null:
				detail = Presentation.score_text(int(result.get("score",0)),int(result.get("total",0)))
			copy(assessments,"Pili-salita · "+str(item.content.title),16,Color("3e304c"))
			copy(assessments,detail,14)
			if result.get("complete",false) and not result.get("pending_sync",false) and result.get("score") != null and int(result.get("total",0)) > 0:
				score_bar(assessments, "Pili-salita · " + str(item.content.title), result.score, result.total)
				if result.has("id"):
					charted_ids[result.id] = true
			assessment_count += 1
	for recorded in w.data.get("activity_attempts",[]):
		if not lesson_titles.has(recorded.get("lesson_id")) or charted_ids.has(recorded.get("id")):
			continue
		var parent: VBoxContainer = practices if recorded.get("kind") == "practice" else assessments
		var summary: String = w.activity_summary(recorded)
		var title: String = lesson_titles[recorded.lesson_id]
		copy(parent,title + " · " + summary,16,Color("3e304c"))
		if recorded.get("kind") == "assessment" and recorded.get("complete",false) and not recorded.get("pending_sync",false) and recorded.get("score") != null:
			score_bar(parent, title + " · " + str(w.activity_ui.NAMES.get(recorded.mode, recorded.mode)), recorded.score, w.activity_points_possible(recorded))
		if recorded.get("mode") == "flashcard":
			copy(parent,"Sariling pagtataya · hindi pagsusulit",14)
		if recorded.get("kind") == "practice":
			practice_count += 1
		else:
			assessment_count += 1
	if read_count == 0:
		copy(readings,"Wala pang babasahing ibinahagi.",14)
	copy(readings,"Tala ng pagbasa, hindi marka ng pag-unawa.",14)
	if assessment_count == 0:
		copy(assessments,"Wala pang resulta. Lilitaw ito pagkatapos ng unang pagtataya.",14)
	if practice_count == 0:
		copy(practices,"Wala pang pagsasanay. Maaari kang bumalik sa mga laro.",14)
	w.button("Pumili ng susunod na laro →",func(): w.navigate(2))
	w.show_achievements()

func profile() -> void:
	var name_value: String = str(Backend.profile.get("display_name",str(Backend.profile.get("first_name",""))+" "+str(Backend.profile.get("last_name",""))))
	var identity := section(name_value,"profile")
	var details := "Username: "+str(Backend.profile.get("username",""))+"\nKlase: "+str(Backend.classroom.get("name",""))
	var code: String = Backend.classroom.get("code", "")
	if not code.is_empty():
		details += "\nCode ng klase: " + code
	copy(identity,details,14)
	var name_field: LineEdit = w.field("display_name","Pangalang ipapakita",name_value)
	name_field.max_length = 120
	var feedback: Label = copy(w.body,"",14,Color("93443d"))
	feedback.name = "NameFeedback"
	feedback.visible = false
	name_field.text_changed.connect(func(_value): feedback.visible = false)
	w.button("I-save ang pangalan",func():
		if name_field.text.strip_edges().is_empty():
			feedback.text = "Maglagay ng pangalang ipapakita."
			feedback.visible = true
			name_field.grab_focus()
		else:
			w.native_accounts.save_profile(),true)
	w.label("Mas komportableng pag-aaral",32)
	var large := CheckButton.new()
	large.name = "LargerLearningText"
	large.text = "Mas malaking teksto"
	large.button_pressed = w.large_text
	Presentation.style_setting_switch(large, false)
	large.custom_minimum_size.y = 48
	large.add_theme_font_size_override("font_size",16)
	large.toggled.connect(func(value: bool): w.large_text = value)
	w.body.add_child(large)
	Motion.toggle(w.body,true)
	GameAudio.mute_button(w.body,true)
	disclosure("Mga setting ng tunog at musika","AudioSettings",func(): GameAudio.controls(w))
	w.button("Palitan ang password",func():
		w.guard(func():
			w.route = "account_password"
			w.dirty = false
			w.render()),true)
	disclosure("Kailangan ko ng tulong","StudentHelp",func(): w.label("Lumapit sa guro kung kailangan mo ng tulong sa account o aralin.",26))
	var signout: Button = w.button("Mag-sign out",w.sign_out,true)
	signout.add_theme_color_override("font_color",Color("93443d"))

func result_heading(title: String, detail: String) -> void:
	var center := CenterContainer.new()
	center.add_child(w.shell.home_art("workspace/nav-progress-v1.webp",Vector2(72,72)))
	w.body.add_child(center)
	var heading: Label = copy(w.body,title,28,Color("3e304c"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var score: Label = copy(w.body,detail,24,Color("51317f"))
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func gallery() -> void:
	var groups := [[],[]]
	for item in w.data.get("lessons",[]):
		if item.get("_unavailable",false):
			if item.get("_has_games",false) or item.content.get("kind") == "game":
				w.card(item.content.title,"Kailangan munang ma-download habang online.",func(): w.open_lesson(item),"Kumonekta para mag-download")
			continue
		if not item.content.questions.is_empty():
			groups[0].append({"lesson":item,"activity":{},"legacy":true})
		for a in item.content.get("activities",[]):
			groups[1 if a.mode in ["flashcard","typing"] else 0].append({"lesson":item,"activity":a,"legacy":false})
	for index in range(2):
		if groups[index].is_empty():
			continue
		w.label("Subukan ang natutuhan" if index == 0 else "Magsanay sa sarili mong bilis",32)
		var grid := GridContainer.new()
		grid.name = "AssessmentGames" if index == 0 else "PracticeGames"
		var count: int = groups[index].size()
		grid.columns = mini(2,count) if w.shell.size.x >= 380 else 1
		grid.resized.connect(func(): grid.columns = mini(2,count) if w.shell.size.x >= 380 else 1)
		grid.add_theme_constant_override("h_separation",12)
		grid.add_theme_constant_override("v_separation",12)
		w.body.add_child(grid)
		for entry in groups[index]:
			var item: Dictionary = entry.lesson
			var a: Dictionary = entry.activity
			var ready: bool = item.content.get("kind","lesson") == "game" or w.reading_for(item.id).complete
			var title: String = "Pili-salita" if entry.legacy else str(w.activity_ui.NAMES.get(a.mode,a.mode))
			var detail: String = str(item.content.title)+"\n"+("Pagsasanay · Walang marka" if index == 1 else "Unang pagtataya")
			var prerequisite := Progression.locked_prerequisite(w.data, item.id)
			if not prerequisite.is_empty():
				detail += "\nNaka-lock · " + Progression.lock_text(prerequisite)
			else:
				detail += "\n"+("Handa nang sagutan" if ready else "Tapusin muna ang pagbasa")
			if not entry.legacy and a.mode == "time_attack":
				detail += "\n20 segundo bawat tanong"
			var target := game_tile(title,detail,func():
				if not ready:
					w.open_lesson(item)
				elif entry.legacy:
					w.start_game(item)
				else:
					w.activity_ui.open(item,a),grid)
			target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if groups[0].is_empty() and groups[1].is_empty():
		w.card("Wala pang larong ibinahagi","Dito lilitaw ang mga larong ibabahagi ng iyong guro.")

func game_tile(title: String, detail: String, action: Callable, parent: Node) -> Button:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel",w.shell.home_box(Color("fffdf6"),Color("e5dac6"),16,0,14))
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation",12)
	var art: TextureRect = w.shell.home_art("workspace/nav-games-v1.webp",Vector2(30,30))
	art.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(art)
	copy(column,title,18,Color("3e304c"))
	copy(column,detail,14)
	panel.add_child(column)
	var target: Button = w.button("",action,true,panel)
	target.accessibility_name = title+". "+detail
	target.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for state in ["normal","hover","disabled"]:
		target.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	return target

func activity_result(activity) -> void:
	var record: Dictionary = activity.record
	var detail := "Natapos ang pagsasanay · walang marka"
	if record.get("kind") == "assessment":
		detail = assessment_result(record)
	result_heading("Isang hakbang ang natapos mo!",detail)
	w.button("Tingnan ang progreso",func(): w.navigate(3))
	disclosure("Balikan ang sagot at paliwanag","ActivityReview_"+str(record.get("id","")),func():
		for i in range(record.get("answers",[]).size()):
			activity.feedback_index = i
			w.label(str(activity.activity.items[i].prompt),29)
			var answer: Dictionary = record.answers[i]
			if answer.get("response") != null:
				w.label("Ipinasa mo: "+activity.readable_response(activity.activity.items[i],answer.response),24)
			activity.show_feedback(answer,false))
	if activity.activity.mode == "flashcard" and record.answers.any(func(answer): return answer.get("rating") == "review"):
		w.button("Balikan ang mga kard",func():
			w.route = "activity_cards"
			w.render(),true)
	w.button("Magsanay muli · walang bagong marka",func(): activity.start(true),true)

func assessment_result(record: Dictionary) -> String:
	var detail := Presentation.score_text(int(record.get("score",0)),Progression.points_possible(record)) + " · unang pagtataya"
	var stars := Progression.stars_for(record)
	if stars > 0:
		detail += "\n%s sa 3 bituin" % stars
	return detail

func legacy_result() -> void:
	result_heading("Isang hakbang ang natapos mo!",assessment_result(w.attempt))
	w.button("Tingnan ang progreso",func(): w.navigate(3))
	disclosure("Balikan ang sagot at paliwanag","LegacyReview_"+str(w.attempt.get("id","")),func():
		for i in range(w.attempt.get("answers",[]).size()):
			var answer: Dictionary = w.attempt.answers[i]
			var question: Dictionary = w.lesson.content.questions[i]
			w.label("%s · %s" % [i+1,question.prompt],29)
			w.feedback_card(answer,"Sagot mo: "+str(question.choices[int(answer.choice)])+"\n"+str(answer.explanation)))
	w.button("Magsanay muli · walang bagong marka",func(): w.activity_ui.legacy_practice(w.lesson),true)

