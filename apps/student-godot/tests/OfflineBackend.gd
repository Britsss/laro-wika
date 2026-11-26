extends "res://scripts/Backend.gd"
## Source-only network fault injection; excluded from Android export with tests/.
var disconnected := false
func _transport(path: String, body: Dictionary, authenticated := true, credential := "") -> Dictionary:
	if disconnected:
		return {"error":{"code":"network"}}
	return await super._transport(path, body, authenticated, credential)
