extends RefCounted

const NAMES := {"multiple_choice":"Pili-salita", "matching":"Tambalang Salita", "drag_match":"Pangkatin ang mga Pahayag", "flashcard":"Balik-salita", "story":"Pag-unawa sa Kuwento", "time_attack":"Oras-salita", "typing":"Buo-pangungusap", "typed_answer":"Isulat ang Salita", "spoken_answer":"Sabihin ang Salita"}
const SPOKEN_INSTRUCTIONS := "Sabihin ang sagot. Maaari mo rin itong isulat."
const PLAY_HINTS := {
	"multiple_choice": "Pumili ng sagot, saka pindutin ang “Sagot ko na.”",
	"matching": "Itapat ang pahayag sa kahulugan nito. Maaari mo ring pindutin muna ang pahayag at pagkatapos ang kahulugan.",
	"drag_match": "Ilipat ang pahayag sa tamang pangkat. Maaari mo ring pindutin muna ang pahayag at pagkatapos ang pangkat.",
	"story": "Basahin ang teksto at piliin ang sagot.",
	"time_attack": "Pumili ng sagot, saka pindutin ang “Sagot ko na.”",
	"typing": "Ilipat ang mga salita sa tamang ayos upang mabuo ang pangungusap. Maaari mo ring pindutin ang isang salita upang idagdag o ibalik ito.",
}
const OLD_TITLES := {"drag_match":"Salita-sort", "story":"Kuwento-quest"}

static func display_title(mode: String, title: String) -> String:
	if OLD_TITLES.has(mode) and title == OLD_TITLES[mode]:
		return NAMES[mode]
	return title

static func publication_title(content: Dictionary) -> String:
	var title := str(content.get("title", ""))
	var activities: Array = content.get("activities", [])
	if content.get("kind") == "game" and activities.size() == 1:
		return display_title(str(activities[0].get("mode", "")), title)
	return title

static func default_instructions(mode: String, fallback: String) -> String:
	if mode == "spoken_answer":
		return SPOKEN_INSTRUCTIONS
	if mode in ["matching", "drag_match", "typing"]:
		return PLAY_HINTS[mode]
	return fallback

static func display_instructions(activity_data: Dictionary) -> String:
	var original := str(activity_data.get("instructions", ""))
	var mode := str(activity_data.get("mode", ""))
	if mode == "spoken_answer" and original == "Sabihin ang sagot. Maaari mo ring i-type ito.":
		return SPOKEN_INSTRUCTIONS
	if original in ["Basahin, pumili at kumpirmahin. Basahin ang paliwanag bago magpatuloy.", "Basahin at kumpirmahin ang sagot."]:
		return default_instructions(mode, original)
	return original
