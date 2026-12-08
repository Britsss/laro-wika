extends SceneTree
## Checks the redesigned Ako route with fictional account data and awards.

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	root.content_scale_size = Vector2i(720, 1280)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.size = Vector2i(390, 844)
	var backend := root.get_node("Backend")
	backend.profile = {"display_name":"Old alias", "first_name":"Maya", "last_name":"Santos", "username":"fictional.student", "avatar_id":"mariella"}
	backend.classroom = {"id":"example", "name":"Venus", "code":"BUKAS6"}
	var workspace = load("res://tests/student_reading_fixture.gd").new()
	root.add_child(workspace)
	workspace.selected_class = backend.classroom.duplicate()
	workspace.loading = false
	workspace.route = "profile"
	workspace.tab = 4
	var catalog: Array = []
	var awards: Array = []
	var medal = load("res://scripts/AchievementMedal.gd")
	var ids: Array = medal.ARTWORK_IDS + medal.GAME_ARTWORK_IDS
	for index in range(ids.size()):
		var id: String = ids[index]
		catalog.append({"id":id, "name":"Badge " + id, "description":"Fictional award", "category":id.get_slice("_", 0), "threshold":int(id.get_slice("_", 1))})
		awards.append({"achievement_id":id, "awarded_at":"2026-12-03T02:%02d:00Z" % index})
	workspace.data = {"achievements":awards, "achievement_catalog":catalog}
	workspace.render()
	for frame in range(5):
		await process_frame
	var badge := workspace.find_child("AkoLatestBadge", true, false) as Button
	check(badge != null, "Ako displays the latest badge.")
	if badge:
		check(badge.accessibility_name.begins_with("Badge sentence_1"), "The newest earned badge is named.")
		var texture := badge.icon as AtlasTexture
		check(texture != null and texture.atlas.resource_path == medal.GAME_ATLAS_PATH and texture.region.position == Vector2(1024, 512), "The latest badge uses the matching atlas cell.")
	var detail := workspace.find_child("AkoAccountDetails", true, false) as Control
	check(not detail.visible, "Account details start collapsed.")
	workspace.find_child("AkoAccountDetailsToggle", true, false).set_pressed(true)
	check(detail.visible, "Account details can be opened.")
	workspace.find_child("AkoAccountDetailsToggle", true, false).set_pressed(false)
	var audio := workspace.find_child("AkoAudioToggle", true, false) as Button
	var game_audio := root.get_node("GameAudio")
	var original_mute: bool = game_audio.muted
	game_audio.set_preference("muted", true, false)
	check(audio.text.ends_with("Naka-mute"), "Ako shows the actual mute preference.")
	game_audio.set_preference("muted", original_mute, false)
	var original_awards := awards.duplicate()
	if "--capture-profile" in OS.get_cmdline_user_args():
		var captures := OS.get_environment("LW_AKO_CAPTURE_DIR")
		if captures.is_empty():
			captures = "user://"
		workspace.data.achievements = [{"achievement_id":"reading_1", "awarded_at":"2026-12-03T02:00:00Z"}]
		catalog[0].name = "Unang Pagbasa"
		for dimensions in [Vector2i(390, 844), Vector2i(320, 500)]:
			DisplayServer.window_set_size(dimensions)
			workspace.large_text = dimensions.x == 320
			workspace.render()
			await _settle()
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(captures.path_join("%dx%d-ako.png" % [dimensions.x, dimensions.y])) == OK, "Ako capture saved.")
			var large := workspace.find_child("LargerLearningText", true, false) as Control
			var motion := workspace.find_child("ReducedMotion", true, false) as Control
			var pane: Rect2 = workspace.shell.scroll.get_global_rect()
			check(pane.encloses(large.get_global_rect()) and pane.encloses(motion.get_global_rect()), "Both learning switches fit without scrolling at %s." % dimensions)
		workspace.data.achievements = original_awards
		workspace.render()
	await _account_flows(workspace, backend)
	workspace.data.achievements = []
	workspace.render()
	check(workspace.find_child("AkoLatestBadge", true, false) == null, "No badges appear for an empty account.")
	_offline_sign_out(workspace, backend)
	if "--check-device-settings" in OS.get_cmdline_user_args():
		await _device_settings(workspace)
	workspace.queue_free()
	await _settle()
	if failures == 0:
		print("Student profile badge checks passed")
	quit(int(failures > 0))

func _settle() -> void:
	for frame in range(6):
		await process_frame

