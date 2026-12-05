extends "res://scripts/StudentWorkspace.gd"

const DEFAULT_AVATAR := "mariella"
const ADDIE_PORTRAIT_REGION := Rect2(210, 34, 740, 815)
const AVATARS := {
	"christian": ["Christian", "workspace/classmates/christian.webp"],
	"irah": ["Irah", "workspace/classmates/irah.webp"],
	"jeremia": ["Jeremiah", "workspace/classmates/jeremia.webp"],
	"lein": ["Lein", "workspace/classmates/lein.webp"],
	"mariella": ["Mariella", "workspace/classmates/mariella.webp"],
	"addie": ["Addie", "workspace/addie.png"],
}

func account_heading() -> void:
	_compact_title(w.body, "Ang aking account").add_theme_font_size_override("font_size", 29)

func profile() -> void:
	var person: Dictionary = Backend.profile
	var name_value := str(person.get("display_name", "")).strip_edges()
	if name_value.is_empty():
		name_value = ("%s %s" % [person.get("first_name", ""), person.get("last_name", "")]).strip_edges()
	var username := str(person.get("username", ""))
	var identity := section("")
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	identity.add_child(line)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(details)
	var display_name := copy(details, name_value if not name_value.is_empty() else "Mag-aaral", 22, Color("3e304c"))
	display_name.add_theme_font_override("font", preload("res://scripts/Typography.gd").font("heading", 2.0))
	if not username.is_empty():
		copy(details, "Username: " + username)
	var classroom: Dictionary = Backend.classroom
	var classroom_name := str(classroom.get("name", "")).strip_edges()
	copy(details, classroom_name if not classroom_name.is_empty() else "Wala pang klase")
	var code := str(classroom.get("code", ""))
	if not code.is_empty():
		copy(details, "Code ng klase: " + code, 15)
	var avatar := str(person.get("avatar_id", DEFAULT_AVATAR))
	if not AVATARS.has(avatar):
		avatar = DEFAULT_AVATAR
	var portrait := _avatar_art(avatar, Vector2(58, 64))
	portrait.name = "AkoAvatarPortrait"
	portrait.accessibility_name = "Avatar: " + AVATARS[avatar][0]
	line.add_child(portrait)
	var name_tools := VBoxContainer.new()
	name_tools.add_theme_constant_override("separation", 8)
	identity.add_child(name_tools)
	_name_editor(name_tools, name_value)
	_avatar_picker(identity, avatar, name_tools)
	_show_profile_badges()
	_connection_status()
	var help := section("")
	disclosure("Kailangan ko ng tulong", "StudentHelp", func():
		copy(w.body, "Lumapit sa guro kung kailangan mo ng tulong sa account o aralin."), help)
	_size_account_controls()

func _show_profile_badges() -> void:
	var awards: Array = w.data.get("achievements", []).duplicate()
	if awards.is_empty():
		return
	awards.sort_custom(func(first, second):
		if first.awarded_at == second.awarded_at:
			return first.achievement_id < second.achievement_id
		return first.awarded_at > second.awarded_at)
	var definitions := {}
	for definition in w.data.get("achievement_catalog", []):
		definitions[definition.id] = definition
	var badges := HFlowContainer.new()
	badges.name = "ProfileBadges"
	badges.accessibility_name = "Mga nakamit"
	badges.alignment = FlowContainer.ALIGNMENT_CENTER
	badges.add_theme_constant_override("h_separation", 8)
	badges.add_theme_constant_override("v_separation", 6)
	for award in awards:
		var definition: Dictionary = definitions.get(award.achievement_id, {})
		if definition.is_empty():
			continue
		var medal := preload("res://scripts/AchievementMedal.gd").new()
		medal.name = "Badge_" + str(definition.id)
		medal.achievement_id = str(definition.id)
		medal.earned = true
		medal.icon_size = 58
		medal.accessibility_name = str(definition.name)
		badges.add_child(medal)
	if badges.get_child_count() > 0:
		section("").add_child(badges)
	else:
		badges.free()

func _avatar_art(id: String, dimensions: Vector2) -> TextureRect:
	var art: TextureRect = w.shell.home_art(AVATARS[id][1], dimensions)
	if id == "addie":
		var portrait := AtlasTexture.new()
		portrait.atlas = art.texture
		portrait.region = ADDIE_PORTRAIT_REGION
		portrait.filter_clip = true
		art.texture = portrait
	return art

