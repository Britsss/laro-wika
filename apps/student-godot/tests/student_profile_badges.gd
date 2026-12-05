extends SceneTree
## Checks the real Ako route with fictional awards.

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
	backend.profile = {"display_name":"Maya", "username":"fictional.student"}
	backend.classroom = {"id":"example", "name":"Baitang 6 · Sampaguita"}
	var workspace = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(workspace)
	workspace.loading = false
	workspace.route = "profile"
	workspace.tab = 4
	var catalog: Array = []
	var awards: Array = []
	var medal = load("res://scripts/AchievementMedal.gd")
	var ids: Array = medal.ARTWORK_IDS + medal.GAME_ARTWORK_IDS
	for index in range(ids.size()):
		var id: String = ids[index]
		catalog.append({"id":id, "name":"Badge " + id})
		awards.append({"achievement_id":id, "awarded_at":"2026-12-03T02:%02d:00Z" % index})
	workspace.data = {"achievements":awards, "achievement_catalog":catalog}
	workspace.render()
	for frame in range(5):
		await process_frame
	var grid: HFlowContainer = workspace.find_child("ProfileBadges", true, false)
	check(grid != null, "Ako displays the award grid.")
	if grid != null:
		check(grid.get_child_count() == ids.size(), "All earned badges are displayed.")
		check(grid.get_child(0).name == &"Badge_sentence_1", "Newest award appears first.")
		for icon in grid.get_children():
			var texture: Texture2D = icon.artwork
			check(texture != null and icon.earned and not icon.accessibility_name.is_empty(), "Every icon has artwork and an accessible name.")
			var id := String(icon.achievement_id)
			var milestone: bool = id in medal.ARTWORK_IDS
			var atlas_path: String = medal.MILESTONE_ATLAS_PATH if milestone else medal.GAME_ATLAS_PATH
			var index: int = medal.ARTWORK_IDS.find(id) if milestone else medal.GAME_ARTWORK_IDS.find(id)
			var expected_origin := Vector2(index % 3 * 512, floori(index / 3.0) * 512)
			check(texture is AtlasTexture and texture.atlas != null and texture.atlas.resource_path == atlas_path
				and texture.region == Rect2(expected_origin, Vector2(512, 512)), "Each badge uses the matching atlas cell.")
		check(grid.get_line_count() >= 2, "Icons wrap on a narrow phone layout.")
		check(grid.find_children("*", "Label", true, false).is_empty(), "The profile shows only icons.")
	if "--capture-profile" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://badge-profile.png") == OK, "Profile capture saved.")
	workspace.data.achievements = []
	workspace.render()
	check(workspace.find_child("ProfileBadges", true, false) == null, "No badges appear for an empty account.")
	workspace.queue_free()
	await process_frame
	if failures == 0:
		print("Student profile badge checks passed")
	quit(int(failures > 0))