func _account_flows(workspace, backend) -> void:
	workspace.find_child("AkoEditProfile", true, false).pressed.emit()
	check(workspace.student_ui.profile_editor_open(), "Profile editing opens within Ako.")
	workspace.find_child("AkoEditName", true, false).pressed.emit()
	var field := workspace.edit_fields.nickname as LineEdit
	check(field.text.is_empty() and backend.student_greeting_name() == "Maya Santos", "Legacy display names do not replace the roster name.")
	field.text = "  Mia  "
	field.text_changed.emit(field.text)
	workspace.fail_nickname_save = true
	workspace.find_child("AkoSaveName", true, false).pressed.emit()
	check(backend.student_greeting_name() == "Maya Santos", "An unconfirmed save preserves the greeting.")
	workspace.fail_nickname_save = false
	root.get_node("Notifications").reset()
	await workspace.native_accounts.retry_operation()
	check(backend.student_greeting_name() == "Mia" and workspace.find_child("AkoDisplayName", true, false).text == "Maya Santos", "The saved nickname personalizes the greeting and preserves the enrolled name.")
	root.get_node("Notifications").reset()
	workspace.route = "home"
	workspace.tab = 0
	workspace.render()
	var welcome = workspace.find_child("HomeWelcome", true, false)
	check(welcome != null and welcome.find_children("*", "Label", true, false).any(func(label): return label.text == "Kumusta, Mia!" and label.is_visible_in_tree()), "Home visibly greets the learner by nickname.")
	workspace.route = "profile"
	workspace.tab = 4
	workspace.render()
	workspace.find_child("AkoEditName", true, false).pressed.emit()
	workspace.edit_fields.nickname.text = ""
	workspace.find_child("AkoSaveName", true, false).pressed.emit()
	check(backend.student_greeting_name() == "Maya Santos" and backend.profile.display_name == "Old alias", "Clearing a nickname restores the enrolled name without modifying legacy data.")
	root.get_node("Notifications").reset()
	workspace.find_child("AkoChangeAvatar", true, false).pressed.emit()
	for id in ["christian", "irah", "jeremia", "lein", "mariella", "addie"]:
		var choice := workspace.find_child("Avatar_" + id, true, false) as Button
		check(choice != null and choice.icon != null, "The picker shows the shipped avatar for " + id)
	var choice := workspace.find_child("Avatar_addie", true, false) as Button
	choice.button_pressed = true
	choice.button_group.pressed.emit(choice)
	workspace.fail_avatar_save = true
	workspace.find_child("AkoSaveAvatar", true, false).pressed.emit()
	check(workspace.student_ui.editing_avatar() and backend.profile.avatar_id == "mariella", "An interrupted save keeps the pending choice and the confirmed portrait.")
	var operation_id: String = workspace.native_accounts.operation.get("operation_id", "")
	workspace.fail_avatar_save = false
	await workspace.native_accounts.retry_operation()
	check(backend.profile.avatar_id == "addie" and not operation_id.is_empty() and workspace.avatar_requests[1].operation_id == operation_id, "Avatar retry confirms the same request.")
	root.get_node("Notifications").reset()
	workspace.find_child("AkoCloseProfileEditor", true, false).pressed.emit()
	workspace.find_child("AccountPassword", true, false).pressed.emit()
	check(workspace.route == "account_password", "The password row opens the existing password form.")
	workspace.back()
	await _settle()
	var password := workspace.find_child("AccountPassword", true, false) as Control
	check(workspace.route == "profile" and is_instance_valid(password), "Password back returns to Ako.")
	if DisplayServer.get_name() != "headless" and password:
		var pane: Rect2 = workspace.shell.scroll.get_global_rect()
		var row := password.get_global_rect()
		check(pane.grow(1).encloses(row), "The password row is visible after returning. Pane %s, row %s." % [pane, row])
	workspace.find_child("AkoLatestBadge", true, false).pressed.emit()
	await _settle()
	var rewards := workspace.find_child("ProgressAchievementsToggle", true, false) as Button
	check(workspace.route == "progress" and rewards != null and rewards.button_pressed, "The badge opens the expanded Progreso achievements section.")
	workspace.route = "profile"
	workspace.render()

func _offline_sign_out(workspace, backend) -> void:
	var store = load("res://scripts/OfflineLearning.gd").new()
	store.state = {"queue":[{"id":"unsynced"}], "conflicts":[]}
	store.offline = true
	backend.offline_store = store
	workspace.render()
	check(workspace.find_child("AkoSync", true, false) != null, "Pending offline work can be found in Ako.")
	workspace.find_child("AkoSignOut", true, false).pressed.emit()
	var notifications := root.get_node("Notifications")
	check(notifications.active.get("title") == "May hindi pa na-sync na gawain" and notifications.active.get("cancel_text") == "Manatiling naka-sign in", "Signing out with queued work warns before discarding it.")
	notifications.back()
	check(store.pending_count() == 1, "Staying signed in preserves the queued work.")
	notifications.reset()
	backend.offline_store = null

func _device_settings(workspace) -> void:
	var isolated := OS.get_environment("LW_AKO_SETTINGS_DIR").replace("\\", "/").trim_suffix("/")
	var data_dir := OS.get_user_data_dir().replace("\\", "/")
	if isolated.is_empty() or not data_dir.begins_with(isolated + "/"):
		check(false, "Preference writes require an isolated Godot data directory. Found " + data_dir)
		return
	var size_switch := workspace.find_child("LargerLearningText", true, false) as CheckButton
	size_switch.set_pressed(false)
	size_switch.set_pressed(true)
	var config := ConfigFile.new()
	check(workspace.large_text and config.load("user://student-text.cfg") == OK and config.get_value("display", "large_text", false), "The learning switch applies immediately and writes the device preference.")
	var reopened = load("res://tests/student_reading_fixture.gd").new()
	root.add_child(reopened)
	await reopened.open(false, 4)
	var restored := reopened.find_child("LargerLearningText", true, false) as CheckButton
	check(restored != null and restored.button_pressed and reopened.large_text, "A new student workspace loads the larger text preference.")
	reopened.queue_free()
