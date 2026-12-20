extends Control
## Galerie de dev pour verifier l'interface Office a l'oeil (F10 > dev/ui_gallery.tscn, ou F6
## dans l'editeur). Trois pages, choisies a gauche :
##   Kit      chaque brique de scripts/office : couleurs, textes, boutons de toutes les sortes,
##            champs du theme, lignes de reglage, fenetre, barre, bandeau, dock, notifications ;
##   Windows  les fenetres autonomes (Parametres, reglages de partie, menu Echap, confirmation,
##            chapeaux), ouvertes par-dessus la galerie ;
##   Screens  les vrais ecrans de partie : une MockGame (hote local + bots) arretee a la phase
##            voulue, dans chaque mode. La galerie se ferme ; F10 pour y revenir.

## Phases a atteindre par mode : texte du bouton, phase, orateur (MockGame.Speaker).
var screens := {
	"Classic (players write topics)": [
		["Lobby", Game.Phase.LOBBY, 0], ["Write", Game.Phase.WRITE, 0], ["Intro", Game.Phase.INTRO, 0],
		["Research", Game.Phase.RESEARCH, 0], ["Talk intro", Game.Phase.TALK_INTRO, 0],
		["Talk: I speak", Game.Phase.TALK, 1], ["Talk: audience", Game.Phase.TALK, 2],
		["Judge (wheel dare, random)", Game.Phase.JUDGE, 0], ["Vote", Game.Phase.VOTE, 0],
		["Results", Game.Phase.RESULTS, 0], ["Final", Game.Phase.FINAL, 0]],
	"Expert Mode (drawn topics)": [
		["Intro", Game.Phase.INTRO, 0], ["Talk intro", Game.Phase.TALK_INTRO, 0],
		["Talk: audience", Game.Phase.TALK, 2], ["Vote", Game.Phase.VOTE, 0], ["Results", Game.Phase.RESULTS, 0]],
	"Larper + Accomplice": [
		["Write (question)", Game.Phase.WRITE, 0], ["Answers", Game.Phase.ANSWERS, 0], ["Intro", Game.Phase.INTRO, 0],
		["Debate", Game.Phase.DEBATE, 0], ["Vote", Game.Phase.VOTE, 0], ["Results", Game.Phase.RESULTS, 0],
		["Final", Game.Phase.FINAL, 0]],
}
const FILLER := "The quick brown fox jumps over the lazy dog."

var _pages: Array[Control] = []
var _nav: Array[Button] = []
var _toasts: OfficeToasts
var _bots: OptionButton
var _role: OptionButton


