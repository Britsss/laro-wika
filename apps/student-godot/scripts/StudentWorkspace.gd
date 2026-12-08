extends RefCounted
const GameWording := preload("res://scripts/GameWording.gd")
## Student presentation only. Writes, recovery and scoring stay in the controllers.
const UiIcon := preload("res://scripts/UiIcon.gd")
const GameIcons := preload("res://scripts/GameIcons.gd")
var w
var expanded: Dictionary = {}
const HomeAnimatic = preload("res://scripts/HomeAnimatic.gd")
var home_animatic: HomeAnimatic
var aralin_completed_expanded: Variant
var aralin_all_complete := false
var aralin_class_id := ""
var aralin_return: Dictionary = {}
var laro_class_id := ""
var laro_groups: Dictionary = {}
var laro_return: Dictionary = {}
var progress_return: Dictionary = {}
var game_animatic_key := ""
var game_animatic_started := -1
var game_animatic_route := ""

const HOME_ADDIE_STILL := "workspace/home/addie-reading.png"
const LessonReadingAnimatic := preload("res://scripts/LessonReadingAnimatic.gd")
const MARIELLA_READING := "workspace/classmates/mariella-reading.png"
const READING_ANIMATIC_SECONDS := 1.5
const HOME_INK := Color("3e304c")
const HOME_MUTED := Color("61516d")
const HEADING = preload("res://scripts/Typography.gd")

const Progression = preload("res://scripts/StudentProgression.gd")
const EntryButton = preload("res://scripts/StudentEntryButton.gd")

func _init(workspace) -> void:
	w = workspace

func section(title: String, icon := "", parent: Node = null) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", w.shell.home_box(Color("fffdf6"),Color("e5dac6"),16,0,18))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	panel.add_child(column)
	if not title.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",10)
		if not icon.is_empty():
			row.add_child(w.shell.home_art("workspace/nav-"+icon+"-v1.webp",Vector2(32,32)))
		var words: Label = w.shell.home_text(title,18,Color("3e304c"),550)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		column.add_child(row)
	(parent if parent else w.body).add_child(panel)
	return column

func copy(parent: Node, text: String, size := 16, color := Color("726779")) -> Label:
	var words: Label = w.shell.home_text(text,size,color)
	parent.add_child(words)
	return words

func disclosure(title: String, key: String, draw: Callable, parent: VBoxContainer = null, footer: VBoxContainer = null, marker: Texture2D = null) -> VBoxContainer:
	var host: VBoxContainer = parent if parent else w.body
	var toggle: Button = w.button(title, func(): pass, not footer, footer if footer else host)
	var indicator := UiIcon.EXPANDED if expanded.get(key, false) else UiIcon.COLLAPSED
	UiIcon.button(toggle, marker if marker else indicator, 28 if marker else 20)
	var chevron: TextureRect
	if marker:
		toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
		chevron = UiIcon.art(UiIcon.UP if expanded.get(key, false) else UiIcon.DOWN, 18)
		toggle.add_child(chevron)
		chevron.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		chevron.offset_left = -30
		chevron.offset_right = -12
		chevron.offset_top = -9
		chevron.offset_bottom = 9
	toggle.name = key+"Toggle"
	toggle.toggle_mode = true
	toggle.set_pressed_no_signal(expanded.get(key, false))
	if key.begins_with("Reading"):
		toggle.custom_minimum_size.y = 48
		toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var contents := VBoxContainer.new()
	contents.name = key
	contents.add_theme_constant_override("separation",12)
	contents.visible = expanded.get(key,false)
	host.add_child(contents)
	var previous: VBoxContainer = w.body
	w.body = contents
	draw.call()
	w.body = previous
	toggle.toggled.connect(func(value: bool):
		expanded[key] = value
		contents.visible = value
		var state := UiIcon.EXPANDED if value else UiIcon.COLLAPSED
		if chevron:
			chevron.texture = UiIcon.UP if value else UiIcon.DOWN
		else:
			toggle.icon = state
		if value and footer and contents.get_child_count() > 0:
			w.shell.scroll.ensure_control_visible.call_deferred(contents.get_child(0))
		if not value and key.begins_with("ReadingHelp"):
			w.read_aloud.cancel())
	return contents

func home_welcome(greeting: String) -> void:
	var column := VBoxContainer.new()
	column.name = "HomeWelcome"
	column.add_theme_constant_override("separation", 3)
	w.body.add_child(column)
	if not w.selected_class.is_empty():
		copy(column, "Klase: " + str(w.selected_class.get("name", "")), 17 if w.large_text else 15, HOME_MUTED)
	var heading := copy(column, greeting, 26 if w.large_text else 24, HOME_INK)
	heading.add_theme_font_override("font", HEADING.font("heading", 2.0))

func empty_home() -> void:
	var retry := home_panel("Wala pang aralin", "Dito lilitaw ang araling ibabahagi ng iyong guro.", w.refresh, "Suriin muli")
	retry.name = "EmptyHomeRetry"

func mission(title: String, description: String, action: Callable, cta: String, context: String, reading := false) -> void:
	var target := home_panel(title, description, action, cta, context, reading)
	target.name = "HomePrimaryAction"

func home_panel(title: String, description: String, action := Callable(), cta := "", context := "", reading := false) -> Button:
	var panel := PanelContainer.new()
	var is_mission := not context.is_empty()
	panel.name = "HomeMission" if is_mission else "HomeStatus"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var surface: StyleBoxFlat = w.shell.home_box(Color("fffaf0"), Color("e5d8be"), 0, 0, 0)
	surface.set_border_width_all(0)
	surface.border_width_top = 1
	surface.content_margin_top = 13
	surface.content_margin_bottom = 7
	if is_mission:
		surface = w.shell.home_box(Color("ede2ff"), Color("b699e2"), 18, 0, 13)
		surface.set_border_width_all(2)
		surface.content_margin_bottom = 13
	panel.add_theme_stylebox_override("panel", surface)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	panel.add_child(column)
	w.body.add_child(panel)
	var words := column
	if is_mission:
		var banner := HBoxContainer.new()
		banner.add_theme_constant_override("separation", 5)
		column.add_child(banner)
		words = VBoxContainer.new()
		words.add_theme_constant_override("separation", 5)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		banner.add_child(words)
		var title_parts := title.split(" · ", false, 2)
		var lesson_context := title_parts[0] + " · " + title_parts[1] if title_parts.size() == 3 and title_parts[0].begins_with("Q") and title_parts[1].begins_with("Linggo ") else ""
		if not lesson_context.is_empty():
			context = lesson_context if reading else context + " · " + lesson_context
			title = title_parts[2]
		var context_row := HBoxContainer.new()
		context_row.add_theme_constant_override("separation", 6)
		words.add_child(context_row)
		var context_label := copy(context_row, context, 16 if w.large_text else 14, Color("654390"))
		context_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		context_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var portrait_size := Vector2(34, 32) if w.large_text else Vector2(80, 76)
		var art: TextureRect = w.shell.home_art(HOME_ADDIE_STILL, portrait_size)
		art.name = "HomeAddie"
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if w.large_text:
			context_row.add_child(art)
		else:
			banner.add_child(art)
	var heading := copy(words, title, 25 if w.large_text else 23, HOME_INK)
	heading.add_theme_font_override("font", HEADING.font("heading", 2.0))
	copy(words, description, 18 if w.large_text else 16, HOME_MUTED)
	if not action.is_valid():
		return null
	var action_margin := MarginContainer.new()
	action_margin.add_theme_constant_override("margin_top", 2)
	column.add_child(action_margin)
	var target: Button = w.button(cta,action,false,action_margin)
	EntryButton.style(target, true, false, true)
	target.add_theme_font_size_override("font_size",19 if w.large_text else 17)
	if is_mission:
		target.icon = EntryButton.FORWARD
		target.expand_icon = true
		target.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		target.add_theme_constant_override("icon_max_width",18)
	return target

func bind_home_animatic() -> void:
	if not is_instance_valid(home_animatic):
		home_animatic = HomeAnimatic.new()
		w.add_child(home_animatic)
	var cast := w.shell.header.find_child("HomeCast", true, false) as TextureRect
	var addie := w.body.find_child("HomeAddie", true, false) as TextureRect
	home_animatic.bind(cast, addie, w.shell.home_texture)


func reset_home_animatic() -> void:
	if is_instance_valid(home_animatic):
		home_animatic.clear()


func _play_reading_poses(art: TextureRect, middle: Texture2D, resting: Texture2D, started: int, reduced_pose: Texture2D = null) -> void:
	var elapsed := (Time.get_ticks_msec() - started) / 1000.0
	var still := reduced_pose if reduced_pose else art.texture
	if Motion.reduced() or not Motion.active:
		art.texture = still
		return
	if elapsed >= READING_ANIMATIC_SECONDS:
		art.texture = resting
		return
	var timeline := art.create_tween()
	var settle := func():
		if Motion.reduced():
			timeline.kill()
			art.texture = still
	Motion.preference_changed.connect(settle)
	art.tree_exiting.connect(func(): Motion.preference_changed.disconnect(settle), CONNECT_ONE_SHOT)
	var update_pose := func(time: float):
		if not Motion.active:
			timeline.kill()
			art.texture = still
		elif time >= 1.05:
			art.texture = resting
		elif time >= 0.50:
			art.texture = middle
	update_pose.call(elapsed)
	if timeline.is_valid():
		timeline.tween_method(update_pose, elapsed, READING_ANIMATIC_SECONDS, READING_ANIMATIC_SECONDS - elapsed)


