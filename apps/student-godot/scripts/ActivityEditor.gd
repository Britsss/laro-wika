extends RefCounted
const GameWording := preload("res://scripts/GameWording.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")
const MIN_CHOICES := 3
const MAX_CHOICES := 5
var w
var activity: Dictionary = {}
var item_index := 0
const NAMES = GameWording.NAMES

func _init(workspace) -> void:
	w = workspace

func enable_v2() -> void:
	var content: Dictionary = w.editor.content
	if not content.has("activities"):
		content.activities = []
		if not content.questions.is_empty():
			var converted: Array = []
			for q in content.questions:
				converted.append({"id":"item-" + str(converted.size()+1),"prompt":q.prompt,"choices":q.choices,"solution":q.correct,"explanation":q.explanation})
			content.activities.append({"id":"pili-salita","mode":"multiple_choice","title":"Pili-salita","instructions":"Pumili ng sagot at kumpirmahin bago basahin ang paliwanag.","items":converted})
		content.questions = []
	content.schema_version = 2

func overview(parent: VBoxContainer = null) -> void:
	var standalone: bool = w.editor.content.get("kind", "lesson") == "game"
	var section: VBoxContainer = parent if parent else w.body
	if standalone:
		w.aralin_section("Gawain sa laro")
	for a in w.editor.content.get("activities", []):
		if standalone:
			var summary := HBoxContainer.new()
			summary.add_theme_constant_override("separation", 8)
			section.add_child(summary)
			summary.add_child(w.shell.home_art("workspace/nav-games-v1.webp", Vector2(28, 28)))
			var count: Label = w.shell.home_text("%s · %s gawain" % [NAMES[a.mode], a.items.size()], 17, Color("443354"), 550)
			count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			summary.add_child(count)
			w.button("I-edit ang laro", edit_activity.bind(a), true, section)
			continue
		var card: VBoxContainer = w.teacher_ui.detail_card(GameWording.display_title(a.mode, a.title), str(NAMES[a.mode]) + " · %s gawain" % a.items.size(), section)
		w.button("I-edit ang laro", edit_activity.bind(a), true, card)
		w.button("Silipin ang " + str(NAMES[a.mode]), func():
			w.collect_editor()
			w.activity_ui.open({"id":w.editor.id,"content":w.editor.content}, a, true), true, card)
	if standalone and not w.editor.content.get("activities", []).is_empty():
		return
	var choices: HFlowContainer
	for mode in NAMES:
		var exists := false
		for a in w.editor.content.get("activities", []):
			if a.mode == mode:
				exists = true
		if mode == "multiple_choice" and not w.editor.content.questions.is_empty():
			exists = true
		if not exists:
			if choices == null:
				choices = HFlowContainer.new()
				choices.add_theme_constant_override("h_separation", 8)
				choices.add_theme_constant_override("v_separation", 8)
				section.add_child(choices)
			var choice: Button = w.button(str(NAMES[mode]), func():
				w.collect_editor()
				enable_v2()
				activity = {"id":"game-"+str(w._uuid()).substr(0,8),"mode":mode,"title":NAMES[mode],"instructions":GameWording.default_instructions(mode, "Basahin, pumili at kumpirmahin. Basahin ang paliwanag bago magpatuloy."),"items":[new_item(mode)]}
				item_index = 0
				w.route = "activity_editor"
				w.render(), true, choices)
			UiIcon.button(choice, UiIcon.ADD)
			choice.custom_minimum_size = Vector2(136, 48)
			choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func edit_activity(value: Dictionary) -> void:
	w.collect_editor()
	activity = value.duplicate(true)
	item_index = 0
	w.route = "activity_editor"
	w.render()

