extends SceneTree
## Standalone native layout and receipt presentation checks, fictional data only.
var ws: Control
var checks := 0
var failures: Array[String] = []
var output := ""
var sample: Dictionary

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for i in range(8):
		await process_frame

func text_in(node: Node, value: String) -> bool:
	var notices := root.get_node("Notifications")
	if node == ws and is_instance_valid(notices.current) and text_in(notices.current, value):
		return true
	if (node is Label or node is Button) and value in node.text:
		return true
	for child in node.get_children():
		if text_in(child, value):
			return true
	return false

func pixels(control: Control) -> Rect2:
	return root.get_stretch_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func capture(title: String) -> void:
	await settle()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(title+".png")) == OK, "capture " + title)

func reset() -> void:
	root.get_node("Notifications").reset()
	ws.teacher = false
	ws.loading = false
	ws.busy = false
	ws.route = "progress"
	ws.tab = 3
	ws.error_message = ""
	ws.pending = {}
	ws.selected_class = {"id":"class-demo","name":"Baitang 6 · Sampaguita"}
	ws.data = sample.duplicate(true)
	ws.clear_achievement_state()
	ws.render()

func run() -> void:
	output = ProjectSettings.globalize_path("res://../../output/achievements-native")
	DirAccess.make_dir_recursive_absolute(output)
	root.get_node("Motion").set_reduced(true, false)
	var backend := root.get_node("Backend")
	backend.base_url = ""
	backend.publishable_key = ""
	backend.fixture_mode = false
	backend.profile = {"first_name":"Maya"}
	ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	var catalog: Array = []
	var names := ["Unang Pagbasa","Masugid na Mambabasa","Tuloy-tuloy na Pagbasa","Unang Gawain","Masiglang Mag-aaral","Tuloy-tuloy na Pagsasanay"]
	for i in range(6):
		var category := "reading" if i < 3 else "activity"
		var threshold: int = [1,3,5][i%3]
		catalog.append({"id":"%s_%d" % [category,threshold],"name":names[i],"category":category,"threshold":threshold,"description":"Tapusin ang %d magkakaibang %s." % [threshold,"araling babasahin" if i<3 else "Pili-salita, anuman ang marka"]})
	var first := {"student_id":"fictional","achievement_id":"reading_1","awarded_at":"2026-10-28T01:00:00Z","backfilled":true}
	sample = {"lessons":[],"reading":[],"attempts":[],"achievement_catalog":catalog,"achievements":[first],"achievement_counts":{"reading":2,"activity":0}}
	for size in [Vector2i(320,854),Vector2i(390,844),Vector2i(480,854),Vector2i(720,1280),Vector2i(320,500),Vector2i(1200,800)]:
		DisplayServer.window_set_size(size)
		await settle()
		reset()
		await settle()
		var suffix := "%sx%s" % [size.x,size.y]
		check(text_in(ws,"Mga Nakamit"),"heading " + suffix)
		check(ws.shell.tabs.get_child_count()==5,"five navigation tabs " + suffix)
		check(text_in(ws,"Hindi pa nakamit · 2 sa 3"),"confirmed progress " + suffix)
		check(text_in(ws,"Kinikilala nito ang dati"),"historical explanation " + suffix)
		check(text_in(ws,"2026-10-28 (UTC)"),"award date " + suffix)
		for definition in catalog:
			check(ws.find_child("Badge_"+definition.id,true,false)!=null,"badge " + definition.id + suffix)
		check(ws.shell.scroll.get_h_scroll_bar().max_value <= ws.shell.scroll.size.x+1,"no horizontal overflow " + suffix)
		for target in get_nodes_in_group("workspace_targets"):
			if ws.is_ancestor_of(target):
				check(pixels(target).size.y>=43.99,"touch target " + suffix)
		await capture("progress-"+suffix)
		if size in [Vector2i(390, 844), Vector2i(720, 1280)]:
			var first_badge: Control = ws.find_child("Badge_reading_1", true, false)
			ws.shell.scroll.scroll_vertical = roundi(first_badge.position.y) - 115
			await capture("progress-badges-" + suffix)
		ws.shell.scroll.scroll_vertical = 100000
		await capture("progress-bottom-"+suffix)
		var final_badge: Control = ws.find_child("Badge_activity_5",true,false)
		check(pixels(final_badge).end.y <= pixels(ws.shell.scroll).end.y+1,"last badge reachable " + suffix)
	for state in ["earned", "locked"]:
		reset()
		ws.data["achievements"] = []
		if state == "earned":
			for definition in catalog:
				ws.data["achievements"].append({
					"achievement_id": definition.id,
					"awarded_at": first.awarded_at,
				})
		ws.render()
		await settle()
		for definition in catalog:
			var badge := ws.find_child("Badge_" + definition.id, true, false)
			var medal := badge.find_child("Medal", true, false) if badge else null
			var artwork: Texture2D = medal.get("artwork") if medal else null
			var index := catalog.find(definition)
			var expected_origin := Vector2(index % 3 * 512, floori(index / 3.0) * 512)
			check(artwork is AtlasTexture and artwork.atlas.resource_path == "res://assets/workspace/badges/milestone-medals.png"
				and artwork.region == Rect2(expected_origin, Vector2(512, 512))
				and medal.earned == (state == "earned"), "%s artwork for %s" % [state, definition.id])
	reset()
	var receipt := {"new_achievements":[first,{"student_id":"fictional","achievement_id":"activity_1","awarded_at":"2026-10-28T01:00:00Z","backfilled":false}]}
	ws.accept_achievements(receipt)
	ws.accept_achievements(receipt)
	check(ws.achievement_notices.size()==2,"multiple simultaneous awards and retry deduplication")
	ws.render()
	await settle()
	check(text_in(ws,"May bago kang nakamit!"),"modal celebration")
	await settle()
	ws.shell.scroll.scroll_vertical = 100000
	await capture("multiple-awards")
	var notice: Control = root.get_node("Notifications").current
	check(notice!=null,"achievement modal exists")
	var dismiss: Button = notice.find_children("*","Button",true,false)[0]
	dismiss.pressed.emit()
	await settle()
	check(ws.achievement_notices.is_empty(),"dismiss clears notice")
	ws.accept_achievements(receipt)
	check(ws.achievement_notices.is_empty(),"recovered receipt does not replay dismissed notice")
	# Exercise the controller's actual unknown-outcome path, not just its consumer.
	var recovery: Control = load("res://tests/AchievementRecoveryWorkspace.gd").new()
	root.add_child(recovery)
	recovery.loading = false
	recovery.selected_class = ws.selected_class
	recovery.data = sample.duplicate(true)
	var completed := {"reading":{"lesson_id":"fictional","page":0,"complete":true},"new_achievements":receipt.new_achievements}
	recovery.replies = [{"error":{"code":"network"}}]
	await recovery.write({"action":"reading","lesson_id":"fictional","page":0,"complete":true})
	check(recovery.achievement_notices.is_empty(),"unknown outcome never celebrates")
	var original: Dictionary = recovery.pending.duplicate(true)
	recovery.replies = [{"confirmed":true,"result":completed}]
	await recovery.check_pending()
	check(recovery.pending.is_empty() and recovery.achievement_notices.size()==2,"confirmed status recovers both awards")
	check(recovery.requests.back().operation_id == original.operation_id,"status uses original operation ID")
	recovery.clear_achievement_state()
	recovery.pending = original
	recovery.replies = [{"confirmed":false},completed]
	await recovery.check_pending()
	check(recovery.requests.back()==original,"absent receipt retries exact immutable request")
	check(recovery.achievement_notices.size()==2,"successful same-request retry presents awards")
	recovery.queue_free()
	ws.clear_achievement_state()
	check(ws.achievement_seen.is_empty(),"account change clears seen awards")
	# Loading and failed requests never present a fabricated locked/empty collection.
	ws.loading = true
	ws.render()
	check(ws.find_child("AchievementHeading",true,false)==null,"loading hides collection")
	ws.loading = false
	ws.data = {}
	ws.error_message = "Hindi makakonekta."
	ws.render()
	check(ws.find_child("AchievementHeading",true,false)==null,"error hides stale collection")
	reset()
	ws.pending = {"action":"reading","operation_id":"fictional"}
	ws.render()
	await settle()
	check(text_in(ws,"Hindi pa kumpirmado"),"pending save modal keeps priority")
	check(ws.find_child("AchievementHeading",true,false)==null,"pending save cannot show speculative badges")
	reset()
	ws.teacher = true
	ws.route = "report_detail"
	ws.report = {"lesson":{"id":"fictional-lesson","content":{"title":"Kathang aralin","questions":[]}},"achievement_catalog":catalog,"selected_student":{"first_name":"Maya","last_name":"Santos","username":"fictional.learner","reading":null,"attempt":null,"achievements":[first]}}
	ws.render()
	check(text_in(ws,"Mga Nakamit · kabuuan sa klase"),"teacher cumulative label")
	check(text_in(ws,"Unang Pagbasa"),"teacher badge name")
	check(text_in(ws,"2026-10-28 (UTC)"),"teacher award date")
	await capture("teacher-report")
	reset()
	ws.accept_achievements(receipt)
	ws.sign_out()
	check(ws.achievement_seen.is_empty() and ws.achievement_notices.is_empty(),"sign-out clears achievement state")
	var result := {"checks":checks,"failures":failures,"fictional_local_data_only":true}
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
