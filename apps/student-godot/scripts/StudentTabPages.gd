extends "res://scripts/StudentWorkspace.gd"

## Character-led landing pages. The workspace controller owns navigation and learner records.
const CAST := {
	"home": ["Christian", "christian", "Sa bakuran", "67438d", "school-courtyard"],
	"lessons": ["Irah", "irah", "Sulok ng pagbasa", "38685c", "teacher-classroom"],
	"games": ["Jeremiah", "jeremia", "Istante ng laro", "854a32", "teacher-classroom"],
	"progress": ["Lein", "lein", "Talaarawan", "475b86", "school-courtyard"],
	"profile": ["Mariella", "mariella", "Aking puwesto", "80516d", "teacher-classroom"],
}
const TITLES := {"lessons":"Mga aralin", "games":"Mga laro", "progress":"Ang aking progreso", "profile":"Ang aking account"}


func masthead() -> void:
	var scene: Array = CAST[w.route]
	var name_value: String = Backend.profile.get("display_name", Backend.profile.get("first_name","kaibigan"))
	var heading := str(TITLES.get(w.route, "Kumusta, %s!" % name_value))
	var color := Color(str(scene[3]))
	w.shell.header.hide()
	var hero := PanelContainer.new()
	hero.name = "ClassmateHeader"
	hero.clip_contents = true
	hero.add_theme_stylebox_override("panel", w.shell.home_box(color,color,0,0,0))
	w.body.add_child(hero)
	var scenery: TextureRect = w.shell.home_art("entry/%s-v1.webp" % scene[4],Vector2.ZERO)
	scenery.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	hero.add_child(scenery)
	var veil := GradientTexture2D.new()
	veil.gradient = Gradient.new()
	veil.gradient.offsets = PackedFloat32Array([0,0.62,1])
	veil.gradient.colors = PackedColorArray([color.darkened(.36),color.darkened(.22),Color(color,.12)])
	veil.fill_to = Vector2(1,0)
	var overlay := TextureRect.new()
	overlay.texture = veil
	overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.add_child(overlay)
	var inset := MarginContainer.new()
	for edge in ["left","top","bottom"]:
		inset.add_theme_constant_override("margin_"+edge,16)
	hero.add_child(inset)
	var line := HBoxContainer.new()
	inset.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation",7)
	line.add_child(words)
	if w.route == "home":
		var logo: TextureRect = w.shell.home_art("logo.png",Vector2(70,35))
		var crop := AtlasTexture.new()
		crop.atlas = logo.texture
		crop.region = Rect2(14,267,1231,632)
		logo.texture = crop
		logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		words.add_child(logo)
	copy(words,"%s · %s" % [scene[2],scene[0]],14,Color("fff0cf"))
	var title: Label = copy(words,heading,29 if not w.large_text else 33,Color.WHITE)
	title.add_theme_font_override("font",preload("res://scripts/Typography.gd").font("heading",2))
	if not w.selected_class.is_empty():
		copy(words,str(w.selected_class.get("name","")),16,Color.WHITE)
	var portrait: TextureRect = w.shell.home_art("workspace/classmates/%s.webp" % scene[1],Vector2.ZERO)
	line.add_child(portrait)
	var fit := func():
		var span := clampf(hero.size.x * (.22 if w.large_text else .31),62,158)
		portrait.custom_minimum_size = Vector2(span,span * 1.15)
	hero.resized.connect(fit)
	fit.call()

func class_badge() -> void:
	masthead()

func mission(title: String, description: String, action: Callable, cta: String) -> void:
	super.mission(title,description,action,cta)
	var kicker := w.body.get_node("HomeMission").get_child(0).get_child(0) as HBoxContainer
	var icon := kicker.get_child(0)
	kicker.remove_child(icon)
	icon.queue_free()
	kicker.add_child(w.shell.home_art("workspace/addie.png",Vector2(38,42)))
	kicker.move_child(kicker.get_child(-1),0)

func lesson_list() -> void:
	super.lesson_list()
	w.body.get_node("HomeEncouragement").hide()
	if w.route != "lessons":
		return
	var trail: VBoxContainer = w.body.get_node("HomeLessonTrail")
	var index := 0
	for item in w.data.get("lessons",[]):
		if item.content.get("kind","lesson") == "game":
			continue
		var reading: Dictionary = w.reading_for(item.id)
		if not reading.complete and int(reading.page)>0 and not item.get("_unavailable",false):
			var old := trail.get_child(index)
			trail.remove_child(old)
			old.queue_free()
			var target := row("↗","Ituloy ang pagbasa · "+str(item.content.title),"Pahina %s sa %s" % [int(reading.page)+1,item.content.pages.size()],func(): w.open_lesson(item,true),trail)
			target.name = "HomeLesson"+str(index+1)
			var panel := target.get_parent() as PanelContainer
			panel.add_theme_stylebox_override("panel",w.shell.home_box(Color("e4f2e9"),Color("8bb89c"),14,0,16))
			trail.move_child(panel,0)
			break
		index += 1

func gallery() -> void:
	super.gallery()
	for group_name in ["AssessmentGames","PracticeGames"]:
		var grid := w.body.get_node_or_null(group_name) as GridContainer
		if grid:
			var next := 0
			for panel in grid.get_children():
				var target := panel.get_child(-1) as Button
				if "Handa nang sagutan" in target.accessibility_name:
					grid.move_child(panel,next)
					next += 1
	# Attach Addie to the first reading prerequisite, leaving the native tile clickable.
	for tile in w.body.find_children("*","Button",true,false):
		if "Tapusin muna ang pagbasa" in tile.accessibility_name:
			var column := tile.get_parent().get_child(0) as VBoxContainer
			if column:
				var guide: TextureRect = w.shell.home_art("workspace/addie.png",Vector2(34,36))
				guide.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				column.add_child(guide)
			break

func progress() -> void:
	var latest := ""
	var accomplishment := ""
	for activity in w.data.get("activity_attempts",[]):
		var stamp := str(activity.get("updated_at",""))
		if activity.get("complete",false) and not activity.get("pending_sync",false) and stamp > latest:
			latest = stamp
			accomplishment = w.activity_summary(activity)
	if not accomplishment.is_empty():
		copy(w.body,"Huling natapos · "+accomplishment,18,Color("475b86"))
	super.progress()

func profile() -> void:
	masthead()
	super.profile()
	var field: Control = w.edit_fields["display_name"]
	var field_group := field.get_parent()
	var identity: VBoxContainer = w.body.get_child(field_group.get_index()-1).get_child(0)
	field_group.reparent(identity,false)
	w.body.get_node("NameFeedback").reparent(identity,false)
	for control in w.body.get_children():
		if control is Button and control.text == "I-save ang pangalan":
			control.reparent(identity,false)
			break
