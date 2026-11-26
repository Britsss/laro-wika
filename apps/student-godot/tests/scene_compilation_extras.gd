extends "res://tests/scene_compilation_learning.gd"
## Focused captures of controls below the first viewport; fictional local data only.
func run() -> void:
	backend = root.get_node("Backend")
	if not backend.fixture_mode:
		quit(1)
		return
	backend.base_url = "http://127.0.0.1:4281"
	output = OS.get_environment("LW_QA_OUTPUT")
	DirAccess.make_dir_recursive_absolute(output)
	app = load("res://scenes/Main.tscn").instantiate()
	root.add_child(app)
	await login(true,"FictionalTeacher!2026")
	check(ws.error_message.is_empty(),"fictional teacher workspace loaded")
	ws.navigate(1)
	await settle()
	ws.shell.scroll.scroll_vertical = 100000
	await pair("class-creation")
	ws.choose_class()
	await pair("class-selection")
	ws.new_draft()
	ws.editor.content.pages = [{"text":"Nagtulungan ang mga bata sa hardin."}]
	ws.editor.content.glossary = [{"word":"bayanihan","meaning":"Pagtutulungan para sa iisang gawain."}]
	ws.editor.content.questions = [{"prompt":"Ano ang bayanihan?","choices":["Pagtutulungan","Pagtulog","Pag-iisa"],"correct":0,"explanation":"Bawat isa ay may ambag."}]
	ws.render()
	await settle()
	for key in ["page_0", "word_0", "prompt_0"]:
		var field: Control = ws.edit_fields[key]
		ws.shell.scroll.scroll_vertical = int(field.position.y)
		ws.shell.scroll.ensure_control_visible(field)
		await pair("editor-"+key)
	ws.dirty = false
	app._sign_out()
	app.show_teacher_verify()
	app.fields.verification.text = "123"
	await app._teacher_verify()
	await pair("teacher-verification-error")
	var result := {"checks":checks,"failures":failures,"source_fixture_only":true}
	var file := FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"  "))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
