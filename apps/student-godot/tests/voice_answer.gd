extends SceneTree

const Store = preload("res://scripts/OfflineLearning.gd")
var failures := 0

class MemoryVault:
	extends RefCounted
	var saved := ""

	func loadLearning(_partition: String) -> String:
		return saved

	func saveLearning(_partition: String, content: String) -> bool:
		saved = content
		return true

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func capture(speech: Node, windows: int, amplitude := 0.0) -> void:
	var frames: PackedVector2Array = speech._frames
	var start := frames.size()
	frames.resize(start + windows * 20)
	for index in range(start, frames.size()):
		frames[index] = Vector2.ONE * amplitude
	speech._frames = frames

func run() -> void:
	var speech := root.get_node("LocalSpeech")
	speech._input_rate = 1000
	capture(speech, 100)
	check(speech._answer_endpoint() == "", "Initial quiet allows a delayed start")
	capture(speech, 1, 0.03)
	capture(speech, 20)
	check(speech._answer_endpoint() == "" and not speech._answer_has_speech, "An isolated noise burst does not start speech")
	capture(speech, 5, 0.03)
	capture(speech, 34)
	check(speech._answer_endpoint() == "" and speech._answer_has_speech, "A short answer is recognized before trailing quiet")
	capture(speech, 1)
	check(speech._answer_endpoint() == "stop", "700 ms of trailing quiet ends an answer")
	speech._frames = PackedVector2Array()
	speech._answer_offset = 0
	speech._answer_recent = 0
	speech._answer_has_speech = false
	speech._answer_quiet = 0
	capture(speech, 250)
	check(speech._answer_endpoint() == "silence", "Five seconds without speech yields a retryable capture error")
	await check_pending_voice("typed_answer")
	await check_pending_voice("spoken_answer")
	print("Voice endpoint and receipt checks, failures: ", failures)
	quit(1 if failures else 0)

func check_pending_voice(mode: String) -> void:
	var vault := MemoryVault.new()
	var store := Store.new()
	store.open(vault, "fixture", "learner")
	var lesson := {"id":"lesson","content":{"kind":"game","activities":[{"id":"voice","mode":mode,"items":[{}]}]}}
	var attempt := {"id":"attempt","lesson_id":"lesson","activity_id":"voice","kind":"assessment","state":"active","answers":[],"complete":false,"total":1}
	store.state.workspace = {"lessons":[lesson], "activity_attempts":[attempt]}
	store.online_data = store.state.workspace.duplicate(true)
	var payload := {"action":"submit_activity","lesson_id":"lesson","activity_id":"voice","attempt_id":"attempt","index":0,"response":"iba","input_method":"voice","operation_id":"voice-op"}
	store.offline = true
	check(store.queue_write(payload).get("error", {}).get("code") == "voice_online_required", "Offline recording does not enqueue a new voice answer")
	store.offline = false
	check(store.queue_write(payload).get("voice_pending", false), "An online check is journaled")
	check(store.view().activity_attempts[0].answers.is_empty(), "An unconfirmed check does not advance")
	var restored := Store.new()
	restored.open(vault, "fixture", "learner")
	restored.online_data = store.online_data
	check(restored.has_pending_voice("attempt"), "The same check remains pending after restart")
	var typed := payload.duplicate()
	typed.erase("input_method")
	check(restored.queue_write(typed).get("error", {}).get("code") == "voice_pending", "Typing cannot race an unconfirmed voice check")
	attempt.voice_retry_index = 0
	var receipt := {"voice_retry":true, "activity_attempt":attempt}
	var result := await restored.synchronize(func(body):
		return {"confirmed":true,"result":receipt} if body.action == "operation_status" else {})
	check(result.get("results", {}).get("voice-op", {}).get("voice_retry", false), "The original operation receipt is recovered")
	check(not restored.has_pending_voice("attempt") and restored.view().activity_attempts[0].voice_retry_index == 0, "Recovered retry keeps the current question and unlocks input")
	var cached_game := JSON.stringify(lesson)
	restored.state.downloads[lesson.id] = {"status":"ready","payload":cached_game,"size_bytes":cached_game.to_utf8_buffer().size(),"checksum":cached_game.sha256_text()}
	restored.offline = true
	typed.operation_id = "typed-op"
	typed.response = "hinuha"
	var offline_result := restored.queue_write(typed)
	check(offline_result.get("pending_sync", false), "Typed fallback can be saved offline for " + mode)
	if offline_result.has("activity_attempt"):
		check(offline_result.activity_attempt.answers.size() == 1 and offline_result.activity_attempt.score == null, "Offline fallback waits for server grading")