func new_item(mode: String) -> Dictionary:
	var i: Dictionary = {"id":"item-"+str(w._uuid()).substr(0,8),"prompt":"","explanation":""}
	match mode:
		"multiple_choice", "story", "time_attack":
			i.choices = []
			i.choices.resize(MIN_CHOICES)
			i.choices.fill("")
			i.solution = 0
			if mode == "story":
				i.passage = ""
		"matching", "drag_match":
			i.left = [{"id":"left-1","text":""},{"id":"left-2","text":""}]
			i.right = [{"id":"right-1","text":""},{"id":"right-2","text":""}]
			i.solution = {"left-1":"right-1","left-2":"right-2"}
		"flashcard":
			i.meaning = ""
			i.example = ""
		"typing":
			i.tokens = [{"id":"token-1","text":""},{"id":"token-2","text":""}]
			i.solution = ["token-1","token-2"]
			i.example = ""
		"typed_answer", "spoken_answer":
			i.accepted = [""]
			i.hint = ""
	return i

func options(id: String, title: String, labels: Array, selected: int) -> OptionButton:
	w.body.add_child(w.shell.home_text(title, 16, Color("443354")))
	var option := OptionButton.new()
	option.accessibility_name = title
	option.custom_minimum_size.y = 48
	option.add_to_group("workspace_targets")
	for value in labels:
		option.add_item(str(value))
	option.selected = selected
	if selected == -1:
		option.text = "Pumili ng tamang sagot"
	w.style_option(option)
	option.item_selected.connect(func(_i): w.dirty = true)
	w.body.add_child(option)
	w.edit_fields[id] = option
	return option

func show_choices(item: Dictionary) -> void:
	var labels: Array = []
	var fields: Array[LineEdit] = []
	for index in range(item.choices.size()):
		var label := "Pagpipilian %s" % (index + 1)
		labels.append(choice_caption(item.choices[index], index))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		w.body.add_child(row)
		var input: LineEdit = w.field("activity_choice_" + str(index), label, item.choices[index], false, row)
		input.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		input.placeholder_text = label
		input.get_meta("keyboard_label").hide()
		fields.append(input)
		if item.choices.size() > MIN_CHOICES:
			var remove: Button = w.button("", remove_choice.bind(index), true, row)
			remove.name = "RemoveActivityChoice" + str(index)
			remove.accessibility_name = "Alisin ang pagpipilian %s" % (index + 1)
			remove.tooltip_text = remove.accessibility_name
			remove.custom_minimum_size = Vector2(48, 48)
			remove.size_flags_vertical = Control.SIZE_SHRINK_END
			UiIcon.button(remove, UiIcon.MINUS)
			remove.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if item.choices.size() < MAX_CHOICES:
		var add: Button = w.button("Magdagdag ng pagpipilian", add_choice, true)
		add.name = "AddActivityChoice"
		UiIcon.button(add, UiIcon.ADD)
	var solution := options("activity_solution", "Tamang sagot", labels, int(item.solution))
	solution.fit_to_longest_item = false
	solution.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for index in fields.size():
		fields[index].text_changed.connect(func(value: String):
			solution.set_item_text(index, choice_caption(value, index)))

func choice_caption(value: String, index: int) -> String:
	var text := value.strip_edges()
	return "Pagpipilian %s" % (index + 1) if text.is_empty() else text

func add_choice() -> void:
	collect()
	activity.items[item_index].choices.append("")
	w.dirty = true
	w.render()

func remove_choice(index: int) -> void:
	collect()
	var item: Dictionary = activity.items[item_index]
	item.choices.remove_at(index)
	if item.solution == index:
		item.solution = -1
	elif item.solution > index:
		item.solution -= 1
	w.dirty = true
	w.render()

