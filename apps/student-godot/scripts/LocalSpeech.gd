extends Node
## The worker outlives individual workspaces so cancelling never blocks navigation.
signal state_changed(request_id: int, state: String)
signal final_transcript(request_id: int, transcript: String)
signal error(request_id: int, code: String)
signal capture_requested

const MODEL_PATH := "res://addons/local_speech/bin/ggml-base-q5_1.bin"
const SpeechText = preload("res://scripts/ReadAloudText.gd")
const RECORD_AUDIO := "android.permission.RECORD_AUDIO"
const CAPTURE_SECONDS := 30
const INPUT_TIMEOUT_MS := 2000
const MODEL_RATE := 16000
const AUDIO_ENERGY_THRESHOLD := 0.000004
const ANSWER_CAPTURE_SECONDS := 10
const ANSWER_MODEL_CONTEXT := 1024
const ANSWER_WINDOW_MS := 20
const ANSWER_ONSET_WINDOWS := 8
const ANSWER_MIN_LOUD_WINDOWS := 5
const ANSWER_INITIAL_QUIET_WINDOWS := 250
const ANSWER_TRAILING_QUIET_WINDOWS := 35

var _request_id := -1
var _permission_id := -1
var _android_paused := false
var _start_on_resume := false
var _input_open := false
var _android_microphone: Object
var _input_rate := 0
var _frames := PackedVector2Array()
var _frame_limit := 0
var _recorded_until := 0
var _input_deadline := 0
var _worker: Thread
var _recognizer: Node
var _answer_capture := false
var _short_answer := false
var _answer_offset := 0
var _answer_recent := 0
var _answer_has_speech := false
var _answer_quiet := 0


func _ready() -> void:
	set_process(false)
	if OS.get_name() == "Android":
		# Run on the CPU across Android GPU vendors.
		ProjectSettings.set_setting("audio/input/transcribe/use_gpu", false)
		if Engine.has_singleton("AndroidMicrophone"):
			_android_microphone = Engine.get_singleton("AndroidMicrophone")
		get_tree().on_request_permissions_result.connect(_on_permission_result)


func available() -> bool:
	var can_capture := OS.get_name() == "Windows" or _android_microphone != null
	return can_capture and ClassDB.class_exists("SpeechToText") and FileAccess.file_exists(MODEL_PATH)

func narration_blocked() -> bool:
	return _request_id >= 0 or _permission_id >= 0


func start(id: int, answer_capture := false, short_answer := false) -> void:
	if not available():
		error.emit(id, "unavailable")
		return
	if _request_id >= 0 or _worker != null or _permission_id >= 0:
		error.emit(id, "busy")
		return
	_request_id = id
	_answer_capture = answer_capture
	_short_answer = short_answer
	capture_requested.emit()
	if OS.get_name() == "Android" and RECORD_AUDIO not in OS.get_granted_permissions():
		_permission_id = id
		state_changed.emit(id, "permission")
		if _request_id != id:
			_permission_id = -1
		elif OS.request_permission(RECORD_AUDIO):
			_permission_id = -1
			_open_input(id)
		return
	_open_input(id)


func _on_permission_result(permission: String, granted: bool) -> void:
	if permission != RECORD_AUDIO:
		return
	var id := _permission_id
	_permission_id = -1
	if id < 0 or _request_id != id:
		return
	if granted:
		_open_input(id)
	else:
		_fail(id, "permission")


func _open_input(id: int) -> void:
	if _request_id != id:
		return
	if _android_paused:
		_start_on_resume = true
		return
	if _android_microphone != null:
		_input_rate = _android_microphone.startCapture()
		_input_open = _input_rate > 0
	elif AudioServer.set_input_device_active(true) == OK:
		_input_open = true
		_input_rate = roundi(AudioServer.get_input_mix_rate())
	else:
		_input_rate = 0
	if _input_rate <= 0:
		_fail(id, "audio")
		return
	var now := Time.get_ticks_msec()
	_input_deadline = now + INPUT_TIMEOUT_MS
	var seconds := ANSWER_CAPTURE_SECONDS if _answer_capture else CAPTURE_SECONDS
	_recorded_until = now + seconds * 1000
	_frame_limit = _input_rate * seconds
	_frames.clear()
	_answer_offset = 0
	_answer_recent = 0
	_answer_has_speech = false
	_answer_quiet = 0
	set_process(true)
	state_changed.emit(id, "listening")


