extends VBoxContainer

var workspace: Control
var session: Node
var field: LineEdit
var status: Label
var speak: Button
var finish: Button
var cancel: Button
var context_key: String

func build(owner_workspace: Control, answer: LineEdit, key: String) -> void:
	workspace = owner_workspace
	field = answer
	context_key = key
	session = workspace.read_aloud
	session.configure_answer(key)
	status = workspace.text_label("", 24)
	add_child(status)
	speak = workspace.button("Sabihin ang sagot", func(): session.request_start(workspace, self), true, self)
	finish = workspace.button("Itigil", session.stop, true, self)
	cancel = workspace.button("Kanselahin", session.cancel, true, self)
	field.text_changed.connect(_edited)
	session.changed.connect(_refresh)
	_refresh()

func _edited(_value: String) -> void:
	if session.active():
		session.cancel()

func _refresh() -> void:
	if not is_inside_tree() or session.context != context_key:
		return
	speak.visible = not session.active()
	finish.visible = session.state == "listening"
	cancel.visible = session.active()
	status.text = {"permission":"Payagan ang mikropono upang magsimula.", "preparing":"Inihahanda ang mikropono…", "listening":"Nakikinig… Sabihin ang iyong sagot.", "processing":"Kinukuha ang iyong sagot…"}.get(session.state, "")
	if session.state == "result" and not workspace.busy and workspace.pending.is_empty():
		field.text = session.transcript.strip_edges().left(field.max_length)
		field.text_changed.emit(field.text)
		status.text = "Suriin ang sagot. Maaari mo itong baguhin bago ipasa."
	elif session.state == "error":
		var message := preload("res://scripts/ReadAloudPanel.gd").error_message(session.error_code)
		workspace.notify(message, "error", "Hindi makumpleto ang pakikinig", {"event":"speech:" + str(session.request_id), "once":true})
	status.visible = not status.text.is_empty()
