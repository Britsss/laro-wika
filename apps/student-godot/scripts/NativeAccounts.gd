extends RefCounted
## Native account screens reuse the same provisioning and one-time handoff as the portal.
const UiIcon := preload("res://scripts/UiIcon.gd")
var w
var row: Dictionary = {}
var issues: Dictionary = {}
var operation: Dictionary = {}
var credentials: Array = []
var batches: Array = []

func _init(workspace) -> void:
	w = workspace

func clear() -> void:
	row = {}
	issues = {}
	operation = {}
	credentials = []
	batches = []

func start() -> void:
	row = {}
	issues = {}
	w.route = "account_create"
	w.render()

func message(text: String, kind := "information") -> void:
	w.notify(text, kind)

func input(id: String, title: String, value := "", secret := false) -> LineEdit:
	var control: LineEdit = w.teacher_ui.detail_field(id, title, value) if w.route == "account_create" else w.field(id, title, value)
	control.max_length = 128 if secret else (32 if id == "username" else 80)
	control.secret = secret
	return control


func render() -> void:
	match w.route:
		"account_create":
			w.teacher_ui.account_steps(0)
			var username := input("username", "Username", row.get("username", ""))
			w.teacher_ui.detail_note("3–32 letra, numero, tuldok, underscore o gitling. Halimbawa: maya.santos", username.get_parent())
			input("first_name", "Pangalan", row.get("first_name", ""))
			input("last_name", "Apelyido", row.get("last_name", ""))
			w.teacher_ui.detail_action("Suriin ang account", review)
		"account_review":
			w.teacher_ui.account_steps(1)
			w.body.add_child(w.shell.home_text(row.first_name + " " + row.last_name, 20, Color("443354"), 600))
			w.teacher_ui.detail_note("Username: " + row.username)
			w.teacher_ui.detail_note("Isang beses lamang ipapakita ang temporary password. Ibigay ito nang pribado sa mag-aaral.")
			w.teacher_ui.detail_action("Gumawa ng student account", create)
		"account_pending":
			w.teacher_ui.detail_card("Hindi pa kumpirmado ang kahilingan", "Suriin ang katayuan para maipagpatuloy ang parehong kahilingan.")
			w.teacher_ui.detail_action("Suriin at ipagpatuloy", resume)
			w.teacher_ui.detail_action("Mag-sign out", w.sign_out, true)
		"account_credentials":
			w.teacher_ui.account_steps(2)
			w.teacher_ui.detail_note("Ibigay nang pribado. Mawawala ito kapag umalis ka sa screen.")
			for entry in credentials:
				var card: VBoxContainer = w.teacher_ui.detail_card(str(entry.username), "Temporary password")
				card.add_child(w.shell.home_text(str(entry.temporary_password), 20, Color("365d3b"), 550))
			w.teacher_ui.detail_action("Tapos na ang pribadong handoff", func():
				credentials = []
				w.route = "roster"
				w.refresh())
		"account_history":
			var list: VBoxContainer = w.teacher_ui.detail_list()
			w.body.add_child(list)
			if batches.is_empty():
				w.teacher_ui.detail_card("Wala pang account request", "")
			for batch in batches:
				var date := str(batch.created_at).substr(0, 16).replace("T", " · ")
				var status: String = {"complete":"Kumpleto", "processing":"Pinoproseso", "pending":"Hinihintay"}.get(batch.state, str(batch.state))
				var ongoing: bool = batch.state in ["pending", "processing"]
				var color := Color("916017") if ongoing else Color("366745") if batch.state == "complete" else Color("756e60")
				w.teacher_ui.detail_row(list, date, "Ipagpatuloy ang kahilingan" if ongoing else "", UiIcon.REQUEST, func():
					operation = {"action":"process_roster", "operation_id":batch.id}
					resume(), false, status, color)
			if not batches.is_empty():
				w.teacher_ui.detail_note("Kung nakuha na ang password, gamitin ang reset sa roster.")
		"account_password":
			input("current_password", "Kasalukuyang password", "", true)
			input("new_password", "Bagong password", "", true).accessibility_description = Backend.NEW_PASSWORD_HINT
			w.label(Backend.NEW_PASSWORD_HINT, 21, Color("626953"))
			input("confirm_password", "Ulitin ang bagong password", "", true)
			w.button("Palitan ang password", change_password)
			w.button("Bumalik", w.navigate.bind(-1), true)

