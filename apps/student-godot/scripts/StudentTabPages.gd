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

const Medal := preload("res://scripts/AchievementMedal.gd")

func account_heading() -> void:
	_compact_title(w.body, "Ako").add_theme_font_size_override("font_size", 29)

func profile() -> void:
	w.body.add_theme_constant_override("separation", 9)
	var person: Dictionary = Backend.profile
	var name_value := str(person.get("display_name", "")).strip_edges()
	if name_value.is_empty():
		name_value = ("%s %s" % [person.get("first_name", ""), person.get("last_name", "")]).strip_edges()
	var avatar := str(person.get("avatar_id", DEFAULT_AVATAR))
	if not AVATARS.has(avatar):
		avatar = DEFAULT_AVATAR
	var classroom: Dictionary = Backend.classroom
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	w.body.add_child(line)
	var circle := PanelContainer.new()
	circle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	circle.add_theme_stylebox_override("panel", w.shell.home_box(Color("e8daf7"), Color.TRANSPARENT, 50, 0, 8))
	line.add_child(circle)
	var portrait := _avatar_art(avatar, Vector2(76, 76))
	portrait.name = "AkoAvatarPortrait"
	portrait.accessibility_name = "Avatar: " + AVATARS[avatar][0]
	circle.add_child(portrait)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 2)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(details)
	var display_name := copy(details, name_value if not name_value.is_empty() else "Mag-aaral", 24, HOME_INK)
	display_name.name = "AkoDisplayName"
	display_name.add_theme_font_override("font", HEADING.font("heading", 2.0))
	var classroom_name := str(classroom.get("name", "")).strip_edges()
	copy(details, "Klase: " + classroom_name if not classroom_name.is_empty() else "Wala pang klase", 16, HOME_MUTED)
	var edit := _entry_action(details, "I-edit ang profile", func(): pass)
	edit.name = "AkoEditProfile"
	edit.icon = null
	edit.custom_minimum_size = Vector2(0, 48)
	edit.add_theme_font_size_override("font_size", 16)

	var editor := VBoxContainer.new()
	editor.name = "AkoProfileEditor"
	editor.add_theme_constant_override("separation", 8)
	w.body.add_child(editor)
	var recovering: bool = not w.native_accounts.operation.is_empty()
	editor.visible = recovering or expanded.get("AkoProfileEditor", false)
	edit.visible = not editor.visible
	edit.pressed.connect(func(): _set_profile_editor(true))
	var name_tools := VBoxContainer.new()
	name_tools.add_theme_constant_override("separation", 8)
	editor.add_child(name_tools)
	_name_editor(name_tools, name_value)
	_avatar_picker(editor, avatar, name_tools)
	_account_row(editor, "Isara ang pag-edit", func(): _set_profile_editor(false), null).name = "AkoCloseProfileEditor"

	var detail_group := VBoxContainer.new()
	w.body.add_child(detail_group)
	var account_details := _account_disclosure(detail_group, "Detalye ng account", "AkoAccountDetails")
	var username := str(person.get("username", "")).strip_edges()
	var code := str(classroom.get("code", "")).strip_edges()
	copy(account_details, "Username: " + username if not username.is_empty() else "Walang nakatalang username.")
	if not code.is_empty():
		copy(account_details, "Code ng klase: " + code)
	var settings := VBoxContainer.new()
	settings.add_theme_constant_override("separation", 5)
	w.body.add_child(settings)
	_learning_settings(settings)
	var fit := func():
		var account: VBoxContainer = detail_group.get_parent()
		if not is_instance_valid(account):
			return
		var compact := KeyboardLayout.area_pixels(false).size.y <= 600
		if compact != (detail_group.get_index() > settings.get_index()):
			account.move_child(detail_group, settings.get_index())
	KeyboardLayout.changed.connect(fit, CONNECT_DEFERRED)
	detail_group.tree_exiting.connect(func(): KeyboardLayout.changed.disconnect(fit), CONNECT_ONE_SHOT)
	fit.call()
	_show_latest_badge()
	_account_heading("Account at tulong")
	_account_row(w.body, "Palitan ang password", w.open_account_tab.bind("account_password")).name = "AccountPassword"
	var help := _account_disclosure(w.body, "Kailangan ko ng tulong", "StudentHelp")
	copy(help, "Lumapit sa guro kung kailangan mo ng tulong sa account o aralin.")
	_connection_status()
	var signout := _account_row(w.body, "Mag-sign out", w.sign_out, null)
	signout.name = "AkoSignOut"
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		signout.add_theme_color_override(state, Color("93443d"))
	_size_account_controls()