func _avatar_picker(parent: VBoxContainer, saved: String, name_tools: Control) -> void:
	var draft: Dictionary = w.native_accounts.operation
	var recovering: bool = draft.get("action", "") == "update_student_avatar"
	var saved_name: String = AVATARS[saved][0]
	if not recovering and Backend.offline_enabled() and Backend.offline_store.offline:
		copy(parent, "Kumonekta sa internet para palitan ang avatar.")
		return
	var picker := VBoxContainer.new()
	picker.name = "AkoAvatarPicker"
	picker.add_theme_constant_override("separation", 8)
	var change: Button = w.button("Palitan ang avatar", func():
		picker.show()
		Motion.transfer_focus(picker.find_child("Avatar_" + saved, true, false) as Button)
		w.shell.scroll.ensure_control_visible.call_deferred(picker.get_child(0)), true, parent)
	change.name = "AkoChangeAvatar"
	change.accessibility_name = "Palitan ang avatar: " + saved_name
	parent.add_child(picker)
	copy(picker, "Pumili ng avatar", 19, Color("3e304c"))
	var preview := copy(picker, "Kasalukuyang avatar: " + saved_name)
	var choices := GridContainer.new()
	choices.columns = 2 if w.large_text else 3
	choices.add_theme_constant_override("h_separation", 6)
	choices.add_theme_constant_override("v_separation", 6)
	picker.add_child(choices)
	var group := ButtonGroup.new()
	for id: String in AVATARS:
		var choice: Button = w.button(AVATARS[id][0], func(): pass, true, choices)
		choice.name = "Avatar_" + id
		choice.toggle_mode = true
		choice.button_group = group
		var art := _avatar_art(id, Vector2.ZERO)
		choice.icon = art.texture
		art.free()
		choice.expand_icon = true
		choice.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		choice.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		choice.add_theme_constant_override("icon_max_width", 56)
		choice.add_theme_font_size_override("font_size", 15)
		choice.custom_minimum_size = Vector2(0, 84)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var selected_style: StyleBoxFlat = w.shell.home_box(Color("e9dcf6"), Color("74439a"), 10, 2, 6)
		choice.add_theme_stylebox_override("pressed", selected_style)
		choice.add_theme_stylebox_override("hover_pressed", selected_style)
		choice.set_pressed_no_signal(id == draft.get("avatar_id", saved))
		choice.set_meta("blocked", recovering)
		choice.disabled = recovering or w.busy
	var save: Button = _entry_action(picker, "I-save ang avatar", func():
		var choice := group.get_pressed_button()
		if choice:
			w.native_accounts.save_avatar(String(choice.name).trim_prefix("Avatar_")))
	save.name = "AkoSaveAvatar"
	var update_selection := func(choice: BaseButton):
		var selected := String(choice.name).trim_prefix("Avatar_") if choice else saved
		preview.text = ("Kasalukuyang avatar: " if selected == saved else "Napiling avatar: ") + AVATARS[selected][0]
		var blocked := selected == saved and not recovering
		save.set_meta("blocked", blocked)
		save.disabled = blocked or w.busy
	group.pressed.connect(update_selection)
	update_selection.call(group.get_pressed_button())
	w.button("Kanselahin", func():
		if not w.native_accounts.operation.is_empty():
			w.guard(func(): pass)
			return
		var saved_choice := choices.get_node("Avatar_" + saved) as Button
		for choice: Button in choices.get_children():
			choice.set_pressed_no_signal(choice == saved_choice)
		update_selection.call(saved_choice)
		picker.hide()
		Motion.transfer_focus(change), true, picker).name = "AkoCancelAvatar"
	picker.visibility_changed.connect(func():
		name_tools.visible = not picker.visible
		change.visible = not picker.visible)
	var name_editor := name_tools.get_node("AkoNameEditor") as Control
	name_editor.visibility_changed.connect(func():
		change.visible = not name_editor.visible and not picker.visible)
	picker.visible = recovering
	change.visible = not recovering and not name_editor.visible

func editing_avatar() -> bool:
	var picker: Control = w.body.find_child("AkoAvatarPicker", true, false) if is_instance_valid(w.body) else null
	return is_instance_valid(picker) and picker.visible

func reopen_avatar_picker(avatar: String) -> void:
	var change: Button = w.body.find_child("AkoChangeAvatar", true, false)
	if not is_instance_valid(change):
		return
	change.pressed.emit()
	var choice: Button = w.body.find_child("Avatar_" + avatar, true, false)
	if is_instance_valid(choice):
		choice.button_pressed = true
		choice.button_group.pressed.emit(choice)

func cancel_avatar_edit() -> void:
	var cancel: Button = w.body.find_child("AkoCancelAvatar", true, false)
	if is_instance_valid(cancel) and not cancel.disabled:
		cancel.pressed.emit()

