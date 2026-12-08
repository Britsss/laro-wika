extends RefCounted

const MODES := {
	"multiple_choice": preload("res://assets/workspace/games/art/quiz.png"),
	"matching": preload("res://assets/workspace/games/art/pair.png"),
	"drag_match": preload("res://assets/workspace/games/art/sorting.png"),
	"flashcard": preload("res://assets/workspace/games/art/deck.png"),
	"story": preload("res://assets/workspace/nav-lessons-v1.webp"),
	"time_attack": preload("res://assets/workspace/games/art/stopwatch.png"),
	"typing": preload("res://assets/workspace/games/art/words.png"),
	"typed_answer": preload("res://assets/workspace/games/art/pencil.png"),
	"spoken_answer": preload("res://assets/workspace/games/art/microphone.png"),
}
const PAUSE := preload("res://assets/workspace/games/icons/pause.svg")
const FLASHCARD_FACE := preload("res://assets/workspace/games/art/card-face.png")
const SORT_TRAY := preload("res://assets/workspace/games/art/sort-tray.png")
const STORY_PAGE := preload("res://assets/workspace/games/art/story-page.png")
const SENTENCE_RACK := preload("res://assets/workspace/games/art/sentence-rack.png")
const MICROPHONE_FACE := preload("res://assets/workspace/games/art/microphone-face.png")

static func for_mode(mode: String) -> Texture2D:
	return MODES.get(mode)
