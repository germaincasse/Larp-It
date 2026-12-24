extends Control
## Menu principal, maquette B-Menu : barre du haut (bienvenue, etat Steam, horloge), logo et
## accroche, carte profil (niveau, XP, prochain chapeau) et carte Twitch a gauche, fenetre "Play" a
## droite (trouver une partie, heberger, rejoindre un ami ou un code, solo, reseau local replie), dock en
## bas (parametres, regles, personnalisation, credits, quitter). Tout est construit en code (kit Office) ;
## la scene garde le decor 3D et les fenetres (amis, salons, regles, credits, chapeaux, parametres).

## Nombre de bots lances par le bouton "Solo with bots".
@export_range(1, 7) var solo_bot_count: int = 3

const _ICONS := "res://assets/icons/lucide/%s.svg"

@onready var _settings_window: SettingsWindow = %SettingsWindow
@onready var _match_window: LobbyBrowser = %MatchWindow
@onready var _friends_window: OsWindow = %FriendsWindow
@onready var _friends_list: FriendList = %FriendsList
@onready var _customise_window: CustomiseWindow = %CustomiseWindow
@onready var _tutorial_window: TutorialWindow = %TutorialWindow
@onready var _credits_window: OsWindow = %CreditsWindow
@onready var _credits_text: RichTextLabel = %CreditsText

var _bar: OfficeBar
var _steam_dot: Panel
var _steam_label: Label
var _avatar: Panel
var _avatar_initial: Label
var _avatar_picture: TextureRect
var _name: Label
var _level: Label
var _xp: ProgressBar
var _next_hat: Label
var _twitch_card: Control
var _rejoin: Button
var _matchmaking: Button
var _host_steam: Button
var _join_friend: Button
var _code_edit: LineEdit
var _solo: Button
var _lan_box: Control
var _lan_row: Control
var _address_edit: LineEdit
var _status: Label
## La carte Twitch fermee (croix) reste cachee jusqu'au prochain lancement.
var _twitch_dismissed := false


func _ready() -> void:
	_build()
	# La fenetre des parametres passe au-dessus de tout ce qui vient d'etre construit, et
	# les petits hacks du menu (MenuGlitches) au-dessus d'elle.
	move_child(_settings_window, -1)
	move_child(%Glitches, -1)
	(%Glitches as MenuGlitches).locale_flipped.connect(_refresh_profile)
	SteamService.avatar_loaded.connect(_on_avatar_loaded)
	SteamService.request_avatar(SteamService.steam_id)
	_refresh_profile()
	Profile.changed.connect(_refresh_profile)
	_settings_window.language_changed.connect(_on_language_changed)
	_settings_window.opened.connect(func() -> void: _bar.app_label.text = tr("Settings"))
	_settings_window.closed.connect(func() -> void:
		_refresh_profile()
		_twitch_card.visible = not Profile.twitch_mode and not _twitch_dismissed)
	# Parametres et "How to play" s'ouvrent au meme endroit : un seul a la fois.
	_settings_window.opened.connect(_tutorial_window.close)
	_tutorial_window.opened.connect(_settings_window.close)
	%FriendsJoinButton.pressed.connect(_on_friends_join)
	%FriendsRefreshButton.pressed.connect(_fill_friends)
	# Partie locale : visible en debug ; en release, Ctrl+P (raccourci cache) la montre.
	_show_local_play(OS.is_debug_build())
	_set_status("")
	# Jeu lance depuis une invitation Steam : on rejoint tout de suite.
	if SteamService.pending_join_lobby != 0:
		var lobby_id := SteamService.pending_join_lobby
		SteamService.pending_join_lobby = 0
		_set_status(tr("Connecting..."))
		Net.join_steam(lobby_id)


func _process(_delta: float) -> void:
	if Net.connecting:
		_set_status(tr("Connection to the host lost. Getting the match back...") if Net.is_migrating() else tr("Connecting..."))
	_rejoin.visible = SteamService.lost_lobby_id != 0 and not Net.connecting