func workspace_settings() -> void:
	var accessibility := section("Accessibility")
	var large := CheckButton.new()
	large.name = "LargerLearningText"
	large.text = "Mas malaking teksto"
	large.accessibility_name = large.text
	large.button_pressed = w.large_text
	Presentation.style_setting_switch(large, false)
	large.add_theme_font_size_override("font_size", 16)
	accessibility.add_child(large)
	Motion.toggle(accessibility, true).add_theme_font_size_override("font_size", 16)

	var audio := section("Tunog at musika")
	GameAudio.controls(w, audio)

	var account := section("Account")
	w.button("Palitan ang password", w.open_account_tab.bind("account_password"), true, account).name = "AccountPassword"
	var divider := HSeparator.new()
	account.add_child(divider)
	var signout: Button = w.button("Mag-sign out", w.sign_out, true, account)
	signout.name = "AkoSignOut"
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		signout.add_theme_color_override(state, Color("93443d"))

	large.toggled.connect(func(value: bool):
		w.large_text = value
		_size_account_controls())
	_size_account_controls()

func _size_account_controls() -> void:
	for node in w.body.find_children("*", "Control", true, false):
		if node is BaseButton or node is LineEdit or node is HSlider:
			node.custom_minimum_size.y = maxf(node.custom_minimum_size.y, 48)
		if node is Button:
			node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if node is Label or node is Button or node is LineEdit:
			if not node.has_meta("ako_font_size"):
				node.set_meta("ako_font_size", node.get_theme_font_size("font_size"))
			node.add_theme_font_size_override("font_size", int(node.get_meta("ako_font_size")) + (4 if w.large_text else 0))

func _name_editor(parent: VBoxContainer, saved: String) -> void:
	var editor := VBoxContainer.new()
	editor.name = "AkoNameEditor"
	editor.add_theme_constant_override("separation", 8)
	var edit: Button = w.button("Palitan ang pangalan", func():
		editor.show()
		var field: LineEdit = w.edit_fields["display_name"]
		field.grab_focus()
		field.caret_column = field.text.length()
		w.shell.scroll.ensure_control_visible.call_deferred(field), true, parent)
	edit.name = "AkoEditName"
	parent.add_child(editor)
	editor.visibility_changed.connect(func(): edit.visible = not editor.visible)
	var operation: Dictionary = w.native_accounts.operation
	var recovering: bool = operation.get("action", "") == "update_student_profile"
	var field: LineEdit = w.field("display_name", "Pangalang ipapakita", str(operation.get("display_name", saved)), false, editor, false)
	field.max_length = 120
	var feedback := copy(editor, "Maglagay ng pangalang ipapakita.", 15, Color("93443d"))
	feedback.name = "NameFeedback"
	feedback.hide()
	field.text_changed.connect(func(value: String):
		feedback.hide()
		w.dirty = value.strip_edges() != saved)
	var submit: Button = _entry_action(editor, "I-save ang pangalan", func():
		if field.text.strip_edges().is_empty():
			feedback.show()
			field.grab_focus()
			w.shell.scroll.ensure_control_visible.call_deferred(feedback)
		else:
			w.native_accounts.save_profile())
	submit.name = "AkoSaveName"
	field.text_submitted.connect(func(_value: String):
		if not submit.disabled:
			submit.pressed.emit())
	w.button("Kanselahin", func():
		if not w.native_accounts.operation.is_empty():
			w.guard(func(): pass)
			return
		w.dirty = false
		field.text = saved
		feedback.hide()
		editor.hide()
		Motion.transfer_focus(edit), true, editor).name = "AkoCancelName"
	editor.visible = recovering

func editing_name() -> bool:
	var editor: Control = w.body.find_child("AkoNameEditor", true, false) if is_instance_valid(w.body) else null
	return is_instance_valid(editor) and editor.visible

func cancel_name_edit() -> void:
	var cancel: Button = w.body.find_child("AkoCancelName", true, false)
	if is_instance_valid(cancel) and not cancel.disabled:
		cancel.pressed.emit()

func _connection_status() -> void:
	if not Backend.offline_enabled():
		return
	var store = Backend.offline_store
	var pending_count: int = store.waiting_count()
	var conflicts: Array = store.state.get("conflicts", [])
	var error: String = store.storage_error if not store.storage_error.is_empty() else store.download_error
	if not store.offline and pending_count == 0 and conflicts.is_empty() and error.is_empty():
		return
	var status := section("Koneksyon")
	if store.offline:
		copy(status, "Offline. Kumonekta para palitan ang pangalan o password.")
	if pending_count > 0:
		copy(status, "%s gawain ang naghihintay na ma-sync." % pending_count)
	for conflict in conflicts:
		copy(status, str(conflict))
	if not error.is_empty():
		copy(status, error)
	w.button("Suriin ang download / Mag-sync muli", func(): w.guard(w.retry_sync), true, status)
