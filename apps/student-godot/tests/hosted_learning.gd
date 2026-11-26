extends SceneTree
## Opt-in native HTTP acceptance. Controlled teacher; fictional class/student only.
var checks := 0
var failures: Array[String] = []
var backend
var state: Dictionary = {}
var operations: Array = []
var run_file := ""
var report_file := ""

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures.append(message)
	return value

func uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0,8),hex.substr(8,4),hex.substr(12,4),hex.substr(16,4),hex.substr(20,12)]

func write_state() -> void:
	state.operations = operations
	FileAccess.open(run_file,FileAccess.WRITE).store_string(JSON.stringify(state,"  "))

func result() -> void:
	var report := {"checks":checks,"failures":failures,"project":"wsyzvaukhyclkjtyjezr","hosted_native_http":true,"physical_android":false,"manual_native_ui":false,"two_teacher_isolation":false,"otp_flow_verified":false,"teacher_confirmation":state.get("teacher_confirmation","pending"),"class_id":state.get("class_id",""),"lesson_id":state.get("lesson_id","")}
	FileAccess.open(report_file,FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print(JSON.stringify({"checks":checks,"failures":failures,"hosted_native_http":true,"physical_android":false}))
	quit(0 if failures.is_empty() else 1)

func failed(response: Dictionary, step: String) -> bool:
	if not check(not response.has("error"),step):
		result()
		return true
	return false

func learning(action: String, extra: Dictionary = {}) -> Dictionary:
	var payload := {"action":action,"lesson_id":state.lesson_id,"class_id":state.class_id,"operation_id":uuid()}
	payload.merge(extra,true)
	operations.append({"action":action,"operation_id":payload.operation_id})
	write_state()
	return await backend.learning(payload)

func account(payload: Dictionary) -> Dictionary:
	operations.append({"action":payload.action,"operation_id":payload.get("operation_id","")})
	write_state()
	return await backend.account(payload)

func run() -> void:
	await process_frame
	backend = root.get_node("Backend")
	if OS.has_feature("template") or backend.fixture_mode or not "--hosted-reviewed" in OS.get_cmdline_user_args() or backend.base_url != "https://wsyzvaukhyclkjtyjezr.supabase.co":
		quit(1)
		return
	run_file = ProjectSettings.globalize_path("res://../../.local/hosted-native-run.json")
	report_file = ProjectSettings.globalize_path("res://../../output/grade6/native-hosted-journey.json")
	if FileAccess.file_exists(run_file):
		print("A hosted native run already exists. Inspect its operations before retrying; no writes were replayed.")
		quit(1)
		return
	var private_teacher: Variant = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../.local/teacher-verification.json")))
	var existing_confirmed := "--existing-confirmed-teacher" in OS.get_cmdline_user_args()
	if not private_teacher is Dictionary or not private_teacher.get("email") is String or not private_teacher.get("password") is String:
		print("Configure the private controlled teacher credentials before running this journey.")
		quit(1)
		return
	if not private_teacher.has("verified_at") and not existing_confirmed:
		print("Verify the controlled teacher's email, or explicitly select an existing server-confirmed teacher. Neither option establishes OTP acceptance here.")
		quit(1)
		return
	var content: Variant = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../output/grade6/native-test-content.json")))
	if not content is Dictionary or not content.get("activities") is Array or content.activities.size() != 8:
		print("Generate the eight-mode QA content before starting a hosted run.")
		quit(1)
		return
	state = {"run_id":uuid(),"started_at":Time.get_datetime_string_from_system(true),"class_id":"","lesson_id":uuid()}
	write_state()
	var response: Dictionary = await backend.login_teacher(private_teacher.email,private_teacher.password)
	if failed(response,"native hosted teacher sign-in"):
		return
	# login_teacher calls onboard_teacher, which requires server-confirmed email.
	# A local timestamp or this opt-in flag cannot confirm an Auth identity.
	state.teacher_confirmation = "server-confirmed sign-in and teacher onboarding"
	write_state()
	var cid := uuid()
	response = await account({"action":"create_class","name":"QA Filipino 6 · "+str(state.run_id).substr(0,8),"operation_id":cid})
	if failed(response,"native hosted fictional class creation"):
		return
	state.class_id = response.class.id
	var code: String = response.class.code
	write_state()
	content.title = "QA fictional eight-mode acceptance · "+str(state.run_id).substr(0,8)
	response = await learning("save_draft",{"version":0,"content":content})
	if failed(response,"native hosted eight-mode draft"):
		return
	response = await learning("publish",{"version":1})
	if failed(response,"native hosted immutable publication"):
		return
	var batch := uuid()
	var username := "qa."+str(state.run_id).substr(0,8)
	response = await account({"action":"prepare_roster","class_id":cid,"operation_id":batch,"rows":[{"username":username,"first_name":"Kathang-isip","last_name":"QA Student"}]})
	if failed(response,"native hosted fictional roster reservation"):
		return
	response = await account({"action":"process_roster","operation_id":batch})
	if failed(response,"native hosted fictional student provisioning"):
		return
	response = await account({"action":"take_credentials","operation_id":batch})
	if failed(response,"native hosted one-time credential handoff"):
		return
	var temporary: String = response.credentials[0].temporary_password
	await backend.logout()
	response = await backend.login_student(username,temporary)
	if failed(response,"native hosted student username sign-in"):
		return
	check(backend.profile.get("must_change_password",false),"first password change is required")
	response = await backend.change_password(temporary,"Fictional!"+uuid())
	temporary = ""
	if failed(response,"native hosted password replacement"):
		return
	response = await account({"action":"join_class","code":code})
	if failed(response,"native hosted class confirmation"):
		return
	response = await backend.load_profile()
	if failed(response,"native hosted enrolled profile"):
		return
	response = await learning("reading",{"page":0,"complete":true})
	if failed(response,"native hosted reading completion"):
		return
	for a in content.activities:
		response = await learning("start_activity",{"activity_id":a.id,"practice":false})
		if failed(response,"native hosted start "+a.mode):
			return
		var attempt_id: String = response.activity_attempt.id
		var item: Dictionary = a.items[0]
		var answer: Variant = "review" if a.mode == "flashcard" else (" HINUHA " if a.mode == "typed_answer" else item.solution)
		if a.mode == "multiple_choice":
			answer = 2
		response = await learning("submit_activity",{"activity_id":a.id,"attempt_id":attempt_id,"index":0,"response":answer})
		if failed(response,"native hosted submit "+a.mode):
			return
		check(response.activity_attempt.complete,"native hosted complete "+a.mode)
		if a.mode in ["flashcard","typing"]:
			check(response.activity_attempt.score == null,"hosted practice remains ungraded "+a.mode)
	await backend.logout()
	response = await backend.login_teacher(private_teacher.email,private_teacher.password)
	private_teacher = null
	if failed(response,"native hosted teacher return"):
		return
	response = await backend.learning({"action":"report","class_id":cid,"lesson_id":state.lesson_id})
	if failed(response,"native hosted teacher report"):
		return
	check(response.students.size() == 1,"report is scoped to the fictional class")
	check(response.students[0].activity_attempts.size() == 8,"all eight modes appear in teacher report")
	check(response.students[0].attempt.score == 0,"actual zero score remains distinct from missing results")
	state.finished_at = Time.get_datetime_string_from_system(true)
	write_state()
	await backend.logout()
	result()