func show_editor() -> void:
	var actions: HBoxContainer = w.shell.build_teacher_editor_footer()
	var apply: Button = w.teacher_ui.detail_action("Isama sa draft", keep, false, actions)
	apply.icon = null
	apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply.accessibility_name = "Isama sa draft ng laro" if w.editor.content.get("kind", "lesson") == "game" else "Isama sa draft ng aralin"
	var items := HBoxContainer.new()
	items.add_theme_constant_override("separation", 8)
	w.body.add_child(items)
	item_arrow(items, -1, "Nakaraang gawain", UiIcon.BACK)
	var position: Label = w.shell.home_text("Gawain %s sa %s" % [item_index + 1, activity.items.size()], 20 if w.large_text else 17, Color("443354"), 550)
	position.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	position.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.add_child(position)
	item_arrow(items, 1, "Susunod na gawain", UiIcon.FORWARD)
	var i: Dictionary = activity.items[item_index]
	w.field("activity_prompt", "Tanong" if i.has("choices") else "Salita o tanong", i.prompt, true)
	if i.has("passage"):
		w.field("activity_passage", "Tekstong babalikan habang sumasagot", i.passage, true)
	if i.has("choices"):
		w.aralin_section("Mga pagpipilian")
		show_choices(i)
	if i.has("left"):
		w.aralin_section("Mga kahulugan" if activity.mode == "matching" else "Mga pangkat")
		for n in range(i.right.size()):
			w.field("right_"+str(n), "Kahulugan o pangkat " + str(n+1), i.right[n].text)
		for n in range(i.left.size()):
			w.field("left_"+str(n), "Salita " + str(n+1), i.left[n].text)
			var selected := 0
			var labels: Array = []
			for r in range(i.right.size()):
				labels.append("Kahulugan o pangkat " + str(r+1))
				if i.right[r].id == i.solution.get(i.left[n].id):
					selected = r
			options("map_"+str(n), "Tamang katapat", labels, selected)
			w.field("rationale_"+str(n), "Paliwanag ng katapat", i.get("rationales", {}).get(i.left[n].id, i.explanation), true)
		w.button("Magdagdag ng salita" + (" at kahulugan" if activity.mode == "matching" else ""), func():
			collect()
			if i.left.size() < 12:
				var n: int = i.left.size()+1
				i.left.append({"id":"left-"+str(n),"text":""})
				if activity.mode == "matching":
					i.right.append({"id":"right-"+str(n),"text":""})
				i.solution["left-"+str(n)] = "right-"+str(n) if activity.mode == "matching" else "right-1"
			w.render(), true)
		if activity.mode == "drag_match":
			w.button("Magdagdag ng pangkat", func():
				collect()
				if i.right.size() < 6:
					i.right.append({"id":"right-"+str(i.right.size()+1),"text":""})
				w.render(), true)
	if i.has("tokens"):
		w.aralin_section("Mga bahagi ng pangungusap")
		for n in range(i.tokens.size()):
			w.field("token_"+str(n), "Bahagi " + str(n+1), i.tokens[n].text)
		w.button("Magdagdag ng bahagi", func():
			collect()
			if i.tokens.size() < 24:
				var token_id := "token-"+str(i.tokens.size()+1)
				i.tokens.append({"id":token_id,"text":""})
				i.solution.append(token_id)
			w.render(), true)
		w.teacher_ui.detail_note("Pagsasanay ito. Ang halimbawang pangungusap ay gabay, hindi awtomatikong marka.")
	if i.has("meaning"):
		w.field("activity_meaning", "Kahulugan", i.meaning, true)
	if i.has("example"):
		w.field("activity_example", "Halimbawang pangungusap", i.example, true)
	if i.has("accepted"):
		w.field("activity_accepted", "Mga tinatanggap na sagot · isa sa bawat linya", "\n".join(i.accepted), true)
		w.field("activity_hint", "Pahiwatig · opsyonal", i.hint)
		if activity.mode == "typed_answer":
			w.teacher_ui.detail_note("Hindi mahalaga ang laki ng letra at sobrang espasyo. Mahalaga ang baybay, bantas at mga tuldik.")
	w.field("activity_explanation", "Paliwanag pagkatapos kumpirmahin", i.explanation, true)
	var details: VBoxContainer = w.teacher_ui.editor_section("Detalye ng laro", "activity:" + str(activity.id), false)
	w.field("activity_title", "Pamagat ng laro", GameWording.display_title(activity.mode, activity.title), false, details)
	w.field("activity_instructions", "Panuto", GameWording.display_instructions(activity), true, details)
	if activity.items.size() < 20:
		w.button("Magdagdag ng gawain", func():
			collect()
			activity.items.append(new_item(activity.mode))
			item_index = activity.items.size()-1
			w.render(), true)
	if activity.items.size() > 1:
		w.button("Alisin ang gawaing ito", func():
			collect()
			activity.items.remove_at(item_index)
			item_index = maxi(0,item_index-1)
			w.render(), true)
	w._teacher_home_divider(w.body)
	w.teacher_ui.detail_risk_action("Alisin ang larong ito", func():
		w.popup("Alisin ang laro sa draft?", "Hindi nito binabago ang nailathalang aralin.", func():
			var remaining: Array = []
			for a in w.editor.content.activities:
				if a.id != activity.id:
					remaining.append(a)
			w.editor.content.activities = remaining
			w.dirty = true
			w.route = "editor"
			w.render()))

