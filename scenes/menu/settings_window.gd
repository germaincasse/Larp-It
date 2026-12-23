class_name SettingsWindow
extends Control
## Parametres du joueur, maquette B-Settings : fenetre "Settings" a onglets a gauche
## (General, Audio, Controls, Twitch), lignes blanches a interrupteurs, listes et curseurs,
## pied "Changes are saved as you make them." + Done. Chaque reglage est applique et
## enregistre tout de suite (Profile). La scene se pose dans n'importe quel ecran.

## Le joueur a choisi une autre langue : les textes ecrits par code sont a refaire.
signal language_changed
signal opened
signal closed

## Nom de chaque langue, ecrit dans cette langue (jamais traduit).
const LANGUAGE_NAMES: Dictionary = {
	"en": "English", "fr": "Français", "zh_CN": "简体中文", "ru": "Русский", "es": "Español",
	"pt_BR": "Português (Brasil)", "de": "Deutsch", "ja": "日本語", "pl": "Polski", "ko": "한국어",
}

## Choix du menu "FPS limit", 0 = aucune limite.
const FPS_LIMITS: PackedInt32Array = [0, 30, 60, 120, 144, 165, 240]

## Actions reattribuables, dans l'ordre de la grille, et leur nom affiche.
const KEYS := [
	[&"move_forward", "Move forward"], [&"move_back", "Move back"], [&"move_left", "Move left"],
	[&"move_right", "Move right"], [&"jump", "Jump"], [&"grab", "Interact"], [&"throw", "Throw"],
	[&"aim", "Aim"], [&"talk_sit", "Sit down"], [&"radial_menu", "Item wheel"], [&"talk_phone", "Phone"],
	[&"talk_phone_turn", "Turn phone"], [&"talk_question", "Raise hand"], [&"talk_clear", "Clear board"], [&"talk_prev_slide", "Previous slide"],
	[&"talk_next_slide", "Next slide"], [&"leaderboard", "Leaderboard"],
	[&"push_to_talk", "Push to talk"], [&"toggle_mute", "Mute microphone"], [&"chat_open", "Open chat"],
]

## Onglets : nom et couleur de la pastille.
const TABS := [["General", Office.SLATE, "settings"], ["Audio", Office.BLUE, "volume-2"], ["Controls", Office.AMBER, "keyboard"], ["Twitch", Office.TWITCH, "video"]]

## Duree d'affichage du message "touche deja prise", en secondes.
@export var conflict_message_time: float = 2.5

var _window: OfficeWindow
var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _twitch_mode: CheckButton
var _twitch_row: Control
var _twitch: LineEdit
var _show_fps: CheckButton
var _voice: CheckButton
var _mic_test: Button
var _mic_level: ProgressBar
var _mic_colors: Array[StyleBoxFlat] = []  ## barre du test : trop faible, entendu
var _key_buttons := {}  ## action -> Button
var _key_message: Label
var _reset_keys: Button

## Action dont on attend la nouvelle touche, &"" sinon.
var _listening: StringName = &""
var _message_timer: SceneTreeTimer
var _conflict_text := ""