func stop(id: int) -> void:
	if _request_id != id or not _input_open:
		return
	_drain_capture()
	_close_input()
	var recorded := _frames
	_frames = PackedVector2Array()
	_begin_transcription(id, recorded, _input_rate)


func cancel(id: int) -> void:
	if _request_id == id:
		_reset_request()
		set_process(_worker != null)


func _process(_delta: float) -> void:
	if _worker != null:
		if not _worker.is_alive():
			var result: Dictionary = _worker.wait_to_finish()
			_worker = null
			_recognizer = result.get("recognizer", _recognizer)
			var id := _request_id
			_reset_request()
			set_process(false)
			if id >= 0:
				if result.has("transcript"):
					final_transcript.emit(id, result.transcript)
				else:
					error.emit(id, result.code)
		return
	if _request_id < 0:
		return
	_drain_capture()
	var now := Time.get_ticks_msec()
	if _frames.is_empty() and now >= _input_deadline:
		_fail(_request_id, "audio")
	elif _answer_capture and _input_open:
		match _answer_endpoint():
			"silence": _fail(_request_id, "silence")
			"stop":
				if _short_answer and OS.is_debug_build():
					print("SPOKEN_ANSWER id=%d auto_stop_at_ms=%d quiet_ms=%d" % [_request_id, now, _answer_quiet * ANSWER_WINDOW_MS])
				stop(_request_id)
			_:
				if now >= _recorded_until or _frames.size() >= _frame_limit:
					if _answer_has_speech:
						stop(_request_id)
					else:
						_fail(_request_id, "silence")
	elif _frames.size() >= _frame_limit or now >= _recorded_until:
		stop(_request_id)


func _drain_capture() -> void:
	var remaining := _frame_limit - _frames.size()
	if remaining <= 0:
		return
	if _android_microphone != null:
		var pcm: PackedByteArray = _android_microphone.readCapture(remaining)
		for offset in range(0, pcm.size(), 2):
			var sample := pcm.decode_s16(offset) / 32768.0
			_frames.append(Vector2(sample, sample))
	else:
		var count := mini(AudioServer.get_input_frames_available(), remaining)
		if count > 0:
			_frames.append_array(AudioServer.get_input_frames(count))


func _answer_endpoint() -> String:
	var window := maxi(1, roundi(_input_rate * ANSWER_WINDOW_MS / 1000.0))
	while _answer_offset + window <= _frames.size():
		var energy := 0.0
		for i in range(_answer_offset, _answer_offset + window):
			var sample := (_frames[i].x + _frames[i].y) * 0.5
			energy += sample * sample
		_answer_offset += window
		var loud := energy / window > AUDIO_ENERGY_THRESHOLD
		if not _answer_has_speech:
			_answer_recent = ((_answer_recent << 1) | int(loud)) & ((1 << ANSWER_ONSET_WINDOWS) - 1)
			var loud_windows := 0
			for bit in range(ANSWER_ONSET_WINDOWS):
				loud_windows += (_answer_recent >> bit) & 1
			_answer_has_speech = loud_windows >= ANSWER_MIN_LOUD_WINDOWS
			if not _answer_has_speech and _answer_offset >= window * ANSWER_INITIAL_QUIET_WINDOWS:
				return "silence"
		else:
			_answer_quiet = 0 if loud else _answer_quiet + 1
			if _answer_quiet >= ANSWER_TRAILING_QUIET_WINDOWS:
				return "stop"
	return ""


func _begin_transcription(id: int, recorded: PackedVector2Array, input_rate: int) -> void:
	if recorded.is_empty():
		_fail(id, "audio")
		return
	_worker = Thread.new()
	if _worker.start(_transcribe.bind(recorded, input_rate, _recognizer, _short_answer, id)) != OK:
		_worker = null
		_fail(id, "recognizer")
		return
	set_process(true)
	state_changed.emit(id, "processing")


func _fail(id: int, code: String) -> void:
	cancel(id)
	error.emit(id, code)


