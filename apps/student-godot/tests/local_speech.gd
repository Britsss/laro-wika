extends SceneTree
## Run with -- <PCM16 WAV path> <expected words>.
const Text = preload("res://scripts/ReadAloudText.gd")
var events: Array[Dictionary] = []


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		fail("Provide a Filipino PCM16 WAV and the words expected in the transcript.")
		return
	var speech := root.get_node("LocalSpeech")
	if not speech.available():
		fail("Run setup-whisper.ps1 before this acceptance check.")
		return
	ProjectSettings.set_setting("audio/input/transcribe/use_gpu", false)
	var clip := AudioStreamWAV.load_from_file(args[0], {"force/8_bit": false, "edit/trim": false})
	if clip == null or clip.format != AudioStreamWAV.FORMAT_16_BITS:
		fail("The acceptance clip must be a PCM16 WAV.")
		return
	var frames := to_input_frames(clip)
	speech.final_transcript.connect(func(id: int, value: String): events.append({"id": id, "transcript": value}))
	speech.error.connect(func(id: int, code: String): events.append({"id": id, "code": code}))

	speech._request_id = 10
	speech._permission_id = 10
	speech._on_permission_result("android.permission.RECORD_AUDIO", false)
	if events != [{"id": 10, "code": "permission"}] or speech._request_id != -1:
		fail("Denied microphone permission did not release the request.")
		return
	events.clear()
	speech._request_id = 11
	speech._permission_id = 11
	speech.cancel(11)
	speech._on_permission_result("android.permission.RECORD_AUDIO", true)
	if not events.is_empty() or speech._input_open or speech._permission_id != -1:
		fail("Late microphone permission started a cancelled request.")
		return

	speech._request_id = 1
	speech._begin_transcription(1, frames, clip.mix_rate)
	speech.cancel(1)
	if not await worker_finishes(speech) or not events.is_empty():
		fail("Cancelled transcription emitted a result or failed to finish.")
		return

	speech._request_id = 2
	speech._begin_transcription(2, frames, clip.mix_rate)
	if not await worker_finishes(speech) or events.size() != 1 or events[0].id != 2:
		fail("Retry failed to emit exactly one result.")
		return
	var heard := " ".join(Text.tokens(str(events[0].get("transcript", ""))))
	if not heard.contains(" ".join(Text.tokens(args[1]))):
		fail("Expected words were missing from the recorded sample. Result: " + str(events[0]))
		return

	var silence := PackedVector2Array()
	silence.resize(clip.mix_rate)
	speech._request_id = 3
	speech._begin_transcription(3, silence, clip.mix_rate)
	if not await worker_finishes(speech) or events.size() != 2 or events[1] != {"id": 3, "code": "silence"}:
		fail("Silence did not produce the expected error.")
		return
	speech._request_id = 4
	speech._short_answer = true
	speech._begin_transcription(4, frames, clip.mix_rate)
	if not await worker_finishes(speech) or events.size() != 3 or events[2].id != 4:
		fail("Spoken-answer recognition did not return exactly one result.")
		return
	var short_answer := " ".join(Text.tokens(str(events[2].get("transcript", ""))))
	if not short_answer.contains(" ".join(Text.tokens(args[1]))):
		fail("The shorter audio window lost expected words from the recorded sample. Result: " + str(events[2]))
		return
	print("Local Whisper: recorded Filipino, short answers, permission handling, cancellation, retry and silence passed.")
	quit(0)


func worker_finishes(speech: Node) -> bool:
	var deadline := Time.get_ticks_msec() + 35000
	while speech._worker != null and Time.get_ticks_msec() < deadline:
		await process_frame
	return speech._worker == null


func to_input_frames(clip: AudioStreamWAV) -> PackedVector2Array:
	var bytes := clip.data
	var stride := 4 if clip.stereo else 2
	var input_count := floori(float(bytes.size()) / stride)
	var frames := PackedVector2Array()
	frames.resize(input_count)
	for index in frames.size():
		var offset := index * stride
		var left := bytes.decode_s16(offset) / 32768.0
		var right := bytes.decode_s16(offset + 2) / 32768.0 if clip.stereo else left
		frames[index] = Vector2(left, right)
	return frames


func fail(message: String) -> void:
	push_error(message)
	quit(1)