func review() -> void:
	row = {}
	for key in ["username", "first_name", "last_name"]:
		row[key] = w.edit_fields[key].text.strip_edges()
	var result: Dictionary = await w.request({"action":"validate_roster", "class_id":w.selected_class.id, "rows":[row]}, true)
	if result.has("error"):
		return
	issues = {}
	for issue in result.get("issues", []):
		issues[issue.field] = issue.message
	w.dirty = true
	w.route = "account_review" if issues.is_empty() else "account_create"
	w.render()
	if not issues.is_empty():
		w.validation(issues)

func create() -> void:
	if w.busy:
		return
	if operation.is_empty():
		operation = {"action":"prepare_roster", "class_id":w.selected_class.id, "rows":[row.duplicate(true)], "operation_id":w._uuid()}
	w.dirty = false
	await resume()

func resume() -> void:
	if w.busy or operation.is_empty():
		return
	w.route = "account_pending"
	w.render()
	var result: Dictionary = await w.request(operation, true)
	if request_failed(result):
		return
	if result.has("issues") and not result.issues.is_empty():
		issues = {}
		for issue in result.issues:
			issues[issue.field] = issue.message
		operation = {}
		w.route = "account_create"
		w.render()
		w.validation(issues)
		return
	if operation.action in ["prepare_roster", "process_roster"]:
		operation = {"action":"process_roster", "operation_id":operation.operation_id}
		if result.batch.state != "complete":
			result = await w.request(operation, true)
			if request_failed(result):
				return
			if result.batch.state != "complete":
				pending_notice()
				return
		operation = {"action":"take_credentials", "operation_id":operation.operation_id}
		result = await w.request(operation, true)
		if request_failed(result):
			return
	credentials = result.get("credentials", [])
	operation = {}
	w.dirty = false
	w.route = "account_credentials" if not credentials.is_empty() else "roster"
	await w.refresh()
	if credentials.is_empty():
		message("Nakuha na ang password. Gumamit ng bagong reset kung nawala ang handoff.", "warning")
	else:
		message("Handa na ang temporary password. Ibigay ito nang pribado sa mag-aaral.", "success")

func request_failed(result: Dictionary) -> bool:
	if not result.has("error"):
		return false
	var code: String = result.error.get("code", "")
	if code in ["unconfirmed", "response", "service_unavailable", "provider", "network"]:
		pending_notice()
	if code in ["credentials_unavailable", "not_allowed", "operation_conflict", "duplicate"]:
		operation = {}
		w.route = "roster"
		w.render()
		if code != "credentials_unavailable":
			message(str(result.error.get("message", "Hindi makumpleto ang kahilingan.")), "error")
		if code == "credentials_unavailable":
			message("Nakuha na ang password. Gamitin ang reset sa roster para sa bagong handoff.", "warning")
	return true

func pending_notice() -> void:
	w.notify("Suriin at ipagpatuloy ang parehong kahilingan bago gumawa ng panibagong pagbabago.", "warning", "Hindi pa kumpirmado", {"cue":"pending", "required":true, "event":"account_pending:" + str(operation.get("operation_id", "")), "action_text":"Suriin at ipagpatuloy", "action":retry_operation, "cancel_text":"Mag-sign out", "cancel":w.sign_out})

func retry_operation() -> void:
	match operation.get("action", ""):
		"update_student_nickname": save_nickname()
		"update_student_avatar": save_avatar(str(operation.avatar_id))
		_: resume()

func history() -> void:
	var result: Dictionary = await w.request({"action":"roster_history", "class_id":w.selected_class.id}, true)
	if result.has("error"):
		return
	batches = result.batches
	w.route = "account_history"
	w.render()

