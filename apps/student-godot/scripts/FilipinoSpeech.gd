extends Node
## Keeps workspace-specific callbacks separate from the persistent Whisper worker.
signal state_changed(request_id: int, state: String)
signal final_transcript(request_id: int, transcript: String)
signal error(request_id: int, code: String)
var local_speech: Node

func _ready() -> void:
	local_speech = get_node("/root/LocalSpeech")
	local_speech.state_changed.connect(state_changed.emit)
	local_speech.final_transcript.connect(final_transcript.emit)
	local_speech.error.connect(error.emit)

func available() -> bool:
	return local_speech.available()

func start(request_id: int) -> void:
	local_speech.start(request_id)

func start_answer(request_id: int) -> void:
	local_speech.start(request_id, true)

func start_spoken_answer(request_id: int) -> void:
	local_speech.start(request_id, true, true)

func stop(request_id: int) -> void:
	local_speech.stop(request_id)

func cancel(request_id: int) -> void:
	if is_instance_valid(local_speech):
		local_speech.cancel(request_id)