func _home_section() -> VBoxContainer:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 4)
	w.body.add_child(group)
	var divider := ColorRect.new()
	divider.color = Color("ddd0e8")
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.custom_minimum_size.y = 1
	group.add_child(divider)
	return group


func home_upcoming(item: Dictionary, prerequisite: Dictionary, current_reading_id: String) -> void:
	var group := _home_section()
	group.name = "HomeUpcoming"
	if not item.is_empty():
		var heading := copy(group, "Susunod na aralin", 23 if w.large_text else 20, HOME_INK)
		heading.add_theme_font_override("font", HEADING.font("heading", 2.0))
		var title: String = GameWording.publication_title(item.content)
		var parts := title.split(" · ", false, 2)
		if parts.size() == 3 and parts[0].begins_with("Q") and parts[1].begins_with("Linggo "):
			title = parts[1] + " · " + parts[2]
		copy(group, title, 18 if w.large_text else 16, HOME_INK)
		if not prerequisite.is_empty():
			var detail := "Mabubuksan pagkatapos ng pagbasa sa itaas." if prerequisite.id == current_reading_id else Progression.lock_text(prerequisite)
			copy(group, detail, 16 if w.large_text else 14, HOME_MUTED)
		elif item.get("_unavailable", false):
			copy(group, "Kailangan pang i-download", 16 if w.large_text else 14, HOME_MUTED)
	var link: Button = w.button("Tingnan ang mga aralin", func(): w.navigate(1), true, group)
	link.name = "HomeAllLessons"
	link.alignment = HORIZONTAL_ALIGNMENT_LEFT
	link.custom_minimum_size.y = 48
	link.add_theme_font_size_override("font_size", 18 if w.large_text else 16)
	link.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var held: StyleBoxFlat = w.shell.home_box(Color("eee4fa"), Color.TRANSPARENT, 10, 0, 0)
	held.set_border_width_all(0)
	for state in ["pressed", "hover_pressed"]:
		link.add_theme_stylebox_override(state, held)


func home_reading_progress(completed: int, total: int) -> void:
	var group := _home_section()
	group.name = "HomeReadingProgress"
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	group.add_child(panel)
	var target: Button = w.button("", func(): w.navigate(3), true, panel)
	target.name = "HomeProgress"
	target.custom_minimum_size.y = 48
	var detail := "%d sa %d pagbasa ang natapos" % [completed, total]
	target.accessibility_name = "Progreso. " + detail + ". Tingnan ang progreso."
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "disabled"]:
		target.add_theme_stylebox_override(state, empty)
	var held: StyleBoxFlat = w.shell.home_box(Color("eee4fa"), Color.TRANSPARENT, 10, 0, 0)
	held.set_border_width_all(0)
	for state in ["pressed", "hover_pressed"]:
		target.add_theme_stylebox_override(state, held)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 8)
	panel.add_child(line)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	var heading := copy(words, "Progreso", 23 if w.large_text else 20, HOME_INK)
	heading.add_theme_font_override("font", HEADING.font("heading", 2.0))
	copy(words, detail, 17 if w.large_text else 15, HOME_MUTED)
	var arrow := UiIcon.art(UiIcon.FORWARD, 18)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(arrow)
	score_bar(group, "Progreso sa pagbasa", completed, total)
	group.get_child(-1).mouse_filter = Control.MOUSE_FILTER_IGNORE


func confirmed_totals() -> Dictionary:
	return w.data["_confirmed_rewards"] if w.data.has("_confirmed_rewards") else Progression.totals(w.data)

func row(number: String, title: String, detail: String, action: Callable, parent: Node = null, locked := false, checkpoint := "", featured := false, icon := "", index_style := {}) -> Button:
	var compact: bool = w.route in ["lessons", "games", "overview", "progress"]
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var face: StyleBoxFlat = w.shell.home_box(Color("fffdf6"),Color("e5dac6"),14,0,14)
	if compact:
		face = w.shell.home_box(Color("f0e7fb") if featured else Color.TRANSPARENT, Color("d7c4ed") if featured else Color("e5dac6"), 14 if featured else 0, 0, 12)
		if not featured:
			face.set_border_width_all(0)
			face.border_width_bottom = int(index_style.get("divider", true))
	if not index_style.is_empty():
		face.content_margin_top = 5
		face.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", face)
	(parent if parent else w.body).add_child(panel)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation",12)
	var press_marker: Control
	if not icon.is_empty():
		var art: TextureRect = w.shell.home_art("workspace/nav-%s-v1.webp" % icon, Vector2(28, 28))
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(art)
		press_marker = art
	elif checkpoint.is_empty() and index_style.has("marker"):
		var art := UiIcon.art(index_style.marker, 28)
		line.add_child(art)
		press_marker = art
	else:
		var marker: Label = w.shell.home_text(number,16,Color("6942a0"),500)
		marker.custom_minimum_size.x = 28
		marker.autowrap_mode = TextServer.AUTOWRAP_OFF
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if checkpoint.is_empty():
			line.add_child(marker)
			press_marker = marker
		else:
			var pin := PanelContainer.new()
			pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pin.custom_minimum_size = Vector2(36,36)
			pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var fill := Color("eee2ff") if checkpoint == "open" else Color("e0f2d9") if checkpoint == "complete" else Color("f5ece0")
			var rim := Color("ad83d4") if checkpoint == "open" else Color("8ab480") if checkpoint == "complete" else Color("cbb69c")
			pin.add_theme_stylebox_override("panel", w.shell.home_box(fill, rim, 18, 2, 0))
			var symbol: Texture2D = index_style.get("marker", UiIcon.CHECK if checkpoint == "complete" else null)
			if symbol:
				var art := UiIcon.art(symbol, 22)
				art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				pin.add_child(art)
				marker.free()
			else:
				marker.text = str(int(number))
				marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				marker.add_theme_color_override("font_color", Color("795f4d") if locked else Color("6942a0"))
				pin.add_child(marker)
			if index_style.has("order"):
				var rail_marker := VBoxContainer.new()
				rail_marker.add_theme_constant_override("separation", 0)
				line.add_child(rail_marker)
				rail_marker.add_child(pin)
				var order_label := copy(rail_marker, str(index_style.order), 14 if w.large_text else 12, HOME_MUTED)
				order_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			else:
				line.add_child(pin)
			press_marker = pin
	var words := VBoxContainer.new()
	words.name = "RowWords"
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 3 if not index_style.is_empty() else 6)
	copy(words,title,22 if compact and w.large_text else 17,Color("3e304c"))
	if not detail.is_empty():
		copy(words,detail,18 if compact and w.large_text else (15 if compact else 14), HOME_MUTED if not index_style.is_empty() else (Color("51317f") if featured else Color("726779")))
	line.add_child(words)
	var trailing: Texture2D = index_style.get("trailing", null if locked else UiIcon.FORWARD)
	if trailing:
		press_marker = UiIcon.art(trailing, 18)
		press_marker.name = "RowArrow"
		line.add_child(press_marker)
	panel.add_child(line)
	var target: Button = w.button("",action,true,panel)
	target.accessibility_name = title+". "+detail
	target.size_flags_vertical = Control.SIZE_EXPAND_FILL
	target.custom_minimum_size.y = 52
	# The button owns input and focus. Its press cue paints below the content.
	panel.move_child(target, 0)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		target.add_theme_stylebox_override(state, empty)
	target.draw.connect(func():
		if target.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]:
			var marker_center := press_marker.get_global_transform() * (press_marker.size * 0.5)
			var center := target.get_global_transform().affine_inverse() * marker_center
			var radius := 21.0 if locked else 14.0
			target.draw_circle(center, radius, Color("eaddca") if locked else Color("e2d2f5"), true, -1.0, true))
	return target

func compact_heading(title: String, portrait: String, include_grade := false) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	w.body.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(words)
	_compact_title(words, title)
	if not w.selected_class.is_empty():
		var context := str(w.selected_class.get("name", "Klase"))
		if include_grade and w.selected_class.has("grade"):
			context = "Grade %s · %s" % [w.selected_class.grade, context]
		copy(words, context, 19 if w.large_text else 16, HOME_MUTED)
	if not portrait.is_empty() and not w.large_text:
		line.add_child(w.shell.home_art("workspace/classmates/%s.webp" % portrait, Vector2(58, 64)))

func _compact_title(parent: Node, title: String) -> Label:
	var heading := copy(parent, title, 34 if w.large_text else 29, Color("3e304c"))
	heading.add_theme_font_override("font", preload("res://scripts/Typography.gd").font("heading", 2.0))
	return heading

func _entry_action(parent: Node, title: String, action: Callable) -> Button:
	var target: Button = w.button(title, action, false, parent)
	EntryButton.style(target, true, false, true)
	target.icon = EntryButton.FORWARD
	target.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	target.expand_icon = true
	target.add_theme_constant_override("icon_max_width", 18)
	target.add_theme_font_size_override("font_size", 20 if w.large_text else 17)
	return target

