extends Node
## Android bridge. All callbacks are deferred onto Godot's main thread.
signal state_changed(request_id: int, state: String)
signal final_transcript(request_id: int, transcript: String)
signal error(request_id: int, code: String)
var native: Object

func _ready() -> void:
	if OS.get_name() == "Android" and Engine.has_singleton("FilipinoSpeech"):
		native = Engine.get_singleton("FilipinoSpeech")
		native.connect("speech_state", _state, CONNECT_DEFERRED)
		native.connect("speech_result", _result, CONNECT_DEFERRED)
		native.connect("speech_error", _error, CONNECT_DEFERRED)

func available() -> bool:
	return native != null and native.isAvailable()

func start(request_id: int) -> void:
	if available():
		native.start(request_id)
	else:
		error.emit(request_id, "unavailable")

func stop(request_id: int) -> void:
	if native:
		native.stop(request_id)

func cancel(request_id: int) -> void:
	if native:
		native.cancel(request_id)

func _state(id: int, value: String) -> void:
	state_changed.emit(id, value)

func _result(id: int, value: String) -> void:
	final_transcript.emit(id, value)

func _error(id: int, value: String) -> void:
	error.emit(id, value)
