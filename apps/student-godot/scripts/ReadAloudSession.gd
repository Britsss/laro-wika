extends Node
## Survives reader control rebuilds, but never a workspace/session exit.
signal changed
const Text = preload("res://scripts/ReadAloudText.gd")
var adapter: Node
var context := ""
var passages := PackedStringArray()
var dictating_answer := false
var short_answer := false
var passage := 0
var state := "idle"
var transcript := ""
var error_code := ""
var disclosed := false
var request_id := 0
var deadline := 0
static var _sequence := 0

func _next_request() -> void:
	_sequence += 1
	request_id = _sequence

func _ready() -> void:
	changed.connect(func(): _sync_audio(active()))
	if adapter == null:
		adapter = preload("res://scripts/FilipinoSpeech.gd").new()
	add_child(adapter)
	adapter.state_changed.connect(_on_state)
	adapter.final_transcript.connect(_on_result)
	adapter.error.connect(_on_error)

func configure(key: String, text: String) -> void:
	if key == context:
		return
	clear()
	context = key
	passages = Text.passages(text)

func active() -> bool:
	return state in ["preparing", "permission", "listening", "processing"]

func configure_answer(key: String, spoken := false) -> void:
	if dictating_answer and context == key and short_answer == spoken:
		return
	clear()
	context = key
	dictating_answer = true
	short_answer = spoken

func take_answer() -> String:
	if not dictating_answer or state != "result":
		return ""
	state = "checking"
	var answer := transcript
	transcript = ""
	return answer

func finish_answer_check(code := "") -> void:
	if state != "checking":
		return
	if code.is_empty():
		cancel()
	else:
		state = "error"
		error_code = code
		changed.emit()

func awaiting_android_permission() -> bool:
	return OS.get_name() == "Android" and state == "permission"

func request_start(workspace: Control, view: Control) -> void:
	if workspace.busy or not workspace.pending.is_empty():
		return
	if disclosed:
		start()
		return
	var key := context
	var message := "Dito mismo sa device pinoproseso ang iyong boses. Hindi iniimbak ng Laro’t Wika ang audio."
	if dictating_answer:
		message += " Ipapadala ang nakilalang salita para masuri ang iyong sagot."
	else:
		message += " Walang marka ang pagsasanay sa pagbasa."
	workspace.popup("Bago gamitin ang mikropono", message, func():
		if is_instance_valid(view) and view.is_inside_tree() and context == key:
			disclosed = true
			if not workspace.busy and workspace.pending.is_empty():
				start())

func start() -> void:
	if active() or (passages.is_empty() and not dictating_answer) or not disclosed:
		return
	_next_request()
	transcript = ""
	error_code = ""
	state = "preparing"
	deadline = Time.get_ticks_msec() + 30000
	changed.emit()
	if short_answer and adapter.has_method("start_spoken_answer"):
		adapter.start_spoken_answer(request_id)
	elif dictating_answer and adapter.has_method("start_answer"):
		adapter.start_answer(request_id)
	else:
		adapter.start(request_id)

func stop() -> void:
	if state != "listening":
		return
	_on_state(request_id, "processing")
	adapter.stop(request_id)

func cancel() -> void:
	var old := request_id
	_next_request()
	state = "idle"
	deadline = 0
	transcript = ""
	error_code = ""
	if is_instance_valid(adapter):
		adapter.cancel(old)
	changed.emit()

func clear() -> void:
	cancel()
	context = ""
	dictating_answer = false
	short_answer = false
	passages.clear()
	passage = 0

func select_passage(value: int) -> void:
	cancel()
	passage = clampi(value, 0, maxi(0, passages.size() - 1))
	changed.emit()

func _on_state(id: int, value: String) -> void:
	if id != request_id or not active() or value not in ["permission", "preparing", "listening", "processing"]:
		return
	if state == value:
		return
	state = value
	var grace_ms := 60000 if value == "permission" else 35000
	if value == "processing" and OS.get_name() == "Android":
		grace_ms = 90000
	deadline = Time.get_ticks_msec() + grace_ms
	changed.emit()

func _on_result(id: int, value: String) -> void:
	if id != request_id or not active():
		return
	if Text.tokens(value).is_empty():
		_on_error(id, "silence")
		return
	transcript = value.left(4096)
	state = "result"
	deadline = 0
	changed.emit()

func _on_error(id: int, code: String) -> void:
	if id != request_id or not active():
		return
	state = "error"
	error_code = code
	deadline = 0
	changed.emit()

func _process(_delta: float) -> void:
	if active() and deadline > 0 and Time.get_ticks_msec() >= deadline:
		var old := request_id
		adapter.cancel(old)
		_on_error(old, "timeout")
		_next_request()

func _notification(what: int) -> void:
	var desktop_background := OS.get_name() == "Windows" and what == NOTIFICATION_APPLICATION_FOCUS_OUT
	var paused := what == NOTIFICATION_APPLICATION_PAUSED and not awaiting_android_permission()
	if (desktop_background or paused) and active():
		cancel()

func _exit_tree() -> void:
	cancel()
	_sync_audio(false)

func _sync_audio(capturing: bool) -> void:
	# Keep the speech session independently loadable by the native adapter tests.
	var audio := get_node_or_null("/root/GameAudio")
	if audio:
		audio.set_microphone(capturing)
