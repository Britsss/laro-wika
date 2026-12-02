extends SceneTree
## Rendered presentation checks, using fictional data and no network writes.
var ws: Control
var checks := 0
var failures: Array[String] = []
var output := ""

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for i in range(8):
		await process_frame
	# Presentation recalculates physical font floors on a 120ms interval.
	await create_timer(0.16).timeout

func pixels(control: Control) -> Rect2:
	return root.get_stretch_transform()*control.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,control.size)

func text_in(node: Node, value: String) -> bool:
	if (node is Label or node is Button) and value in node.text:
		return true
	for child in node.get_children():
		if text_in(child,value):
			return true
	return false

func capture(name: String) -> void:
	await settle()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name+".png")) == OK,"capture "+name)

func geometry(context: String) -> void:
	await settle()
	var frame := pixels(ws.shell)
	check(frame.size.distance_to(Vector2(DisplayServer.window_get_size())) < 1,"fills native window "+context)
	check(frame.position.length() < 1,"no centered phone inset "+context)
	check(ws.body.size.x <= 720.1,"content width bounded "+context)
	check(ws.shell.scroll.get_h_scroll_bar().max_value <= ws.shell.scroll.size.x+1,"horizontal containment "+context)
	check(pixels(ws.shell.scroll).size.y > 80,"usable content pane "+context)
	if ws.route in ["overview", "reader", "activity_ready", "activity_play", "activity_result"]:
		var compact: Control = ws.shell.compact_header
		var header := pixels(compact)
		var back: Button = compact.find_children("*", "Button", true, false).front()
		var back_size := pixels(back).size
		check(compact.is_visible_in_tree() and back.is_visible_in_tree() and minf(back_size.x, back_size.y) >= 43.9, "compact Back target "+context)
		check(not ws.shell.tabs.is_visible_in_tree(), "no bottom tabs "+context)
		check(absf(pixels(ws.shell.scroll).end.y - frame.end.y) < 1.1, "content extends to bottom "+context)
		ws.shell.scroll.scroll_vertical = 100000
		await settle()
		check(pixels(compact) == header, "compact header stays in place "+context)
		ws.shell.scroll.scroll_vertical = 0
		return
	for target in ws.shell.tabs.get_children():
		check(pixels(target).size.x >= 44 and pixels(target).size.y >= 44,"navigation target "+context)
		for caption in target.find_children("*","Label",true,false):
			check(caption.get_line_count() == 1,"navigation label stays on one line "+context)
	var header := pixels(ws.shell.header)
	var tabs := pixels(ws.shell.tabs)
	ws.shell.scroll.scroll_vertical = 100000
	await settle()
	check(pixels(ws.shell.header) == header and pixels(ws.shell.tabs) == tabs,"stationary chrome "+context)
	check(tabs.end.y <= DisplayServer.window_get_size().y+1,"navigation on screen "+context)
	ws.shell.scroll.scroll_vertical = 0