func _ready() -> void:
	visible = false
	theme = Office.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	add_child(dim)

	_window = OfficeWindow.new("Settings", Office.SLATE, true, preload("res://assets/icons/lucide/settings.svg"))
	_window.set_anchors_preset(Control.PRESET_CENTER)
	_window.custom_minimum_size = Vector2(1350, 840)
	_window.offset_left = -675
	_window.offset_right = 675
	_window.offset_top = -420 + 15
	_window.offset_bottom = 420 + 15
	_window.close_requested.connect(close)
	add_child(_window)

	var split := Office.hbox(0)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_window.body.add_child(split)
	var nav_style := Office.box(Color.TRANSPARENT, 0, Office.RULE, 0, Vector2(15, 18))
	nav_style.border_width_right = 2
	var nav := Office.panel(nav_style)
	nav.custom_minimum_size.x = 300
	split.add_child(nav)
	var tabs := Office.vbox(6)
	nav.add_child(tabs)
	var group := ButtonGroup.new()
	for i in TABS.size():
		var tab := Office.button(TABS[i][0], "Nav")
		tab.toggle_mode = true
		tab.button_group = group
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.custom_minimum_size.y = 60
		tab.add_theme_font_size_override("font_size", 22)
		tab.pressed.connect(show_page.bind(i))
		tab.icon = Office.square_icon(TABS[i][1], 27, load("res://assets/icons/lucide/%s.svg" % TABS[i][2]))
		Office.keep_icon_colors(tab)
		tab.add_theme_constant_override("h_separation", 15)
		tabs.add_child(tab)
		_tabs.append(tab)

	var pages := Office.margin(33, 24)
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(pages)
	for build in [_build_general, _build_audio, _build_controls, _build_twitch]:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var page := Office.vbox(12)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(page)
		pages.add_child(scroll)
		build.call(page)
		_pages.append(scroll)

	var foot := _window.footer()
	var saved := Office.label("Changes are saved as you make them.", 20, 400, Office.MUTED)
	saved.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	saved.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(saved)
	var done := Office.button("Done", "Primary")
	done.custom_minimum_size = Vector2(150, 60)
	done.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		close())
	foot.add_child(done)

	Profile.bindings_changed.connect(_refresh_keys)
	# F3 change aussi ce reglage : l'interrupteur suit.
	Profile.changed.connect(func() -> void: _show_fps.set_pressed_no_signal(Profile.show_fps))
	show_page(0)
	_refresh_keys()


func open() -> void:
	visible = true
	opened.emit()


func close() -> void:
	if not visible:
		return
	_stop_listening()
	_mic_test.button_pressed = false
	visible = false
	closed.emit()


func _exit_tree() -> void:
	if _mic_test != null and _mic_test.button_pressed:
		Voice.set_mic_test(false)


func _process(_delta: float) -> void:
	if _mic_test.button_pressed:
		_mic_level.value = Voice.mic_test_level
		_mic_level.add_theme_stylebox_override("fill", _mic_colors[int(Voice.mic_test_heard)])


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Montre une page (0 General, 1 Audio, 2 Controls, 3 Twitch).
func show_page(index: int) -> void:
	_stop_listening()
	_mic_test.button_pressed = false
	for i in _pages.size():
		_pages[i].visible = i == index
		_tabs[i].set_pressed_no_signal(i == index)


func page_count() -> int:
	return _pages.size()


## Allume le mode Twitch (carte du menu) et ouvre les parametres sur le champ de la chaine.
func enable_twitch_mode() -> void:
	_twitch_mode.button_pressed = true  # toggled : enregistre, montre le champ, partage la chaine
	show_page(3)
	open()
	_twitch.grab_focus.call_deferred()


func _heading(page: VBoxContainer, text: String) -> void:
	page.add_child(Office.label(text, 27, 700))


func _section(page: VBoxContainer, text: String) -> void:
	var title := Office.caption(text, Office.MUTED, 20)
	title.custom_minimum_size.y = 42
	title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	page.add_child(title)


## Ajoute une carte de lignes a la page et la renvoie.
func _group(page: VBoxContainer) -> VBoxContainer:
	var rows := Office.group()
	page.add_child(rows.get_meta("card"))
	return rows


