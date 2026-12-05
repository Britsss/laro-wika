extends SceneTree
## Checks filters and artwork on the full catalog using a compact student viewport.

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
	root.size = Vector2i(320, 580)
	var workspace = load("res://scripts/LearningWorkspace.gd").new()
	var medal = load("res://scripts/AchievementMedal.gd")
	root.add_child(workspace)
	workspace.loading = false
	workspace.selected_class = {"id":"fictional", "name":"Venus"}
	workspace.route = "progress"
	workspace.tab = 3
	workspace.render()
	var definitions: Array = []
	for id in medal.ARTWORK_IDS + medal.GAME_ARTWORK_IDS:
		var parts := String(id).rsplit("_", true, 1)
		definitions.append({"id":id, "category":parts[0], "name":"Badge " + id, "threshold":int(parts[1]), "description":"Tapusin ang gawain."})
	for family in medal.EXTENDED_TIERS:
		for threshold in medal.EXTENDED_TIERS[family]:
			var id := "%s_%d" % [family, threshold]
			definitions.append({"id":id, "category":family, "name":"Badge " + id, "threshold":threshold, "description":"Tapusin ang gawain."})
	var awards := [
		{"achievement_id":"reading_1", "awarded_at":"2026-12-03T01:00:00Z"},
		{"achievement_id":"spoken_1", "awarded_at":"2026-12-03T02:00:00Z"},
	]
	workspace.data = {"achievement_catalog":definitions, "achievements":awards, "achievement_counts":{"reading":2, "spoken":1}}
	workspace.show_achievements()
	for frame in range(6):
		await process_frame
	var cards: VBoxContainer = workspace.find_child("AchievementCollection", true, false)
	var all_filter: Button = workspace.find_child("AchievementsAll", true, false)
	var earned_filter: Button = workspace.find_child("AchievementsEarned", true, false)
	check(cards.find_children("Badge_*", "PanelContainer", false, false).size() == 36, "All 36 badges are visible by default.")
	check(workspace.shell.scroll.get_h_scroll_bar().max_value <= workspace.shell.scroll.size.x + 1, "The collection fits without horizontal scrolling.")
	for definition in definitions:
		var panel := cards.find_child("Badge_" + definition.id, false, false)
		var icon: Control = panel.find_child("Medal", true, false)
		check(icon.artwork is AtlasTexture, "Artwork exists for every milestone.")
	check(medal.milestone_number("lesson_pair_8") == 8 and medal.milestone_number("reading_1") == 0, "New tiers show their threshold.")
	earned_filter.pressed.emit()
	check(cards.find_children("Badge_*", "PanelContainer", false, false).size() == 2, "Earned shows the two earned badges.")
	all_filter.pressed.emit()
	check(cards.find_children("Badge_*", "PanelContainer", false, false).size() == 36, "All restores every badge.")
	if "--capture-collection" in OS.get_cmdline_user_args():
		workspace.shell.scroll.ensure_control_visible(cards.find_child("Badge_spoken_3", false, false))
		for frame in range(4):
			await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://achievement-collection.png") == OK, "Collection preview saved.")
	workspace.data.achievements = []
	earned_filter.pressed.emit()
	check(cards.get_child_count() == 1 and cards.get_child(0).text == "Wala ka pang nakamit na badge.", "Earned has an empty state.")
	workspace.queue_free()
	for frame in range(3):
		await process_frame
	if failures == 0:
		print("Achievement collection checks passed")
	quit(int(failures > 0))