func aralin_list() -> void:
	w.body.add_theme_constant_override("separation", 10)
	var lessons: Array = w.data.get("lessons", []).filter(func(item): return item.content.get("kind", "lesson") != "game")
	var class_id: String = str(w.selected_class.get("id", ""))
	if aralin_class_id != class_id:
		reset_aralin()
		aralin_class_id = class_id
	if lessons.is_empty():
		var empty := section("Wala pang aralin")
		copy(empty, "Dito lilitaw ang mga araling ibabahagi ng iyong guro.")
		return
	var list := VBoxContainer.new()
	list.name = "AralinLessonList"
	list.add_theme_constant_override("separation", 0)
	w.body.add_child(list)
	list.draw.connect(func():
		if list.size.y > 52:
			list.draw_line(Vector2(30, 26), Vector2(30, list.size.y - 26), Color("e5dac6"), 1.5, true))
	list.resized.connect(list.queue_redraw)
	var finished := 0
	var order := {}
	for index in lessons.size():
		order[lessons[index].id] = index + 1
		if finished == index and w.reading_for(lessons[index].id).complete:
			finished += 1
	var earlier := list
	if finished > 0:
		if finished == lessons.size() and not aralin_all_complete:
			aralin_completed_expanded = null
		aralin_all_complete = finished == lessons.size()
		earlier = _aralin_completed_group(list, finished, finished == lessons.size())
	else:
		aralin_all_complete = false
	for index in lessons.size():
		var item: Dictionary = lessons[index]
		var reading: Dictionary = w.reading_for(item.id)
		var prerequisite := Progression.locked_prerequisite(w.data, item.id)
		var locked := not prerequisite.is_empty()
		var unavailable: bool = item.get("_unavailable", false)
		var page_count: int = item.content.get("pages", []).size()
		var can_read := not locked and not unavailable and page_count > 0
		var saved: bool = can_read and reading.has("lesson_id") and not reading.complete
		var detail := "Handa nang basahin"
		if locked:
			detail = "Tapusin muna ang Aralin %d." % order[prerequisite.id]
		elif unavailable:
			detail = "Kumonekta sa internet para ma-download."
		elif page_count == 0:
			detail = "Wala pang pahinang mababasa."
		else:
			if reading.complete:
				detail = "Tapos nang basahin"
			elif saved:
				detail = "Pahina %s sa %s" % [clampi(int(reading.page) + 1, 1, page_count), page_count]
			else:
				detail += " · %s pahina" % page_count
			if Backend.offline_enabled() and not saved:
				var status: String = Backend.offline_store.status(item.id)
				var offline_detail := status.get_slice(" · ", 1)
				if not offline_detail.is_empty():
					detail += "\n" + offline_detail
		var checkpoint := "locked" if locked or unavailable else ("complete" if reading.complete else "open")
		var parent := earlier if index < finished else list
		var style := {"divider": not saved}
		if saved:
			style.marker = UiIcon.BOOKMARK
			style.trailing = null
		elif locked:
			style.marker = UiIcon.LOCK
		if style.has("marker") or reading.complete:
			style.order = index + 1
		var target := row(str(index + 1), GameWording.publication_title(item.content), detail, w.open_lesson.bind(item), parent, locked, checkpoint, false, "", style)
		target.name = "HomeLesson" + str(index + 1)
		target.set_meta("aralin_lesson_id", item.id)
		target.accessibility_name = "Aralin %d. %s" % [index + 1, target.accessibility_name]
		if saved:
			_aralin_resume(parent, item, detail)


func _aralin_completed_group(list: VBoxContainer, count: int, all_complete: bool) -> VBoxContainer:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 0)
	var title := "Aralin 1" if count == 1 else "Aralin 1–%d" % count
	var detail := "Tapos nang basahin"
	var disclosure := row("", title, detail, func(): group.visible = not group.visible, list, false, "complete", false, "", {"trailing": UiIcon.DOWN})
	disclosure.name = "AralinCompleted"
	list.add_child(group)
	group.visible = all_complete if aralin_completed_expanded == null else bool(aralin_completed_expanded)
	var arrow := disclosure.get_parent().find_child("RowArrow", true, false) as TextureRect
	var sync := func():
		arrow.texture = UiIcon.UP if group.visible else UiIcon.DOWN
		disclosure.accessibility_name = "%s. %s. %s" % [title, detail, "Itago ang mga aralin." if group.visible else "Ipakita ang mga aralin."]
	disclosure.pressed.connect(func():
		aralin_completed_expanded = group.visible
		sync.call())
	sync.call()
	return group


func _aralin_resume(parent: VBoxContainer, item: Dictionary, detail: String) -> void:
	var line := MarginContainer.new()
	line.add_theme_constant_override("margin_left", 60)
	parent.add_child(line)
	var target: Button = w.button("Ituloy ang pagbasa", w.open_lesson.bind(item, true), true, line)
	target.name = "AralinResume"
	target.accessibility_name = "Ituloy ang pagbasa. %s. %s." % [GameWording.publication_title(item.content), detail]
	target.custom_minimum_size.y = 44
	target.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	target.set_meta("wrap_text", false)
	target.autowrap_mode = TextServer.AUTOWRAP_OFF
	target.add_theme_font_size_override("font_size", 20 if w.large_text else 17)
	UiIcon.button(target, UiIcon.FORWARD, 17, true)
	var normal := StyleBoxEmpty.new()
	var hover: StyleBoxFlat = w.shell.home_box(Color("eee2ff"), Color.TRANSPARENT, 8, 0, 0)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		target.add_theme_stylebox_override(state, normal if state == "normal" else hover)
	target.add_theme_color_override("font_color", Color("6942a0"))
	target.add_theme_color_override("font_hover_color", Color("51317f"))
	target.add_theme_color_override("font_pressed_color", Color("51317f"))
	parent.add_child(_reading_divider())


func reset_aralin() -> void:
	aralin_completed_expanded = null
	aralin_all_complete = false
	aralin_class_id = ""
	aralin_return.clear()


func remember_aralin_position(lesson_id: String) -> void:
	var row_control := _aralin_lesson_button(lesson_id)
	aralin_return = {"lesson_id": lesson_id, "scroll": w.shell.scroll.scroll_vertical}
	if row_control:
		aralin_return.row_y = _aralin_row_y(row_control)


func restore_aralin_position() -> void:
	var position := aralin_return.duplicate()
	aralin_return.clear()
	if position.is_empty() or not is_instance_valid(w.shell):
		return
	var pane: ScrollContainer = w.shell.scroll
	await w.get_tree().process_frame
	await w.get_tree().process_frame
	if not is_instance_valid(pane) or pane != w.shell.scroll or w.route != "lessons":
		return
	var row_control := _aralin_lesson_button(position.lesson_id)
	var offset := int(position.scroll)
	if row_control and row_control.is_visible_in_tree() and position.has("row_y"):
		offset += roundi(_aralin_row_y(row_control) - float(position.row_y))
	pane.scroll_vertical = offset


func _aralin_row_y(row_control: Control) -> float:
	var body_transform: Transform2D = w.body.get_global_transform()
	return (body_transform.affine_inverse() * row_control.global_position).y


func _aralin_lesson_button(lesson_id: String) -> Button:
	for button in w.body.find_children("*", "Button", true, false):
		if button.get_meta("aralin_lesson_id", "") == lesson_id:
			return button
	return null

func overview() -> void:
	var item: Dictionary = w.lesson
	var title := _compact_title(w.body, GameWording.publication_title(item.content))
	title.name = "AralinLessonTitle"
	var page_count: int = item.content.pages.size()
	var reading: Dictionary = w.reading_for(item.id)
	var bookmarked := clampi(int(reading.page), 0, page_count - 1)
	var resumable: bool = reading.has("lesson_id") and not reading.complete
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 8)
	w.body.add_child(status)
	if reading.complete or resumable:
		status.add_child(UiIcon.art(UiIcon.CHECK if reading.complete else UiIcon.BOOKMARK, 22))
	var detail := "%d pahina" % page_count
	if reading.complete:
		detail = "Tapos nang basahin"
	elif resumable:
		detail = "Pahina %d sa %d" % [bookmarked + 1, page_count]
	var status_text := copy(status, detail, 20 if w.large_text else 17, HOME_MUTED)
	status_text.name = "AralinReadingStatus"
	status_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var action := "Basahin muli" if reading.complete else ("Ituloy ang pagbasa" if resumable else "Simulan ang pagbasa")
	var read := _entry_action(w.body, action, func():
		w.begin_lesson_reading(0 if reading.complete else bookmarked))
	read.name = "AralinRead"
	w.body.add_child(_reading_divider())
	var description := str(item.content.get("description", "")).strip_edges()
	var stacked: bool = w.large_text or w.shell._student_available_width() < 360
	var story: BoxContainer = VBoxContainer.new() if stacked else HBoxContainer.new()
	story.add_theme_constant_override("separation", 12)
	w.body.add_child(story)
	if not description.is_empty():
		var summary := copy(story, description, 20 if w.large_text else 17, HOME_INK)
		summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var art := _overview_character()
	art.size_flags_horizontal = Control.SIZE_SHRINK_END
	story.add_child(art)
	var activities: Array = item.content.get("activities", [])
	if reading.complete and (not item.content.questions.is_empty() or not activities.is_empty()):
		w.body.add_child(_reading_divider())
		copy(w.body, "Mga gawain", 22 if w.large_text else 19, HOME_INK)
		var games := VBoxContainer.new()
		games.add_theme_constant_override("separation", 0)
		w.body.add_child(games)
		if not item.content.questions.is_empty():
			row("", "Balikan ang resulta" if w.attempt_for(item.id).get("complete", false) else "Pili-salita", "", w.start_game.bind(item), games, false, "", false, "games")
		for activity in activities:
			row("", str(w.activity_ui.NAMES[activity.mode]), "", w.activity_ui.open.bind(item, activity), games, false, "", false, "games")