func _build_general(page: VBoxContainer) -> void:
	_heading(page, "General")
	var rows := _group(page)
	var language := _select(330)
	for code in Profile.LANGUAGES:
		language.add_item(str(LANGUAGE_NAMES.get(code, code)))
	language.select(maxi(Profile.LANGUAGES.find(Profile.language), 0))
	language.item_selected.connect(_on_language_selected)
	rows.add_child(Office.setting_row("Language", language))
	rows.add_child(Office.setting_row("Dark mode", _switch(Profile.dark_mode, Profile.set_dark_mode)))
	var text_size := _select(330)
	for size in Profile.TEXT_SIZES:
		text_size.add_item("%d%%" % roundi(size * 100.0))
	text_size.select(maxi(Profile.TEXT_SIZES.find(Profile.text_size), 0))
	text_size.item_selected.connect(func(index: int) -> void: Profile.set_text_size(Profile.TEXT_SIZES[index]))
	rows.add_child(Office.setting_row("Text size", text_size))
	rows.add_child(Office.setting_row("Fullscreen", _switch(Profile.fullscreen, Profile.set_fullscreen)))
	var graphics := _select(330)
	for quality in ["Auto", "Low", "Medium", "High"]:  # ordre de Profile.graphics, a partir de -1
		graphics.add_item(tr(quality))
	graphics.select(Profile.graphics + 1)
	graphics.item_selected.connect(func(index: int) -> void: Profile.set_graphics(index - 1))
	rows.add_child(Office.setting_row("Graphics", graphics))
	rows.add_child(Office.setting_row("V-Sync", _switch(Profile.vsync, Profile.set_vsync)))
	_show_fps = _switch(Profile.show_fps, Profile.set_show_fps)
	rows.add_child(Office.setting_row("Show FPS", _show_fps))
	rows.add_child(Office.setting_row("System cursor", _switch(Profile.system_cursor, Profile.set_system_cursor)))
	var fps := _select(330)
	for limit in FPS_LIMITS:
		fps.add_item(tr("Unlimited") if limit == 0 else str(limit))
	fps.select(maxi(FPS_LIMITS.find(Profile.max_fps), 0))
	fps.item_selected.connect(func(index: int) -> void: Profile.set_max_fps(FPS_LIMITS[index]))
	rows.add_child(Office.setting_row("FPS limit", fps))
	rows.add_child(Office.setting_row("Field of view",
		_slider(50, 110, 1, Profile.field_of_view, Profile.set_field_of_view, "%d°", 1.0), "", true))


func _build_audio(page: VBoxContainer) -> void:
	_heading(page, "Audio")
	var rows := _group(page)
	var master := _slider(0, 1, 0.05, Profile.master_volume, Profile.set_master_volume, "%d%%", 100.0)
	var sounds := _slider(0, 1, 0.05, Profile.sfx_volume, Profile.set_sfx_volume, "%d%%", 100.0)
	# Un petit son en relachant le curseur, pour entendre le volume choisi.
	for line in [master, sounds]:
		(line.get_child(0) as HSlider).drag_ended.connect(func(_changed: bool) -> void: Sfx.play("ui_click"))
	rows.add_child(Office.setting_row("Master volume", master))
	rows.add_child(Office.setting_row("Music", _slider(0, 1, 0.05, Profile.music_volume, Profile.set_music_volume, "%d%%", 100.0)))
	rows.add_child(Office.setting_row("Sounds", sounds))
	# Jusqu'a 200 % : des joueurs s'entendaient trop peu (test du 2026-12-18).
	var voice_volume_row := Office.setting_row("Voice volume",
		_slider(0, Profile.MAX_VOICE_VOLUME, 0.05, Profile.voice_volume, Profile.set_voice_volume, "%d%%", 100.0), "", true)
	rows.add_child(voice_volume_row)

	_section(page, "Voice chat")
	var voice_rows := _group(page)
	var mic := _select(360)
	# Liste relue a chaque ouverture : un casque branche apres le lancement du jeu y apparait. Le
	# micro vraiment ouvert est choisi, et grises ceux qui ne servent a rien (Voice.is_mic_usable).
	var devices: Array[String] = []
	var refresh_mics := func() -> void:
		devices.assign(AudioServer.get_input_device_list())
		mic.clear()
		for i in devices.size():
			mic.add_item(tr("System default") if devices[i] == "Default" else devices[i])
			mic.set_item_disabled(i, not Voice.is_mic_usable(devices[i]))
		if not devices.is_empty():
			mic.select(maxi(devices.find(AudioServer.input_device), 0))
	refresh_mics.call()
	mic.get_popup().about_to_popup.connect(refresh_mics)
	mic.item_selected.connect(func(index: int) -> void:
		Profile.set_mic_device(devices[index])
		Voice.retry_mics())
	var mic_row := Office.setting_row("Microphone", mic)
	var gain_row := Office.setting_row("Mic gain", _slider(Profile.MIN_MIC_GAIN, Profile.MAX_MIC_GAIN, 0.05, Profile.mic_gain, Profile.set_mic_gain, "%.1f×", 1.0))
	var talk_key := Office.setting_row("Push to talk", _switch(Profile.push_to_talk, Profile.set_push_to_talk),
		"Others only hear you while you hold the key (see Controls).")
	var test_row := Office.setting_row("Microphone test", _build_mic_test(), "You hear yourself. The bar turns green when others would hear you.", true)
	# Sans chat vocal, le micro, son gain et le volume des voix (plus rien n'est joue) sont grises.
	var dim_voice := func(enabled: bool) -> void:
		for row: Control in [mic_row, gain_row, voice_volume_row, talk_key, test_row]:
			row.modulate.a = 1.0 if enabled else 0.4
		_mic_test.disabled = not enabled
		if not enabled:
			_mic_test.button_pressed = false
	_voice = _switch(Profile.voice_enabled, func(enabled: bool) -> void:
		Profile.set_voice_enabled(enabled)
		dim_voice.call(enabled))
	dim_voice.call(Profile.voice_enabled)
	# Le reglage change aussi ailleurs : touche toggle_mute (Voice.toggle_mute), ou l'autre fenetre
	# des Parametres (menu, menu pause, construites une fois). Un interrupteur reste sur "coupe"
	# alors que le chat vocal tournait (test du 2026-12-18).
	# Passer par _voice lie la fonction a la fenetre : Profile, un autoload, oublie la connexion avec elle.
	Profile.changed.connect(func() -> void:
		if _voice.button_pressed != Profile.voice_enabled:
			_voice.set_pressed_no_signal(Profile.voice_enabled)
			dim_voice.call(Profile.voice_enabled))
	voice_rows.add_child(Office.setting_row("Voice chat", _voice))
	voice_rows.add_child(mic_row)
	voice_rows.add_child(talk_key)
	voice_rows.add_child(gain_row)
	voice_rows.add_child(test_row)