func _set_profile_editor(value: bool) -> void:
	var editor := w.body.get_node_or_null("AkoProfileEditor") as VBoxContainer
	var edit := w.body.find_child("AkoEditProfile", true, false) as Button
	if not is_instance_valid(editor) or not is_instance_valid(edit):
		return
	if not value and (editing_name() or editing_avatar()):
		if not w.native_accounts.operation.is_empty() or w.dirty:
			w.guard(func(): _set_profile_editor(false))
			return
		if editing_name():
			cancel_name_edit()
		else:
			cancel_avatar_edit()
	expanded["AkoProfileEditor"] = value
	editor.visible = value
	edit.visible = not value
	if value:
		w.shell.scroll.ensure_control_visible.call_deferred(editor.get_child(0))
		Motion.transfer_focus(editor.find_child("AkoEditName", true, false))
	else:
		Motion.transfer_focus(edit)

func profile_editor_open() -> bool:
	var editor: Control = w.body.get_node_or_null("AkoProfileEditor") if is_instance_valid(w.body) else null
	return is_instance_valid(editor) and editor.visible

func close_profile_editor() -> void:
	_set_profile_editor(false)

func reset_account_view() -> void:
	for key in ["AkoProfileEditor", "AkoAccountDetails", "AkoAudio", "StudentHelp"]:
		expanded.erase(key)

func _show_latest_badge() -> void:
	var definitions := {}
	for definition in w.data.get("achievement_catalog", []):
		definitions[definition.id] = definition
	var newest: Dictionary = {}
	for award in w.data.get("achievements", []):
		var id := str(award.get("achievement_id", ""))
		if not definitions.has(id):
			continue
		var date := str(award.get("awarded_at", ""))
		var previous_date := str(newest.get("awarded_at", ""))
		if newest.is_empty() or date > previous_date or (date == previous_date and id < str(newest.achievement_id)):
			newest = award
	if newest.is_empty():
		return
	_account_heading("Mga nakamit")
	var id := str(newest.achievement_id)
	var title := str(definitions[id].get("name", "Mga nakamit"))
	var badge := _account_row(w.body, title + "\nTingnan ang mga nakamit", w.open_progress_achievements, null, Color("eee4f8"))
	badge.name = "AkoLatestBadge"
	badge.accessibility_name = title + ". Tingnan ang mga nakamit."
	badge.custom_minimum_size.y = 60
	var artwork := Medal.badge_texture(id)
	UiIcon.button(badge, artwork if artwork else preload("res://assets/workspace/notification-icons/achievement.png"), 42)
	for state in ["normal", "pressed"]:
		badge.get_theme_stylebox(state).content_margin_right = 36
	var arrow := UiIcon.art(UiIcon.COLLAPSED, 18)
	badge.add_child(arrow)
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	arrow.offset_left = -29
	arrow.offset_right = -11
	arrow.offset_top = -9
	arrow.offset_bottom = 9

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
	choices.name = "AkoAvatarChoices"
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

func _account_heading(title: String, parent: Node = null) -> void:
	var heading := copy(parent if parent else w.body, title, 20, HOME_INK)
	heading.add_theme_font_override("font", HEADING.font("heading", 2.0))

