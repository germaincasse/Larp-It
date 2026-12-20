class_name HelpApp
extends HBoxContainer
## Application Help du bureau : un tutoriel par outil, choisi dans la liste de gauche.
## Ajouter un tutoriel : une entree dans TOPICS (nom de l'outil, son icone, ses etapes) et
## chaque phrase dans locale/ui.csv, dans toutes les langues. Une etape { "text", "key" } cite
## une touche du joueur : "%s" y devient la touche de l'action "key" (TalkHud.key_label).

const TOPICS := [
	{"title": "Edgelord", "icon": "res://assets/icons/apps/browser.svg", "steps": [
		"Edgelord is your web browser. Search on Glouglou to find pages about your subject.",
		"Click a result to read the page. The arrows go back and forward, the house goes home.",
	]},
	{"title": "Notes", "icon": "res://assets/icons/apps/notes.svg", "steps": [
		"Write down what you learn while you research.",
		"Copy and paste are off: type your notes yourself.",
		"During your talk, your phone shows your notes, unless the host turned them off.",
	]},
	{"title": "Brief", "icon": "res://assets/icons/apps/brief.svg", "steps": [
		"The brief reminds you of the theme and of the subject you have to present.",
		"Closed it? Open it again from its desktop icon.",
	]},
	{"title": "Pointless", "icon": "res://assets/icons/apps/slides.svg", "steps": [
		"Pointless makes the slide for your talk. You only get one, so make it count.",
		"Add text puts a text box on the slide. Click it to type, drag it to move it, drag its corner to resize it.",
		"Add image opens Glouglou: click Search images, then click a picture to put it on your slide.",
		"Click a text box or a picture: the panel on the right sets its size, its effect and when it appears.",
		"Click the empty slide for its background, its transition and the reveal order. Preview plays it.",
		{"text": "During your talk, press %s to show the next element.", "key": "talk_next_slide"},
	]},
]

var _topic := 0
var _list := ItemList.new()
var _icon := TextureRect.new()
var _title := Office.label("", 28, 800, Office.INK)
var _steps := Office.vbox(14)


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	_list.custom_minimum_size.x = 200
	_list.focus_mode = Control.FOCUS_NONE
	_list.fixed_icon_size = Vector2i(28, 28)
	_list.add_theme_font_size_override("font_size", 17)
	_list.item_selected.connect(_show)
	add_child(_list)
	var page := Office.vbox(18)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var header := Office.hbox(14)
	_icon.custom_minimum_size = Vector2(48, 48)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(_icon)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_title)
	page.add_child(header)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_steps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_steps)
	page.add_child(scroll)
	add_child(page)
	_fill_list()
	Game.config_changed.connect(_fill_list)  # l'hote coche Slides dans le salon, ou ce bureau existe deja


func _fill_list() -> void:
	_list.clear()
	for topic: Dictionary in TOPICS:
		if topic["title"] == "Pointless" and not Game.slides_on():
			continue  # dernier de TOPICS : les index de la liste restent ceux de TOPICS
		_list.add_item(topic["title"], load(topic["icon"]) as Texture2D)
	_show(mini(_topic, _list.item_count - 1))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show(_topic)


## Montre le tutoriel de l'outil `title` (nom dans TOPICS, "Pointless" par exemple).
func show_topic(title: String) -> void:
	for i in TOPICS.size():
		if TOPICS[i]["title"] == title:
			_show(i)


func _show(index: int) -> void:
	_topic = index
	_list.select(index)
	var topic: Dictionary = TOPICS[index]
	_icon.texture = load(topic["icon"]) as Texture2D
	_title.text = topic["title"]
	for step in _steps.get_children():
		step.queue_free()
	var steps: Array = topic["steps"]
	for i in steps.size():
		var line := Office.hbox(12)
		var badge := Office.panel(Office.box(Office.BLUE, 15, Color.TRANSPARENT, 0, Vector2(0, 2)))
		badge.custom_minimum_size = Vector2(30, 30)
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var number := Office.label(str(i + 1), 15, 800, Office.ON_COLOR)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_child(number)
		line.add_child(badge)
		var text := Office.label(_step_text(steps[i]), 18, 500, Office.INK)
		text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # deja traduit (et la touche inseree)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.custom_minimum_size.x = 1
		line.add_child(text)
		_steps.add_child(line)


func _step_text(step: Variant) -> String:
	if step is Dictionary:
		return tr(step["text"]) % TalkHud.key_label(StringName(step["key"]))
	return tr(step)
