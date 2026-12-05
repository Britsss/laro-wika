extends RefCounted
## Small generated control artwork shared by account entry and both workspaces.

const ADD := preload("res://assets/ui-icons/add.png")
const BACK := preload("res://assets/ui-icons/back.png")
const BOOKMARK := preload("res://assets/ui-icons/bookmark.svg")
const CHECK := preload("res://assets/ui-icons/check.png")
const CLASS_CODE := preload("res://assets/ui-icons/class-code.png")
const CLASS_TOOLS := preload("res://assets/ui-icons/class-tools.png")
const CLOSE := preload("res://assets/ui-icons/close.png")
const COLLAPSED := preload("res://assets/ui-icons/collapsed.png")
const DOWN := preload("res://assets/ui-icons/down.png")
const EXPANDED := preload("res://assets/ui-icons/expanded.png")
const EXTERNAL := preload("res://assets/ui-icons/external.png")
const FORWARD := preload("res://assets/ui-icons/forward.png")
const LOCK := preload("res://assets/ui-icons/lock.svg")
const MINUS := preload("res://assets/ui-icons/minus.png")
const REQUEST := preload("res://assets/ui-icons/account-request.png")
const RETRY := preload("res://assets/ui-icons/retry.png")
const SEARCH := preload("res://assets/ui-icons/search.png")
const SIGN_OUT := preload("res://assets/ui-icons/sign-out.png")
const STUDENT_ADD := preload("res://assets/ui-icons/student-add.png")
const UNSELECTED := preload("res://assets/ui-icons/unselected.png")
const UP := preload("res://assets/ui-icons/up.png")
const UPLOAD := preload("res://assets/ui-icons/upload.png")

static func button(control: Button, icon: Texture2D, width := 20, trailing := false) -> void:
	control.icon = icon
	control.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT if trailing else HORIZONTAL_ALIGNMENT_LEFT
	control.expand_icon = true
	control.add_theme_constant_override("icon_max_width", width)
	control.add_theme_constant_override("h_separation", 6)

static func art(icon: Texture2D, width := 20) -> TextureRect:
	var mark := TextureRect.new()
	mark.texture = icon
	mark.custom_minimum_size = Vector2.ONE * width
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return mark