func _build() -> void:
	var online := SteamService.available

	_bar = OfficeBar.new()
	add_child(_bar)
	var steam := Office.panel(Office.box(Office.WHITE, 99, Office.RULE, 2, Vector2(15, 4)))
	steam.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var steam_row := Office.hbox(9)
	_steam_dot = Office.dot(Office.GREEN if online else Office.RED, 12)
	steam_row.add_child(_steam_dot)
	_steam_label = Office.label("Steam online" if online else "Steam offline", 18, 600)
	steam_row.add_child(_steam_label)
	steam.add_child(steam_row)
	_bar.right.add_child(steam)
	if OS.is_debug_build():
		var dev := Office.button("Dev scenes", "Flat")
		dev.add_theme_font_size_override("font_size", 18)
		dev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dev.pressed.connect(DevScenes.toggle)
		_bar.right.add_child(dev)

	var logo := TextureRect.new()
	logo.texture = preload("res://assets/ui/logo.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.position = Vector2(72, 126)
	logo.size = Vector2(780, 200)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)
	var tagline := Office.label("Don't get caught larping.", 39, 700, Color.WHITE)
	tagline.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	tagline.add_theme_constant_override("shadow_offset_y", 3)
	tagline.add_theme_constant_override("shadow_outline_size", 12)
	tagline.position = Vector2(96, 339)
	add_child(tagline)

	var side := Office.vbox(30)
	side.position = Vector2(84, 450)
	side.custom_minimum_size.x = 570
	side.theme = Office.theme()
	add_child(side)
	side.add_child(_build_profile_card())
	_twitch_card = _build_twitch_card()
	_twitch_card.visible = not Profile.twitch_mode
	side.add_child(_twitch_card)

	add_child(_build_play_window(online))
	add_child(_build_dock())


func _build_profile_card() -> Control:
	var card := Office.panel(Office.floating(Color(Office.PANEL, 0.96)))
	var pad := Office.margin(24, 21)
	card.add_child(pad)
	var row := Office.hbox(21)
	pad.add_child(row)
	_avatar = Office.dot(Office.GREEN, 78)
	_avatar.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_avatar_initial = Office.label("", 33, 700, Color.WHITE)
	_avatar_initial.set_anchors_preset(Control.PRESET_FULL_RECT)
	_avatar_initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_avatar_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_avatar_initial.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_avatar.add_child(_avatar_initial)
	_avatar_picture = TextureRect.new()
	_avatar_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_avatar_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_avatar_picture.visible = false
	_avatar.add_child(_avatar_picture)
	row.add_child(_avatar)
	var text := Office.vbox(3)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	_name = Office.label("", 27, 700)
	_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(_name)
	_level = Office.label("", 18, 400, Office.MUTED)
	_level.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.add_child(_level)
	_xp = ProgressBar.new()
	_xp.show_percentage = false
	_xp.custom_minimum_size.y = 9
	text.add_child(_xp)
	_next_hat = Office.label("", 18, 400, Office.MUTED)
	_next_hat.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.add_child(_next_hat)
	row.add_child(text)
	return card


func _build_twitch_card() -> Control:
	var style := Office.floating(Color(Office.PANEL, 0.96), 15)
	var card := Office.panel(style)
	var pad := Office.margin(18, 15)
	card.add_child(pad)
	var row := Office.hbox(18)
	pad.add_child(row)
	row.add_child(Office.app_icon(Office.TWITCH, 48, load(_ICONS % "video")))
	var text := Office.vbox(0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(Office.label("Streaming on Twitch?", 21, 700))
	var body := Office.label("Your chat becomes the audience in game.", 18, 400, Office.MUTED)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(body)
	row.add_child(text)
	var turn_on := Office.button("Turn on", "Primary")
	turn_on.add_theme_font_size_override("font_size", 20)
	for state in ["normal", "hover", "pressed"]:
		turn_on.add_theme_stylebox_override(state, Office.box(Office.TWITCH.lightened(0.12 if state == "hover" else 0.0), 9, Color.TRANSPARENT, 0, Vector2(18, 8)))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		turn_on.add_theme_color_override(state, Color.WHITE)
	turn_on.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	turn_on.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_settings_window.enable_twitch_mode()
		_twitch_card.hide())
	row.add_child(turn_on)
	var dismiss := Office.button("×", "Flat")
	dismiss.add_theme_font_size_override("font_size", 27)
	dismiss.add_theme_color_override("font_color", Office.GREY)
	dismiss.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dismiss.tooltip_text = "Dismiss"
	dismiss.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_twitch_dismissed = true
		_twitch_card.hide())
	row.add_child(dismiss)
	return card


