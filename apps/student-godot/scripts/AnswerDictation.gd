extends VBoxContainer

var workspace: Control
var session: Node
var field: LineEdit
var submit: Button
var status: Label
var speak: Button
var finish: Button
var type_instead: Button
var context_key: String
var retry_used := false

func build(owner_workspace: Control, answer: LineEdit, answer_submit: Button, key: String, used_retry: bool) -> void:
	workspace = owner_workspace
	field = answer
	submit = answer_submit
	context_key = key
	retry_used = used_retry
	field.get_parent().hide()
	submit.hide()
	add_theme_constant_override("separation", 10)
	session = workspace.read_aloud
	session.configure_answer(key, workspace.activity_ui.activity.mode == "spoken_answer")
	status = workspace.text_label("", 26)
	add_child(status)
	speak = workspace.button("Pindutin para magsalita", func(): session.request_start(workspace, self), false, self)
	finish = workspace.button("Itigil", session.stop, true, self)
	var fallback_label := "I-type ang sagot" if workspace.activity_ui.activity.mode == "spoken_answer" else "Hindi muna pwedeng magsalita"
	type_instead = workspace.button(fallback_label, _show_typing, true, self)
	session.changed.connect(_refresh)
	_refresh()

func _show_typing() -> void:
	workspace.activity_ui.typing_answer = true
	hide()
	session.cancel()
	field.get_parent().show()
	submit.show()
	field.grab_focus.call_deferred()

func _refresh() -> void:
	if not is_inside_tree() or not is_visible_in_tree() or session.context != context_key:
		return
	var answer: String = session.take_answer()
	var checking: bool = session.state == "checking"
	speak.visible = not session.active() and not checking
	finish.visible = session.state == "listening"
	type_instead.visible = not checking
	status.text = {"permission":"Payagan ang mikropono upang magsimula.", "preparing":"Inihahanda ang mikropono…", "listening":"Nakikinig…", "processing":"Sinusuri ang sagot…", "checking":"Sinusuri ang sagot…"}.get(session.state, "")
	if session.state == "idle" and retry_used:
		status.text = "Hindi tugma ang nakilalang sagot. Subukan muli o i-type ang sagot."
	elif session.state == "error":
		match session.error_code:
			"silence", "timeout":
				status.text = "Hindi malinaw ang narinig. Subukan muli o i-type ang sagot."
			"answer_check":
				status.text = "Hindi nasuri ang sagot. Subukan muli o i-type ang sagot."
			_:
				status.text = preload("res://scripts/ReadAloudPanel.gd").error_message(session.error_code)
	status.visible = not status.text.is_empty()
	if not answer.is_empty():
		workspace.activity_ui.submit_voice(answer)
