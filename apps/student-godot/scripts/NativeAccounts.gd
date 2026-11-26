extends RefCounted
## Native account screens reuse the same provisioning and one-time handoff as the portal.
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

func input(id: String, title: String, value := "", secret := false) -> void:
	var control = w.field(id, title, value)
	control.max_length = 128 if secret else (32 if id == "username" else 80)
	control.secret = secret


func render() -> void:
	match w.route:
		"account_create":
			w.teacher_ui.account_steps(0)
			w.card("Magdagdag ng mag-aaral", "Klase: " + str(w.selected_class.name))
			input("username", "Username", row.get("username", ""))
			w.label("3–32 letra, numero, tuldok, underscore o gitling. Halimbawa: maya.santos", 21, Color("626953"))
			input("first_name", "Pangalan", row.get("first_name", ""))
			input("last_name", "Apelyido", row.get("last_name", ""))
			w.button("Suriin ang account", review)
		"account_review":
			w.teacher_ui.account_steps(1)
			w.card(row.first_name + " " + row.last_name, "Username: " + row.username + "\nKlase: " + w.selected_class.name)
			w.label("Isang beses lamang ipapakita ang temporary password. Ibigay ito nang pribado sa mag-aaral.", 25)
			w.button("Gumawa ng student account", create)
			w.button("Baguhin ang detalye", func():
				w.route = "account_create"
				w.render(), true)
		"account_pending":
			w.label("Hindi pa kumpirmado ang kahilingan.", 25)
			w.button("Suriin at ipagpatuloy", resume)
			w.button("Mag-sign out", w.sign_out, true)
		"account_credentials":
			w.teacher_ui.account_steps(2)
			w.label("Ibigay nang pribado. Mawawala ito kapag umalis ka sa screen.", 25)
			for entry in credentials:
				w.card(str(entry.username), "Temporary password:\n" + str(entry.temporary_password))
			w.button("Tapos na ang pribadong handoff", func():
				credentials = []
				w.route = "roster"
				w.refresh())
		"account_history":
			w.card("Mga account request", "Ipagpatuloy ang naputol na paggawa. Kung nakuha na ang password, gamitin ang reset sa roster.")
			for batch in batches:
				w.button(str(batch.created_at).substr(0, 16) + " · " + str(batch.state), func():
					operation = {"action":"process_roster", "operation_id":batch.id}
					resume(), true)
		"account_password":
			input("current_password", "Kasalukuyang password", "", true)
			input("new_password", "Bagong password · 12–128 character", "", true)
			input("confirm_password", "Ulitin ang bagong password", "", true)
			w.button("Palitan ang password", change_password)
	w.button("Bumalik", func(): w.navigate(-1 if w.teacher else 4), true)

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
	w.notify("Suriin at ipagpatuloy ang parehong kahilingan bago gumawa ng panibagong pagbabago.", "warning", "Hindi pa kumpirmado", {"cue":"pending", "required":true, "event":"account_pending:" + str(operation.get("operation_id", "")), "action_text":"Suriin at ipagpatuloy", "action":save_profile if operation.get("action", "") == "update_student_profile" else resume, "cancel_text":"Mag-sign out", "cancel":w.sign_out})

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

func save_profile() -> void:
	var value: String = w.edit_fields.display_name.text.strip_edges()
	if value.is_empty() or value.length() > 120:
		w.validation({"display_name":"Pangalan: gumamit ng 1–120 character."})
		return
	if operation.is_empty():
		operation = {"action":"update_student_profile", "display_name":value, "operation_id":w._uuid()}
	var result: Dictionary = await w.request(operation, true)
	if result.has("error"):
		if result.error.get("code", "") in ["display_name", "operation_conflict", "not_allowed"]:
			operation = {}
		elif result.error.get("code", "") in ["unconfirmed", "response", "service_unavailable", "provider", "network"]:
			pending_notice()
		return
	operation = {}
	Backend.profile.display_name = result.display_name
	w.dirty = false
	w.render()
	message("Naka-save na ang iyong pangalan.", "success")

func change_password() -> void:
	var current: String = w.edit_fields.current_password.text
	var replacement: String = w.edit_fields.new_password.text
	var errors := {}
	if current.is_empty():
		errors.current_password = "Ilagay ang kasalukuyang password."
	if replacement.length() < 12 or replacement.length() > 128:
		errors.new_password = "Gumamit ng 12–128 character para sa bagong password."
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
	w.route = "account_password" if result.get("error", {}).get("code", "") == "current_password" else "profile"
	w.render()
	if w.route == "account_password":
		w.validation({"current_password":"Hindi tama ang kasalukuyang password."})
		return
	message(str(result.error.message) + " Pumasok muli kung napalitan na ang password." if result.has("error") else "Napalitan na ang password.", "error" if result.has("error") else "success")
