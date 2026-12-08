extends RefCounted

const XP_PER_COMPLETION := 10
const XP_PER_LEVEL := 50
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
	if not record.get("complete", false) or record.get("pending_sync", false) or record.get("mode") in ["typing", "flashcard"]:
		return 0
	var total := points_possible(record)
	var score: Variant = record.get("score")
	if record.get("kind") == "practice":
		score = 0
		for answer in record.get("answers", []):
			if answer.has("correct_count"):
				score += int(answer.correct_count)
			elif answer.has("correct"):
				score += int(answer.correct)
			else:
				return 0
	if total <= 0 or score == null:
		return 0
	var scaled := int(score) * 100
	if scaled >= total * THREE_STAR_PERCENT:
		return 3
	return 2 if scaled >= total * TWO_STAR_PERCENT else 1


static func totals(data: Dictionary) -> Dictionary:
	var publications := {}
	for item in data.get("lessons", []):
		publications[item.id] = item.content.get("kind", "lesson")
	for id in data.get("archived_lesson_ids", []):
		publications[id] = "lesson"
	var read := {}
	for record in data.get("reading", []):
		if publications.get(record.get("lesson_id", "")) == "lesson" and record.get("complete", false) and not record.get("pending_sync", false):
			read[record.lesson_id] = true
	var best := {}
	var keys := {}
	var aliases := {}
	var practices: Array = []
	for records in [data.get("activity_attempts", []), data.get("attempts", [])]:
		for record in records:
			if not publications.has(record.get("lesson_id", "")):
				continue
			if record.get("kind") == "practice":
				practices.append(record)
				continue
			var stars := stars_for(record)
			if stars > 0:
				var identity := activity_key(record)
				var attempt_id := str(record.id) if record.get("id") else ""
				var key: String = keys.get(attempt_id, identity)
				aliases[identity] = key
				if not attempt_id.is_empty():
					keys[attempt_id] = key
				best[key] = maxi(best.get(key, 0), stars)
	for practice in practices:
		var key: String = aliases.get(activity_key(practice), activity_key(practice))
		if best.has(key):
			best[key] = maxi(best[key], stars_for(practice))
	var total_stars := 0
	for stars in best.values():
		total_stars += int(stars)
	var xp := XP_PER_COMPLETION * (read.size() + best.size())
	@warning_ignore("integer_division")
	var level := 1 + xp / XP_PER_LEVEL
	return {"stars":total_stars, "xp":xp, "level":level, "xp_remaining":XP_PER_LEVEL - xp % XP_PER_LEVEL,
		"best":best, "activity_keys":aliases}


static func activity_key(record: Dictionary) -> String:
	return JSON.stringify([record.lesson_id, record.get("activity_id", "legacy-pili")])


static func best_stars(record: Dictionary, rewards: Dictionary) -> int:
	var key: String = rewards.activity_keys.get(activity_key(record), activity_key(record))
	return rewards.best.get(key, 0)


static func merge_confirmed_records(data: Dictionary, result: Dictionary) -> void:
	for award in result.get("new_achievements", []):
		var awards: Array = data.get_or_add("achievements", [])
		if not awards.any(func(previous): return previous.achievement_id == award.achievement_id):
			awards.append(award.duplicate(true))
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
