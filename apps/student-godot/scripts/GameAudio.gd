extends Node
## Presentation only: confirmed events enter here, never score or account writes.
const UiIcon := preload("res://scripts/UiIcon.gd")
signal preferences_changed
signal cue_started(cue: String)
signal microphone_started
const SETTINGS_PATH := "user://audio.cfg"
var preferences_path := SETTINGS_PATH
const CUES := ["ui-tap", "ui-back", "page-turn", "word-reveal", "answer-correct", "answer-reflect", "reading-complete", "activity-complete"]
const MUSIC := {"entry":"bgm-account-entry", "home":"bgm-student-workspace", "game":"bgm-games", "reading":"bgm-student-workspace"}
var effects_enabled := true
var music_enabled := true
var muted := false
var effects_volume := 0.8
var music_volume := 0.5
var context := ""
var microphone_active := false
var narrating := false
var foreground := true
var seen: Dictionary = {}
var effects: Array[AudioStreamPlayer] = []
var players: Array[AudioStreamPlayer] = []
var streams: Dictionary = {}
var owner_ref: WeakRef
var ui_player: AudioStreamPlayer
var _music_context := ""
var _music_player := 0
var _fade: Tween
var _epoch := 0
var _duck_until := 0

func _ready() -> void:
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	for i in range(4):
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		effects.append(player)
	ui_player = AudioStreamPlayer.new()
	ui_player.bus = "SFX"
	add_child(ui_player)
	for i in range(2):
		var player := AudioStreamPlayer.new()
		player.bus = "Music"
		add_child(player)
		players.append(player)
	var config := ConfigFile.new()
	if config.load(preferences_path) == OK:
		effects_enabled = bool(config.get_value("audio", "effects", true))
		music_enabled = bool(config.get_value("audio", "music", music_enabled))
		muted = bool(config.get_value("audio", "muted", false))
		effects_volume = clampf(float(config.get_value("audio", "effects_volume", 0.8)), 0, 1)
		music_volume = clampf(float(config.get_value("audio", "music_volume", 0.5)), 0, 1)
	get_tree().node_added.connect(_added)
	_mix()

func set_preference(key: String, value: Variant, persist := true) -> void:
	match key:
		"effects": effects_enabled = bool(value)
		"music": music_enabled = bool(value)
		"muted": muted = bool(value)
		"effects_volume": effects_volume = clampf(float(value), 0, 1)
		"music_volume": music_volume = clampf(float(value), 0, 1)
		_: return
	if persist:
		var config := ConfigFile.new()
		var values := {"effects":effects_enabled, "music":music_enabled, "muted":muted, "effects_volume":effects_volume, "music_volume":music_volume}
		for entry in values:
			config.set_value("audio", entry, values[entry])
		config.save(preferences_path)
	if muted or not effects_enabled:
		_epoch += 1
		_stop_effects()
	_mix()
	_sync_music()
	preferences_changed.emit()

func _mix() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(0.0001, effects_volume)) - 8)
	var duck := 18.0 if narrating else (6.0 if Time.get_ticks_msec() < _duck_until else 0.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, music_volume)) - 6 - duck)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), muted or not effects_enabled or effects_volume <= 0 or microphone_active or not foreground)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), muted or not music_enabled or microphone_active or not foreground or context.is_empty())

func set_context(value: String, workspace: Node = null) -> void:
	owner_ref = weakref(workspace) if workspace != null else null
	if context != value:
		_epoch += 1
	if value in ["", "entry"]:
		_stop_effects(false)
	context = value
	_mix()
	_sync_music()

func end_session() -> void:
	set_context("")
	seen.clear()

func set_microphone(value: bool) -> void:
	microphone_active = value
	if value:
		microphone_started.emit()
		_epoch += 1
		_stop_effects()
	_mix()
	_sync_music()

func set_narrating(value: bool) -> void:
	narrating = value
	_mix()

func _stream(cue: String) -> AudioStream:
	if not streams.has(cue):
		var source := load("res://assets/audio/" + cue + ".wav") as AudioStreamWAV
		if source == null:
			return null
		if cue.begins_with("bgm-"):
			source.loop_mode = AudioStreamWAV.LOOP_FORWARD
			source.loop_begin = 0
			source.loop_end = roundi(source.get_length() * source.mix_rate)
		streams[cue] = source
	return streams[cue]

func audible() -> bool:
	return not context.is_empty() and not muted and foreground and not microphone_active

func play_cue(cue: String) -> void:
	var ui := cue in ["ui-tap", "ui-back"]
	var allowed := not muted and foreground and not microphone_active
	if not allowed or (not ui and context in ["", "entry"]) or not effects_enabled or effects_volume <= 0 or cue not in CUES:
		return
	if ui:
		ui_player.stream = _stream(cue)
		ui_player.play()
		cue_started.emit(cue)
		return
	var player: AudioStreamPlayer = null
	for candidate in effects:
		if not candidate.playing:
			player = candidate
			break
	if player == null:
		player = effects[0]
		player.stop()
	player.stream = _stream(cue)
	player.play()
	cue_started.emit(cue)
	if cue not in ["ui-tap", "ui-back", "page-turn"]:
		_duck_until = Time.get_ticks_msec() + 1700
		_mix()

