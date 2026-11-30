class_name GameSettingsWindow
extends OsWindow
## Reglages de partie de l'hote, ouverts depuis le lobby : duree des phases, recharge des
## hacks, themes et sujets tires au sort, salon public et filtre de gros mots. Chaque
## changement est applique et enregistre tout de suite (Game.set_rule, set_hack_cooldown,
## set_topic_enabled...) : pas de bouton de validation.

## Durees de GameRules et leur libelle, dans l'ordre de la partie.
const TIMER_LABELS := [
	["write_time", "Writing topics"], ["intro_time", "Theme announcement"], ["research_time", "Research"],
	["larper_window", "Larper gets their PC back"], ["talk_intro_time", "Next speaker announcement"],
	["talk_time", "Talk"], ["judge_time", "Challenge judging"], ["vote_time", "Vote"], ["results_time", "Results"],
]

var _tab_row: HBoxContainer
var _pages: MarginContainer  ## une page visible a la fois
var _tab_group := ButtonGroup.new()
var _current := 0


func _ready() -> void:
	super()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	$VBox/Content.add_child(box)
	_tab_row = HBoxContainer.new()
	box.add_child(_tab_row)
	_pages = MarginContainer.new()
	_pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_pages)
	var reset := Button.new()
	reset.text = "Reset to defaults"
	reset.custom_minimum_size.y = 48
	reset.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Game.reset_settings()
		_fill())
	box.add_child(reset)


func open() -> void:
	_fill()
	super()


## Reconstruit les onglets depuis Game (themes de la langue du moment compris).
func _fill() -> void:
	for child in _tab_row.get_children() + _pages.get_children():
		child.get_parent().remove_child(child)
		child.queue_free()

	var timers := _new_page("Timers")
	for entry: Array in TIMER_LABELS:
		var rule: String = entry[0]
		_seconds_row(timers, entry[1], Game.rules.get(rule), Game.rule_minimum(rule),
				func(value: float) -> void: Game.set_rule(rule, value))

	var hacks := _new_page("Hacks")
	_seconds_row(hacks, "Between any two hacks", Game.rules.hack_global_cooldown, 0.0,
			func(value: float) -> void: Game.set_rule("hack_global_cooldown", value))
	hacks.add_child(HSeparator.new())
	_hint(hacks, "Before the larper can use the same hack again:")
	for hack in Game.catalog.hacks:
		if hack != null:
			_seconds_row(hacks, hack.display_name, hack.cooldown, 0.0,
					func(value: float) -> void: Game.set_hack_cooldown(hack.id, value))

	var topics := _new_page("Topics", false)
	var expert_mode := CheckBox.new()
	expert_mode.text = "Expert Mode"
	expert_mode.button_pressed = not Game.rules.player_topics
	expert_mode.toggled.connect(func(on: bool) -> void: Game.set_player_topics(not on))
	topics.add_child(expert_mode)
	_hint(topics, "Topics are drawn from the themes below instead of written by the players.")
	topics.add_child(HSeparator.new())
	_hint(topics, "Unchecked themes and subjects are never drawn. A theme needs at least one subject per player.")
	var tree := Tree.new()
	tree.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # noms deja dans la langue des sujets
	tree.hide_root = true
	# Meme allure que les listes du theme (ItemList) : le theme ne style pas Tree.
	for style in ["panel", "focus", "selected", "selected_focus"]:
		tree.add_theme_stylebox_override(style, get_theme_stylebox(style.trim_suffix("_focus"), "ItemList"))
	for color in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		tree.add_theme_color_override(color, get_theme_color(color, "ItemList"))
	tree.add_theme_color_override("guide_color", Color.TRANSPARENT)
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	topics.add_child(tree)
	var root := tree.create_item()
	for entry: Dictionary in Game.topic_entries():
		var theme_id := str(entry.get("id", ""))
		var theme_item := tree.create_item(root)
		_check_item(theme_item, str(entry.get("name", theme_id)), Game.topic_key(theme_id))
		theme_item.collapsed = true
		for subject: Dictionary in entry.get("subjects", []):
			_check_item(tree.create_item(theme_item), str(subject["name"]), Game.topic_key(theme_id, str(subject["name"])))
	tree.item_edited.connect(func() -> void:
		var item := tree.get_edited()
		Game.set_topic_enabled(str(item.get_metadata(0)), item.is_checked(0)))

	var lobby := _new_page("Lobby")
	var filter := CheckBox.new()
	filter.text = "Profanity filter"
	filter.button_pressed = Game.rules.profanity_filter
	filter.toggled.connect(func(on: bool) -> void: Game.set_profanity_filter(on))
	var public_lobby := CheckBox.new()
	public_lobby.text = "Public lobby (matchmaking)"
	public_lobby.button_pressed = SteamService.lobby_public
	public_lobby.disabled = Net.transport != Net.Transport.STEAM
	# Un salon public est ouvert a des inconnus : le filtre s'active avec (decochable ensuite).
	public_lobby.toggled.connect(func(on: bool) -> void:
		SteamService.set_lobby_public(on)
		if on and not filter.button_pressed:
			filter.set_pressed_no_signal(true)
			Game.set_profanity_filter(true, false))
	lobby.add_child(public_lobby)
	_hint(lobby, "Players looking for a match can join a public lobby. Otherwise only your Steam friends can.")
	lobby.add_child(HSeparator.new())
	lobby.add_child(filter)
	_hint(lobby, "Hides swear words and slurs in player names, topics, notes and chat.")
	lobby.add_child(HSeparator.new())
	var unban := Button.new()
	unban.text = tr("Clear bans (%d)") % Net.ban_count()
	unban.disabled = Net.ban_count() == 0
	unban.custom_minimum_size.y = 44
	unban.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Net.clear_bans()
		unban.text = tr("Clear bans (%d)") % 0
		unban.disabled = true)
	lobby.add_child(unban)
	_hint(lobby, "Banned players can't join your games again. Kick and ban from the player list.")

	_show_page(mini(_current, _pages.get_child_count() - 1))


