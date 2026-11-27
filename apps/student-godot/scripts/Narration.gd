extends Node

signal changed

const Voice := preload("res://scripts/NarrationVoice.gd")
const CHUNK_LIMIT := 360
const SENTENCE_ENDS := ".!?…"
const SPACE := " \t\r\n"

var _voice: RefCounted = Voice.new()
var _context := ""
var _status := ""
var _chunks := PackedStringArray()
var _index := 0
var _sequence := 0
var _active_id := 0
var _timer := Timer.new()


func _ready() -> void:
	_timer.one_shot = true
	add_child(_timer)
	_timer.timeout.connect(func(): _finish("failed"))
	_voice.playback_event.connect(_on_event)
	GameAudio.preferences_changed.connect(_on_preferences)
	GameAudio.microphone_started.connect(stop)
	LocalSpeech.capture_requested.connect(stop)


func set_context(context: String) -> void:
	if context == _context:
		return
	stop()
	_context = context


func active() -> bool:
	return _active_id != 0


func message() -> String:
	return _status


func toggle(passage: String) -> void:
	if active():
		stop()
		return
	if _context.is_empty():
		return
	if GameAudio.muted:
		_finish("muted")
		return
	if GameAudio.microphone_active or LocalSpeech.narration_blocked():
		_finish("microphone")
		return
	if not GameAudio.foreground:
		return
	_chunks = split_text(passage)
	if _chunks.is_empty():
		return
	_index = 0
	GameAudio.set_narrating(true)
	_speak_chunk()


func stop() -> void:
	if active() or not _status.is_empty():
		_finish("")


func _speak_chunk() -> void:
	_sequence += 1
	_active_id = _sequence
	_status = "Inihahanda ang boses…" if _index == 0 else "Binabasa…"
	_timer.start(15.0)
	changed.emit()
	_voice.speak(_active_id, _chunks[_index])


func _on_event(id: int, event: String) -> void:
	if id != _active_id:
		return
	match event:
		"started":
			_timer.start(120.0)
			_status = "Binabasa…"
			changed.emit()
		"finished":
			_index += 1
			if _index < _chunks.size():
				_speak_chunk()
			else:
				_finish("")
		"unavailable", "failed":
			_finish(event)


func _finish(reason: String) -> void:
	var was_active := active()
	_active_id = 0
	_chunks.clear()
	_timer.stop()
	if was_active:
		_voice.stop()
	_status = {
		"unavailable": "Walang naka-install na offline na boses para sa Filipino sa device na ito.",
		"failed": "Hindi mabasa ang teksto ngayon. Subukan muli.",
		"muted": "Naka-mute ang app. Buksan ang tunog para makinig.",
		"microphone": "Tapusin muna ang paggamit ng mikropono.",
	}.get(reason, "")
	GameAudio.set_narrating(false)
	changed.emit()


func _on_preferences() -> void:
	if GameAudio.muted and active():
		_finish("muted")


func _notification(what: int) -> void:
	if is_node_ready() and what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		stop()


static func split_text(passage: String) -> PackedStringArray:
	var chunks := PackedStringArray()
	var remaining := passage.strip_edges()
	while remaining.length() > CHUNK_LIMIT:
		var sentence_end := 0
		var space_end := 0
		for position in range(1, CHUNK_LIMIT + 1):
			if remaining[position] in SPACE:
				space_end = position
				if remaining[position - 1] in SENTENCE_ENDS:
					sentence_end = position
		var boundary := sentence_end if sentence_end > 0 else space_end
		if boundary == 0:
			boundary = CHUNK_LIMIT
		chunks.append(remaining.left(boundary).strip_edges())
		remaining = remaining.substr(boundary).strip_edges()
	if not remaining.is_empty():
		chunks.append(remaining)
	return chunks