## Niveau du micro et bouton qui lance ou arrete l'essai (Voice.set_mic_test).
func _build_mic_test() -> Control:
	var line := Office.hbox(18)
	_mic_level = ProgressBar.new()
	_mic_level.show_percentage = false
	_mic_level.max_value = 1.0
	_mic_level.step = 0.01
	_mic_level.custom_minimum_size = Vector2(240, 15)
	_mic_level.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mic_colors = [Office.box(Office.AMBER, 9), Office.box(Office.GREEN, 9)]
	line.add_child(_mic_level)
	_mic_test = Office.button("Test")
	_mic_test.toggle_mode = true
	_mic_test.custom_minimum_size = Vector2(120, 54)
	_mic_test.toggled.connect(func(on: bool) -> void:
		Voice.set_mic_test(on)
		_mic_test.text = "Stop" if on else "Test"
		_mic_level.value = 0.0)
	line.add_child(_mic_test)
	return line


func _build_controls(page: VBoxContainer) -> void:
	var head := Office.hbox(12)
	var title := Office.label("Controls", 27, 700)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_reset_keys = Office.button("Reset keys")
	_reset_keys.add_theme_font_size_override("font_size", 20)
	_reset_keys.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_stop_listening()
		Profile.reset_key_bindings())
	head.add_child(_reset_keys)
	page.add_child(head)

	var mouse := _group(page)
	mouse.add_child(Office.setting_row("Mouse speed",
		_slider(0.3, 2.5, 0.05, Profile.mouse_sensitivity, Profile.set_mouse_sensitivity, "%.1f×", 1.0), "", true))

	_key_message = Office.label("", 20, 400, Office.MUTED)
	_key_message.custom_minimum_size.y = 42
	_key_message.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	page.add_child(_key_message)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 9)
	page.add_child(grid)
	for entry in KEYS:
		var row := Office.panel(Office.box(Office.WHITE, 12, Office.RULE_LIGHT, 2, Vector2(18, 4)))
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.custom_minimum_size.y = 51
		var line := Office.hbox(12)
		row.add_child(line)
		var name := Office.label(entry[1], 21, 500)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(name)
		var key := Office.button("")
		key.toggle_mode = true
		key.custom_minimum_size = Vector2(66, 39)
		key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		key.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.add_theme_constant_override("icon_max_width", 24)  # icone de souris : a la taille d'une lettre
		key.add_theme_font_size_override("font_size", 18)
		var kbd := Office.box(Office.PANEL, 9, Office.BORDER, 2, Vector2(12, 2))
		kbd.border_width_bottom = 5
		var listening := Office.box(Office.GREEN_SOFT, 9, Office.GREEN, 2, Vector2(12, 2))
		listening.border_width_bottom = 5
		for state in ["normal", "hover"]:
			key.add_theme_stylebox_override(state, kbd)
		for state in ["pressed", "hover_pressed"]:
			key.add_theme_stylebox_override(state, listening)
		key.pressed.connect(_start_listening.bind(entry[0]))
		line.add_child(key)
		_key_buttons[entry[0]] = key
		grid.add_child(row)


