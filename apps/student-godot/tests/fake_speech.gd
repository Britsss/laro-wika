extends Node
signal state_changed(request_id: int, state: String)
signal final_transcript(request_id: int, transcript: String)
signal error(request_id: int, code: String)
var supported := true
var started := -1
var cancelled := -1
var stopped := -1
var cancellations: Array[int] = []
func available() -> bool:
	return supported
func start(id: int) -> void:
	started = id
	state_changed.emit(id, "permission")
func stop(id: int) -> void:
	stopped = id
func cancel(id: int) -> void:
	cancelled = id
	cancellations.append(id)