func _build_play_window(online: bool) -> Control:
	var window := OfficeWindow.new("Play", Office.GREEN, false, load(_ICONS % "gamepad-2"))
	window.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	window.offset_left = -84 - 660
	window.offset_right = -84
	window.offset_top = 144
	window.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var pad := Office.margin(24, 24)
	window.body.add_child(pad)
	var column := Office.vbox(15)
	pad.add_child(column)

	# Partie perdue en route (SteamService.lost_lobby_id) : _process le montre.
	_rejoin = Office.button("Rejoin match", "Primary", load(_ICONS % "rotate-cw"))
	_rejoin.custom_minimum_size.y = 78
	_rejoin.add_theme_font_size_override("font_size", 24)
	_rejoin.add_theme_constant_override("icon_max_width", 27)
	_rejoin.visible = false
	_rejoin.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Net.join_steam(SteamService.lost_lobby_id))
	column.add_child(_rejoin)

	_matchmaking = Office.button("", "Primary")
	_matchmaking.custom_minimum_size.y = 108
	_matchmaking.disabled = not SteamService.has_lists()
	var inside := Office.hbox(21)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 27
	var color := Office.GREEN_INK if not _matchmaking.disabled else Office.SUBTLE
	var globe := TextureRect.new()
	globe.texture = load(_ICONS % "globe")
	globe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	globe.custom_minimum_size = Vector2(42, 42)
	globe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	globe.modulate = color
	inside.add_child(globe)
	var words := Office.vbox(0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(Office.label("Find a match", 30, 700, color))
	var sub := Office.label("Join a public game, or open one", 20, 500, color)
	sub.modulate.a = 0.8
	words.add_child(sub)
	inside.add_child(words)
	_matchmaking.add_child(inside)
	_matchmaking.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_match_window.open())
	column.add_child(_matchmaking)

	var pair := GridContainer.new()
	pair.columns = 2
	pair.add_theme_constant_override("h_separation", 15)
	_host_steam = _big_button("Host", 78, 24)
	_host_steam.disabled = not online
	_host_steam.pressed.connect(_on_host_steam)
	pair.add_child(_host_steam)
	_join_friend = _big_button("Join a friend", 78, 24)
	_join_friend.disabled = not SteamService.has_lists()
	_join_friend.pressed.connect(_open_friends)
	pair.add_child(_join_friend)
	column.add_child(pair)

	var code_row := Office.hbox(12)
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "Lobby code"
	_code_edit.custom_minimum_size.y = 60
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.editable = online
	_code_edit.text_submitted.connect(func(_text: String) -> void: _on_join_code())
	code_row.add_child(_code_edit)
	var join_code := _big_button("Join", 60, 21)
	join_code.disabled = not online
	join_code.pressed.connect(_on_join_code)
	code_row.add_child(join_code)
	column.add_child(code_row)

	if not online:
		var note := Office.label("Steam isn't running, so online play is off. Start Steam, or play solo below."
				if OS.has_feature("editor") else "Steam isn't running, so online play is off.", 20, 400, Color("6B4500"))
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_stylebox_override("normal", Office.box(Office.AMBER_SOFT, 12, Office.AMBER_LINE, 2, Vector2(18, 12)))
		column.add_child(note)

	_solo = Office.button("Solo with bots", "Ghost")
	_solo.custom_minimum_size.y = 72
	_solo.add_theme_font_size_override("font_size", 22)
	_solo.pressed.connect(_on_solo)
	column.add_child(_solo)

	_status = Office.label("", 20, 600, Office.MUTED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)

	# Reseau local, replie sous un filet (details/summary de la maquette).
	var lan_style := Office.box(Office.WHITE, 0, Office.RULE, 0, Vector2(24, 6))
	lan_style.border_width_top = 2
	lan_style.corner_radius_bottom_left = 16
	lan_style.corner_radius_bottom_right = 16
	var lan := Office.panel(lan_style)
	_lan_box = lan
	window.body.add_child(lan)
	var lan_column := Office.vbox(6)
	lan.add_child(lan_column)
	var toggle := Office.button("▸  " + tr("Local network (LAN)"), "Flat")
	toggle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.toggle_mode = true
	toggle.add_theme_font_size_override("font_size", 20)
	toggle.add_theme_color_override("font_color", Office.MUTED)
	toggle.add_theme_color_override("font_pressed_color", Office.MUTED)
	toggle.add_theme_stylebox_override("pressed", toggle.get_theme_stylebox("normal"))
	lan_column.add_child(toggle)
	var lan_pad := Office.margin(0, 0, 0, 15)
	_lan_row = lan_pad
	_lan_row.visible = false
	var lan_line := Office.hbox(12)
	lan_pad.add_child(lan_line)
	var host_lan := _big_button("Host on LAN", 60, 21)
	host_lan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_lan.pressed.connect(_on_host_local)
	lan_line.add_child(host_lan)
	_address_edit = LineEdit.new()
	_address_edit.placeholder_text = "127.0.0.1"
	_address_edit.custom_minimum_size.y = 60
	_address_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address_edit.text_submitted.connect(func(_text: String) -> void: _on_join_local())
	lan_line.add_child(_address_edit)
	var join_lan := _big_button("Join", 60, 21)
	join_lan.pressed.connect(_on_join_local)
	lan_line.add_child(join_lan)
	lan_column.add_child(lan_pad)
	toggle.toggled.connect(func(open: bool) -> void:
		Sfx.play("ui_click")
		toggle.text = ("▾  " if open else "▸  ") + tr("Local network (LAN)")
		_lan_row.visible = open)
	return window


