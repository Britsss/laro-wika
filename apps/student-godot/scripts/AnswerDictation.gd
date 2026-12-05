extends VBoxContainer

const GameIcons := preload("res://scripts/GameIcons.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")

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
var voice_first := false
var voice_panel: VBoxContainer

func build(owner_workspace: Control, answer: LineEdit, answer_submit: Button, key: String, used_retry: bool) -> void:
	workspace = owner_workspace
	field = answer
	submit = answer_submit
	context_key = key
	retry_used = used_retry
	voice_first = workspace.activity_ui.activity.mode == "spoken_answer"
	add_theme_constant_override("separation", 10)
	session = workspace.read_aloud
	session.configure_answer(key, voice_first)
	voice_panel = VBoxContainer.new()
	voice_panel.name = "VoiceAnswerPanel"
	voice_panel.add_theme_constant_override("separation", 8)
	add_child(voice_panel)
	if voice_first:
		speak = workspace.button("", func(): session.request_start(workspace, self), true, voice_panel)
		speak.name = "MicrophoneControl"
		speak.accessibility_name = "Pindutin para magsalita"
		speak.tooltip_text = speak.accessibility_name
		var size_px := 120 if workspace.large_text else 152
		speak.custom_minimum_size = Vector2(size_px, size_px)
		speak.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		speak.set_meta("motion_bound", true)
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var skin := StyleBoxTexture.new()
			skin.texture = GameIcons.MICROPHONE_FACE
			if state in ["pressed", "hover_pressed"]:
				skin.modulate_color = Color("dabef4")
			elif state == "disabled":
				skin.modulate_color = Color("e4c9fa")
			speak.add_theme_stylebox_override(state, skin)
		speak.add_theme_stylebox_override("focus", workspace.shell.home_box(Color.TRANSPARENT, Color("956513"), size_px / 2, 0, 0))
	else:
		var voice_option: Button = workspace.student_ui.game_text_action(self, "Sabihin ang sagot", func():
			voice_panel.show()
			field.get_parent().hide()
			submit.hide()
			_refresh()
			speak.grab_focus())
		UiIcon.button(voice_option, GameIcons.for_mode("spoken_answer"))
		voice_panel.hide()
		voice_panel.visibility_changed.connect(func(): voice_option.visible = not voice_panel.visible)
	status = workspace.shell.home_text("", 19 if workspace.large_text else 17)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	voice_panel.add_child(status)
	var actions: Node = submit.get_parent() if voice_first else voice_panel
	if not voice_first:
		speak = workspace.button("Pindutin para magsalita", func(): session.request_start(workspace, self), false, actions)
	finish = workspace.button("Tapusin ang pagsasalita", session.stop, false, actions)
	type_instead = workspace.student_ui.game_text_action(voice_panel, "I-type ang sagot", _show_typing)
	if voice_first:
		field.get_parent().hide()
		submit.hide()
	session.changed.connect(_refresh)
	_refresh()

func _show_typing() -> void:
	workspace.activity_ui.typing_answer = true
	speak.hide()
	finish.hide()
	hide()
	session.cancel()
	field.get_parent().show()
	submit.show()
	if voice_first:
		workspace.shell.student_footer.show()
	field.grab_focus.call_deferred()

func _refresh() -> void:
	if not is_inside_tree() or not voice_panel.is_visible_in_tree() or session.context != context_key:
		return
	var answer: String = session.take_answer()
	var checking: bool = session.state == "checking"
	var can_speak: bool = not session.active() and not checking
	speak.visible = voice_first or can_speak
	if voice_first:
		speak.set_meta("blocked", not can_speak)
		speak.disabled = not can_speak or workspace.busy
	finish.visible = session.state == "listening"
	if voice_first:
		workspace.shell.student_footer.visible = finish.visible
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
	if voice_first and status.text.is_empty():
		status.text = "Pindutin para magsalita"
	status.visible = not status.text.is_empty()
	if not answer.is_empty():
		workspace.activity_ui.submit_voice(answer)
