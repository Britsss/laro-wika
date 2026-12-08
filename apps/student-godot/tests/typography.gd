extends SceneTree
## Audit the effective fonts after inheritance, theme overrides and screen rebuilds.
const Fonts = preload("res://scripts/Typography.gd")
var checks := 0
var inspected := 0
var failures: Array[String] = []
var groups := {}
var app: Control
var ws: Control

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func settle() -> void:
	await process_frame
	await process_frame
	await process_frame

func inspect(node: Node) -> void:
	if node is Label or node is Button or node is LineEdit or node is TextEdit or node is RichTextLabel or node is PopupMenu:
		var font: Font = node.get_theme_font("normal_font" if node is RichTextLabel else "font")
		inspected += 1
		check("Fredoka" in font.get_font_name(), "Fredoka family: " + str(node.get_path()))
		check(font is FontVariation, "explicit weight rather than asset Light default: " + str(node.get_path()))
		if font is FontVariation:
			var weight: int = font.variation_opentype.get("wght", 300)
			check(weight >= 400 and weight <= (650 if node is Button else 600), "readable role weight: " + str(node.get_path()))
			check(not font.base_font is FontVariation, "no stacked font variations: " + str(node.get_path()))
			groups[str(weight)] = groups.get(str(weight), 0) + 1
	for child in node.get_children():
		inspect(child)

func role(control: Control, expected: int, title: String) -> void:
	var font := control.get_theme_font("font") as FontVariation
	check(font != null and font.variation_opentype.get("wght", 300) == expected, title)

func run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(390,844)
	var original: bool = root.get_node("Motion").reduced()
	root.get_node("Motion").set_reduced(true, false)
	app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await settle()
	for method in ["show_landing", "show_password_change", "show_class_code", "show_teacher_details", "show_teacher_verify"]:
		app.call(method)
		await settle()
		inspect(app)
	for student in [true,false]:
		app.show_login(student)
		await settle()
		inspect(app)
		role(app.find_child("StudentBack" if student else "TeacherBack", true, false), 500, "entry navigation uses label role")
	ws = load("res://scripts/LearningWorkspace.gd").new()
	root.add_child(ws)
	ws.loading = false
	ws.data = {"lessons":[], "drafts":[], "students":[], "achievement_catalog":[], "achievements":[]}
	ws.selected_class = {"id":"fictional", "name":"Fictional class", "code":"BUKAS6", "active":true}
	for teacher in [true,false]:
		ws.teacher = teacher
		for destination in ["home", "classes", "lessons", "games", "profile", "account_password"]:
			ws.route = destination
			ws.render()
			await settle()
			inspect(ws)
	var notices := root.get_node("Notifications")
	notices.reset()
	notices.show_message(ws, "error", "Hindi makumpleto", "Hindi tugma ang username o password. Suriin at subukan muli.")
	await settle()
	inspect(notices.current)
	role(notices.current.find_child("ModalTitle", true, false), 600, "modal title matches existing heading weight")
	role(notices.current.find_child("ModalMessage", true, false), 450, "modal body matches existing body weight")
	role(notices.current.get_ok_button(), 550, "modal action matches existing button weight")
	notices.reset()
	# Popups and tooltips also have a project-level theme, outside the main tree.
	var orphan := Label.new()
	root.add_child(orphan)
	role(orphan, 450, "project-wide fallback inherits Fredoka body role")
	orphan.queue_free()
	var base := Fonts.base(Fonts.font())
	for character in "ñÑáéíóúÁÉÍÓÚüÜ":
		check(base.has_char(character.unicode_at(0)), "Filipino diacritic remains in Fredoka: " + character)
	var sampled := Fonts.font("body", 2.0)
	check(sampled.variation_opentype.wght == 450 and sampled.base_font is FontFile and sampled.base_font.oversampling == 2.0, "Home rendering override retains weight without nesting")
	check(is_equal_approx(Fonts.font("body").variation_embolden, 0.5) and is_equal_approx(Fonts.font("heading").variation_embolden, 1.2), "shared role thickness matches existing workspace settings")
	root.get_node("Motion").set_reduced(original, false)
	print(JSON.stringify({"checks":checks, "inspected_controls":inspected, "weight_groups":groups, "failures":failures, "local_font_audit":true}))
	quit(0 if failures.is_empty() else 1)