func run() -> void:
	output = OS.get_environment("LW_QA_OUTPUT")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../../output/student-remake-native/design")
	DirAccess.make_dir_recursive_absolute(output)
	root.get_node("Motion").set_reduced(true,false)
	var backend := root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	backend.fixture_mode = false
	backend.profile = {"first_name":"Maya","display_name":"Maya Santos","username":"fictional.maya"}
	backend.classroom = {"id":"fictional-class","name":"Baitang 6 · Sampaguita"}
	ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	ws.set_process(false)
	ws.loading = false
	ws.selected_class = backend.classroom.duplicate()
	var item := {"id":"fictional-lesson","content":{"title":"Bayanihan sa hardin","description":"Kathang-isip na kuwento tungkol sa pagtutulungan.","pages":[{"text":"Maagang dumating si Maya sa paaralan. Nakita niya si Lolo Ben sa munting hardin.\n\nNag-alok siyang tumulong upang matapos ang gawain."},{"text":"Dumating sina Leo at Ina. Sama-sama nilang inalagaan ang mga halaman."}],"glossary":[{"word":"bayanihan","meaning":"Sama-samang pagtulong."}],"questions":[],"activities":[{"id":"choice","mode":"multiple_choice","title":"Pili-salita","instructions":"Piliin ang kahulugan.","items":[{"id":"one","prompt":"Ano ang bayanihan?","choices":["Pagtutulungan","Pag-iisa","Pagtulog"]}]},{"id":"cards","mode":"flashcard","title":"Balik-salita","instructions":"Balikan ang kahulugan.","items":[{"id":"card","prompt":"Bayanihan","meaning":"Pagtutulungan"}]}]}}
	ws.lesson = item
	ws.data = {"lessons":[item],"reading":[],"attempts":[],"activity_attempts":[],"achievements":[],"achievement_catalog":[]}
	for dimensions in [Vector2i(320,500),Vector2i(320,854),Vector2i(390,844),Vector2i(480,854),Vector2i(720,1280),Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		await settle()
		for route in ["home","lessons","overview","reader","games","progress","profile"]:
			ws.route = route
			ws.tab = {"home":0,"lessons":1,"overview":1,"reader":1,"games":2,"progress":3,"profile":4}[route]
			ws.render()
			await geometry(route+str(dimensions))
			await capture("%s-%sx%s" % [route,dimensions.x,dimensions.y])
		ws.route = "home"
		ws.tab = 0
		ws.data.lessons = []
		ws.render()
		await geometry("empty-home"+str(dimensions))
		check(text_in(ws,"Dito lilitaw ang araling ibabahagi ng iyong guro."),"empty class guidance exists "+str(dimensions))
		check(ws.find_child("HomeMission",true,false) == null,"empty state has no fictional next lesson")
		ws.shell.scroll.scroll_vertical = 100000
		await settle()
		var retry: Button = ws.find_child("EmptyHomeRetry",true,false)
		check(is_instance_valid(retry) and pixels(retry).end.y <= pixels(ws.shell.scroll).end.y+1,"empty retry reachable "+str(dimensions))
		if dimensions == Vector2i(320,500):
			await capture("empty-home-scrolled-320x500")
		ws.shell.scroll.scroll_vertical = 0
		await capture("empty-home-%sx%s" % [dimensions.x,dimensions.y])
		ws.data.lessons = [item]
	# Resize the same empty view, rather than rebuilding it at each size.
	ws.route = "home"
	ws.data.lessons = []
	ws.render()
	for dimensions in [Vector2i(1200,800),Vector2i(480,854),Vector2i(320,500),Vector2i(390,844)]:
		DisplayServer.window_set_size(dimensions)
		await geometry("live-empty-resize"+str(dimensions))
		var retry: Button = ws.find_child("EmptyHomeRetry",true,false)
		check(is_instance_valid(retry) and retry.size.x <= ws.body.size.x+1,"empty retry fits after live resize")
	ws.error_message = "Fictional connection error"
	ws.render()
	check(ws.find_child("EmptyHomeRetry",true,false) == null and text_in(ws,"Hindi ma-update"),"Error is not shown as a confirmed empty class")
	ws.error_message = ""
	ws.loading = true
	ws.render()
	check(ws.find_child("EmptyHomeRetry",true,false) == null and ws.find_child("WorkspaceLoading",true,false) != null,"Loading stays distinct from empty")
	ws.loading = false
	var game_only: Dictionary = item.duplicate(true)
	game_only.content.kind = "game"
	game_only.content.pages = []
	ws.data.lessons = [game_only]
	ws.render()
	check(ws.find_child("EmptyHomeRetry",true,false) == null and text_in(ws,"May laro para sa iyo"),"Games-only class retains its real next action")
	ws.data.lessons = [item]
	for dimensions in [Vector2i(480,854),Vector2i(1200,800)]:
		DisplayServer.window_set_size(dimensions)
		await settle()
		ws.activity_ui.activity = item.content.activities[0]
		ws.activity_ui.record = {"id":"fake-attempt","lesson_id":item.id,"activity_id":item.content.activities[0].id,"kind":"assessment","state":"active","answers":[],"complete":false}
		ws.activity_ui.feedback_index = -1
		for route in ["activity_ready","activity_play","account_password"]:
			ws.route = route
			ws.render()
			await geometry(route+str(dimensions))
		ws.activity_ui.record = {"id":"fake-attempt","lesson_id":item.id,"activity_id":item.content.activities[0].id,"kind":"assessment","state":"feedback","answers":[{"response":1,"correct":false,"total":1,"explanation":"Sama-samang pagtulong ang bayanihan.","solution":0}],"score":0,"complete":true}
		ws.route = "activity_result"
		ws.render()
		await geometry("activity_result"+str(dimensions))
		await capture("activity-result-%sx%s" % [dimensions.x,dimensions.y])
	DisplayServer.window_set_size(Vector2i(390,844))
	ws.route = "reader"
	ws.tab = 0
	ws.render()
	check(ws.tab == 1,"Reading opened from Home selects Aralin")
	check(not ws.find_child("ReadingHelp",true,false).visible,"Speech help initially collapsed")
	check(not ws.find_child("ReadingGlossary",true,false).visible,"Glossary initially collapsed")
	await settle()
	check(pixels(ws.find_child("ReadingTools",true,false)).size.y < 80,"Page and text controls remain compact")
	ws.find_child("ReadingHelpToggle",true,false).button_pressed = true
	check(ws.find_child("ReadingHelp",true,false).visible,"Speech help opens")
	ws.find_child("ReadingGlossaryToggle",true,false).button_pressed = true
	check(ws.find_child("ReadingGlossary",true,false).visible,"Glossary opens")
	await capture("reading-help-expanded")
	ws.large_text = true
	ws.render()
	check(ws.find_child("ReadingPassage",true,false).get_theme_font_size("font_size") >= 24,"Larger passage text")
	await capture("reading-large")
	ws.route = "games"
	ws.render()
	check(ws.find_child("AssessmentGames",true,false).get_child_count() == 1,"Only assigned assessments appear")
	check(ws.find_child("PracticeGames",true,false).get_child_count() == 1,"Ungraded practice grouped separately")
	var assessment_panel: PanelContainer = ws.find_child("AssessmentGames",true,false).get_child(0)
	assessment_panel.find_child("LaroGame1", true, false).pressed.emit()
	check(ws.route == "overview","Game card preserves the reading prerequisite")
	ws.data.reading = [{"lesson_id":item.id,"page":1,"complete":true}]
	ws.route = "games"
	ws.render()
	assessment_panel = ws.find_child("AssessmentGames",true,false).get_child(0)
	assessment_panel.find_child("LaroGame1", true, false).pressed.emit()
	check(ws.route == "activity_ready" and ws.activity_ui.activity.mode == "multiple_choice","Assessment card opens its assigned activity")
	ws.route = "games"
	ws.render()
	var practice_panel: PanelContainer = ws.find_child("PracticeGames",true,false).get_child(0)
	practice_panel.find_child("LaroGame1", true, false).pressed.emit()
	check(ws.route == "activity_ready" and ws.activity_ui.activity.mode == "flashcard","Practice card opens its assigned activity")
	ws.data.activity_attempts = [{"id":"zero","lesson_id":item.id,"activity_id":"choice","kind":"assessment","mode":"multiple_choice","complete":true,"score":0,"answers":[{"total":1}]},{"id":"practice","lesson_id":item.id,"activity_id":"choice","kind":"practice","mode":"multiple_choice","complete":true,"score":null,"answers":[{}]}]
	ws.route = "progress"
	ws.render()
	check(text_in(ws,"Iskor: 0 sa 1"),"A confirmed zero remains zero")
	check(text_in(ws,"Natapos ang pagsasanay · Walang marka") or text_in(ws,"natapos na ang pagsasanay, walang marka"),"Practice remains ungraded")
	await capture("progress-zero-and-practice")
	ws.route = "profile"
	ws.render()
	ws.find_child("AkoEditName", true, false).pressed.emit()
	ws.edit_fields.display_name.text = " "
	for target in ws.target_buttons:
		if target.text == "I-save ang pangalan":
			target.pressed.emit()
	check(ws.find_child("NameFeedback",true,false).visible,"Empty name has inline feedback")
	check(ws.native_accounts.operation.is_empty(),"Invalid name does not start an account write")
	await capture("profile-inline-validation")
	ws.clear_achievement_state()
	check(ws.student_ui.expanded.is_empty(),"Private disclosure identities clear with session state")
	ws.teacher = true
	ws.route = "profile"
	ws.render()
	check(ws.shell.teacher_home and not ws.shell.student_remake,"Switching to teacher rebuilds the student shell")
	ws.teacher = false
	ws.route = "profile"
	ws.render()
	check(ws.shell.student_remake and not ws.shell.teacher_home,"Switching back restores the student shell")
	var report := {"checks":checks,"failures":failures,"fictional_local_data_only":true}
	var file := FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