func confirmed(payload: Dictionary, response: Dictionary, already_complete := false) -> void:
	if response.has("error"):
		return
	var action: String = payload.get("action", "")
	var cue := ""
	var key := ""
	var complete := false
	var completion_key := ""
	if action in ["answer", "submit_activity"]:
		var result: Dictionary = response.get("attempt" if action == "answer" else "activity_attempt", {})
		var answers: Array = result.get("answers", [])
		if answers.is_empty():
			return
		key = "%s:%s:%s" % [action, result.get("id", ""), payload.get("index", answers.size()-1)]
		var answer: Dictionary = answers.back()
		if answer.has("correct"):
			cue = "answer-correct" if answer.correct else "answer-reflect"
		elif answer.get("timeout", false):
			cue = "answer-reflect"
		complete = result.get("complete", false)
		completion_key = "complete:" + str(result.get("id", ""))
	elif action == "reading" and response.get("reading", {}).get("complete", false) and not already_complete:
		key = "reading:" + str(payload.get("lesson_id", ""))
		cue = "reading-complete"
	else:
		return
	if seen.has(key):
		return
	seen[key] = true
	# Consume even silent events: toggling audio must never replay old results.
	if not cue.is_empty():
		play_cue(cue)
	if complete and not seen.has(completion_key):
		seen[completion_key] = true
		var epoch := _epoch
		if not cue.is_empty() and audible() and effects_enabled:
			await get_tree().create_timer(_stream(cue).get_length() + 0.05).timeout
		if epoch == _epoch:
			play_cue("activity-complete")

func _stop_effects(stop_ui := true) -> void:
	if stop_ui and is_instance_valid(ui_player):
		ui_player.stop()
	for player in effects:
		player.stop()

func _sync_music() -> void:
	if players.is_empty():
		return
	var desired: String = MUSIC.get(context, "") if audible() and music_enabled and music_volume > 0 else ""
	if desired == _music_context:
		return
	if _fade and _fade.is_valid():
		_fade.kill()
	_music_context = desired
	if desired.is_empty():
		for player in players:
			if player.playing:
				player.stream_paused = true
		return
	# Resume the same context after mute/capture/backgrounding, without restarting.
	for i in range(players.size()):
		if (players[i].playing or players[i].stream_paused) and players[i].has_meta("track") and players[i].get_meta("track") == desired:
			_music_player = i
			players[i].stream_paused = false
			players[i].volume_db = 0
			players[1-i].stop()
			return
	var previous := players[_music_player]
	_music_player = 1 - _music_player
	var next := players[_music_player]
	next.stop()
	next.stream = _stream(desired)
	next.set_meta("track", desired)
	next.volume_db = -60
	next.stream_paused = false
	next.play()
	_fade = create_tween().set_parallel()
	_fade.tween_property(next, "volume_db", 0.0, 0.6)
	_fade.tween_property(previous, "volume_db", -60.0, 0.6)
	_fade.chain().tween_callback(previous.stop)

# Factories and dynamic controls can override metadata for their semantic action.
func tag_button(button: Button) -> void:
	if button.has_meta("audio_cue"):
		return
	var caption := button.text.strip_edges().trim_prefix("←").strip_edges()
	if caption.begins_with("Bumalik") or caption in ["Kanselahin", "Isara", "Close", "Back", "Return"]:
		button.set_meta("audio_cue", "ui-back")

func _added(node: Node) -> void:
	if node is Button and not node.has_meta("audio_bound"):
		tag_button(node)
		node.set_meta("audio_bound", true)
		# Play before handlers that disable, free or rebuild the activated control.
		var handlers: Array = node.pressed.get_connections()
		for handler in handlers:
			node.pressed.disconnect(handler.callable)
		node.pressed.connect(_button_pressed.bind(weakref(node)))
		for handler in handlers:
			node.pressed.connect(handler.callable, handler.flags)

func _button_pressed(reference: WeakRef) -> void:
	var target := reference.get_ref() as Button
	if target == null or target.disabled or target.get_meta("audio_silent", false):
		return
	play_cue(str(target.get_meta("audio_cue", "ui-tap")))

func _process(_delta: float) -> void:
	if owner_ref != null and (owner_ref.get_ref() == null or not owner_ref.get_ref().is_inside_tree()):
		set_context("")
	if _duck_until > 0 and Time.get_ticks_msec() >= _duck_until:
		_duck_until = 0
		_mix()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		foreground = false
		_epoch += 1
		_stop_effects()
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		foreground = true
	else:
		return
	if is_inside_tree() and not players.is_empty():
		_mix()
		_sync_music()

