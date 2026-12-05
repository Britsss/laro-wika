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
	root.size = Vector2i(480, 854)
	var workspace = load("res://scripts/LearningWorkspace.gd").new()
	var medal = load("res://scripts/AchievementMedal.gd")
	root.add_child(workspace)
	workspace.loading = false
	workspace.selected_class = {"id":"fictional", "name":"Venus"}
	workspace.route = "progress"
	workspace.tab = 3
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
	definitions[0].name = "Unang Pagbasa"
	definitions[0].description = "Tapusin ang 1 araling babasahin."
	definitions[-1].name = "Basahin at Magsanay sa Iba’t Ibang Aralin"
	definitions[-1].description = "Tapusin ang pagbabasa at pagsasanay sa walong aralin."
	workspace.student_ui.expanded["ProgressAchievements"] = true
	workspace.render()
	for frame in range(6):
		await process_frame
	var cards: VBoxContainer = workspace.find_child("AchievementCollection", true, false)
	var all_filter: Button = workspace.find_child("AchievementsAll", true, false)
	var earned_filter: Button = workspace.find_child("AchievementsEarned", true, false)
	check(is_equal_approx(all_filter.size.x, earned_filter.size.x) and is_equal_approx(all_filter.position.y, earned_filter.position.y), "Phone filters share the row equally.")
	for filter in [all_filter, earned_filter]:
		var font: Font = filter.get_theme_font("font")
		var caption: float = font.get_string_size(filter.text, HORIZONTAL_ALIGNMENT_LEFT, -1, filter.get_theme_font_size("font_size")).x
		check(filter.size.x >= caption + filter.get_theme_stylebox("normal").get_minimum_size().x and filter.size.y >= 48, "Phone filter fits its label and touch target.")
	var rules: Button = workspace.find_child("ProgressRewardRulesToggle", true, false)
	var explanation: Control = workspace.find_child("ProgressRewardRules", true, false)
	check(all_filter.button_pressed and not earned_filter.button_pressed and not explanation.visible, "All is selected and reward rules start collapsed.")
	rules.set_pressed(true)
	check(explanation.visible, "Reward rules can be expanded.")
	rules.set_pressed(false)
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
		await _scroll_to_control(workspace, workspace.find_child("ProgressAchievementsToggle", true, false))
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://achievement-collection.png") == OK, "Collection preview saved.")
	root.size = Vector2i(320, 500)
	workspace.large_text = true
	workspace.render()
	for frame in range(6):
		await process_frame
	cards = workspace.find_child("AchievementCollection", true, false)
	all_filter = workspace.find_child("AchievementsAll", true, false)
	earned_filter = workspace.find_child("AchievementsEarned", true, false)
	check(is_equal_approx(all_filter.size.x, earned_filter.size.x) and earned_filter.position.y >= all_filter.get_rect().end.y, "Large-text filters stack at full width.")
	var last_badge := cards.find_child("Badge_lesson_pair_8", false, false) as Control
	var scroll: ScrollContainer = workspace.shell.scroll
	check(last_badge.get_global_rect().end.x <= scroll.get_global_rect().end.x, "Long Filipino badge copy fits at the narrow width.")
	if "--capture-collection" in OS.get_cmdline_user_args():
		await _scroll_to_control(workspace, all_filter)
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://achievement-collection-large.png") == OK, "Large-text collection preview saved.")
	scroll.ensure_control_visible(last_badge)
	for frame in range(4):
		await process_frame
	var pane := scroll.get_global_rect()
	var badge_rect := last_badge.get_global_rect()
	check(pane.grow(1).encloses(badge_rect), "The final badge scrolls fully into view above navigation (%s within %s)." % [badge_rect, pane])
	workspace.data.achievements = []
	earned_filter.pressed.emit()
	check(cards.get_child_count() == 1 and cards.get_child(0).text == "Wala ka pang nakamit na badge.", "Earned has an empty state.")
	workspace.queue_free()
	for frame in range(3):
		await process_frame
	if failures == 0:
		print("Achievement collection checks passed")
	quit(int(failures > 0))

func _scroll_to_control(workspace, target: Control) -> void:
	var scroll: ScrollContainer = workspace.shell.scroll
	var local_position := scroll.get_global_transform().affine_inverse() * target.global_position
	scroll.scroll_vertical += roundi(local_position.y) - 12
	for frame in range(4):
		await process_frame