func _reset_request() -> void:
	_request_id = -1
	_answer_capture = false
	_short_answer = false
	_start_on_resume = false
	_close_input()
	_frames.clear()


func _close_input() -> void:
	if _input_open:
		if _android_microphone != null:
			_android_microphone.stopCapture()
		else:
			AudioServer.set_input_device_active(false)
		_input_open = false


static func _transcribe(recorded: PackedVector2Array, input_rate: int, engine: Node, short_answer: bool, id: int) -> Dictionary:
	var samples := _to_model_samples(recorded, input_rate)
	if not _contains_audio(samples):
		return {"code": "silence"}
	var debug_timing := short_answer and OS.is_debug_build()
	var init_ms := 0
	if engine == null:
		var init_start := Time.get_ticks_msec()
		engine = ClassDB.instantiate("SpeechToText") as Node
		if engine == null:
			return {"code": "unavailable"}
		var model := load(MODEL_PATH)
		if model == null:
			engine.free()
			return {"code": "unavailable"}
		engine.set("language", ClassDB.class_get_integer_constant("SpeechToText", "Tagalog"))
		engine.set("language_model", model)
		init_ms = Time.get_ticks_msec() - init_start
		if _recognizer_failed(engine):
			engine.free()
			return {"code": "recognizer"}
	var audio_context := ANSWER_MODEL_CONTEXT if short_answer else 0
	var transcribe_start := Time.get_ticks_msec()
	var result := _recognize(engine, samples, audio_context)
	var used_full_window := audio_context > 0 and SpeechText.tokens(result.get("transcript", "")).is_empty()
	if used_full_window:
		result = _recognize(engine, samples, 0)
	if debug_timing:
		var now := Time.get_ticks_msec()
		print("SPOKEN_ANSWER id=%d decoded_at_ms=%d model_init_ms=%d decode_ms=%d full_window_retry=%s" % [id, now, init_ms, now - transcribe_start, used_full_window])
	result.recognizer = engine
	return result


static func _recognize(engine: Node, samples: PackedFloat32Array, audio_context: int) -> Dictionary:
	var tokens: Array = engine.call("transcribe", samples, "", audio_context)
	if _recognizer_failed(engine):
		return {"code": "recognizer"}
	var transcript := "" if tokens.is_empty() else str(tokens[0]).strip_edges().left(4096)
	return {"code": "silence"} if transcript.is_empty() else {"transcript": transcript}


static func _recognizer_failed(engine: Node) -> bool:
	return engine.has_method("get_last_error") and not str(engine.call("get_last_error")).is_empty()


static func _to_model_samples(frames: PackedVector2Array, input_rate: int) -> PackedFloat32Array:
	# The microphone and playback device may run at different sample rates.
	var ratio := float(input_rate) / MODEL_RATE
	var samples := PackedFloat32Array()
	samples.resize(floori(frames.size() / ratio))
	for index in samples.size():
		var start := index * ratio
		var end := (index + 1) * ratio
		var weighted := 0.0
		for source in range(floori(start), mini(ceili(end), frames.size())):
			var frame := frames[source]
			var overlap := minf(end, source + 1.0) - maxf(start, source)
			weighted += (frame.x + frame.y) * 0.5 * overlap
		samples[index] = weighted / ratio
	return samples


static func _contains_audio(samples: PackedFloat32Array) -> bool:
	# Require more than a short click or a silent input before running the model.
	var loud_windows := 0
	const WINDOW := MODEL_RATE / 50
	for offset in range(0, samples.size() - WINDOW + 1, WINDOW):
		var energy := 0.0
		for index in range(offset, offset + WINDOW):
			energy += samples[index] * samples[index]
		if energy / WINDOW > AUDIO_ENERGY_THRESHOLD:
			loud_windows += 1
			if loud_windows >= 5:
				return true
	return false


func _exit_tree() -> void:
	_reset_request()
	if _worker != null:
		var result: Dictionary = _worker.wait_to_finish()
		_recognizer = result.get("recognizer", _recognizer)
		_worker = null
	if _recognizer != null:
		_recognizer.free()
		_recognizer = null


func _notification(what: int) -> void:
	if OS.get_name() != "Android":
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_android_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_android_paused = false
		if _start_on_resume:
			_start_on_resume = false
			_open_input.call_deferred(_request_id)
