extends RefCounted
## Session-only read cache. Never receives mutation/password responses.
const FRESH_MS := 30000
class Flight extends RefCounted:
	signal finished
	var result: Dictionary = {}
var entries: Dictionary = {}
var flights: Dictionary = {}
var revision := 0
var clock: Callable = func(): return Time.get_ticks_msec()

func key(payload: Dictionary) -> String:
	var fields := payload.keys()
	fields.sort()
	var normalized: Dictionary = {}
	for field in fields:
		normalized[field] = payload[field]
	return JSON.stringify(normalized)

func peek(payload: Dictionary) -> Dictionary:
	var item: Dictionary = entries.get(key(payload), {})
	if item.is_empty():
		return {}
	item.used = clock.call()
	return item.value.duplicate(true)

func fresh(payload: Dictionary) -> bool:
	var item: Dictionary = entries.get(key(payload), {})
	return not item.is_empty() and int(clock.call()) - int(item.time) < FRESH_MS

func read(payload: Dictionary, transport: Callable, force := false) -> Dictionary:
	assert(payload.get("action", "") in ["classes", "workspace", "report"])
	var id := key(payload)
	if not force and fresh(payload):
		return peek(payload)
	var flight_id := str(revision) + id
	if flights.has(flight_id):
		var existing: Flight = flights[flight_id]
		await existing.finished
		return existing.result.duplicate(true)
	var flight := Flight.new()
	flights[flight_id] = flight
	var version := revision
	var result: Dictionary = await transport.call(payload)
	if version != revision:
		result = {"error":{"code":"cancelled","message":"Kinansela ang lumang kahilingan."}}
	elif not result.has("error"):
		entries[id] = {"payload":payload.duplicate(true), "value":result.duplicate(true), "time":clock.call(), "used":clock.call()}
		_trim(str(payload.action), 5 if payload.action == "workspace" else 10)
	flight.result = result
	flights.erase(flight_id)
	flight.finished.emit()
	return result.duplicate(true)

func _trim(action: String, limit: int) -> void:
	var matching: Array = []
	for id in entries:
		if entries[id].payload.action == action:
			matching.append(id)
	matching.sort_custom(func(a, b): return entries[a].used < entries[b].used)
	while matching.size() > limit:
		entries.erase(matching.pop_front())

func invalidate(class_id := "", include_classes := false) -> void:
	# Fence reads begun before a mutation, including cache misses.
	revision += 1
	for id in entries.keys():
		var payload: Dictionary = entries[id].payload
		if payload.get("class_id", "") == class_id or include_classes and payload.action == "classes":
			entries[id].time = -FRESH_MS

func patch(payload: Dictionary, result: Dictionary, class_id: String) -> void:
	if result.has("class"):
		for item in entries.values():
			if item.payload.action == "classes":
				var values: Array = item.value.get("classes", [])
				var found := false
				for i in values.size():
					if values[i].id == result.class.id:
						values[i] = result.class.duplicate(true)
						found = true
				if not found:
					values.append(result.class.duplicate(true))
	if payload.get("action", "") == "save_draft" and result.has("draft"):
		for item in entries.values():
			if item.payload.action == "workspace" and item.payload.class_id == class_id:
				var drafts: Array = item.value.get("drafts", [])
				var found := false
				for i in drafts.size():
					if drafts[i].id == result.draft.id:
						drafts[i] = result.draft.duplicate(true)
						found = true
				if not found:
					drafts.append(result.draft.duplicate(true))

func clear() -> void:
	revision += 1
	entries.clear()