func _account_row(parent: VBoxContainer, title: String, action: Callable, icon: Texture2D = UiIcon.COLLAPSED, fill := Color.TRANSPARENT) -> Button:
	var target: Button = w.button(title, action, true, parent)
	target.alignment = HORIZONTAL_ALIGNMENT_LEFT
	target.add_theme_font_size_override("font_size", 16)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		target.add_theme_color_override(state, HOME_INK)
	var face: StyleBoxFlat = w.shell.home_box(fill, Color("e5dac6"), 12 if fill.a > 0 else 0, 0, 8)
	if fill.a == 0:
		face.set_border_width_all(0)
		face.border_width_bottom = 1
	var held := face.duplicate() as StyleBoxFlat
	held.bg_color = Color("e8daf7")
	for state in ["normal", "hover", "disabled"]:
		target.add_theme_stylebox_override(state, face)
	for state in ["pressed", "hover_pressed"]:
		target.add_theme_stylebox_override(state, held)
	if icon:
		UiIcon.button(target, icon, 18, true)
	return target

func _account_disclosure(parent: VBoxContainer, title: String, key: String) -> VBoxContainer:
	var toggle := _account_row(parent, title, func(): pass)
	toggle.name = key + "Toggle"
	toggle.toggle_mode = true
	var contents := VBoxContainer.new()
	contents.name = key
	parent.add_child(contents)
	var update := func(value: bool):
		contents.visible = value
		toggle.icon = UiIcon.EXPANDED if value else UiIcon.COLLAPSED
	var opened: bool = expanded.get(key, false)
	toggle.set_pressed_no_signal(opened)
	update.call(opened)
	toggle.toggled.connect(func(value: bool):
		expanded[key] = value
		update.call(value))
	return contents

func _learning_settings(parent: VBoxContainer) -> void:
	_account_heading("Mga setting sa pag-aaral", parent)
	var accessibility := VBoxContainer.new()
	accessibility.add_theme_constant_override("separation", 0)
	parent.add_child(accessibility)
	var large := CheckButton.new()
	large.name = "LargerLearningText"
	large.text = "Mas malaking teksto"
	large.accessibility_name = large.text
	large.button_pressed = w.large_text
	Presentation.style_setting_switch(large, false)
	large.add_theme_font_size_override("font_size", 16)
	accessibility.add_child(large)
	accessibility.add_child(_reading_divider())
	Motion.toggle(accessibility, true).add_theme_font_size_override("font_size", 16)
	accessibility.add_child(_reading_divider())
	var audio := _account_disclosure(accessibility, "Tunog at musika", "AkoAudio")
	var audio_toggle := accessibility.get_node("AkoAudioToggle") as Button
	var sync_audio := func():
		var status := "Naka-mute" if GameAudio.muted else ("Naka-on" if GameAudio.effects_enabled or GameAudio.music_enabled else "Naka-off")
		audio_toggle.text = "Tunog at musika  ·  " + status
		audio_toggle.accessibility_name = "Tunog at musika. " + status
	GameAudio.preferences_changed.connect(sync_audio)
	audio_toggle.tree_exiting.connect(func(): GameAudio.preferences_changed.disconnect(sync_audio), CONNECT_ONE_SHOT)
	sync_audio.call()
	GameAudio.controls(w, audio)
	large.toggled.connect(func(value: bool):
		w.set_student_text_size(value)
		_size_account_controls())

func _size_account_controls() -> void:
	var choices := w.body.find_child("AkoAvatarChoices", true, false) as GridContainer
	if choices:
		choices.columns = 2 if w.large_text else 3
	for node in w.body.find_children("*", "Control", true, false):
		if node is BaseButton or node is LineEdit or node is HSlider:
			node.custom_minimum_size.y = maxf(node.custom_minimum_size.y, 48)
		if node is Button:
			node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if node is Label or node is Button or node is CheckButton or node is LineEdit:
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
	w.button("Suriin ang download / Mag-sync muli", func(): w.guard(w.retry_sync), true, status).name = "AkoSync"