func _reading_divider() -> HSeparator:
	var divider := HSeparator.new()
	var rule := StyleBoxLine.new()
	rule.color = Color("e5dac6")
	divider.add_theme_stylebox_override("separator", rule)
	return divider


func _overview_character() -> TextureRect:
	var art := LessonReadingAnimatic.new()
	art.name = "AralinOverviewCharacter"
	art.custom_minimum_size = Vector2(70, 82) if w.large_text else Vector2(78, 96)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sheet: Texture2D = w.shell.home_texture(MARIELLA_READING)
	var cell_width := sheet.get_width() / 3.0
	for index in range(3):
		var pose := AtlasTexture.new()
		pose.atlas = sheet
		pose.region = Rect2(index * cell_width, 0, cell_width, sheet.get_height())
		pose.filter_clip = true
		art.poses.append(pose)
	return art


func reader(is_preview := false) -> void:
	var item: Dictionary = w.lesson
	var page_count: int = item.content.pages.size()
	var page_text: String = item.content.pages[w.page].text
	w.body.add_theme_constant_override("separation", 12)
	var title := copy(w.body, GameWording.publication_title(item.content), 24 if w.large_text else 22, HOME_INK)
	title.add_theme_font_override("font", HEADING.font("heading", 1.2))
	var tools := HBoxContainer.new()
	tools.name = "ReadingTools"
	tools.add_theme_constant_override("separation", 12)
	w.body.add_child(tools)
	var progress := VBoxContainer.new()
	progress.alignment = BoxContainer.ALIGNMENT_CENTER
	progress.add_theme_constant_override("separation", 8)
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(progress)
	var page_position := "Pahina %s sa %s" % [w.page + 1, page_count]
	var position := copy(progress, page_position, 17 if w.large_text else 15, Color("61516d"))
	position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var meter := ProgressBar.new()
	meter.max_value = page_count
	meter.value = w.page + 1
	meter.show_percentage = false
	meter.accessibility_name = page_position
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.custom_minimum_size.y = 6
	meter.add_theme_stylebox_override("background", w.shell.home_box(Color("e9dfd2"), Color.TRANSPARENT, 4, 0, 0))
	meter.add_theme_stylebox_override("fill", w.shell.home_box(Color("7644c6"), Color.TRANSPARENT, 4, 0, 0))
	progress.add_child(meter)
	var text_size: Button = w.button("Teksto",func():
		if is_preview:
			w.large_text = not w.large_text
		else:
			w.set_student_text_size(not w.large_text)
		w.render()
		Motion.transfer_focus(w.body.get_node("ReadingTools/ReaderTextSize")), true, tools)
	UiIcon.button(text_size, UiIcon.MINUS if w.large_text else UiIcon.ADD, 18)
	text_size.name = "ReaderTextSize"
	text_size.accessibility_name = "Karaniwang laki ng teksto" if w.large_text else "Palakihin ang teksto"
	text_size.custom_minimum_size = Vector2(110, 48)
	text_size.set_meta("wrap_text", false)

	var paper := VBoxContainer.new()
	paper.add_theme_constant_override("separation", 8)
	w.body.add_child(paper)
	w.narration_control("Pakinggan ang pahina", page_text, paper)
	var passage := copy(paper, page_text, 25 if w.large_text else 20, HOME_INK)
	passage.name = "ReadingPassage"
	passage.add_theme_constant_override("line_spacing", 10 if w.large_text else 8)

	if is_preview:
		if w.page < page_count - 1:
			_entry_action(w.body, "Susunod na pahina", func(): w.turn_page(w.page + 1)).set_meta("audio_silent", true)
		if w.page > 0:
			var previous := _reader_previous(w.body)
			previous.text = "Nakaraang pahina"
		if not item.content.glossary.is_empty():
			_reader_glossary(w.body, item.content.glossary)
		return

	w.read_aloud.configure(str(item.id) + ":" + str(w.page), page_text)
	disclosure("Tulong sa pagbasa", "ReadingHelpOptions", func():
		if not item.content.glossary.is_empty():
			_reader_glossary(w.body, item.content.glossary)
		disclosure("Magsanay bumasa · opsyonal", "ReadingHelp", func():
			var practice := preload("res://scripts/ReadAloudPanel.gd").new()
			w.body.add_child(practice)
			practice.build(w, w.read_aloud)))
	_reader_footer(page_count)


func _reader_glossary(host: VBoxContainer, glossary: Array) -> void:
	disclosure("Kahulugan ng mga salita", "ReadingGlossary", func():
		for word in glossary:
			var definition: Button = w.button(word.word, w.notify.bind(word.meaning, "information", word.word), true, w.body)
			definition.accessibility_name = word.word + " · kahulugan"
			definition.alignment = HORIZONTAL_ALIGNMENT_LEFT
			definition.custom_minimum_size.y = 48
			definition.set_meta("audio_cue", "word-reveal"), host)


func _reader_previous(parent: Node) -> Button:
	var previous: Button = w.button("Nakaraan", w.turn_page.bind(w.page - 1), true, parent)
	previous.name = "ReaderPrevious"
	previous.accessibility_name = "Nakaraang pahina"
	UiIcon.button(previous, UiIcon.BACK, 16)
	previous.custom_minimum_size.y = 48
	previous.set_meta("audio_silent", true)
	return previous


func _reader_footer(page_count: int) -> void:
	var actions: HBoxContainer = w.shell.build_student_reader_footer()
	if page_count > 1:
		var previous := _reader_previous(actions)
		previous.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		previous.size_flags_vertical = Control.SIZE_FILL
		previous.set_meta("wrap_text", false)
		previous.autowrap_mode = TextServer.AUTOWRAP_OFF
		previous.set_meta("blocked", w.page == 0)
		previous.disabled = w.page == 0
	var last: bool = w.page == page_count - 1
	var label := "Tapos ko nang basahin" if last else "Susunod na pahina"
	var action: Callable = w.complete_reading if last else w.turn_page.bind(w.page + 1)
	var forward := _entry_action(actions, label, action)
	forward.name = "ReaderFinish" if last else "ReaderNext"
	forward.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	forward.size_flags_stretch_ratio = 1.65
	if not last:
		forward.set_meta("audio_silent", true)

func score_bar(parent: VBoxContainer, title: String, score: int, total: int) -> void:
	if total <= 0:
		return
	var bar := ProgressBar.new()
	bar.max_value = 100.0
	bar.step = 0.0
	bar.value = 100.0 * score / total
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	bar.accessibility_name = title + " · " + Presentation.score_text(score, total)
	bar.add_theme_stylebox_override("background", w.shell.home_box(Color("e7dfeb"), Color.TRANSPARENT, 6, 0, 0))
	bar.add_theme_stylebox_override("fill", w.shell.home_box(Color("78519c"), Color.TRANSPARENT, 6, 0, 0))
	parent.add_child(bar)

