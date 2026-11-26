extends RefCounted
var w
var activity: Dictionary = {}
var item_index := 0
var starters: Array = []
var library_loading := false
var library_failed := false
const NAMES = preload("res://scripts/ActivityWorkspace.gd").NAMES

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

func overview() -> void:
	var standalone: bool = w.editor.content.get("kind", "lesson") == "game"
	w.label("Hiwalay na laro" if standalone else "Mga laro · hanggang walong uri", 31)
	w.label("Isang laro, walang kailangang babasahin." if standalone else "Maaaring walang laro ang aralin. Bawat uri ay maaaring idagdag nang isang beses.", 24)
	for a in w.editor.content.get("activities", []):
		w.card(str(NAMES[a.mode]), str(a.title) + " · %s gawain" % a.items.size(), func():
			w.collect_editor()
			activity = a.duplicate(true)
			item_index = 0
			w.route = "activity_editor"
			w.render(), "I-edit ang laro")
		w.button("Silipin ang " + str(NAMES[a.mode]), func():
			w.collect_editor()
			w.activity_ui.open({"id":w.editor.id,"content":w.editor.content}, a, true), true)
	if standalone and not w.editor.content.get("activities", []).is_empty():
		return
	for mode in NAMES:
		var exists := false
		for a in w.editor.content.get("activities", []):
			if a.mode == mode:
				exists = true
		if mode == "multiple_choice" and not w.editor.content.questions.is_empty():
			exists = true
		if not exists:
			w.button("+ " + str(NAMES[mode]), func():
				w.collect_editor()
				enable_v2()
				activity = {"id":"game-"+str(w._uuid()).substr(0,8),"mode":mode,"title":NAMES[mode],"instructions":"Basahin, pumili at kumpirmahin. Basahin ang paliwanag bago magpatuloy.","items":[new_item(mode)]}
				item_index = 0
				w.route = "activity_editor"
				w.render(), true)

func new_item(mode: String) -> Dictionary:
	var i: Dictionary = {"id":"item-"+str(w._uuid()).substr(0,8),"prompt":"","explanation":""}
	match mode:
		"multiple_choice", "story", "time_attack":
			i.choices = ["", "", ""]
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
		"typed_answer":
			i.accepted = [""]
			i.hint = ""
	return i

func options(id: String, title: String, labels: Array, selected: int) -> void:
	w.label(title, 24)
	var option := OptionButton.new()
	option.accessibility_name = title
	option.custom_minimum_size.y = 48
	option.add_to_group("workspace_targets")
	for value in labels:
		option.add_item(str(value))
	option.selected = selected
	w.style_option(option)
	option.item_selected.connect(func(_i): w.dirty = true)
	w.body.add_child(option)
	w.edit_fields[id] = option

func show_editor() -> void:
	w.field("activity_title", "Pamagat ng laro", activity.title)
	w.field("activity_instructions", "Panuto", activity.instructions, true)
	w.label("Gawain %s sa %s" % [item_index+1, activity.items.size()], 26)
	var i: Dictionary = activity.items[item_index]
	w.field("activity_prompt", "Salita o tanong", i.prompt, true)
	if i.has("passage"):
		w.field("activity_passage", "Tekstong babalikan habang sumasagot", i.passage, true)
	if i.has("choices"):
		for n in range(3):
			w.field("activity_choice_"+str(n), "Pagpipilian " + str(n+1), i.choices[n])
		options("activity_solution", "Tamang sagot", ["Pagpipilian 1","Pagpipilian 2","Pagpipilian 3"], int(i.solution))
	if i.has("left"):
		w.label("Mga kahulugan" if activity.mode == "matching" else "Mga pangkat", 28)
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
		w.label("Mga bahagi ng pangungusap", 28)
		for n in range(i.tokens.size()):
			w.field("token_"+str(n), "Bahagi " + str(n+1), i.tokens[n].text)
		w.button("Magdagdag ng bahagi", func():
			collect()
			if i.tokens.size() < 24:
				var token_id := "token-"+str(i.tokens.size()+1)
				i.tokens.append({"id":token_id,"text":""})
				i.solution.append(token_id)
			w.render(), true)
		w.label("Pagsasanay ito. Ang halimbawang pangungusap ay gabay, hindi awtomatikong marka.", 24)
	if i.has("meaning"):
		w.field("activity_meaning", "Kahulugan", i.meaning, true)
	if i.has("example"):
		w.field("activity_example", "Halimbawang pangungusap", i.example, true)
	if i.has("accepted"):
		w.field("activity_accepted", "Mga tinatanggap na sagot · isa sa bawat linya", "\n".join(i.accepted), true)
		w.field("activity_hint", "Pahiwatig · opsyonal", i.hint)
		w.label("Hindi mahalaga ang laki ng letra at sobrang espasyo. Mahalaga ang baybay, bantas at mga tuldik.", 23)
	w.field("activity_explanation", "Paliwanag pagkatapos kumpirmahin", i.explanation, true)
	if item_index > 0:
		w.button("Nakaraang gawain", func():
			collect()
			item_index -= 1
			w.render(), true)
	if item_index < activity.items.size()-1:
		w.button("Susunod na gawain", func():
			collect()
			item_index += 1
			w.render(), true)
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
	w.button("Isama sa draft ng aralin", keep)
	w.button("Alisin ang larong ito", func():
		w.popup("Alisin ang laro sa draft?", "Hindi nito binabago ang nailathalang aralin.", func():
			var remaining: Array = []
			for a in w.editor.content.activities:
				if a.id != activity.id:
					remaining.append(a)
			w.editor.content.activities = remaining
			w.dirty = true
			w.route = "editor"
			w.render()), true)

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
		for n in range(3):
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

func show_library() -> void:
	if library_failed:
		w.card("Hindi mabuksan ang mga aralin", "Subukang buksan muli ang aklatan.", _load_library, "Subukan muli")
		return
	if starters.is_empty():
		w.show_loading_status()
		if not library_loading:
			library_loading = true
			_load_library.call_deferred()
		return
	for preset in starters:
		w.card(preset.content.title, preset.content.description, w.new_draft.bind(preset.content), "Gamitin bilang draft")

func _load_library() -> void:
	if not is_instance_valid(w) or not w.is_inside_tree():
		return
	var presets = JSON.parse_string(FileAccess.get_file_as_string("res://content/filipino6.json"))
	library_loading = false
	library_failed = not (presets is Array and not presets.is_empty())
	if not library_failed:
		starters = presets
	if w.route == "starter_library":
		w.render()
