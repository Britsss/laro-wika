extends SceneTree
## Exercises the Aralin UI and navigation with in-memory teacher data.

const VENUS := {"id":"venus", "name":"Venus", "active":true}
const EARTH := {"id":"earth", "name":"Earth na may napakahabang pangalan ng seksyon", "active":true}

var workspace
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func settle() -> void:
	await create_timer(0.12).timeout
	await process_frame

func touch(position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.window_id = root.get_window_id()
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func swipe_up(field: Control) -> void:
	var position := root.get_stretch_transform() * (field.get_global_transform_with_canvas() * (field.size * 0.5))
	touch(position, true)
	for step in range(4):
		var drag := InputEventScreenDrag.new()
		drag.window_id = root.get_window_id()
		drag.relative = Vector2(0, -24)
		drag.screen_relative = drag.relative
		position += drag.relative
		drag.position = position
		Input.parse_input_event(drag)
		Input.flush_buffered_events()
		await process_frame
	touch(position, false)
	await settle()

func check_form_scrolling() -> void:
	var pane := workspace.shell.scroll as ScrollContainer
	var page := workspace.edit_fields.page_0 as TextEdit
	var title := workspace.edit_fields.title as LineEdit
	var original_scroll := pane.scroll_vertical
	var tab_bar := workspace.shell.teacher_home_scrollbar as VScrollBar
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var tab_color: Color = tab_bar.get_theme_stylebox(state).bg_color
		check(pane.get_v_scroll_bar().get_theme_stylebox(state).bg_color == tab_color and page.get_v_scroll_bar().get_theme_stylebox(state).bg_color == tab_color, "Form and text area scrollbars use the teacher tab colors for " + state)
	pane.scroll_vertical = 0
	await settle()
	await swipe_up(title)
	check(pane.scroll_vertical > 0, "A swipe starting on the title scrolls the form.")
	pane.ensure_control_visible(page)
	await settle()
	var short_page_start := pane.scroll_vertical
	await swipe_up(page)
	check(pane.scroll_vertical > short_page_start, "A swipe starting inside a short page scrolls the form.")
	check(not page.has_selection(), "A vertical swipe does not select text.")
	var original_text := page.text
	page.text = "Halimbawang babasahin.\n".repeat(30)
	pane.ensure_control_visible(page)
	await settle()
	var inner := page.get_v_scroll_bar()
	var outline := page.get_theme_stylebox("normal") as StyleBoxFlat
	check(is_equal_approx(inner.position.y, float(outline.corner_radius_top_right)), "The text scrollbar starts at the upper corner curve.")
	check(is_equal_approx(inner.get_rect().end.y, page.size.y - outline.corner_radius_bottom_right), "The text scrollbar ends at the lower corner curve.")
	inner.value = 0
	var long_page_start := pane.scroll_vertical
	await swipe_up(page)
	check(inner.value > 0 and pane.scroll_vertical == long_page_start, "A swipe inside an overflowing page scrolls its text first.")
	inner.value = inner.max_value - inner.page
	await swipe_up(page)
	check(pane.scroll_vertical > long_page_start, "A swipe at the end of an overflowing page continues scrolling the form.")
	check(is_equal_approx(inner.get_rect().end.y, page.size.y - outline.corner_radius_bottom_right), "The scrollbar keeps its lower endpoint after scrolling.")
	page.text = original_text
	page.release_focus()
	pane.scroll_vertical = original_scroll
	await settle()

func button_named(label: String) -> Button:
	for target in workspace.target_buttons:
		var button := target as Button
		if is_instance_valid(button) and button.is_visible_in_tree():
			if button.text == label or button.accessibility_name.begins_with(label):
				return button
	return null

func press(label: String) -> void:
	var button := button_named(label)
	check(is_instance_valid(button) and not button.disabled, "Expected an enabled button for " + label)
	if is_instance_valid(button) and not button.disabled:
		button.pressed.emit()
	await settle()

func search(value: String) -> void:
	var field := workspace.edit_fields.get("teacher_search") as LineEdit
	check(is_instance_valid(field), "Aralin includes class-scoped search.")
	if is_instance_valid(field):
		field.text = value
		field.text_changed.emit(value)

func confirm_dialog() -> void:
	var dialog = root.get_node("Notifications").current
	check(is_instance_valid(dialog), "The screen asks before leaving or keeping edits.")
	if is_instance_valid(dialog):
		dialog.primary.pressed.emit()
	await settle()

func lesson(id: String, title: String, pages: Array, published := false) -> Dictionary:
	return {"id":id, "published":published, "version":1, "content":{
		"title":title, "description":"", "pages":pages, "glossary":[], "questions":[]}}

func _run() -> void:
	var body_page := {"text":"Halimbawang babasahin."}
	var ready := lesson("ready", "Mahabang pamagat ng araling handa nang suriin ng guro", [body_page])
	var unfinished := lesson("unfinished", "Mahabang aralin na may kulang", [body_page, body_page, body_page, {"text":""}])
	var shared := lesson("shared", "Pang-uri at Pang-abay", [body_page], true)
	var drafts := [unfinished, shared, ready]
	var game := lesson("game", "Mga salita sa kuwento", [], true)
	game.content.kind = "game"
	game.content.schema_version = 2
	game.content.activities = [{"id":"cards", "mode":"flashcard", "title":"Mga salita", "instructions":"Basahin ang salita.", "items":[{"id":"word", "prompt":"masaya", "meaning":"natutuwa", "example":"Masaya siya."}]}]
	drafts.append(game)
	for index in range(12):
		drafts.append(lesson("extra-%d" % index, "Mahabang pagsasanay %02d" % index, [body_page]))
	workspace = load("res://tests/teacher_aralin_fixture.gd").new()
	workspace.teacher = true
	root.add_child(workspace)
	workspace.large_text = DisplayServer.window_get_size().x <= 340
	workspace.lose_publish_response = "--confirmed-publish" not in OS.get_cmdline_user_args()
	workspace.classes = [VENUS, EARTH]
	workspace.selected_class = VENUS
	workspace.snapshots = {
		"venus":{"students":[], "drafts":drafts, "lessons":[]},
		"earth":{"students":[], "drafts":[], "lessons":[]}}
	workspace.data = workspace.snapshots.venus.duplicate(true)
	workspace.loading = false
	workspace.route = "lessons"
	workspace.render()
	await settle()
	var first_ready := button_named("Suriin: " + ready.content.title)
	var incomplete := button_named("Ituloy ang draft: " + unfinished.content.title)
	check(is_instance_valid(first_ready) and is_instance_valid(incomplete), "Both draft actions are rendered.")
	if is_instance_valid(first_ready) and is_instance_valid(incomplete):
		check(first_ready.global_position.y < incomplete.global_position.y, "Ready drafts are listed before incomplete drafts.")

	search("pang-uri")
	check(button_named("Pang-uri at Pang-abay") != null and button_named("Suriin") == null, "Search includes the shared section.")
	await press("Pang-uri at Pang-abay")
	check(workspace.route == "teacher_lesson" and button_named("Kopyahin sa bagong draft") != null and button_named("Tingnan ang ulat") != null, "Published lesson actions appear on its detail screen.")
	var archive_action := button_named("I-archive ang aralin")
	check(is_instance_valid(archive_action) and archive_action.disabled, "A server without archive support shows the archive action as unavailable.")
	await press("Silipin bilang mag-aaral")
	check(workspace.route == "preview" and workspace.lesson.id == shared.id and workspace.body.find_child("ReadingPassage", true, false) != null, "Preview uses the student reader layout for the published lesson.")
	check(button_named("Bumalik sa Detalye ng aralin") != null and button_named("Tapos ko nang basahin") == null, "Preview identifies its parent and hides the completion action.")
	await press("Bumalik sa Detalye ng aralin")
	await press("Kopyahin sa bagong draft")
	check(workspace.route == "editor" and workspace.editor.id != shared.id and button_named("Bumalik sa Detalye ng aralin") != null, "The copied draft identifies its published source.")
	await press("Bumalik sa Detalye ng aralin")
	await confirm_dialog()
	check(workspace.route == "teacher_lesson" and workspace.editor.id == shared.id, "Discarding the copy returns to the original published lesson.")
	await press("Bumalik")
	check(workspace.edit_fields.get("teacher_search").text == "pang-uri", "Back restores the class search.")
	search("walang ganitong pamagat")
	check(workspace.find_child("TeacherLessonNoResults", true, false).visible, "An unmatched query shows an empty search result.")

	search("mahabang")
	workspace.shell.scroll.scroll_vertical = 400
	await settle()
	var previous_scroll: int = workspace.shell.scroll.scroll_vertical
	await press("Suriin: " + ready.content.title)
	check(workspace.route == "publish" and button_named("Ibahagi sa Venus").disabled, "Ready draft opens class-specific review with confirmation required.")
	await press("Bumalik")
	check(workspace.shell.scroll.scroll_vertical == previous_scroll and workspace.edit_fields.get("teacher_search").text == "mahabang", "Returning directly from review restores the Aralin scroll and query.")
	await press("Ituloy ang draft: " + unfinished.content.title)
	var last_page := workspace.edit_fields.get("page_3") as Control
	check(workspace.route == "editor" and is_instance_valid(last_page) and workspace.shell.scroll.scroll_vertical > 0, "Incomplete draft opens at the first blank reading page.")
	if is_instance_valid(last_page):
		check(workspace.shell.scroll.get_global_rect().intersects(last_page.get_global_rect()), "The blank page is in view.")
		last_page.grab_focus()
		var keyboard = root.get_node("KeyboardLayout")
		keyboard._set_test_height(210)
		await settle()
		check(workspace.shell.compact_header.visible and workspace.shell.scroll.get_global_rect().intersects(last_page.get_global_rect()), "The keyboard keeps the missing field in view.")
		check(not workspace.shell.teacher_editor_footer.visible, "The fixed actions make room for the keyboard.")
		keyboard._set_test_height(-1)
		last_page.release_focus()
		last_page.text = "Bagong tekstong hindi pa na-save."
		last_page.text_changed.emit()
	await settle()
	await check_form_scrolling()
	var original_editor_scroll: int = workspace.shell.scroll.scroll_vertical
	check(workspace.shell.teacher_editor_footer.visible and not workspace.shell.scroll.is_ancestor_of(workspace.shell.teacher_editor_footer), "The draft footer stays outside the scrolling form.")
	await press("Silipin bilang mag-aaral")
	check(not is_instance_valid(workspace.shell.teacher_editor_footer), "Preview has no editor footer.")
	check(workspace.route == "preview" and workspace.lesson.content.pages[3].text == "Bagong tekstong hindi pa na-save.", "Preview includes unsaved text.")
	await press("Bumalik sa Draft")
	check(workspace.route == "editor" and workspace.dirty and workspace.edit_fields.page_3.text == "Bagong tekstong hindi pa na-save.", "Back from preview preserves the unsaved reading page.")
	check(workspace.shell.scroll.scroll_vertical == original_editor_scroll, "Back from preview restores the editor position.")
	var optional_games := button_named("Mga laro · opsyonal")
	check(is_instance_valid(optional_games), "Optional games have a disclosure.")
	if is_instance_valid(optional_games):
		optional_games.button_pressed = true
	await settle()
	var game_type: String = workspace.activity_ui.NAMES.flashcard
	await press(game_type)
	check(workspace.route == "activity_editor", "An optional activity opens inside the lesson draft.")
	await press("Bumalik sa Draft")
	await confirm_dialog()
	check(workspace.route == "editor" and workspace.editor.id == unfinished.id and workspace.editor.content.get("activities", []).size() == 1, "Keeping an attached game returns to the same lesson draft.")
	await press("Bumalik sa Mga aralin")
	await confirm_dialog()

	await press("Suriin: " + ready.content.title)
	var approval := workspace.edit_fields.get("publication_approval") as CheckBox
	approval.button_pressed = true
	await press("Ibahagi sa Venus")
	check(workspace.last_publish.class_id == VENUS.id and workspace.last_publish.lesson_id == ready.id, "Publishing sends the selected class and draft.")
	if workspace.lose_publish_response:
		check(not workspace.pending.is_empty(), "The unconfirmed operation stays available for confirmation.")
		await workspace.check_pending()
		await settle()
	check(workspace.route == "publication_done", "A confirmed publication opens the receipt.")
	root.get_node("Notifications").reset()
	await press("Bumalik sa mga aralin")
	check(button_named(ready.content.title) != null, "The confirmed publication appears in the class list.")
	await press(ready.content.title)
	await press("Tingnan ang ulat")
	check(workspace.route == "reports" and workspace.last_report.lesson_id == ready.id and workspace.last_report.class_id == VENUS.id, "The report uses the published lesson and its class.")
	workspace.navigate(2)
	await settle()
	await press("Mga laro")
	check(workspace.find_child("TeacherGameShared", true, false).visible, "Published games appear under the shared section.")
	await press(game.content.title)
	check(workspace.route == "activity_ready" and workspace.activity_ui.preview, "Published standalone games open a student preview.")
	await press("Bumalik sa Mga laro")
	check(workspace.route == "games", "Back from a standalone game preview returns to the games list.")
	await press("Gumawa ng laro")
	check(workspace.route == "game_create" and button_named("Bumalik sa Mga laro") != null, "Game type selection is its own Aralin subpage.")
	await press(str(workspace.activity_ui.NAMES.multiple_choice))
	var prompt := workspace.edit_fields.get("activity_prompt") as TextEdit
	check(is_instance_valid(prompt) and workspace.shell.scroll.get_global_rect().intersects(prompt.get_global_rect()), "The multiple-choice prompt is visible on entry.")
	if is_instance_valid(prompt):
		prompt.text = "Alin ang salitang kilos?"
	workspace.edit_fields.activity_choice_0.text = "Tumakbo"
	workspace.edit_fields.activity_solution.selected = 0
	await press("Magdagdag ng gawain")
	workspace.edit_fields.activity_solution.selected = 0
	await press("Nakaraang gawain")
	check(workspace.edit_fields.activity_prompt.text == "Alin ang salitang kilos?" and workspace.edit_fields.activity_choice_0.text == "Tumakbo", "Item navigation preserves the unsaved prompt and choice.")
	await press("Isama sa draft ng laro")
	check(workspace.route == "editor" and button_named("Bumalik sa Mga laro") != null, "The standalone game draft identifies the games list as its parent.")
	var game_draft_id: String = workspace.editor.id
	await press("Silipin bilang mag-aaral")
	check(workspace.route == "activity_ready" and workspace.activity_ui.preview, "The standalone draft opens its student preview from the footer.")
	await press("Bumalik sa Draft")
	check(workspace.route == "editor" and workspace.dirty and workspace.editor.id == game_draft_id, "Game preview returns to the same unsaved draft.")
	await press("Bumalik sa Mga laro")
	await confirm_dialog()
	check(workspace.route == "games", "Back from the standalone draft returns to games.")
	await press("Bumalik sa Mga aralin")

	workspace.delayed_venus = true
	workspace._teacher_revalidate_view()
	await settle()
	check(workspace.venus_reads_waiting > 0, "A Venus read is still running during the class switch.")
	await press("Venus")
	await press(EARTH.name)
	workspace.delayed_venus = false
	workspace.release_venus.emit()
	await settle()
	check(workspace.route == "lessons" and workspace.selected_class.id == EARTH.id and button_named("Suriin") == null and button_named("Gumawa ng aralin") != null, "Switching classes stays in Aralin and a late reply cannot replace the empty class.")
	check(workspace.shell.scroll.get_global_rect().encloses(button_named("Gumawa ng aralin").get_global_rect()), "Creating the first lesson fits above the fold even with a long class name.")
	await press("Mga laro")
	check(workspace.route == "games" and workspace.selected_class.id == EARTH.id, "The games shortcut keeps the current class.")
	await press("Bumalik")
	await press("Gumawa ng aralin")
	check(workspace.route == "editor" and workspace.selected_class.id == EARTH.id and workspace.editor.version == 0, "Create starts a new draft for the selected class.")
	check(workspace.shell.scroll.get_global_rect().encloses(workspace.edit_fields.title.get_global_rect()), "The title fits before scrolling even with a long class name.")

	var original := shared.duplicate(true)
	original.content.activities = game.content.activities.duplicate(true)
	workspace.snapshots[EARTH.id].drafts.append(original)
	workspace.editor = original.duplicate(true)
	workspace.teacher_ui.open_route("teacher_lesson")
	await settle()
	await press("I-edit ang aralin")
	workspace.edit_fields.title.text = "Inayos na aralin"
	workspace.editor.content.activities[0].items[0].meaning = "nagagalak"
	await press("I-save ang draft")
	var notices := root.get_node("Notifications")
	check(notices.active.get("title") == "I-save bilang bagong draft?", "A denied revision offers to save the edits as a new draft.")
	notices._close(false)
	await settle()
	check(workspace.editor.id == original.id and workspace.edit_fields.title.text == "Inayos na aralin", "Cancelling the copy keeps the edits in the revision editor.")
	await press("Suriin")
	await confirm_dialog()
	var saved: Dictionary = workspace.snapshots[EARTH.id].drafts.back()
	check(workspace.route == "publish" and saved.id != original.id and not saved.published, "Approving a copy saves a new private draft and opens its review.")
	check(saved.content.title == "Inayos na aralin" and saved.content.activities[0].items[0].meaning == "nagagalak", "The copy includes lesson edits and linked game edits.")
	check(workspace.snapshots[EARTH.id].drafts.front() == original, "Saving the copy leaves the published lesson and game intact.")

	workspace.free()
	if failures == 0:
		print("Teacher Aralin flow checks passed")
	quit(int(failures > 0))