func controls(workspace, parent: VBoxContainer) -> void:
	parent.add_child(workspace.text_label("Naka-save sa device na ito.", 23))
	for entry in [["muted", "I-mute ang lahat"], ["effects", "Mga tunog ng laro"], ["music", "Musika sa background"]]:
		var toggle: Button = workspace.button(entry[1], func(): pass, true, parent)
		toggle.name = "Audio_" + str(entry[0])
		toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
		toggle.set_meta("audio_silent", true)
		toggle.toggle_mode = true
		toggle.toggled.connect(func(value: bool): set_preference(entry[0], value))
		var sync := func():
			var enabled: bool = {"effects":effects_enabled, "music":music_enabled, "muted":muted}[entry[0]]
			toggle.set_pressed_no_signal(enabled)
			toggle.text = entry[1] + (" · naka-on" if enabled else " · naka-off")
			UiIcon.button(toggle, UiIcon.CHECK if enabled else UiIcon.UNSELECTED)
			toggle.accessibility_name = toggle.text
			var surface: StyleBoxFlat = workspace.shell.home_box(Color("efe5f8") if enabled else Color("fffdf6"), Color("9e80bd") if enabled else Color("d9cbb5"), 12, 0, 10)
			for state in ["normal", "hover", "pressed", "hover_pressed"]:
				toggle.add_theme_stylebox_override(state, surface)
		sync.call()
		preferences_changed.connect(sync)
		toggle.tree_exiting.connect(func(): preferences_changed.disconnect(sync), CONNECT_ONE_SHOT)
	for entry in [["effects_volume", "Lakas ng mga tunog", effects_volume], ["music_volume", "Lakas ng musika", music_volume]]:
		_volume_control(parent, workspace.text_label("", 24), entry[0], entry[1], entry[2], false)

func interface_controls(workspace, parent: VBoxContainer) -> void:
	_interface_switch(workspace, parent, "TeacherInterfaceSounds", "Mga tunog ng interface", "effects")
	var caption: Label = workspace.shell.home_text("", 18 if workspace.large_text else 15, Color("625842"))
	var volume := _volume_control(parent, caption, "effects_volume", "Lakas ng tunog", effects_volume, true)
	volume.focus_entered.connect(func(): workspace.shell._reveal_home_focus.call_deferred(volume))
	_interface_switch(workspace, parent, "TeacherMuteAudio", "I-mute ang lahat", "muted")

func _interface_switch(workspace, parent: VBoxContainer, name: String, title: String, key: String) -> void:
	var toggle := CheckButton.new()
	toggle.name = name
	toggle.text = title
	toggle.accessibility_name = title
	toggle.custom_minimum_size.y = 48
	Presentation.style_setting_switch(toggle, true)
	toggle.add_theme_font_size_override("font_size", 19 if workspace.large_text else 16)
	parent.add_child(toggle)
	toggle.focus_entered.connect(func(): workspace.shell._reveal_home_focus.call_deferred(toggle))
	var sync := func(): toggle.set_pressed_no_signal(muted if key == "muted" else effects_enabled)
	sync.call()
	toggle.toggled.connect(func(value: bool): set_preference(key, value))
	preferences_changed.connect(sync)
	toggle.tree_exiting.connect(func(): preferences_changed.disconnect(sync), CONNECT_ONE_SHOT)

func _volume_control(parent: VBoxContainer, caption: Label, key: String, title: String, value: float, teacher: bool) -> HSlider:
	var slider := HSlider.new()
	Presentation.style_setting_slider(slider, teacher)
	slider.name = "Audio_" + key
	slider.accessibility_name = title
	slider.min_value = 0
	slider.max_value = 1
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size.y = 48
	slider.add_to_group("workspace_targets")
	parent.add_child(caption)
	parent.add_child(slider)
	var update := func(level: float): caption.text = title + ": " + str(roundi(level * 100)) + "%"
	update.call(value)
	slider.value_changed.connect(func(level: float):
		set_preference(key, level)
		update.call(level))
	return slider

func mute_button(parent: Control, pixel_layout := false) -> void:
	var control := Button.new()
	control.name = "QuickMute"
	control.set_meta("audio_silent", true)
	control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	control.custom_minimum_size.y = 44 if pixel_layout else 72
	if not pixel_layout:
		control.add_to_group("workspace_targets")
	control.add_theme_font_override("font", preload("res://scripts/Typography.gd").font("button", 2.0))
	control.add_theme_font_size_override("font_size", 16 if pixel_layout else 26)
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("fffaf0")
	surface.border_color = Color("b9a4cc")
	surface.set_border_width_all(2)
	surface.set_corner_radius_all(16)
	surface.set_content_margin_all(12)
	control.add_theme_stylebox_override("normal", surface)
	control.add_theme_stylebox_override("hover", surface)
	var pressed := surface.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("eee0f8")
	control.add_theme_stylebox_override("pressed", pressed)
	var focus := surface.duplicate() as StyleBoxFlat
	focus.bg_color = Color.TRANSPARENT
	focus.border_color = Color("a16b16")
	control.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		control.add_theme_color_override(state, Color("55406e"))
	var sync := func():
		control.text = "Ibalik ang tunog" if muted else "I-mute ang lahat"
		control.accessibility_name = control.text
	sync.call()
	control.pressed.connect(func(): set_preference("muted", not muted))
	preferences_changed.connect(sync)
	control.tree_exiting.connect(func(): preferences_changed.disconnect(sync), CONNECT_ONE_SHOT)
	parent.add_child(control)
