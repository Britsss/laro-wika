extends SceneTree
## Hosted-shaped HTTP integration against the explicitly selected source fixture.
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func run() -> void:
	var teacher: Node = root.get_node("Backend")
	if not teacher.fixture_mode:
		push_error("This harness requires --fixture and a fresh fictional backend.")
		quit(1)
		return
	var result: Dictionary = await teacher.login_teacher("teacher@example.test", "FictionalTeacher!2026")
	check(not result.has("error"), "teacher login")
	var original: String = teacher.refresh_token
	teacher.expires_at = 0
	result = await teacher.account({"action": "classes"})
	check(not result.has("error") and teacher.refresh_token != original, "real HTTP refresh before teacher API request")
	var student: Node = load("res://scripts/Backend.gd").new()
	root.add_child(student)
	student.base_url = teacher.base_url
	result = await student.login_student("sample.learner", "FictionalStudent!2026")
	check(not result.has("error") and student.profile.get("must_change_password", false), "student login is bound before password setup")
	original = student.refresh_token
	student.expires_at = 0
	result = await student.load_profile()
	check(not result.has("error") and student.refresh_token != original, "bound student session survives real HTTP refresh")
	var before_change: String = student.refresh_token
	result = await student.change_password("FictionalStudent!2026", "FictionalSession!2026")
	check(not result.has("error") and not student.profile.get("must_change_password", true), "password change replaces entire session")
	check(student.refresh_token != before_change, "password change replaces refresh token")
	result = await student.account({"action": "join_class", "code": "BUKAS6"})
	check(not result.has("error"), "class enrollment after password setup")
	result = await teacher.account({"action": "reset_password", "student_id": student.profile.id, "operation_id": "0c330b49-7886-443d-bb73-9cac5aa35918"})
	check(not result.has("error"), "teacher resets student")
	student.expires_at = 0
	result = await student.load_profile()
	check(result.get("error", {}).get("code") == "session_invalid", "refreshed pre-reset session stays rejected")
	check(student.token.is_empty() and student.refresh_token.is_empty(), "invalid session clears native credentials")
	student.queue_free()
	teacher.clear_session()
	print("SESSION_HTTP_CHECKS=", checks, " FAILURES=", failures.size())
	quit(0 if failures.is_empty() else 1)
