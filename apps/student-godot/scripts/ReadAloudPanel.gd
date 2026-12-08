extends PanelContainer
## Ephemeral view; recognition state belongs to the workspace's session node.
const UiIcon := preload("res://scripts/UiIcon.gd")
const Text = preload("res://scripts/ReadAloudText.gd")
const EntryButton = preload("res://scripts/StudentEntryButton.gd")
var session: Node
var column: VBoxContainer
var workspace: Control

func build(owner_workspace: Control, speech_session: Node) -> void:
	name = "ReadAloudPractice"
	workspace = owner_workspace
	session = speech_session
	add_theme_stylebox_override("panel", workspace.shell.home_box(Color("fffdf6"), Color("e5dac6"), 16, 0, 16))
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	session.changed.connect(_refresh, CONNECT_DEFERRED)
	_refresh()

func copy(value: String, color := Color("61516d"), size := 16, parent: Node = null) -> void:
	var label: Label = workspace.shell.home_text(value, size + (3 if workspace.large_text else 0), color)
	(parent if parent else column).add_child(label)

func action(value: String, callback: Callable, secondary := false) -> Button:
	var control: Button = workspace.button(value, callback, secondary, column)
	control.custom_minimum_size.y = 48
	if not secondary:
		EntryButton.style(control, true, false, true)
	return control

func _refresh() -> void:
	if not is_inside_tree() or not is_instance_valid(workspace):
		return
	for child in column.get_children():
		if child is Button:
			workspace.target_buttons.erase(child)
		column.remove_child(child)
		child.queue_free()
	copy("Maaaring magkamali ang pagkilala sa boses. Walang marka ang pagsasanay.")
	if not session.adapter.available():
		copy("Hindi magagamit ang pagkilala sa boses sa device na ito. Maaari ka pa ring magbasa.")
		return
	if session.passages.is_empty():
		copy("Walang siping babasahin sa pahinang ito.")
		return
	var excerpt := PanelContainer.new()
	excerpt.add_theme_stylebox_override("panel", workspace.shell.home_box(Color("f1e8fc"), Color("decaef"), 12, 0, 12))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 6)
	column.add_child(excerpt)
	excerpt.add_child(words)
	copy("Sipi %s sa %s" % [session.passage + 1, session.passages.size()], Color("654390"), 15, words)
	copy(session.passages[session.passage], Color("3e304c"), 20, words)
	if session.active():
		copy({"permission":"Payagan ang mikropono upang magsimula.", "preparing":"Inihahanda ang pagkilala sa Filipino…", "listening":"Nakikinig… Basahin ang sipi. Hanggang 30 segundo.", "processing":"Kinukuha ang nakilalang salita…"}.get(session.state, "Sandali lang…"), Color("51317f"), 17)
		if session.state == "listening":
			action("Itigil", session.stop)
		action("Kanselahin", session.cancel, true)
	else:
		if session.state == "error":
			workspace.notify(error_message(session.error_code), "error", "Hindi makumpleto ang pakikinig", {"event":"speech:" + str(session.request_id), "once":true})
		if session.state == "result":
			_show_result()
		action("Subukan muli" if session.state in ["error", "result"] else "Simulan", _start)
		if session.passage > 0:
			UiIcon.button(action("Nakaraang sipi", func(): session.select_passage(session.passage - 1), true), UiIcon.BACK)
		if session.passage < session.passages.size() - 1:
			UiIcon.button(action("Susunod na sipi", func(): session.select_passage(session.passage + 1), true), UiIcon.FORWARD, 20, true)

func _show_result() -> void:
	copy("Narinig: " + session.transcript, Color("3e304c"), 18)
	var groups := {
		"matched": [],
		"missing": [],
		"additional": [],
		"different": [],
	}
	for word in Text.compare(session.passages[session.passage], session.transcript):
		match word.kind:
			"matched", "missing": groups[word.kind].append(word.expected)
			"additional": groups.additional.append(word.heard)
			"different": groups.different.append("%s → narinig: %s" % [word.expected, word.heard])
	if not groups.matched.is_empty():
		copy("Tugma: " + ", ".join(groups.matched), Color("426632"))
	if not groups.missing.is_empty():
		copy("Hindi narinig: " + ", ".join(groups.missing), Color("995038"))
	if not groups.additional.is_empty():
		copy("Dagdag na narinig: " + ", ".join(groups.additional), Color("725193"))
	if not groups.different.is_empty():
		copy("Magkaiba: " + " · ".join(groups.different), Color("995038"))

func _start() -> void:
	session.request_start(workspace, self)

func _exit_tree() -> void:
	if is_instance_valid(workspace) and is_instance_valid(column):
		for child in column.get_children():
			if child is Button:
				workspace.target_buttons.erase(child)

static func error_message(code: String) -> String:
	return {
		"permission":"Hindi pinayagan ang mikropono. Payagan ito sa Settings ng app at subukan muli.",
		"unavailable":"Hindi magagamit ang pagkilala sa boses sa device na ito.",
		"silence":"Walang malinaw na salitang narinig. Lumapit sa mikropono at subukan muli.",
		"audio":"Hindi mabasa ang mikropono. Suriin ang koneksiyon at pahintulot ng mikropono sa Settings, saka subukan muli.",
		"recognizer":"Nagkaproblema sa pagkilala sa boses. Subukan muli.",
		"timeout":"Natagalan ang pagkilala sa boses. Subukan muli gamit ang maikling sipi.",
		"busy":"May boses pang pinoproseso. Maghintay sandali at subukan muli.",
	}.get(code, "Hindi makilala ang boses ngayon. Suriin ang mikropono at subukan muli.")