func _build_twitch(page: VBoxContainer) -> void:
	_heading(page, "Twitch")
	var rows := _group(page)
	_twitch_mode = _switch(Profile.twitch_mode, func(enabled: bool) -> void:
		Profile.set_twitch_mode(enabled)
		_twitch_row.visible = enabled
		Net.send_twitch_channel())
	rows.add_child(Office.setting_row("Twitch mode", _twitch_mode,
		"Your channel is read and shared with the room, and the chat votes too."))
	rows.add_child(Office.setting_row("Viewer shouts", _switch(Profile.crowd_shouts, Profile.set_crowd_shouts),
		"Messages from viewers come out of the crowd in the room."))
	rows.add_child(Office.setting_row("In-game chat", _switch(Profile.show_chat, Profile.set_show_chat),
		"A chat column on screen during talks."))
	# Chaine : enregistree a la validation ou en quittant le champ (pas a chaque lettre,
	# l'autoload Twitch se reconnecterait a chaque frappe).
	_twitch = LineEdit.new()
	_twitch.placeholder_text = "Channel name"
	_twitch.custom_minimum_size = Vector2(330, 54)
	_twitch.text = Profile.twitch_channel
	_twitch.text_submitted.connect(_on_twitch_entered)
	_twitch.focus_exited.connect(func() -> void: _on_twitch_entered(_twitch.text))
	_twitch_row = Office.setting_row("Your channel", _twitch, "", true)
	_twitch_row.visible = Profile.twitch_mode
	rows.add_child(_twitch_row)


func _switch(pressed: bool, setter: Callable) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.button_pressed = pressed
	toggle.toggled.connect(setter)
	toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return toggle


func _select(width: int) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(width, 54)
	option.focus_mode = Control.FOCUS_NONE
	option.clip_text = true
	option.fit_to_longest_item = false  # un long nom de micro elargissait toute la fenetre
	option.get_popup().theme = Office.theme()
	return option


## Curseur + valeur lisible a droite (`format` applique a la valeur multipliee par `factor`),
## enregistre a chaque changement. Renvoie la ligne ; le curseur est son premier enfant.
func _slider(low: float, high: float, step: float, value: float, setter: Callable, format: String, factor: float) -> HBoxContainer:
	var line := Office.hbox(18)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(360, 36)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	# La molette fait defiler la page : sur un curseur, elle en changeait la valeur (gain du micro a 0).
	slider.scrollable = false
	line.add_child(slider)
	var label := Office.label("", 21, 600)
	label.add_theme_font_override("font", Office.font(600, true))
	label.custom_minimum_size.x = 72
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(label)
	var show_value := func(new_value: float) -> void: label.text = format % snappedf(new_value * factor, 0.01)
	show_value.call(value)
	slider.value_changed.connect(func(new_value: float) -> void:
		setter.call(new_value)
		show_value.call(new_value))
	return line