func progress() -> void:
	var publications: Array = w.data.get("lessons", [])
	var confirmed_reading: Dictionary = w.data.get("_confirmed_reading", {})
	var legacy_attempts := {}
	for record in w.data.get("attempts", []):
		legacy_attempts[record.lesson_id] = record
	var reading_rows: Array[Dictionary] = []
	var assessment_rows: Array[Dictionary] = []
	var practice_rows: Array[Dictionary] = []
	var publications_by_id := {}
	var assessment_indexes := {}
	var authored_results := {}
	var reading_count := 0
	var has_games := false
	for item in publications:
		var content: Dictionary = item.content
		var title := GameWording.publication_title(content)
		var is_game: bool = content.get("kind", "lesson") == "game"
		var legacy: Dictionary = legacy_attempts.get(item.id, {})
		publications_by_id[item.id] = item
		has_games = has_games or is_game or item.get("_has_games", false) or not content.get("activities", []).is_empty()
		if not is_game:
			var reading: Dictionary = w.reading_for(item.id)
			var pending: bool = reading.get("pending_sync", false)
			var confirmed: bool = confirmed_reading.has(item.id) or (reading.complete and not pending)
			var detail := "Natapos ang pagbasa" if confirmed else "Hindi pa nasisimulan"
			if not confirmed and reading.has("lesson_id") and not reading.complete:
				var page := int(reading.page) + 1
				var pages: int = content.get("pages", []).size()
				detail = "Naka-save sa pahina %d" % page
				if pages > 0:
					detail += " sa %d" % pages
			if pending:
				detail = detail + " · Naghihintay ng sync" if confirmed or not reading.complete else "Natapos sa device · Naghihintay ng sync"
			reading_count += int(confirmed)
			var saved: bool = reading.has("lesson_id") and not reading.complete and not confirmed
			var action := Callable()
			if w._home_reading_available(item):
				action = w.open_lesson.bind(item, saved)
			reading_rows.append({
				"key": "reading:" + str(item.id), "title": title, "detail": detail,
				"started": confirmed or reading.has("lesson_id"), "saved": saved, "action": action,
				"pending": pending, "date": _progress_date(reading), "icon": "lessons",
			})
		if not legacy.is_empty() or not content.get("questions", []).is_empty():
			has_games = true
			var id := str(legacy.get("id", ""))
			if not id.is_empty():
				assessment_indexes[id] = assessment_rows.size()
			assessment_rows.append(_progress_result(item, {}, "Pili-salita", legacy, true))

	for record in w.data.get("activity_attempts", []):
		var item: Dictionary = publications_by_id.get(record.get("lesson_id"), {})
		if item.is_empty():
			continue
		has_games = true
		var mode := str(record.get("mode", ""))
		var game_title: String = w.activity_ui.NAMES.get(mode, "Laro")
		var activity := _progress_match_activity(item, record)
		var row := _progress_result(item, activity, game_title, record)
		if record.get("kind") == "practice":
			practice_rows.append(row)
			continue
		var activity_id := str(activity.get("id", record.get("activity_id", "")))
		if not activity_id.is_empty():
			authored_results[[record.lesson_id, activity_id]] = true
		var id := str(record.get("id", ""))
		if not id.is_empty() and assessment_indexes.has(id):
			var index: int = assessment_indexes[id]
			var existing := assessment_rows[index]
			if row.confirmed and (not existing.confirmed or (row.reviewable and not existing.reviewable)):
				assessment_rows[index] = row
			continue
		if not id.is_empty():
			assessment_indexes[id] = assessment_rows.size()
		assessment_rows.append(row)

	for item in publications:
		for activity in item.content.get("activities", []):
			var mode := str(activity.get("mode", ""))
			if mode in ["flashcard", "typing"] or authored_results.has([item.id, activity.id]):
				continue
			var game_title: String = w.activity_ui.NAMES.get(mode, "Laro")
			assessment_rows.append(_progress_result(item, activity, game_title, {}))

	var assessment_count := 0
	for row in assessment_rows:
		assessment_count += int(row.confirmed)
	_progress_summary(reading_count, reading_rows.size(), assessment_count)
	var assessments := _progress_ordered(assessment_rows)
	var featured := {}
	for result in assessments:
		if result.confirmed and result.reviewable:
			featured = result
			break
	if featured.is_empty():
		for reading in _progress_ordered(reading_rows):
			if reading.saved and reading.action.is_valid():
				featured = reading
				break
	if not featured.is_empty():
		_progress_feature(featured)
	elif publications.is_empty():
		copy(w.body, "Dito lilitaw ang mga tala kapag nagbahagi ang guro ng gawain.", _progress_size())

	_progress_connection()
	_progress_section_title(w.body, "Mga tala")
	var records := reading_rows + assessment_rows + practice_rows
	var recent := _progress_ordered(records.filter(func(entry): return entry.started and entry.key != featured.get("key", "")))
	_progress_rows(w.body, recent.slice(0, 2), "Wala pang naitalang gawain." if featured.is_empty() else "", "recent")
	if not records.is_empty():
		disclosure("Tingnan lahat ng tala", "ProgressAllRecords", func():
			_progress_group("Pagbasa", "ProgressReading", _progress_ordered(reading_rows), "Wala pang babasahing ibinahagi.")
			_progress_group("Unang pagtataya", "ProgressAssessments", assessments, "Wala pang resulta ng unang pagtataya.")
			_progress_group("Pagsasanay", "ProgressPractice", _progress_ordered(practice_rows), "Wala pang naitalang pagsasanay."))
	if featured.is_empty() and has_games:
		_entry_action(w.body, "Pumunta sa Laro", func(): w.navigate(2)).name = "ProgressGoToGames"
	var medal := preload("res://assets/workspace/notification-icons/achievement.png")
	var rewards := disclosure("Mga nakamit", "ProgressAchievements", _progress_rewards, null, null, medal)
	rewards.name = "ProgressRewards"


func _progress_rewards() -> void:
	var rewards: VBoxContainer = w.body
	var totals := confirmed_totals()
	var summary := VBoxContainer.new()
	summary.add_theme_constant_override("separation", 3)
	rewards.add_child(summary)
	var heading := copy(summary, "Antas %d · %d XP · %d bituin" % [totals.level, totals.xp, totals.stars], 23 if w.large_text else 20, HOME_INK)
	heading.add_theme_font_override("font", HEADING.font("heading", 2.0))
	@warning_ignore("integer_division")
	var remaining: int = int(totals.xp_remaining) / Progression.XP_PER_COMPLETION
	copy(summary, "%d pang pagbasa o pagtataya para maabot ang Antas %d." % [remaining, totals.level + 1], _progress_size(), HOME_MUTED)
	disclosure("Paano nakukuha ang mga gantimpala?", "ProgressRewardRules", func():
		copy(w.body, "Maaaring mapataas sa pagsasanay ang bituin ng bawat pagtataya. Makakakuha ng 3 bituin sa %d%% pataas, 2 mula %d%% hanggang bago %d%%, at 1 sa mas mababa sa %d%%." % [
			Progression.THREE_STAR_PERCENT, Progression.TWO_STAR_PERCENT, Progression.THREE_STAR_PERCENT, Progression.TWO_STAR_PERCENT], _progress_size())
		copy(w.body, "%d XP sa unang pagkumpleto ng bawat pagbasa at bawat may-markang pagtataya. Madaragdag ang gantimpala kapag nakumpirma ang tala." % Progression.XP_PER_COMPLETION, _progress_size())
	, rewards)
	w.show_achievements(true)


func _progress_match_activity(item: Dictionary, record: Dictionary) -> Dictionary:
	var activity_id := str(record.get("activity_id", ""))
	var matches: Array = item.content.get("activities", []).filter(func(activity):
		return activity.get("mode") == record.get("mode") if activity_id.is_empty() else activity.get("id") == activity_id)
	return matches[0] if matches.size() == 1 else {}


func _progress_result(item: Dictionary, activity: Dictionary, game_title: String, record: Dictionary, legacy := false) -> Dictionary:
	var pending: bool = record.get("pending_sync", false)
	var complete: bool = record.get("complete", false)
	var practice: bool = record.get("kind") == "practice"
	var total := Progression.points_possible(record)
	var confirmed: bool = not practice and not pending and complete and record.get("score") != null and total > 0
	var detail := "Hindi pa naitala"
	if pending:
		detail = "Naka-save sa device · Naghihintay ng sync"
	elif confirmed:
		detail = Presentation.score_text(int(record.score), total)
	elif not record.is_empty() and not complete:
		detail = "Hindi pa natapos"
	elif complete:
		detail = "Natapos ang pagsasanay" if practice else "Wala pang marka"
	if practice:
		detail += " · Walang marka"
		if record.get("mode") == "flashcard":
			detail += "\nSariling pagtataya"
	var prompts: Array = item.content.get("questions", []) if legacy else activity.get("items", [])
	var answers: Array = record.get("answers", [])
	var same_revision := int(item.get("lesson_revision", 1)) == int(record.get("lesson_revision", 1))
	var reviewable: bool = complete and not pending and same_revision and not item.get("_unavailable", false) and not answers.is_empty() and answers.size() <= prompts.size()
	if reviewable:
		reviewable = Progression.locked_prerequisite(w.data, item.id).is_empty()
	var title := _progress_game_title(game_title, GameWording.publication_title(item.content))
	var action := Callable()
	if reviewable:
		action = w.open_recorded_result.bind(item, activity, record)
	elif confirmed:
		action = func(): w.notify(detail, "information", title)
	var key := "result:" + str(record.get("id", ""))
	if record.get("id", "") == "":
		key = JSON.stringify(["result", item.id, activity.get("id", record.get("mode", "legacy")), practice, _progress_date(record)])
	return {
		"key": key, "title": title, "detail": detail, "started": not record.is_empty(),
		"confirmed": confirmed, "reviewable": reviewable, "pending": pending,
		"game": game_title, "publication": GameWording.publication_title(item.content), "icon": "games",
		"date": _progress_date(record), "action": action, "score": int(record.get("score", 0)) if confirmed else 0, "total": total,
	}


func _progress_date(record: Dictionary) -> String:
	var date = record.get("completed_at") if record.get("completed_at") else record.get("updated_at")
	return str(date) if date else ""


func _progress_ordered(rows: Array) -> Array:
	# Preserve publication order for records that predate timestamps.
	var indexes := range(rows.size())
	indexes.sort_custom(func(first, second):
		var a: Dictionary = rows[first]
		var b: Dictionary = rows[second]
		if a.started != b.started:
			return a.started
		if a.date != b.date:
			return a.date > b.date
		return first < second)
	return indexes.map(func(index): return rows[index])


func _progress_game_title(game: String, publication: String) -> String:
	return game if game == publication else game + " · " + publication


func _progress_summary(reading_count: int, reading_total: int, assessment_count: int) -> void:
	var summary := VBoxContainer.new()
	summary.name = "ProgressSummary"
	summary.add_theme_constant_override("separation", 4)
	w.body.add_child(summary)
	var heading := copy(summary, "Progreso", 27 if w.large_text else 25, HOME_INK)
	heading.add_theme_font_override("font", HEADING.font("heading", 2.0))
	copy(summary, "Klase: " + str(w.selected_class.get("name", "")), _progress_size(), HOME_MUTED)
	for metric in [
		[UiIcon.BOOKMARK, "%d sa %d pagbasa ang natapos" % [reading_count, reading_total] if reading_total else "Wala pang ibinahaging pagbasa", "ProgressReadingCount"],
		[UiIcon.CHECK, ("%d naitalang pagtataya" if w.large_text else "%d unang pagtataya ang naitala") % assessment_count, "ProgressAssessmentCount"],
	]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		summary.add_child(line)
		line.add_child(UiIcon.art(metric[0], 20))
		var words := copy(line, metric[1], _progress_size(), HOME_INK)
		words.name = metric[2]
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if metric[2] == "ProgressAssessmentCount":
			words.accessibility_name = "%d unang pagtataya ang naitala" % assessment_count