func item_arrow(row: HBoxContainer, direction: int, caption: String, icon: Texture2D) -> void:
	var target: Button = w.button("", func():
		collect()
		item_index += direction
		w.render(), true, row)
	target.custom_minimum_size = Vector2(48, 48)
	target.accessibility_name = caption
	target.tooltip_text = caption
	UiIcon.button(target, icon, 18)
	target.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var unavailable: bool = item_index + direction < 0 or item_index + direction >= activity.items.size()
	target.set_meta("blocked", unavailable)
	target.disabled = w.busy or unavailable

func collect() -> void:
	if not w.edit_fields.has("activity_title"):
		return
	activity.title = w.edit_fields.activity_title.text
	activity.instructions = w.edit_fields.activity_instructions.text
	var i: Dictionary = activity.items[item_index]
	i.prompt = w.edit_fields.activity_prompt.text
	i.explanation = w.edit_fields.activity_explanation.text
	for key in ["passage","meaning","example","hint"]:
		if i.has(key):
			i[key] = w.edit_fields["activity_"+key].text
	if i.has("choices"):
		for n in range(i.choices.size()):
			i.choices[n] = w.edit_fields["activity_choice_"+str(n)].text
		i.solution = w.edit_fields.activity_solution.selected
	if i.has("left"):
		i.rationales = {}
		for n in range(i.right.size()):
			i.right[n].text = w.edit_fields["right_"+str(n)].text
		for n in range(i.left.size()):
			i.left[n].text = w.edit_fields["left_"+str(n)].text
			i.solution[i.left[n].id] = i.right[w.edit_fields["map_"+str(n)].selected].id
			i.rationales[i.left[n].id] = w.edit_fields["rationale_"+str(n)].text
	if i.has("tokens"):
		for n in range(i.tokens.size()):
			i.tokens[n].text = w.edit_fields["token_"+str(n)].text
	if i.has("accepted"):
		i.accepted = Array(w.edit_fields.activity_accepted.text.split("\n", false))

func keep() -> void:
	collect()
	for index in range(activity.items.size()):
		var item: Dictionary = activity.items[index]
		if item.has("choices") and (item.solution < 0 or item.solution >= item.choices.size()):
			item_index = index
			w.render()
			w.notify("Pumili ng tamang sagot sa gawain %s." % (index + 1), "error")
			return
	enable_v2()
	var replaced := false
	for n in range(w.editor.content.activities.size()):
		if w.editor.content.activities[n].id == activity.id:
			w.editor.content.activities[n] = activity.duplicate(true)
			replaced = true
	if not replaced:
		w.editor.content.activities.append(activity.duplicate(true))
	w.dirty = true
	w.route = "editor"
	w.render()