func _ready() -> void:
	if Args.has("dark"):  # captures en mode sombre, sans toucher au profil
		Profile.dark_mode = true
		Profile.changed.emit()
	theme = Office.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("3B4656")  # fond sombre : les panneaux clairs s'y lisent comme en jeu
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var bar := OfficeBar.new("UI gallery")
	bar.set_status("DEV", Office.AMBER_TEXT, Office.AMBER)
	bar.set_detail("Every Office element, F10 for the dev menu")
	add_child(bar)

	var nav := Office.panel(Office.box(Office.PANEL, 0, Office.BORDER, 0, Vector2(15, 18)))
	nav.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	nav.offset_top = 54
	nav.offset_right = 240
	add_child(nav)
	var nav_list := Office.vbox(6)
	nav.add_child(nav_list)

	var builders: Array[Callable] = [_build_kit, _build_windows, _build_screens]
	for i in builders.size():
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.offset_left = 264
		scroll.offset_top = 72
		scroll.offset_right = -24
		scroll.offset_bottom = -24
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(scroll)
		var page := Office.vbox(30)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(page)
		builders[i].call(page)
		_pages.append(scroll)
		var button := Office.button(["Kit", "Windows", "Screens"][i], "Nav")
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_show_page.bind(i))
		nav_list.add_child(button)
		_nav.append(button)

	_toasts = OfficeToasts.new()
	_toasts.position = Vector2(1440, 78)
	add_child(_toasts)
	for flow: Node in find_children("*", "HFlowContainer", true, false):  # exemples a leur taille, pas etires
		for child: Node in flow.get_children():
			(child as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_show_page(0)
	if Args.has("capture"):
		_capture_all(Args.get_str("capture"))


func _show_page(index: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == index
		_nav[i].set_pressed_no_signal(i == index)


## Bloc de page : titre clair sur le fond sombre, puis le contenu.
func _section(page: VBoxContainer, title: String) -> VBoxContainer:
	var block := Office.vbox(12)
	block.add_child(Office.caption(title, Color("C9CDD4"), 18))
	page.add_child(block)
	return block


## Carte blanche qui tient des exemples cote a cote.
func _card(parent: Control) -> HFlowContainer:
	var card := Office.panel(Office.box(Office.PANEL, 18, Office.BORDER, 2, Vector2(24, 21)))
	parent.add_child(card)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 18)
	flow.add_theme_constant_override("v_separation", 18)
	card.add_child(flow)
	return flow


func _build_kit(page: VBoxContainer) -> void:
	var colors := _card(_section(page, "Palette"))
	for entry: Array in [["INK", Office.INK], ["MUTED", Office.MUTED], ["GREY", Office.GREY], ["SUBTLE", Office.SUBTLE],
			["BORDER", Office.BORDER], ["RULE", Office.RULE], ["RULE_LIGHT", Office.RULE_LIGHT], ["PANEL", Office.PANEL],
			["WHITE", Office.WHITE], ["GREEN", Office.GREEN], ["GREEN_TEXT", Office.GREEN_TEXT], ["GREEN_INK", Office.GREEN_INK],
			["GREEN_SOFT", Office.GREEN_SOFT], ["RED", Office.RED], ["RED_TEXT", Office.RED_TEXT], ["RED_SOFT", Office.RED_SOFT],
			["RED_LINE", Office.RED_LINE], ["AMBER", Office.AMBER], ["AMBER_TEXT", Office.AMBER_TEXT],
			["AMBER_SOFT", Office.AMBER_SOFT], ["AMBER_LINE", Office.AMBER_LINE], ["BLUE", Office.BLUE],
			["SLATE", Office.SLATE], ["PINK", Office.PINK], ["TWITCH", Office.TWITCH], ["SWITCH_OFF", Office.SWITCH_OFF]]:
		var swatch := Office.vbox(6)
		var chip := Office.panel(Office.box(entry[1], 12, Office.RULE, 2))
		chip.custom_minimum_size = Vector2(120, 60)
		swatch.add_child(chip)
		swatch.add_child(Office.caption(entry[0]))
		colors.add_child(swatch)

	var texts := _card(_section(page, "Text"))
	for weight: int in [400, 600, 700]:
		texts.add_child(Office.label("Inter %d" % weight, 27, weight))
	var tabular := Office.label("12:34 tabular", 27, 700)
	tabular.add_theme_font_override("font", Office.font(700, true))
	texts.add_child(tabular)
	texts.add_child(Office.caption("caption (uppercase)"))
	texts.add_child(Office.label("Muted body text", 21, 400, Office.MUTED))
	texts.add_child(Office.key("E"))
	texts.add_child(Office.key("ZQSD"))
	for color: Color in [Office.GREEN, Office.AMBER, Office.RED, Office.SUBTLE]:
		texts.add_child(Office.dot(color, 18))
	for color: Color in [Office.BLUE, Office.GREEN, Office.AMBER, Office.RED, Office.TWITCH]:
		texts.add_child(Office.app_icon(color, 36))

	var buttons := _section(page, "Buttons: normal, disabled, toggled on, with icon")
	for kind: String in ["", "Primary", "Danger", "Ghost", "Flat", "Nav", "Strip"]:
		var row := _card(buttons)
		row.add_child(Office.label(kind if kind != "" else "(default)", 21, 700, Office.MUTED))
		row.add_child(Office.button("Button", kind))
		var disabled := Office.button("Disabled", kind)
		disabled.disabled = true
		row.add_child(disabled)
		var toggled := Office.button("Toggled", kind)
		toggled.toggle_mode = true
		toggled.button_pressed = true
		row.add_child(toggled)
		row.add_child(Office.button("Icon", kind, Office.square_icon(Office.BLUE)))

	var fields := _card(_section(page, "Theme controls"))
	var line := LineEdit.new()
	line.placeholder_text = "Placeholder"
	line.custom_minimum_size.x = 300
	fields.add_child(line)
	var filled := LineEdit.new()
	filled.text = "Read only"
	filled.editable = false
	filled.custom_minimum_size.x = 240
	fields.add_child(filled)
	var option := OptionButton.new()
	for item: String in ["Classic", "Larper + Accomplice"]:
		option.add_item(item)
	fields.add_child(option)
	for on: bool in [false, true]:
		var switch := CheckButton.new()
		switch.text = "Switch"
		switch.button_pressed = on
		fields.add_child(switch)
	var slider := HSlider.new()
	slider.value = 60
	slider.custom_minimum_size.x = 300
	fields.add_child(slider)
	var progress := ProgressBar.new()
	progress.value = 40
	progress.custom_minimum_size = Vector2(300, 18)
	fields.add_child(progress)
	var area := TextEdit.new()
	area.text = FILLER
	area.custom_minimum_size = Vector2(420, 120)
	area.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	fields.add_child(area)
	var tip := Office.button("Hover me (tooltip)")
	tip.tooltip_text = "Tooltip text"
	fields.add_child(tip)

	var settings := _section(page, "Setting rows (Office.group + setting_row)")
	var rows := Office.group()
	rows.add_child(Office.setting_row("A switch", CheckButton.new(), "Help text under the label. " + FILLER))
	var row_slider := HSlider.new()
	row_slider.custom_minimum_size.x = 300
	rows.add_child(Office.setting_row("A slider", row_slider))
	var choice := OptionButton.new()
	choice.add_item("English")
	rows.add_child(Office.setting_row("A choice", choice, "", true))
	var rows_card: Control = rows.get_meta("card")
	rows_card.custom_minimum_size.x = 900
	rows_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	settings.add_child(rows_card)

	var windows := _section(page, "OfficeWindow: plain, closable, with footer")
	var window_row := Office.hbox(24)
	windows.add_child(window_row)
	for entry: Array in [["Plain window", Office.GREEN, false, false], ["Closable", Office.BLUE, true, false],
			["With footer", Office.RED, false, true]]:
		var window := OfficeWindow.new(entry[0], entry[1], entry[2])
		window.custom_minimum_size.x = 480
		var pad := Office.margin(24, 18)
		var body := Office.label(FILLER, 21)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pad.add_child(body)
		window.body.add_child(pad)
		if entry[3]:
			var foot := window.footer()
			var note := Office.label("Footer note", 19, 400, Office.MUTED)
			note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			foot.add_child(note)
			foot.add_child(Office.button("Cancel"))
			foot.add_child(Office.button("Send", "Primary"))
		window.close_requested.connect(func() -> void: _toasts.push("Gallery", "close_requested"))
		window_row.add_child(window)

	var bars := _section(page, "OfficeBar: status, detail, active chip, leave button")
	var bar := OfficeBar.new("Larp Live")
	bar.set_status("REC", Office.RED_TEXT, Office.RED)
	bar.set_detail("%d watching" % 6)
	bar.set_chip_active(true)
	bar.add_leave_button("Leave", func() -> void: _toasts.push("Gallery", "Leave pressed"))
	bars.add_child(bar)

	var bands := _section(page, "OfficeBand: cells, button cell, dark clock cell (normal, hurry)")
	var band_row := Office.hbox(24)
	bands.add_child(band_row)
	for hurry: bool in [false, true]:
		var band := OfficeBand.new()
		band.add_cell("Round", "2 / 3")
		band.add_cell("Presenting", "Fernweh")
		var cell := band.add_button_cell("Mode", "Classic")
		cell.pressed.connect(func() -> void: _toasts.push("Gallery", "Band button pressed"))
		var clock := band.add_dark_cell("Left", "0:07" if hurry else "1:42")
		OfficeBand.warn(clock, hurry)
		band.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		band_row.add_child(band)

	var docks := _section(page, "OfficeDock: hints, one in alert")
	var dock := OfficeDock.new()
	dock.add_hint("ZQSD", "Walk around")
	dock.add_hint("T", "Chat")
	dock.add_hint("E", "Raise hand")
	OfficeDock.set_alert(dock.add_hint("V", "Mic on"), true, "Mic muted")
	dock.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	docks.add_child(dock)

	var toasts := _card(_section(page, "OfficeToasts (top right of the screen)"))
	var push := Office.button("Push a toast", "Primary")
	push.pressed.connect(func() -> void: _toasts.push("fernweh", "joined the meeting"))
	toasts.add_child(push)
	var push_long := Office.button("Push a long one")
	push_long.pressed.connect(func() -> void: _toasts.push("A very long player name", FILLER + " " + FILLER, "Larp Mail"))
	toasts.add_child(push_long)


func _build_windows(page: VBoxContainer) -> void:
	var list := _card(_section(page, "Open over the gallery (Esc or their own button closes them)"))
	var openers := {
		"Settings": func() -> void:
			var window: Node = load("res://scenes/menu/settings_window.tscn").instantiate()
			add_child(window)
			window.call("open")
			window.connect("closed", window.queue_free),
		"Game settings (host)": func() -> void:
			var window: OfficeWindow = load("res://scenes/lobby/game_settings_window.tscn").instantiate()
			window.position = Vector2(60, 84)
			window.size = Vector2(1230, 900)  # comme dans lobby_ui.tscn
			add_child(window)
			window.call("open"),
		"Pause menu": func() -> void:
			var menu: CanvasLayer = load("res://scenes/main/pause_menu.tscn").instantiate()
			add_child(menu)
			menu.call("_refresh_player")
			menu.call("_ask", "")
			menu.visible = true,
		"Confirm dialog": func() -> void:
			ConfirmDialog.ask(self, tr("Leave the game?"), tr("Leave"), func() -> void: _toasts.push("Gallery", "Confirmed")),
		"Customise": func() -> void:
			var window: Node = load("res://scenes/menu/customise_window.tscn").instantiate()
			add_child(window)
			window.call("open"),
		# Version precedente (liste), gardee de cote.
		"Customise (list)": func() -> void:
			var window: Node = load("res://scenes/menu/hats_window.tscn").instantiate()
			add_child(window)
			window.call("open"),
		"Toast": func() -> void: _toasts.push("fernweh", "is ready"),
	}
	for title: String in openers:
		var button := Office.button(title)
		button.pressed.connect(openers[title])
		list.add_child(button)
	var note := Office.label("The main menu is the game's start screen: Screens > Main menu.", 19, 400, Color("C9CDD4"))
	page.add_child(note)


func _build_screens(page: VBoxContainer) -> void:
	var setup := _card(_section(page, "Mock game: local host + bots, stopped at the chosen phase (F10 to come back)"))
	setup.add_child(Office.label("Bots", 21, 600))
	_bots = OptionButton.new()  # liste du theme Office (pas de SpinBox dans le jeu)
	for count in range(1, BotLauncher.BOT_NAMES.size() + 1):
		_bots.add_item(str(count))
	_bots.select(2)
	_bots.tooltip_text = "7 bots fills all 8 seats, for the longest layouts."
	setup.add_child(_bots)
	_role = OptionButton.new()
	for role_name: String in ["Random role", "I'm the larper", "I'm an expert"]:  # ordre de Game.TestRole
		_role.add_item(role_name)
	setup.add_child(_role)
	var menu := Office.button("Main menu", "Primary")
	menu.pressed.connect(func() -> void:
		if Net.is_active():
			Net.leave()
		get_tree().change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")))
	setup.add_child(menu)

	for mode: String in screens:
		var row := _card(_section(page, mode))
		for entry: Array in screens[mode]:
			var button := Office.button(entry[0])
			button.pressed.connect(_start.bind(mode, entry[1], entry[2]))
			row.add_child(button)


func _start(mode: String, phase: Game.Phase, speaker: int) -> void:
	# Directement dans les regles (pas les setters) : le mode n'est pas enregistre dans les
	# reglages du joueur. Les bots l'apprennent en rejoignant (_rpc_config).
	Game.rules.accomplice_mode = mode == "Larper + Accomplice"
	Game.rules.player_topics = mode != "Expert Mode (drawn topics)"
	MockGame.run(phase, speaker as MockGame.Speaker, _bots.selected + 1, _role.selected as Game.TestRole)


## Avec `-- --capture=DOSSIER` : une image de chaque page de la galerie (le kit en plusieurs
## hauteurs), de chaque fenetre, du menu principal et de chaque ecran de partie (`CAPTURES`),
## puis quitte. `--bots=N` (7 par defaut : salle pleine). Ajouter `--name=X` : profil en
## lecture seule, la partie de test ne donne pas d'XP au vrai profil.
## Ecrans : nom du fichier, mode, phase, orateur, role (Game.TestRole), secondes de capture.
const CAPTURES := [
	["lobby", "Classic (players write topics)", 0, 0, 0, [2.0]],
	["classic_write", "Classic (players write topics)", 8, 0, 2, [6.0]],  # la carte arrive une fois assis
	["classic_intro_larper", "Classic (players write topics)", 1, 0, 1, [1.5]],
	["classic_intro_expert", "Classic (players write topics)", 1, 0, 2, [1.5]],
	["classic_research", "Classic (players write topics)", 2, 0, 2, [1.5]],
	["classic_talk_intro", "Classic (players write topics)", 3, 0, 2, [0.8, 5.0]],
	["classic_talk_me", "Classic (players write topics)", 4, 1, 0, [1.5]],
	["classic_talk_audience", "Classic (players write topics)", 4, 2, 0, [1.5]],
	["classic_vote", "Classic (players write topics)", 5, 0, 2, [1.5]],
	["classic_results", "Classic (players write topics)", 6, 0, 2, [1.0, 5.0, 11.0, 19.0]],
	["classic_final", "Classic (players write topics)", 7, 0, 2, [1.0, 6.0, 15.0]],
	["expert_intro", "Expert Mode (drawn topics)", 1, 0, 2, [1.5]],
	["acc_write", "Larper + Accomplice", 8, 0, 2, [1.5]],
	["acc_answers", "Larper + Accomplice", 10, 0, 2, [1.5]],
	["acc_answers_larper", "Larper + Accomplice", 10, 0, 1, [1.5]],
	["acc_intro", "Larper + Accomplice", 1, 0, 2, [1.5]],
	["acc_intro_larper", "Larper + Accomplice", 1, 0, 1, [1.5]],
	["acc_debate", "Larper + Accomplice", 11, 0, 2, [1.5]],
	["acc_vote", "Larper + Accomplice", 5, 0, 2, [1.5]],
	["acc_results", "Larper + Accomplice", 6, 0, 2, [1.0, 6.0, 12.0]],
	["acc_final", "Larper + Accomplice", 7, 0, 2, [1.0, 6.0, 15.0]],
	["classic_judge", "Classic (players write topics)", 9, 0, 2, [1.5]],
]


static func _capture_all(folder: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	DirAccess.make_dir_recursive_absolute(folder)
	await tree.process_frame
	var gallery: Control = tree.current_scene
	var only := Args.get_str("only")  # facultatif : seulement les captures dont le nom contient ce texte
	if only.is_empty() or "kit".contains(only):
		var scroll: ScrollContainer = gallery.get("_pages")[0]
		var step := 0
		while true:
			scroll.scroll_vertical = step * 900
			await _shot(folder, "kit_%d" % step)
			if scroll.scroll_vertical + scroll.size.y >= scroll.get_v_scroll_bar().max_value - 1 or step > 12:
				break
			step += 1
	if only.is_empty() or "windows".contains(only):
		gallery.call("_show_page", 1)
		for title: String in ["Settings", "Game settings (host)", "Pause menu", "Confirm dialog", "Customise"]:
			var before := gallery.get_children() + tree.root.get_children()
			for button: Node in gallery.find_children("*", "Button", true, false):
				if (button as Button).text == title:
					(button as Button).pressed.emit()
			var file := "window_" + title.to_snake_case().replace("(", "").replace(")", "").replace(" ", "")
			await _shot(folder, file)
			for node: Node in gallery.get_children() + tree.root.get_children():
				if node.has_method("page_count"):  # Parametres : chaque onglet
					for page in range(1, int(node.call("page_count"))):
						node.call("show_page", page)
						await _shot(folder, "%s_%d" % [file, page])
				if node.has_method("_ask"):  # menu Echap : la confirmation de Quitter
					node.call("_ask", "quit")
					await _shot(folder, file + "_quit")
				if not node in before:
					node.queue_free()
		gallery.call("_show_page", 2)
		await _shot(folder, "screens_page")
	if only.is_empty() or "menu".contains(only):
		tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
		await _shot(folder, "main_menu", 9.0)  # apres l'ecran de chargement
	var game: Node = tree.root.get_node(^"Game")
	var rules: Resource = game.get("rules")
	for entry: Array in CAPTURES:
		var file: String = entry[0]
		if not only.is_empty() and not file.contains(only):
			continue
		rules.set("accomplice_mode", entry[1] == "Larper + Accomplice")
		rules.set("player_topics", entry[1] != "Expert Mode (drawn topics)")
		var error: String = await MockGame.start(entry[2], entry[3], Args.get_int("bots", 7), entry[4], Args.get_int("port", 24815))
		if not error.is_empty():
			print("CAPTURE skipped ", file, ": ", error)
			continue
		var start := Time.get_ticks_msec()
		var delays: Array = entry[5]
		for i in delays.size():
			var wait := float(delays[i]) - (Time.get_ticks_msec() - start) / 1000.0
			await _shot(folder, file if delays.size() == 1 else "%s_%d" % [file, i], maxf(wait, 0.1))
	tree.root.get_node(^"Net").call("leave")
	await tree.create_timer(1.0).timeout
	tree.quit()


static func _shot(folder: String, file: String, wait := 0.6) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png(folder.path_join(file + ".png"))
	print("CAPTURE ", file)