func _big_button(text: String, height: int, size: int) -> Button:
	var button := Office.button(text)
	button.custom_minimum_size.y = height
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", size)
	button.add_theme_font_override("font", Office.font(700))
	return button


func _build_dock() -> Control:
	var style := Office.floating(Office.PANEL, 21)
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	var dock := Office.panel(style)
	dock.theme = Office.theme()
	dock.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.offset_bottom = -21
	var row := Office.hbox(6)
	dock.add_child(row)
	for entry in [["Settings", Office.SLATE, "settings", _open_settings], ["How to play", Office.BLUE, "circle-help", _tutorial_window.show_rules],
			["Customise", Office.AMBER, "wand-sparkles", _open_hats], ["Credits", Office.PINK, "heart", _open_credits],
			["Quit", Office.RED, "power", get_tree().quit]]:
		var item := Office.button("", "Flat")
		item.custom_minimum_size = Vector2(138, 90)
		var column := Office.vbox(6)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.set_anchors_preset(Control.PRESET_FULL_RECT)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		var icon := Office.app_icon(entry[1], 39, load(_ICONS % entry[2]))
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(icon)
		var label := Office.label(entry[0], 18, 600, Office.RED_TEXT if entry[0] == "Quit" else Office.INK)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
		item.add_child(column)
		item.pressed.connect(entry[3])
		row.add_child(item)
	return dock