func _progress_feature(entry: Dictionary) -> void:
	var result: bool = entry.get("reviewable", false)
	var panel := section("")
	var surface := panel.get_parent() as PanelContainer
	surface.name = "ProgressFeatured"
	surface.add_theme_stylebox_override("panel", w.shell.home_box(Color("eee4fa"), Color.TRANSPARENT, 16, 0, 10))
	panel.add_theme_constant_override("separation", 5)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	panel.add_child(top)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 1)
	top.add_child(words)
	copy(words, "Unang pagtataya" if result else "Naka-save na pagbasa", 16 if w.large_text else 14, HOME_MUTED)
	var title := copy(words, entry.game if result else entry.title, 22 if w.large_text else 23, HOME_INK)
	title.add_theme_font_override("font", HEADING.font("heading", 2.0))
	if not w.large_text:
		top.add_child(w.shell.home_art("workspace/nav-%s-v1.webp" % entry.icon, Vector2(44, 44)))
	if result and entry.game != entry.publication:
		var publication := copy(panel, entry.publication, _progress_size(), HOME_INK)
		publication.max_lines_visible = 1
		publication.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if result:
		var score := copy(panel, "%d sa %d" % [entry.score, entry.total], 21 if w.large_text else 23, HOME_INK)
		score.add_theme_font_override("font", HEADING.font("heading", 2.0))
	else:
		copy(panel, entry.detail, _progress_size(), HOME_INK)
	var target := _entry_action(panel, "Balikan ang resulta" if result else "Ituloy ang pagbasa", func(): pass)
	target.name = "ProgressPrimaryAction"
	target.accessibility_name = "%s. %s. %s." % [target.text, entry.title, entry.detail]
	_bind_progress_entry(target, entry, "featured")


func _progress_connection() -> void:
	if Backend.offline_enabled():
		var store = Backend.offline_store
		if store.offline:
			copy(w.body, "Offline · Mula sa na-save na tala ng klase", _progress_size()).name = "ProgressOffline"
		if store.waiting_count() > 0:
			copy(w.body, "%d kahilingan ang naka-save sa device at naghihintay ng sync." % store.waiting_count(), _progress_size())
		for conflict in store.state.get("conflicts", []):
			copy(w.body, str(conflict), _progress_size())
		var error: String = store.storage_error if not store.storage_error.is_empty() else store.download_error
		if not error.is_empty():
			copy(w.body, error, _progress_size())
		if store.offline or store.waiting_count() > 0 or not error.is_empty() or not store.state.get("conflicts", []).is_empty():
			w.button("Suriin at mag-sync muli", w.retry_sync, true).name = "ProgressSync"
	if Backend.fixture_mode:
		w.label("LOCAL FIXTURE · FICTIONAL CONTENT", 18, w.accent())


func _progress_size() -> int:
	return 19 if w.large_text else 15


func _progress_group(title: String, node_name: String, rows: Array, empty_message: String) -> void:
	var contents := VBoxContainer.new()
	contents.name = node_name
	contents.add_theme_constant_override("separation", 5)
	w.body.add_child(contents)
	_progress_section_title(contents, title)
	_progress_rows(contents, rows, empty_message, node_name)


func _progress_section_title(parent: Node, title: String) -> void:
	var heading := copy(parent, title, 23 if w.large_text else 19, Color("3e304c"))
	heading.add_theme_font_override("font", preload("res://scripts/Typography.gd").font("heading", 2.0))


func _progress_rows(parent: VBoxContainer, rows: Array, empty_message: String, group: String) -> void:
	if rows.is_empty():
		if not empty_message.is_empty():
			copy(parent, empty_message, _progress_size())
		return
	var list := _laro_list(parent)
	for entry in rows:
		if entry.action.is_valid():
			var target := row("", entry.title, entry.detail, func(): pass, list, false, "", false, entry.icon, {"divider": true})
			_bind_progress_entry(target, entry, group)
			continue
		var static_words := VBoxContainer.new()
		static_words.add_theme_constant_override("separation", 3)
		list.add_child(static_words)
		copy(static_words, entry.title, 21 if w.large_text else 17, HOME_INK)
		copy(static_words, entry.detail, _progress_size())
		list.add_child(_reading_divider())


func _bind_progress_entry(target: Button, entry: Dictionary, group: String) -> void:
	target.set_meta("progress_key", entry.key)
	target.set_meta("progress_group", group)
	target.pressed.connect(func():
		if w.route != "progress":
			return
		var position := {
			"key": entry.key, "group": group, "scroll": w.shell.scroll.scroll_vertical,
			"row_y": _aralin_row_y(target), "focus": target.has_focus(),
		}
		progress_return = position
		await entry.action.call()
		if w.route == "progress":
			progress_return.clear())


func restore_progress_position() -> void:
	var position := progress_return.duplicate()
	progress_return.clear()
	var body: VBoxContainer = w.body
	var pane: ScrollContainer = w.shell.scroll
	await w.get_tree().process_frame
	await w.get_tree().process_frame
	if position.is_empty() or not is_instance_valid(body) or body != w.body or w.route != "progress":
		return
	var target: Button
	for button in body.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.get_meta("progress_key", "") == position.key:
			target = button
			if button.get_meta("progress_group", "") == position.group:
				break
	var offset: int = position.scroll
	if target:
		offset += roundi(_aralin_row_y(target) - float(position.row_y))
		if position.focus:
			Motion.transfer_focus(target)
	pane.scroll_vertical = offset

func game_heading(title: String, context := "") -> VBoxContainer:
	var group := VBoxContainer.new()
	group.name = "GameHeading"
	group.add_theme_constant_override("separation", 4)
	w.body.add_child(group)
	_compact_title(group, title)
	if not context.is_empty() and context != title:
		copy(group, context, 19 if w.large_text else 16, Color("61516d"))
	return group

func game_round(position: String, completed: int, total: int) -> VBoxContainer:
	if not w.student_game_detail():
		var preview_heading := game_heading(GameWording.publication_title(w.lesson.content), position)
		preview_heading.add_theme_constant_override("separation", 7)
		preview_heading.get_child(0).add_theme_font_size_override("font_size", 27 if w.large_text else 22)
		w.activity_progress(completed, total, preview_heading)
		return preview_heading
	w.body.add_theme_constant_override("separation", 8)
	var group := VBoxContainer.new()
	group.name = "GameHeading"
	group.add_theme_constant_override("separation", 4)
	w.body.add_child(group)
	var status := HBoxContainer.new()
	status.name = "GameRoundStatus"
	status.add_theme_constant_override("separation", 9)
	group.add_child(status)
	var text := copy(status, position, 19 if w.large_text else 18, Color("583b79"))
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.activity_progress(completed, total, group)
	return group


func game_emblem(parent: Control, mode: String, width: int) -> TextureRect:
	var icon := UiIcon.art(GameIcons.for_mode(mode), width)
	icon.name = "GameEmblem"
	parent.add_child(icon)
	return icon


func game_surface(texture: Texture2D, edge: Vector2, inset: Vector2) -> StyleBoxTexture:
	var face := StyleBoxTexture.new()
	face.texture = texture
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		var horizontal: bool = side == SIDE_LEFT or side == SIDE_RIGHT
		face.set_texture_margin(side, edge.x if horizontal else edge.y)
		face.set_content_margin(side, inset.x if horizontal else inset.y)
	return face

func prepare_game_animatic(route: String) -> void:
	if game_animatic_route != route:
		game_animatic_route = route
		game_animatic_key = ""
		game_animatic_started = -1


func _game_character(name: String, fallback: String, dimensions: Vector2) -> TextureRect:
	var path := "workspace/games/" + name.to_snake_case() + "-"
	var animated := ResourceLoader.exists("res://assets/" + path + "1.png")
	var art: TextureRect = w.shell.home_art(path + "1.png" if animated else fallback, dimensions)
	art.name = name
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if animated:
		var key := "%s:%s:%s" % [name, w.lesson.get("id", ""), w.activity_ui.activity.get("id", "")]
		if game_animatic_key != key:
			game_animatic_key = key
			game_animatic_started = Time.get_ticks_msec()
		var resting: Texture2D = w.shell.home_texture(path + "3.png")
		var middle: Texture2D = w.shell.home_texture(path + "2.png")
		var poses: Array[Texture2D] = [art.texture, middle, resting]
		art.ready.connect(_loop_game_poses.bind(art, poses, game_animatic_started), CONNECT_ONE_SHOT)
	return art


func _loop_game_poses(art: TextureRect, poses: Array[Texture2D], started: int) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	art.add_child(timer)
	var end_times := [750, 1350, 2500]
	var update := func():
		if Motion.reduced():
			timer.stop()
			art.texture = poses[2]
			return
		if not Motion.active:
			art.texture = poses[2]
			timer.start(0.2)
			return
		var phase := posmod(Time.get_ticks_msec() - started, int(end_times.back()))
		var index := 0 if phase < end_times[0] else (1 if phase < end_times[1] else 2)
		art.texture = poses[index]
		timer.start((int(end_times[index]) - phase) / 1000.0)
	timer.timeout.connect(update)
	Motion.preference_changed.connect(update)
	art.tree_exiting.connect(func(): Motion.preference_changed.disconnect(update), CONNECT_ONE_SHOT)
	update.call()


func game_instructions(instructions: String, narration: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	w.body.add_child(line)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 5)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	copy(words, "Panuto", 22 if w.large_text else 20, HOME_INK)
	if not instructions.is_empty():
		copy(words, instructions, 19 if w.large_text else 16, HOME_INK)
	line.add_child(_game_character("LeinPanuto", "workspace/classmates/lein.webp",
		Vector2(72, 92) if w.large_text else Vector2(98, 116)))
	w.narration_control("Pakinggan", narration, w.body)