func reset_student(student: Dictionary) -> void:
	w.popup("I-reset ang password?", "Mawawalan ng bisa ang dating password at session ni %s. Ibigay nang pribado ang bagong password." % student.username, func():
		operation = {"action":"reset_password", "student_id":student.id, "operation_id":w._uuid()}
		resume())

func save_nickname() -> void:
	if w.busy:
		return
	if operation.is_empty():
		var nickname: String = w.edit_fields.nickname.text.strip_edges()
		if nickname.length() > 120:
			w.validation({"nickname":"Hanggang 120 karakter ang palayaw."})
			return
		operation = {"action":"update_student_nickname", "nickname":nickname, "operation_id":w._uuid()}
	elif operation.get("action") != "update_student_nickname":
		return
	var result: Dictionary = await w.request(operation, true)
	var code := str(result.get("error", {}).get("code", ""))
	if code in ["cancelled", "session_invalid", "session_expired"]:
		return
	if code in ["unconfirmed", "response", "service_unavailable", "provider", "network"] or (code.is_empty() and result.get("nickname") != operation.nickname):
		pending_notice()
		return
	operation = {}
	if not code.is_empty():
		return
	Backend.confirm_student_nickname(result.nickname)
	w.dirty = false
	w.render()
	w._reveal_student_row("profile", "AkoEditName")
	message("Inalis na ang iyong palayaw." if result.nickname.is_empty() else "Naka-save na ang iyong palayaw.", "success")

func save_avatar(avatar: String) -> void:
	if w.busy:
		return
	var retrying := not operation.is_empty()
	if operation.is_empty():
		operation = {"action":"update_student_avatar", "avatar_id":avatar, "operation_id":w._uuid()}
	elif operation.get("action", "") != "update_student_avatar":
		return
	var result: Dictionary = await w.request(operation, true)
	var code := str(result.get("error", {}).get("code", ""))
	if code in ["cancelled", "session_invalid", "session_expired"]:
		return
	if code in ["unconfirmed", "response", "service_unavailable", "provider", "network"] or (code.is_empty() and result.get("avatar_id") != operation.avatar_id):
		w.render()
		pending_notice()
		return
	operation = {}
	if not code.is_empty():
		if retrying:
			w.render()
			w.student_ui.reopen_avatar_picker(avatar)
		return
	Backend.confirm_student_avatar(str(result.avatar_id))
	w.render()
	w._reveal_student_row("profile", "AkoChangeAvatar")
	message("Naka-save na ang iyong avatar.", "success")

func change_password() -> void:
	var current: String = w.edit_fields.current_password.text
	var replacement: String = w.edit_fields.new_password.text
	var errors := {}
	if current.is_empty():
		errors.current_password = "Ilagay ang kasalukuyang password."
	var password_error := Backend.new_password_error(replacement)
	if not password_error.is_empty():
		errors.new_password = password_error
	elif replacement == current:
		errors.new_password = "Pumili ng password na iba sa kasalukuyan."
	if replacement != w.edit_fields.confirm_password.text or w.edit_fields.confirm_password.text.is_empty():
		errors.confirm_password = "Hindi magkatugma ang dalawang kopya ng bagong password."
	if not errors.is_empty():
		w.validation(errors)
		return
	w.begin_request("Pinapalitan ang password.")
	var result: Dictionary = await Backend.change_password(current, replacement)
	current = ""
	replacement = ""
	if not is_instance_valid(w) or not w.is_inside_tree():
		return
	w.end_request()
	# Always clear password controls, including after an uncertain Auth response.
	w.dirty = false
	if result.get("error", {}).get("code", "") == "current_password":
		w.render()
		w.validation({"current_password":"Hindi tama ang kasalukuyang password."})
		return
	w.return_from_student_password()
	message(str(result.error.message) + " Pumasok muli kung napalitan na ang password." if result.has("error") else "Napalitan na ang password.", "error" if result.has("error") else "success")