func _set_status(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()


## Ctrl+P (cache, aussi en release) : montre ou cache la partie locale, pour
## tester une version Steam sans deuxieme compte. Ctrl+H (cache, hors release) : un des
## petits hacks du menu tout de suite (MenuGlitches.play_next).
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not key.is_command_or_control_pressed():
		return
	if key.keycode == KEY_P:
		_show_local_play(not _lan_box.visible)
		Sfx.play("ui_click")
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_H and OS.is_debug_build():
		(%Glitches as MenuGlitches).play_next()
		get_viewport().set_input_as_handled()


func _show_local_play(shown: bool) -> void:
	_solo.visible = shown and OS.has_feature("editor")  # jamais de solo avec bots dans un export
	_lan_box.visible = shown


## Carte profil : le compte Steam connecte, ou le pseudo local sans Steam ; niveau et XP.
func _refresh_profile() -> void:
	var shown := SteamService.persona_name if SteamService.available else Profile.player_name
	if shown.strip_edges().is_empty():
		shown = tr("Player")
	_bar.app_label.text = tr("Welcome back, %s") % shown
	_name.text = shown
	_avatar_initial.text = shown.strip_edges().left(1).to_upper()
	var color := Profile.color if Profile.color.a > 0.0 else Color("2ED3D3")
	_avatar.add_theme_stylebox_override("panel", Office.box(color, 78))
	var level := Profile.level()
	var base: int = Cosmetics.LEVEL_XP[level - 1]
	var next := Cosmetics.next_level_xp(level)
	if next >= 0:
		_level.text = "%s · %d / %d XP" % [tr("Level %d") % level, Profile.xp - base, next - base]
		_xp.max_value = maxi(next - base, 1)
		_xp.value = Profile.xp - base
	else:
		_level.text = tr("Level %d") % level
		_xp.max_value = 1
		_xp.value = 1
	var locked := Cosmetics.hats_between(level, Cosmetics.LEVEL_XP.size())
	_next_hat.visible = not locked.is_empty()  # niveau max : tout est debloque
	if not locked.is_empty():
		_next_hat.text = tr("Next hat: %s") % tr(Cosmetics.hat_name(locked[0]))


func _on_avatar_loaded(user_id: int, texture: Texture2D) -> void:
	if user_id == SteamService.steam_id:
		_avatar_picture.texture = texture
		_avatar_picture.show()


## La langue vient de changer (fenetre des parametres) : les textes ecrits par code sont refaits.
func _on_language_changed() -> void:
	_set_status("")
	_refresh_profile()
	_bar.app_label.text = tr("Settings")


func _open_settings() -> void:
	Sfx.play("ui_click")
	_settings_window.open()


func _open_hats() -> void:
	Sfx.play("ui_click")
	_customise_window.open()


func _on_host_steam() -> void:
	Sfx.play("ui_click")
	_set_status(tr("Creating lobby..."))
	Net.host_steam()


func _on_join_code() -> void:
	Sfx.play("ui_click")
	var code := SteamService.clean_code(_code_edit.text)
	if code.is_empty():
		_set_status(tr("This code is not valid."))
		return
	_set_status(tr("Connecting..."))
	Net.join_code(code)


func _on_host_local() -> void:
	Sfx.play("ui_click")
	if Net.host_enet() != OK:
		_set_status(tr("Port %d already in use") % Net.DEFAULT_PORT)


func _on_solo() -> void:
	Sfx.play("ui_click")
	if Net.host_enet() != OK:
		_set_status(tr("Port %d already in use") % Net.DEFAULT_PORT)
		return
	BotLauncher.spawn(solo_bot_count)


func _on_join_local() -> void:
	Sfx.play("ui_click")
	var address := _address_edit.text.strip_edges()
	if address.is_empty():
		address = "127.0.0.1"
	_set_status(tr("Connecting to %s...") % address)
	if Net.join_enet(address) != OK:
		_set_status(tr("Invalid address."))


func _open_friends() -> void:
	Sfx.play("ui_click")
	_fill_friends()
	_friends_window.open()


func _fill_friends() -> void:
	_friends_list.fill(SteamService.get_friends_in_game(), "lobby", "No friends in game")


func _on_friends_join() -> void:
	var selected := _friends_list.get_selected_items()
	if selected.is_empty():
		return
	var lobby_id: Variant = _friends_list.get_item_metadata(selected[0])
	if lobby_id is int and int(lobby_id) != 0:
		_friends_window.close()
		_set_status(tr("Connecting..."))
		Net.join_steam(int(lobby_id))


## Credits des assets tiers (sources : les CREDITS.md / LICENSE.txt de assets/ et addons/).
const CREDITS := """[center][img width=420]res://assets/ui/logo.svg[/img][/center]

[b]Music[/b]
"Backed Vibes", "Bass Vibes", "Hard Boiled", "Ultralounge", "Spy Glass", "On the Ground", "George Street Shuffle", "Mining by Moonlight"
Kevin MacLeod (incompetech.com)
Licensed under Creative Commons: By Attribution 4.0 License
https://creativecommons.org/licenses/by/4.0/

[hr]

[b]Sound effects[/b] (CC0 / public domain)
Kenney (kenney.nl) · Juhani Junkala (SubspaceAudio) · Drozerix
Freesound: Bratok999, Eneasz, FunWithSound, I.fekry, Lumineve, RadioCounseling, Sadiquecat, WasabiWielder, deleted_user_6479820, dr_skitz, jimhancock, nebulasnails, nervousneal, plasterbrain, snakebarney, starnezio, xkeril
Wikimedia Commons: Anonimski, United States Air Force Band, ezwa and natalie (pdsounds.org)

[hr]

[b]Emojis[/b]
All emojis designed by OpenMoji (openmoji.org), the open-source emoji and icon project.
Emily Jäger, Mariella Steeb, Antonia Wagner
License: CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/)

[hr]

[b]Images[/b] (Wikimedia Commons, CC0 / public domain)
Daiima, Benoît Prieur, Romainbehar, Tangopaso, Pearson Scott Foresman, Snowmanradio, The Metropolitan Museum of Art, Marko Blažević, Mikhail Vasilyev, Stefan Ivanov, Cristian Grecu, Brian Holdsworth, Francisco de Goya

[hr]

[b]Icons[/b]
Lucide (lucide.dev), ISC License, Copyright (c) 2026 Lucide Icons and Contributors
Tango Desktop Project (tango.freedesktop.org), public domain

[hr]

[b]Fonts[/b] (SIL Open Font License 1.1)
Archivo Black, Copyright 2017 The Archivo Black Project Authors
Inter, Copyright 2020 The Inter Project Authors
Noto Sans JP / KR / SC, Copyright 2014-2021 Adobe, with Reserved Font Name 'Source'
Patrick Hand, Copyright (c) 2010-2012 Patrick Wagesreiter
VT323, Copyright 2011 The VT323 Project Authors

[hr]

[b]Web[/b]
The in-game browser shows live pages from the web; their content belongs to their authors.
Search by DuckDuckGo and Brave Search. Encyclopedias: Wikipedia and Vikidia (CC BY-SA). Images via Bing and Wikipedia.

[hr]

[b]Profanity filter[/b]
Steam text filtering when available. Word lists: "List of Dirty, Naughty, Obscene, and Otherwise Bad Words" (github.com/LDNOOBW), (c) 2012-2020 Shutterstock, Inc.
Licensed under Creative Commons: By Attribution 4.0 License, some entries left out
https://creativecommons.org/licenses/by/4.0/

[hr]

[b]Software[/b]
GodotSteam, MIT License, Copyright (c) 2015-Current GP Garcia, Chris Ridenour, and Contributors
Steamworks SDK (c) Valve Corporation. Steam and the Steam logo are trademarks of Valve Corporation.
Portions of this software are copyright (c) The FreeType Project (www.freetype.org). All rights reserved.
ENet, Copyright (c) 2002-2020 Lee Salzman
Mbed TLS, Copyright The Mbed TLS Contributors, Apache License 2.0

[hr]

[b]Made with Godot Engine[/b] (godotengine.org)
The license below is the Godot Engine's own license (MIT). It covers the engine only, not Larp It.

"""


func _open_credits() -> void:
	Sfx.play("ui_click")
	# Licence du moteur : obligatoire dans chaque copie du jeu (MIT), en gris sous sa section.
	var godot_license := Engine.get_license_text().replace("[", "[lb]")
	_credits_text.text = CREDITS + "[color=#%s]" % Office.GREY.to_html(false) + godot_license + "[/color]"
	_credits_window.open()