func game_text_action(parent: VBoxContainer, caption: String, action: Callable) -> Button:
	var control: Button = w.button(caption, action, true, parent)
	control.add_theme_font_size_override("font_size", 18 if w.large_text else 17)
	var normal: StyleBoxFlat = w.shell.home_box(Color.TRANSPARENT, Color.TRANSPARENT, 10, 0, 3)
	var pressed: StyleBoxFlat = w.shell.home_box(Color("eee2ff"), Color.TRANSPARENT, 10, 0, 3)
	control.add_theme_stylebox_override("normal", normal)
	control.add_theme_stylebox_override("hover", pressed)
	control.add_theme_stylebox_override("pressed", pressed)
	control.add_theme_stylebox_override("hover_pressed", pressed)
	return control


func game_panel(title: String, detail: String) -> VBoxContainer:
	var panel := section("")
	copy(panel, title, 24 if w.large_text else 20, Color("3e304c"))
	if not detail.strip_edges().is_empty():
		copy(panel, detail, 19 if w.large_text else 16)
	return panel

func game_prompt(prompt: String, instructions: String, emblem := "", compact := false) -> void:
	if w.student_game_detail():
		var layout := VBoxContainer.new()
		layout.add_theme_constant_override("separation", 5)
		w.body.add_child(layout)
		if not emblem.is_empty():
			var art := game_emblem(layout, emblem, 48 if w.large_text else 64)
			art.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var question := copy(layout, prompt, 24 if compact else (26 if w.large_text else 28), HOME_INK)
		question.add_theme_font_override("font", HEADING.font("heading", 1.8))
		if not instructions.is_empty():
			copy(layout, instructions, 17 if w.large_text else 15, HOME_MUTED)
		return
	var panel := section("")
	var face: StyleBoxFlat = w.shell.home_box(Color("f2e9fc"), Color("d2bce9"), 18, 0, 16)
	face.border_width_left = 4
	(panel.get_parent() as PanelContainer).add_theme_stylebox_override("panel", face)
	panel.add_theme_constant_override("separation", 7)
	var question := _compact_title(panel, prompt)
	question.add_theme_font_size_override("font_size", 26 if w.large_text else 22)
	if not instructions.is_empty():
		copy(panel, instructions, 19 if w.large_text else 16, Color("584864"))

func game_tile(control: Button, selected: bool, destination := false) -> void:
	# These tiles provide their own press states.
	control.set_meta("motion_bound", true)
	var face := Color("fffdf7")
	var edge := Color("d5c1e9")
	if destination:
		face = Color("f3edf9")
	if selected:
		face = Color("e7d6fa")
		edge = Color("7442b7")
	var normal: StyleBoxFlat = w.shell.home_box(face, edge, 13, 3, 12)
	var hover: StyleBoxFlat = w.shell.home_box(face.lerp(Color("e7d6fa"), 0.25), edge, 13, 3, 12)
	var pressed: StyleBoxFlat = w.shell.home_box(face, Color("7442b7"), 13, 0, 12)
	pressed.set_border_width_all(2)
	control.add_theme_stylebox_override("normal", normal)
	control.add_theme_stylebox_override("hover", hover)
	for state in ["pressed", "hover_pressed"]:
		control.add_theme_stylebox_override(state, pressed)
	if destination:
		control.add_theme_stylebox_override("disabled", w.shell.home_box(face, edge, 13, 0, 12))
		control.add_theme_color_override("font_disabled_color", Color("584864"))

func game_saved_panel() -> void:
	game_panel("Naka-save sa device", "Makukuha ang resulta pagkatapos mag-sync.")

func result_heading(detail: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	w.body.add_child(line)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 6)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	var heading := _compact_title(words, "Natapos mo ang laro!")
	heading.add_theme_font_size_override("font_size", 27 if w.large_text else 29)
	copy(words, detail, 20 if w.large_text else 18, Color("51317f"))
	line.add_child(_game_character("AddieResulta", "workspace/addie.png",
		Vector2(76, 94) if w.large_text else Vector2(104, 120)))
	var publication := GameWording.publication_title(w.lesson.get("content", {}))
	if not publication.is_empty():
		copy(w.body, publication, 17 if w.large_text else 15, HOME_MUTED)
	w.body.add_child(_reading_divider())

func gallery() -> void:
	var class_id: String = str(w.selected_class.get("id", ""))
	if laro_class_id != class_id:
		reset_laro()
		laro_class_id = class_id
	w.body.add_theme_constant_override("separation", 10)
	var ready: Array[Dictionary] = []
	var blocked: Array[Dictionary] = []
	var completed: Array[Dictionary] = []
	var missing: Array[Dictionary] = []
	var featured: Dictionary = {}
	var offline: bool = Backend.offline_enabled() and Backend.offline_store.offline
	for item in w.data.get("lessons", []):
		var content: Dictionary = item.content
		var standalone: bool = content.get("kind", "lesson") == "game"
		if item.get("_unavailable", false):
			if item.get("_has_games", false) or standalone:
				missing.append({
					"key": JSON.stringify([item.id, "download"]),
					"title": GameWording.publication_title(content), "detail": "Kumonekta para mag-download",
					"action": w.show_missing_download, "opens_download": true,
				})
			continue
		var prerequisite := Progression.locked_prerequisite(w.data, item.id)
		if prerequisite.is_empty() and not standalone and not w.reading_for(item.id).complete:
			prerequisite = item
		var activities: Array = content.get("activities", []).duplicate()
		if not content.get("questions", []).is_empty():
			activities.push_front({})
		for activity in activities:
			var entry := _game_entry(item, activity, prerequisite, offline)
			if not prerequisite.is_empty():
				blocked.append(entry)
			elif entry.complete:
				completed.append(entry)
			else:
				ready.append(entry)
				if featured.is_empty() or entry.priority < featured.priority:
					featured = entry
	if not featured.is_empty():
		ready.erase(featured)
	elif not blocked.is_empty():
		featured = blocked.pop_front()
	elif not missing.is_empty():
		featured = missing.pop_front()
	if not featured.is_empty():
		_laro_feature(featured)

	if not ready.is_empty():
		copy(w.body, "Handa nang laruin", 22 if w.large_text else 20, HOME_INK)
		var list := _laro_list(w.body)
		list.name = "LaroReady"
		for index in ready.size():
			var target := _laro_row(list, ready[index], "games")
			target.name = "LaroGame%d" % (index + 1)
	if not blocked.is_empty():
		_laro_group("Kailangan munang basahin", "LaroReading", blocked, UiIcon.LOCK)
	if not missing.is_empty():
		_laro_group("Kailangan pang i-download", "LaroDownloads", missing, UiIcon.RETRY)
	if not completed.is_empty():
		var returning_to_result := completed.any(func(entry): return entry.key == laro_return.get("key", ""))
		if returning_to_result:
			laro_groups["LaroCompleted"] = true
		_laro_group("Balikan ang mga laro", "LaroCompleted", completed, UiIcon.CHECK, featured.is_empty())
	if featured.is_empty() and completed.is_empty():
		var empty := section("Wala pang larong ibinahagi")
		copy(empty, "Dito lilitaw ang mga larong ibabahagi ng iyong guro.", 19 if w.large_text else 16)