## Le bouton de la touche attend la prochaine touche du clavier ou le prochain bouton de la
## souris (Echap annule).
func _start_listening(action: StringName) -> void:
	Sfx.play("ui_click")
	_listening = action
	_conflict_text = ""
	_refresh_keys()


func _stop_listening() -> void:
	if _listening == &"":
		return
	_listening = &""
	_conflict_text = ""
	_refresh_keys()


func _input(event: InputEvent) -> void:
	if _listening == &"" or not is_visible_in_tree():
		return
	# Un bouton de souris se lie aussi (prendre au clic gauche, lancer au clic droit) : seul
	# Echap annule l'attente. La molette defile la page, elle ne se lie pas.
	var key := event as InputEventKey
	var button := event as InputEventMouseButton
	if button != null and (not button.pressed or not Profile.is_bindable_code(Profile.event_code(button))):
		return
	if key != null and (not key.pressed or key.echo):
		return
	if key == null and button == null:
		return
	# L'evenement ne doit pas faire marcher le joueur, cliquer dans la fenetre ni fermer le menu Echap.
	get_viewport().set_input_as_handled()
	var code := Profile.event_code(event)
	if code == KEY_ESCAPE:
		_stop_listening()
		return
	# Touche deja prise : refusee (pas d'echange, il pourrait creer un autre doublon), on
	# attend une autre touche.
	var taken := Profile.set_key_binding(_listening, code)
	if taken != &"":
		Sfx.play("ui_error")
		_show_conflict(tr("Already used: %s") % _action_name(taken))
		return
	Sfx.play("ui_click")
	_stop_listening()


## Ecrit la touche de chaque action sur son bouton ("..." pendant l'attente), ou l'icone du
## bouton de souris (clic gauche, droit, du milieu).
func _refresh_keys() -> void:
	if _reset_keys == null:
		return
	for action: StringName in _key_buttons:
		var button: Button = _key_buttons[action]
		var waiting := action == _listening
		var code := Profile.bound_key(action)
		# A la manette : ses boutons, fixes (Steam Input sait les changer).
		var pad := Gamepad.label(action)
		button.disabled = pad != ""
		if pad != "":
			button.icon = null
			button.text = pad
			continue
		var icon: Texture2D = null if waiting else TalkHud.mouse_icon(code)
		button.set_pressed_no_signal(waiting)
		button.icon = icon
		# chat_open et toggle_mute sont liees a la lettre, pas a la position : key_label sait la lire.
		var shown := TalkHud.code_name(code) if code < 0 or Profile.key_bindings.has(action) else TalkHud.key_label(action)
		button.text = "..." if waiting else ("" if icon != null else shown)
	_reset_keys.disabled = Profile.key_bindings.is_empty()
	_update_key_message()


## Ligne d'aide au-dessus des touches : le conflit en rouge, l'invite pendant l'attente.
func _update_key_message() -> void:
	if _conflict_text != "":
		_key_message.text = _conflict_text
		_key_message.add_theme_color_override("font_color", Office.RED_TEXT)
	elif Gamepad.active:
		_key_message.text = ""
	else:
		_key_message.text = tr("Press a key") if _listening != &"" else tr("Click a key, then press the new one.")
		_key_message.add_theme_color_override("font_color", Office.MUTED)


func _action_name(action: StringName) -> String:
	for entry in KEYS:
		if entry[0] == action:
			return tr(entry[1])
	return String(action)


func _show_conflict(text: String) -> void:
	_conflict_text = text
	_update_key_message()
	_message_timer = get_tree().create_timer(conflict_message_time, true, true)
	var timer := _message_timer
	timer.timeout.connect(func() -> void:
		if _message_timer == timer:
			_conflict_text = ""
			_update_key_message())


## En partie, les autres joueurs lisent aussi cette chaine (Net la partage).
func _on_twitch_entered(text: String) -> void:
	Profile.set_twitch_channel(text)
	Net.send_twitch_channel()


func _on_language_selected(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_language(Profile.LANGUAGES[index])
	language_changed.emit()
	_refresh_keys()
