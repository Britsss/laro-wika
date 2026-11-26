extends PanelContainer
## Ephemeral view; recognition state belongs to the workspace's session node.
const Text = preload("res://scripts/ReadAloudText.gd")
var session: Node
var column: VBoxContainer
var workspace: Control

func build(owner_workspace: Control, speech_session: Node) -> void:
	name = "ReadAloudPractice"
	workspace = owner_workspace
	session = speech_session
	add_theme_stylebox_override("panel", workspace.style(Color("fffaf0"), Color("ded3b5")))
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	add_child(column)
	session.changed.connect(_refresh, CONNECT_DEFERRED)
	_refresh()

func copy(value: String, color := Color("3f3547"), size := 25) -> void:
	column.add_child(workspace.text_label(value, size, color))

func action(value: String, callback: Callable, secondary := false) -> Button:
	var control: Button = workspace.button(value, callback, secondary, column)
	return control

func _refresh() -> void:
	if not is_inside_tree() or not is_instance_valid(workspace):
		return
	for child in column.get_children():
		if child is Button:
			workspace.target_buttons.erase(child)
		column.remove_child(child)
		child.queue_free()
	copy("Magsanay bumasa", workspace.accent(), 33)
	copy("Opsyonal na pagsasanay lamang. Maaaring magkamali ang pagkilala sa boses. Walang marka ng pagbigkas.")
	if not session.adapter.available():
		copy("Hindi magagamit ang pagkilala sa boses sa device na ito. Maaari ka pa ring magbasa.")
		return
	if session.passages.is_empty():
		copy("Walang siping babasahin sa pahinang ito.")
		return
	copy("Sipi %s sa %s" % [session.passage + 1, session.passages.size()])
	copy(session.passages[session.passage], Color("3f3547"), 30)
	if session.passage > 0:
		action("← Nakaraang sipi", func(): session.select_passage(session.passage - 1), true)
	if session.passage < session.passages.size() - 1:
		action("Susunod na sipi →", func(): session.select_passage(session.passage + 1), true)
	if session.active():
		copy({"permission":"Payagan ang mikropono upang magsimula.", "preparing":"Inihahanda ang pagkilala sa Filipino…", "listening":"Nakikinig… Basahin ang sipi. Hanggang 30 segundo.", "processing":"Kinukuha ang nakilalang salita…"}.get(session.state, "Sandali lang…"))
		if session.state == "listening":
			action("Itigil", session.stop)
		action("Kanselahin", session.cancel, true)
	else:
		if session.state == "error":
			workspace.notify(error_message(session.error_code), "error", "Hindi makumpleto ang pakikinig", {"event":"speech:" + str(session.request_id), "once":true})
		if session.state == "result":
			copy("Narinig: " + session.transcript)
			for word in Text.compare(session.passages[session.passage], session.transcript):
				match word.kind:
					"matched": copy("Tugma: " + word.expected, Color("426632"))
					"missing": copy("Hindi narinig: " + word.expected, Color("995038"))
					"additional": copy("Dagdag na narinig: " + word.heard, Color("725193"))
					"different": copy("Magkaiba: %s → narinig: %s" % [word.expected, word.heard], Color("995038"))
		action("Subukan muli" if session.state in ["error", "result"] else "Simulan", _start)

func _start() -> void:
	session.request_start(workspace, self)

func _exit_tree() -> void:
	if is_instance_valid(workspace) and is_instance_valid(column):
		for child in column.get_children():
			if child is Button:
				workspace.target_buttons.erase(child)

static func error_message(code: String) -> String:
	var details := code.split(":", false, 1)
	var reason: String = details[0] if not details.is_empty() else code
	return {
		"permission":"Hindi pinayagan ang mikropono. Payagan ito sa Settings ng app at subukan muli.",
		"unsupported_language":"Hindi suportado ng speech service ang Filipino. Suriin ang mga wika ng service sa Settings.",
		"language_unavailable":"Hindi pa handa ang Filipino sa speech service. Suriin ang koneksiyon at mga wika sa Settings.",
		"unavailable":"Walang magagamit na speech service. Maaari ka pa ring magbasa.",
		"silence":"Walang malinaw na salitang narinig. Lumapit sa mikropono at subukan muli.",
		"network":"Hindi makakonekta ang speech service. Suriin ang internet at subukan muli.",
		"audio":"Hindi mabasa ang mikropono. Suriin ang pahintulot at koneksiyon ng mikropono, saka subukan muli.",
		"recognizer":"Nagkaproblema ang speech service. Isara ang ibang gumagamit ng mikropono at subukan muli.",
		"timeout":"Natapos ang 30 segundo. Subukan muli gamit ang maikling sipi.",
		"busy":"Abala ang speech service. Maghintay sandali at subukan muli.",
		"cancelled":"Kinansela ang pakikinig. Maaari mong subukan muli.",
	}.get(reason, "Hindi makilala ang boses ngayon (" + code + "). Suriin ang mikropono at subukan muli.")
