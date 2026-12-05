extends SceneTree
## Exercises native revisions against the loopback learning service.
const LESSON := "55555555-5555-4555-8555-555555555555"

class MemoryVault extends RefCounted:
	var snapshot := ""
	func loadLearning(_partition: String) -> String:
		return snapshot
	func saveLearning(_partition: String, value: String) -> bool:
		snapshot = value
		return true

var workspace
var backend
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func require(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		push_error(message)
		quit(1)
	return condition

func click(caption: String) -> bool:
	for target in workspace.target_buttons:
		if is_instance_valid(target) and target is Button and target.text == caption and not target.disabled:
			target.pressed.emit()
			await process_frame
			while workspace.busy:
				await process_frame
			await process_frame
			return true
	return require(false, "Missing enabled button: " + caption)

func edit_title(value: String) -> void:
	var title := workspace.edit_fields.title as LineEdit
	title.text = value
	title.text_changed.emit(value)

func published_row() -> Dictionary:
	var result: Dictionary = await backend.learning({"action":"workspace","class_id":workspace.selected_class.id})
	for row in result.get("drafts", []):
		if row.id == LESSON:
			return row
	return {}

func run() -> void:
	backend = root.get_node("Backend")
	if not require(backend.fixture_mode, "Use the loopback fixture."):
		return
	var port := OS.get_environment("LW_FIXTURE_PORT").to_int()
	if port > 0:
		backend.base_url = "http://127.0.0.1:%d" % port
	var result: Dictionary = await backend.login_student("sample.learner", "FictionalStudent!2026")
	if not require(not result.has("error"), "Student fixture login."):
		return
	result = await backend.change_password("FictionalStudent!2026", "RevisedOffline!2026")
	if not require(not result.has("error"), "Complete password setup."):
		return
	result = await backend.account({"action":"join_class","code":"BUKAS6"})
	if not require(not result.has("error"), "Join the fixture class."):
		return
	await backend.load_profile()
	var store = load("res://scripts/OfflineLearning.gd").new()
	store.open(MemoryVault.new(), backend.base_url, backend.user_id)
	store.enroll(backend.profile, backend.classroom)
	var snapshot: Dictionary = await store.refresh(backend.learning)
	if not require(snapshot.lessons[0].id == LESSON and int(snapshot.lessons[0].lesson_revision) == 1, "Download the original lesson."):
		return
	store.offline = true

	result = await backend.login_teacher("teacher@example.test", "FictionalTeacher!2026")
	if not require(not result.has("error"), "Teacher fixture login."):
		return
	workspace = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(workspace)
	await workspace.open(true)
	var original := await published_row()
	if not require(not original.is_empty(), "Read the published record."):
		return
	workspace.editor = original
	workspace.teacher_ui.open_route("teacher_lesson")
	if not await click("I-edit ang aralin"):
		return
	edit_title("Pribadong pagbabago")
	await workspace.save_draft()
	if not require((await published_row()).content.title == original.content.title, "Saving keeps the published title."):
		return
	await workspace.navigate(-1)
	if not require(workspace.route == "teacher_lesson", "Return to the published details."):
		return
	if not await click("Ituloy ang pag-edit"):
		return
	if not require(workspace.edit_fields.title.text == "Pribadong pagbabago", "Resume the saved private revision."):
		return
	await workspace.navigate(-1)
	await click("Itapon ang draft ng mga pagbabago")
	var notices := root.get_node("Notifications")
	if not require(notices.active.get("kind") == "confirmation", "Discard asks for confirmation."):
		return
	notices._close(true)
	await process_frame
	while workspace.busy:
		await process_frame
	if not require((await published_row()).get("revision_content") == null, "Discard clears the revision."):
		return
	if not await click("I-edit ang aralin"):
		return
	edit_title("Nailathalang pagbabago")
	var preview := "Silipin" if workspace.has_method("preview_draft") else "Silipin bilang mag-aaral"
	if not await click(preview):
		return
	if not require(workspace.route == "preview" and workspace.lesson.content.title == "Nailathalang pagbabago", "Private revision previews in the reader."):
		return
	await workspace.navigate(-1)
	await workspace.save_draft(true)
	if not require(workspace.route == "publish", "Review the revision."):
		return
	var approval := workspace.find_child("PublicationApproval", true, false) as CheckBox
	approval.button_pressed = true
	if not await click("Ilathala ang mga pagbabago"):
		return
	var updated := await published_row()
	if not require(updated.id == LESSON and updated.published and updated.content.title == "Nailathalang pagbabago", "Publish under the original lesson ID."):
		return

	# Start offline after publication using the previously downloaded material, then reconnect.
	var queued: Dictionary = store.queue_write({"action":"reading", "lesson_id":LESSON, "lesson_revision":1,
		"operation_id":workspace._uuid(), "page":1, "complete":true})
	if not require(queued.get("pending_sync", false), "Save original-revision work offline."):
		return
	result = await backend.login_student("sample.learner", "RevisedOffline!2026")
	if not require(not result.has("error"), "Reconnect the same student."):
		return
	snapshot = await store.refresh(backend.learning)
	if not require(store.pending_count() == 0 and snapshot.reading[0].complete and int(snapshot.reading[0].lesson_revision) == 1,
		"Sync the bookmark against the original revision."):
		return
	if not require(snapshot.lessons[0].content.title == original.content.title, "Keep showing the student's revision."):
		return
	await workspace.open(false)
	await workspace.open_lesson(snapshot.lessons[1], true)
	var reading: Dictionary = workspace.reading_for(snapshot.lessons[1].id)
	if not require(workspace.route == "reader" and int(reading.get("lesson_revision", 0)) == 1 and int(reading.page) == 0,
		"Opening the first page records the revision before students advance."):
		return

	var queued_lesson_id: String = snapshot.lessons[1].id
	store.offline = true
	queued = store.queue_write({"action":"reading", "lesson_id":queued_lesson_id, "lesson_revision":1,
		"operation_id":workspace._uuid(), "page":1, "complete":true})
	if not require(queued.get("pending_sync", false) and store.valid_download(store.state.downloads.get(queued_lesson_id, {})), "Queue work on the downloaded lesson."):
		return
	result = await backend.login_teacher("teacher@example.test", "FictionalTeacher!2026")
	if not require(not result.has("error"), "Reconnect the teacher to archive a lesson."):
		return
	await workspace.open(true)
	for item in workspace.data.drafts:
		if item.id == queued_lesson_id:
			workspace.editor = item.duplicate(true)
	workspace.teacher_ui.open_route("teacher_lesson")
	if not await click("I-archive ang aralin"):
		return
	if not require(notices.active.get("kind") == "confirmation", "Archiving asks for confirmation."):
		return
	notices._close(true)
	while workspace.busy:
		await process_frame
	if not require(workspace.editor.get("archived_at") != null, "The teacher sees the archived lesson state."):
		return
	await workspace.navigate(-1)
	var archived_section := workspace.find_child("TeacherLessonArchived", true, false) as Control
	if not require(is_instance_valid(archived_section) and archived_section.is_visible_in_tree(), "Find the archived lesson under Aralin."):
		return

	result = await backend.login_student("sample.learner", "RevisedOffline!2026")
	if not require(not result.has("error"), "Reconnect the student after archiving."):
		return
	snapshot = await store.refresh(backend.learning)
	if not require(not snapshot.lessons.any(func(item): return item.id == queued_lesson_id) and not store.state.downloads.has(queued_lesson_id),
		"Archived content disappears and is removed from downloads."):
		return
	if not require(store.pending_count() == 1 and store.waiting_count() == 0 and store.LESSON_ARCHIVED in store.state.conflicts,
		"The archived lesson's offline work is retained with a specific sync message."):
		return
	result = await backend.login_teacher("teacher@example.test", "FictionalTeacher!2026")
	if not require(not result.has("error"), "Reconnect the teacher to restore the lesson."):
		return
	await workspace.open(true)
	for item in workspace.data.drafts:
		if item.id == queued_lesson_id:
			workspace.editor = item.duplicate(true)
	workspace.teacher_ui.open_route("teacher_lesson")
	if not await click("Ibalik ang aralin"):
		return
	notices._close(true)
	while workspace.busy:
		await process_frame
	if not require(workspace.editor.id == queued_lesson_id and workspace.editor.get("archived_at") == null, "Restoring uses the original lesson ID."):
		return
	result = await backend.login_student("sample.learner", "RevisedOffline!2026")
	if not require(not result.has("error"), "Reconnect the student after restoration."):
		return
	snapshot = await store.refresh(backend.learning)
	if not require(store.pending_count() == 0 and store.valid_download(store.state.downloads.get(queued_lesson_id, {})) and store.LESSON_ARCHIVED not in store.state.conflicts,
		"Restoration redownloads the lesson and syncs the parked work on the next refresh."):
		return
	if not require(snapshot.reading.any(func(item): return item.lesson_id == queued_lesson_id and item.complete), "Restored work is confirmed by the server."):
		return
	print(JSON.stringify({"checks":checks, "failures":[]}))
	workspace.queue_free()
	await process_frame
	quit()
