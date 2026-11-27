extends RefCounted

const XP_PER_COMPLETION := 10
const THREE_STAR_PERCENT := 90
const TWO_STAR_PERCENT := 70


# The workspace and offline snapshot both keep the server's publication order.
static func locked_prerequisite(data: Dictionary, lesson_id: String) -> Dictionary:
	var readings := {}
	for record in data.get("reading", []):
		readings[record.lesson_id] = record
	if readings.has(lesson_id):
		return {}
	var previous: Dictionary = {}
	for item in data.get("lessons", []):
		if item.content.get("kind", "lesson") == "game":
			continue
		if item.id == lesson_id:
			if not previous.is_empty() and not readings.get(previous.id, {}).get("complete", false):
				return previous
			return {}
		previous = item
	return {}


static func lock_text(prerequisite: Dictionary) -> String:
	return "Tapusin muna ang pagbasa sa “%s”." % prerequisite.content.title


static func points_possible(record: Dictionary) -> int:
	if not record.has("activity_id"):
		return int(record.get("total", 0))
	var total := 0
	for answer in record.get("answers", []):
		total += int(answer.get("total", 1))
	return total


static func stars_for(record: Dictionary) -> int:
	if not record.get("complete", false) or record.get("pending_sync", false) or record.get("score") == null or record.get("kind", "assessment") != "assessment":
		return 0
	var total := points_possible(record)
	if total <= 0:
		return 0
	var scaled := int(record.score) * 100
	if scaled >= total * THREE_STAR_PERCENT:
		return 3
	return 2 if scaled >= total * TWO_STAR_PERCENT else 1


static func totals(data: Dictionary) -> Dictionary:
	var publications := {}
	for item in data.get("lessons", []):
		publications[item.id] = item.content.get("kind", "lesson")
	var read := {}
	for record in data.get("reading", []):
		if publications.get(record.lesson_id) == "lesson" and record.get("complete", false) and not record.get("pending_sync", false):
			read[record.lesson_id] = true
	var assessments := {}
	for records in [data.get("activity_attempts", []), data.get("attempts", [])]:
		for record in records:
			var stars := stars_for(record)
			if stars > 0 and publications.has(record.lesson_id) and not assessments.has(record.id):
				# A native Pili-salita assessment also has a legacy row with the same ID.
				assessments[record.id] = stars
	var total_stars := 0
	for stars in assessments.values():
		total_stars += int(stars)
	return {"stars":total_stars, "xp":XP_PER_COMPLETION * (read.size() + assessments.size())}


static func merge_confirmed_records(data: Dictionary, result: Dictionary) -> void:
	var collections := {"reading":"reading", "attempt":"attempts", "activity_attempt":"activity_attempts"}
	for key in collections:
		if not result.has(key):
			continue
		var record: Dictionary = result[key]
		var identity := "id" if key == "activity_attempt" else "lesson_id"
		var rows: Array = data.get_or_add(collections[key], [])
		var index := rows.find_custom(func(row): return row.get(identity) == record[identity])
		if index >= 0:
			rows[index] = record.duplicate(true)
		else:
			rows.append(record.duplicate(true))
