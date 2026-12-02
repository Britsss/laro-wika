extends SceneTree
## Source-only effects, lifecycle, preferences and native recording checks.
var failures: Array[String] = []
var checks := 0
var motion: Node

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func run() -> void:
	motion = root.get_node("Motion")
	var original: bool = motion.reduced()
	motion.set_reduced(false, false)
	var app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	DisplayServer.window_set_size(Vector2i(480,854))
	var output := OS.get_environment("LW_QA_OUTPUT")
	DirAccess.make_dir_recursive_absolute(output)
	var frames := output.path_join("frames")
	DirAccess.make_dir_recursive_absolute(frames)
	for i in range(24):
		await create_timer(1.0/12).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(frames.path_join("welcome-%02d.png" % i))
	check(app.find_child("ReducedMotion", true, false) == null, "welcome omits the motion control")
	var host := Control.new()
	root.add_child(host)
	var effect: Control = motion.effect(host, "leaves")
	check(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "decoration ignores input")
	var before: float = effect.elapsed
	motion.active = false
	await create_timer(0.1).timeout
	check(effect.elapsed == before, "ambient animation pauses without focus")
	motion.active = true
	motion.reveal(host, 0.3)
	motion.pop(host)
	motion.set_reduced(true, false)
	check(not effect.visible, "preference immediately hides ambient effects")
	check(host.modulate.a == 1 and host.scale == Vector2.ONE, "preference settles active transitions")
	before = effect.elapsed
	await create_timer(0.1).timeout
	check(effect.elapsed == before, "reduced motion stops animation updates")
	check(motion.effect(host, "burst", "test-completion") != null, "first acknowledged event accepted")
	check(motion.effect(host, "burst", "test-completion") == null, "same event cannot celebrate twice")
	check(motion.claim("test-answer:1") and not motion.claim("test-answer:1"), "answer identity is deduplicated")
	var bounds := host.get_rect()
	motion.pop(host)
	check(host.get_rect() == bounds, "reduced motion prevents scaling")
	host.queue_free()
	await process_frame
	check(not is_instance_valid(effect), "owner deletion cleans effects")
	app.show_landing()
	var student: Button = app.buttons[0]
	var teacher: Button = app.buttons[1]
	student.pressed.emit()
	teacher.pressed.emit()
	check(app.screen == "student_login", "reduced motion preserves first activation")
	motion.set_reduced(false, false)
	app.show_landing()
	app.buttons[0].pressed.emit()
	app.show_login(false)
	await create_timer(0.4).timeout
	check(app.screen == "teacher_login", "interrupted entrance cannot navigate stale screen")
	app.queue_free()
	await process_frame
	var ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	root.get_node("Backend").profile = {"first_name":"Maya"}
	root.get_node("Backend").classroom = {"name":"Kathang-isip na klase"}
	ws.loading = false
	ws.selected_class = {"id":"motion-class", "name":"Kathang-isip na klase"}
	ws.data = {"lessons":[{"id":"motion-demo", "content":{"title":"Bayanihan sa hardin", "description":"Kathang-isip na kuwento.", "pages":[{"text":"Nagtulungan ang mga bata."}], "glossary":[], "questions":[]}}], "reading":[], "attempts":[]}
	ws.render()
	for i in range(48):
		await create_timer(1.0/12).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(frames.path_join("home-%02d.png" % i))
	var button: Button = ws.find_child("HomePrimaryAction", true, false)
	var button_bounds := button.get_global_rect()
	for i in range(5):
		button.button_down.emit()
		button.button_up.emit()
	await create_timer(0.15).timeout
	check(button.get_global_rect() == button_bounds, "rapid press feedback preserves hit target")
	ws.render()
	await process_frame
	await process_frame
	check(ws.body.modulate.a == 1, "local rerender does not replay entrance")
	ws.data.reading = [{"lesson_id":"motion-demo", "page":0, "complete":true}]
	ws._queue_motion({"action":"reading", "lesson_id":"motion-demo", "operation_id":"motion-demo-read"}, {"reading":{"complete":true}})
	ws.render()
	for i in range(16):
		await create_timer(1.0/20).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(frames.path_join("completion-%02d.png" % i))
	check(motion.seen.has("reading:motion-demo"), "confirmed completion is consumed once")
	ws.route = "reader"
	ws.lesson = ws.data.lessons[0]
	ws.render()
	await process_frame
	await process_frame
	check(ws.shell.header.find_child("MotionEffect", true, false) == null, "reader has no ambient ornament")
	ws.route = "workspace_settings"
	ws.render()
	await process_frame
	check(ws.find_child("ReducedMotion", true, false) != null, "settings expose the motion preference")
	ws.queue_free()
	await process_frame
	motion.set_reduced(true)
	var config := ConfigFile.new()
	check(config.load(motion.SETTINGS_PATH) == OK and config.get_value("motion", "reduced") == true, "device preference persists")
	motion.set_reduced(original)
	var result := {"checks":checks, "failures":failures}
	FileAccess.open(output.path_join("report.json"), FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