func _laro_feature(entry: Dictionary) -> void:
	var panel := section("")
	var face: StyleBoxFlat = w.shell.home_box(Color("f0e7fb"), Color.TRANSPARENT, 16, 0, 12)
	(panel.get_parent() as PanelContainer).add_theme_stylebox_override("panel", face)
	panel.add_theme_constant_override("separation", 5)
	if entry.get("resumable", false):
		copy(panel, "Nasimulan na", 17 if w.large_text else 15, HOME_MUTED)
	var title_line := HBoxContainer.new()
	title_line.add_theme_constant_override("separation", 8)
	panel.add_child(title_line)
	var symbol := GameIcons.for_mode(entry.get("mode", ""))
	var title := copy(title_line, entry.title, 24 if w.large_text else 23, HOME_INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", HEADING.font("heading", 2.0))
	if symbol:
		title_line.add_child(UiIcon.art(symbol, 34 if w.large_text else 46))
	copy(panel, entry.detail, 17 if w.large_text else 15, HOME_MUTED)
	var target := _entry_action(panel, entry.get("caption", "I-download ang laro"), _open_laro_entry.bind(entry))
	target.name = "LaroFeatured"
	target.set_meta("laro_key", entry.key)
	target.accessibility_name = "%s. %s. %s." % [target.text, entry.title, entry.detail]


func _laro_list(parent: Node) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	parent.add_child(list)
	return list


func _laro_row(list: VBoxContainer, entry: Dictionary, icon := "", marker: Texture2D = null) -> Button:
	var style := {"divider": true}
	var symbol := GameIcons.for_mode(entry.get("mode", ""))
	if symbol or marker:
		style.marker = symbol if symbol else marker
		icon = ""
	var target := row("", entry.title, entry.detail, _open_laro_entry.bind(entry), list, false, "", false, icon, style)
	target.set_meta("laro_key", entry.key)
	return target


func _laro_group(title: String, key: String, entries: Array[Dictionary], marker: Texture2D, default_open := false) -> void:
	var list := _laro_list(w.body)
	var group := VBoxContainer.new()
	group.name = key
	group.add_theme_constant_override("separation", 0)
	group.visible = laro_groups.get(key, default_open)
	var toggle := row("", title, "", func(): group.visible = not group.visible, list, false, "", false, "", {"marker": marker, "trailing": UiIcon.DOWN})
	toggle.name = key + "Toggle"
	list.add_child(group)
	var arrow := toggle.get_parent().find_child("RowArrow", true, false) as TextureRect
	var update := func():
		arrow.texture = UiIcon.UP if group.visible else UiIcon.DOWN
		toggle.accessibility_name = title + (". Itago ang listahan." if group.visible else ". Ipakita ang listahan.")
	toggle.pressed.connect(func():
		laro_groups[key] = group.visible
		update.call())
	update.call()
	for entry in entries:
		_laro_row(group, entry, "", marker)


func _game_entry(item: Dictionary, activity: Dictionary, prerequisite: Dictionary, offline: bool) -> Dictionary:
	var legacy := activity.is_empty()
	var mode := "multiple_choice" if legacy else str(activity.get("mode", ""))
	var practice := mode in ["flashcard", "typing"]
	var offline_timed := offline and mode == "time_attack"
	var attempt: Dictionary = w.attempt_for(item.id) if legacy else w.activity_ui.attempt_for(item.id, activity.id)
	if not legacy and (offline_timed or attempt.is_empty() or attempt.get("complete", false)):
		var active_practice: Dictionary = w.activity_ui.active_practice_for(item.id, activity.id)
		if not active_practice.is_empty():
			attempt = active_practice
	var complete: bool = attempt.get("complete", false)
	var resumable: bool = not attempt.is_empty() and not complete and (not offline_timed or attempt.get("kind") == "practice")
	var format := "Pili-salita" if legacy else str(w.activity_ui.NAMES.get(mode, mode))
	var publication := GameWording.publication_title(item.content)
	var authored := GameWording.display_title(mode, str(activity.get("title", ""))).strip_edges()
	var title := publication if authored.is_empty() or authored == format else authored
	var category := "Walang marka" if practice or (offline_timed and not complete) or attempt.get("kind") == "practice" else "Pagtataya"
	var detail := "%s · %s" % [format, category]
	if title != publication and item.content.get("kind", "lesson") != "game":
		detail = publication + " · " + detail
	var caption := "Ituloy ang laro" if resumable else ("Magsanay offline" if offline_timed else "Buksan ang laro")
	var gallery_attempt := attempt if resumable or complete else {}
	var action: Callable = w.start_game.bind(item) if legacy else w.activity_ui.open.bind(item, activity, false, gallery_attempt)
	var opens_download := false
	if complete:
		caption = "Tingnan ang resulta"
		detail += " · " + caption
	if not prerequisite.is_empty():
		var reading := prerequisite
		var earlier := Progression.locked_prerequisite(w.data, reading.id)
		while not earlier.is_empty():
			reading = earlier
			earlier = Progression.locked_prerequisite(w.data, reading.id)
		detail = Progression.lock_text(prerequisite)
		if reading.id != prerequisite.id:
			detail += " Magsimula sa “%s”." % GameWording.publication_title(reading.content)
		var resume: bool = w.reading_for(reading.id).has("lesson_id")
		opens_download = reading.get("_unavailable", false)
		caption = "Kumonekta para mag-download" if opens_download else "Basahin ang aralin"
		action = w.open_lesson.bind(reading, resume)
	return {
		"key": JSON.stringify([item.id, activity.get("id", "legacy-pili")]),
		"mode": mode,
		"title": title, "detail": detail, "caption": caption, "action": action,
		"complete": complete, "resumable": resumable and prerequisite.is_empty(),
		"priority": 0 if resumable else (2 if practice or offline_timed else 1),
		"opens_download": opens_download,
	}


func reset_laro() -> void:
	laro_class_id = ""
	laro_groups.clear()
	laro_return.clear()


func _open_laro_entry(entry: Dictionary) -> void:
	if entry.get("opens_download", false):
		entry.action.call()
		return
	var target := _laro_button(entry.key)
	laro_return = {"key": entry.key, "scroll": w.shell.scroll.scroll_vertical}
	if target:
		laro_return.row_y = _aralin_row_y(target)
	entry.action.call()


func restore_laro_position() -> void:
	var position := laro_return.duplicate()
	laro_return.clear()
	if position.is_empty():
		return
	var body: VBoxContainer = w.body
	var pane: ScrollContainer = w.shell.scroll
	await w.get_tree().process_frame
	await w.get_tree().process_frame
	if not is_instance_valid(body) or body != w.body or w.route != "games":
		return
	var target := _laro_button(position.key)
	var offset := int(position.scroll)
	if target and target.is_visible_in_tree() and position.has("row_y"):
		offset += roundi(_aralin_row_y(target) - float(position.row_y))
	pane.scroll_vertical = offset


func _laro_button(key: String) -> Button:
	for button in w.body.find_children("*", "Button", true, false):
		if button.get_meta("laro_key", "") == key:
			return button
	return null

func activity_result(activity) -> void:
	var record: Dictionary = activity.record
	var detail := "Natapos ang pagsasanay · walang marka"
	if record.get("kind") == "assessment":
		detail = assessment_result(record)
	result_heading(detail)
	show_personal_best(record)
	var missed := first_missed(record)
	if missed >= 0 and missed < activity.activity.items.size():
		copy(w.body, "Balikan ang sagot", 22 if w.large_text else 20, HOME_INK)
		copy(w.body, str(activity.activity.items[missed].prompt), 20 if w.large_text else 18, HOME_INK)
		activity.feedback_index = missed
		activity.show_feedback(record.answers[missed], false)
	var actions: VBoxContainer = w.shell.build_student_game_footer()
	disclosure("Balikan ang mga sagot","ActivityReview_"+str(record.get("id","")),func():
		for i in range(record.get("answers",[]).size()):
			activity.feedback_index = i
			w.label(str(activity.activity.items[i].prompt),29)
			var answer: Dictionary = record.answers[i]
			var has_sort_review: bool = activity.activity.mode == "drag_match" and not answer.get("verdicts", []).is_empty() and not answer.get("pending_sync", false)
			if answer.get("response") != null and answer.get("input_method") != "voice" and not has_sort_review:
				w.label("Ipinasa mo: "+activity.readable_response(activity.activity.items[i],answer.response),24)
			activity.show_feedback(answer,false), w.body, actions)
	if activity.activity.mode == "flashcard" and record.answers.any(func(answer): return answer.get("rating") == "review"):
		w.button("Balikan ang mga kard",func():
			w.route = "activity_cards"
			w.render(),true)
	w.button("Magsanay muli · walang bagong marka",func(): activity.start(true),true)
	w.button("Tingnan ang progreso", func(): w.navigate(3), true)
	game_result_back(actions)

func first_missed(record: Dictionary) -> int:
	return record.get("answers", []).find_custom(func(answer):
		if answer.get("pending_sync", false):
			return false
		if answer.has("correct_count"):
			return int(answer.correct_count) < int(answer.get("total", 1))
		return answer.get("correct") == false)

func show_personal_best(record: Dictionary) -> void:
	var best := Progression.best_stars(record, confirmed_totals())
	if best > Progression.stars_for(record):
		copy(w.body, "Pinakamahusay: %d sa 3 bituin" % best, 17 if w.large_text else 15, HOME_MUTED)

func assessment_result(record: Dictionary) -> String:
	var detail := "%s sa %s · Pagtataya" % [int(record.get("score", 0)), Progression.points_possible(record)]
	var stars := Progression.stars_for(record)
	if stars > 0:
		detail += "\n%s sa 3 bituin" % stars
	return detail

func legacy_result() -> void:
	result_heading(assessment_result(w.attempt))
	show_personal_best(w.attempt)
	var missed := first_missed(w.attempt)
	if missed >= 0 and missed < w.lesson.content.questions.size():
		copy(w.body, "Balikan ang sagot", 22 if w.large_text else 20, HOME_INK)
		copy(w.body, str(w.lesson.content.questions[missed].prompt), 20 if w.large_text else 18, HOME_INK)
		w.feedback_card(w.attempt.answers[missed], str(w.attempt.answers[missed].get("explanation", "")))
	var actions: VBoxContainer = w.shell.build_student_game_footer()
	disclosure("Balikan ang mga sagot","LegacyReview_"+str(w.attempt.get("id","")),func():
		for i in range(w.attempt.get("answers",[]).size()):
			var answer: Dictionary = w.attempt.answers[i]
			var question: Dictionary = w.lesson.content.questions[i]
			w.label("%s · %s" % [i+1,question.prompt],29)
			var chosen := int(answer.get("choice", -1))
			var explanation := str(answer.get("explanation", ""))
			if chosen >= 0 and chosen < question.choices.size():
				explanation = "Sagot mo: " + str(question.choices[chosen]) + "\n" + explanation
			w.feedback_card(answer, explanation), w.body, actions)
	w.button("Magsanay muli · walang bagong marka",func(): w.activity_ui.legacy_practice(w.lesson),true)
	w.button("Tingnan ang progreso", func(): w.navigate(3), true)
	game_result_back(actions)


func game_result_back(actions: VBoxContainer) -> void:
	var destination: String = {"games": "Laro", "overview": "Aralin", "home": "Home", "progress": "Progreso"}.get(w._game_return, "")
	game_text_action(actions, "Bumalik" if destination.is_empty() else "Bumalik sa " + destination,
		func(): w.navigate(-1))

