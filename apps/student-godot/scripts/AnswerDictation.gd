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
var checking := false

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
	session.configure_answer(key)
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
	if not is_inside_tree() or not visible or session.context != context_key:
		return
	var new_result: bool = session.state == "result" and not checking
	checking = checking or new_result
	speak.visible = not session.active() and not checking
	finish.visible = session.state == "listening"
	type_instead.visible = not checking
	status.text = {"permission":"Payagan ang mikropono upang magsimula.", "preparing":"Inihahanda ang mikropono…", "listening":"Nakikinig…", "processing":"Sinusuri ang sagot…", "result":"Sinusuri ang sagot…"}.get(session.state, "")
	if session.state == "idle" and retry_used:
		status.text = "Subukan muli o i-type ang sagot."
	elif session.state == "error":
		status.text = "Hindi malinaw ang narinig. Subukan muli o i-type ang sagot." if session.error_code in ["silence", "timeout"] else preload("res://scripts/ReadAloudPanel.gd").error_message(session.error_code)
	status.visible = not status.text.is_empty()
	if new_result:
		workspace.activity_ui.submit_voice(session.transcript)