func _new_page(title: String, scrolls: bool = true) -> VBoxContainer:
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	if scrolls:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.add_child(rows)
		_pages.add_child(scroll)
	else:
		_pages.add_child(rows)
	var tab := Button.new()
	tab.text = title
	tab.toggle_mode = true
	tab.button_group = _tab_group
	tab.focus_mode = Control.FOCUS_NONE
	tab.theme_type_variation = &"SegmentButton"
	tab.custom_minimum_size.y = 46
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.pressed.connect(_show_page.bind(_tab_row.get_child_count()))
	_tab_row.add_child(tab)
	return rows


func _show_page(index: int) -> void:
	_current = index
	for i in _pages.get_child_count():
		(_pages.get_child(i) as Control).visible = i == index
		(_tab_row.get_child(i) as Button).set_pressed_no_signal(i == index)


func _seconds_row(rows: Container, text: String, value: float, minimum: float, on_changed: Callable) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maxf(600.0, value)  # garde une valeur deja enregistree au-dela de 10 min
	slider.step = 0.5
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(240, 40)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value = value
	var shown := Label.new()
	shown.custom_minimum_size.x = 70
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shown.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	shown.text = "%s s" % slider.value
	slider.value_changed.connect(func(seconds: float) -> void:
		shown.text = "%s s" % seconds
		on_changed.call(seconds))
	row.add_child(slider)
	row.add_child(shown)
	rows.add_child(row)


func _hint(rows: Container, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"SmallLabel"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(label)


func _check_item(item: TreeItem, text: String, key: String) -> void:
	item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
	item.set_editable(0, true)
	item.set_text(0, text)
	item.set_checked(0, Game.is_topic_enabled(key))
	item.set_metadata(0, key)
