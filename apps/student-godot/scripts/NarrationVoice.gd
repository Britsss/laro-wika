extends RefCounted

signal playback_event(id: int, event: String)

var _android: Object
var _windows_ready := false


func speak(id: int, passage: String) -> void:
	if OS.get_name() == "Android" and Engine.has_singleton("LessonNarration"):
		if _android == null:
			_android = Engine.get_singleton("LessonNarration")
			_android.connect("playback_event", _on_event, CONNECT_DEFERRED)
		_android.speak(id, passage)
		return
	if OS.get_name() == "Windows" and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		var voice := _filipino_voice(DisplayServer.tts_get_voices())
		if not voice.is_empty():
			if not _windows_ready:
				DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_STARTED, _on_windows_event.bind("started"))
				DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, _on_windows_event.bind("finished"))
				DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_CANCELED, _on_windows_event.bind("failed"))
				_windows_ready = true
			# Godot's legacy SAPI driver wraps text in XML. OneCore takes plain text.
			var spoken := passage.xml_escape() if "\\speech\\voices\\tokens\\" in voice.to_lower() else passage
			DisplayServer.tts_speak(spoken, voice, 80, 1.0, 1.0, id)
			return
	playback_event.emit(id, "unavailable")


func stop() -> void:
	if _android != null:
		_android.stop()
	elif _windows_ready:
		DisplayServer.tts_stop()


func _on_event(id: int, event: String) -> void:
	playback_event.emit(id, event)


func _on_windows_event(id: int, event: String) -> void:
	_on_event.call_deferred(id, event)


static func _filipino_voice(voices: Array) -> String:
	var fallback := ""
	for voice in voices:
		var locale := str(voice.get("language", "")).to_lower().replace("_", "-")
		var id := str(voice.get("id", ""))
		if id.is_empty():
			continue
		if locale == "fil-ph":
			return id
		if locale.get_slice("-", 0) in ["fil", "tl", "tgl"] and fallback.is_empty():
			fallback = id
	return fallback
