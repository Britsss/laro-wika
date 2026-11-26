extends "res://tests/account_flow.gd"
## Source-only compilation; uses a separate fictional fixture, never hosted services.
func _run() -> void:
	root.get_node("Backend").base_url = "http://127.0.0.1:4281"
	await super._run()

func capture(name: String) -> void:
	var revealed: Array[LineEdit] = []
	for key in app.fields:
		if key in ["password", "current", "replacement", "confirmation"]:
			var field = app.fields[key]
			if field is LineEdit and not field.secret:
				revealed.append(field)
				field.secret = true
	await super.capture(name)
	for field in revealed:
		if is_instance_valid(field):
			field.secret = false
