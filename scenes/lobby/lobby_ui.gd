extends Control
## Salle d'attente, maquettes B-Lobby / B-Lobby-8 : barre "Larp Messenger" (en ligne, Leave),
## bandeau du haut (mode, manches, langue : listes pour l'hote ; nombre de prets), fenetre
## "In this meeting" a droite (8 places, etats HOST / READY / NOT READY, exclusion pour
## l'hote ; Pret, ou reglages + Start pour l'hote), "Your look" en bas a gauche (couleur,
## chapeau, tete), notifications en haut a gauche, touches utiles en bas.
## Construit en code (kit Office) ; la scene garde les fenetres Invite et Game settings.

const SEATS := 8
const _ICONS := "res://assets/icons/lucide/%s.svg"
const MODES := ["Classic", "Larper + Accomplice", "Teams"]  ## dans l'ordre de Game.Mode

@onready var _invite_window: OsWindow = %InviteWindow
@onready var _friends_list: FriendList = %FriendsList
@onready var _game_settings_window: GameSettingsWindow = %GameSettingsWindow

var _bar: OfficeBar
var _band: OfficeBand
var _mode: Button
## Case "Slides" : application Pointless (Game.set_slides), cachee en mode complice (ni PC ni exposes).
var _slides: Button
var _rounds: Button
var _lang: Button
var _ready_count: Label
var _menus := {}  ## bouton du bandeau -> PopupMenu
var _toasts: OfficeToasts
var _meeting: OfficeWindow
var _seat_count: Label
var _seats: Array[Dictionary] = []
var _host_row: Control
var _settings_button: Button
var _invite_button: Button
var _start: Button
var _ready_button: Button
var _role_row: Control
var _role_buttons: Array[Button] = []
var _wait: Label
var _swatches: Array[Button] = []
var _hat_option: OptionButton
var _hat_ids: Array[String] = []
var _face_option: OptionButton

var _last_count_second := -1
## Pour les notifications : joueurs et prets vus au dernier rafraichissement.
var _known_ids: Array[int] = []
## Mode, manches et langue affiches au dernier rafraichissement (vide : premier affichage).
var _known_settings: Array[String] = []
var _known_ready := {}


func _ready() -> void:
	_build()
	move_child(_invite_window, -1)
	move_child(_game_settings_window, -1)
	%InviteSelectedButton.pressed.connect(_invite_selected_friend)
	%OverlayButton.pressed.connect(SteamService.open_invite_overlay)
	Net.players_changed.connect(_refresh)
	Net.players_changed.connect(_show_look)
	Net.lobby_lang_changed.connect(_on_lobby_lang_changed)
	Game.config_changed.connect(_refresh)
	Profile.changed.connect(_fill_hats)
	_fill_hats()
	_show_look()
	_refresh()


func _build() -> void:
	_bar = OfficeBar.new("Larp Messenger")
	_bar.add_leave_button(tr("Leave"), func() -> void:
		ConfirmDialog.ask(self, tr("Leave the game?"), tr("Leave"), Net.leave))
	add_child(_bar)

	_band = OfficeBand.new()
	add_child(_band)
	_mode = _band.add_button_cell("Mode")
	_rounds = _band.add_button_cell("Rounds")
	_slides = _band.add_button_cell("Slides")
	_lang = _band.add_button_cell("Language")
	_ready_count = _band.add_dark_cell("Ready")
	var mode_menu := _menu(_mode)
	for mode in MODES:
		mode_menu.add_item(tr(mode))
	mode_menu.index_pressed.connect(func(index: int) -> void:
		Sfx.play("ui_click")
		Game.set_game_mode(index as Game.Mode)
		if _game_settings_window.visible:
			_game_settings_window.open())  # les durees listees suivent le mode
	var rounds_menu := _menu(_rounds)
	for count in range(1, 11):
		rounds_menu.add_item(str(count))
	rounds_menu.index_pressed.connect(func(index: int) -> void:
		Sfx.play("ui_click")
		Game.set_rounds(index + 1))
	var slides_menu := _menu(_slides)
	slides_menu.add_item(tr("On"))
	slides_menu.add_item(tr("Off"))
	slides_menu.index_pressed.connect(func(index: int) -> void:
		Sfx.play("ui_click")
		Game.set_slides(index == 0))
	var lang_menu := _menu(_lang)
	for code in Profile.LANGUAGES:
		lang_menu.add_item(str(SettingsWindow.LANGUAGE_NAMES.get(code, code)))
	lang_menu.index_pressed.connect(func(index: int) -> void:
		Sfx.play("ui_click")
		Net.set_lobby_lang(Profile.LANGUAGES[index]))

	_toasts = OfficeToasts.new()
	add_child(_toasts)
	add_child(_build_look())
	add_child(_build_meeting())


## Liste deroulante d'une case du bandeau, ouverte sous la case.
func _menu(cell: Button) -> PopupMenu:
	var menu := PopupMenu.new()
	menu.theme = Office.theme()
	menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	cell.add_child(menu)
	cell.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		var rect := cell.get_global_rect()
		menu.popup(Rect2i(Vector2i(rect.position + Vector2(0, rect.size.y + 6)), Vector2i(int(rect.size.x), 0))))
	_menus[cell] = menu
	return menu


func _build_meeting() -> Control:
	_meeting = OfficeWindow.new("In this meeting", Office.GREEN)
	_meeting.icon.visible = false
	_meeting.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_meeting.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_meeting.offset_left = -24 - 510
	_meeting.offset_right = -24
	_meeting.offset_top = 78
	_meeting.title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
	_seat_count = Office.label("", 20, 500, Office.MUTED)
	_seat_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_meeting.title_bar.add_child(_seat_count)

	var list_pad := Office.margin(9, 9)
	_meeting.body.add_child(list_pad)
	var list := Office.vbox(3)
	list_pad.add_child(list)
	for i in SEATS:
		list.add_child(_build_seat())

	var foot := _meeting.footer()
	var column := Office.vbox(12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(column)

	# Role de test (hote avec des bots) : hasard, larpeur, normal (meme ordre que Game.TestRole).
	_role_row = Office.hbox(9)
	var role_label := Office.label("Role", 20, 600, Office.MUTED)
	role_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	role_label.tooltip_text = "Your role when playing with bots"
	role_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_role_row.add_child(role_label)
	var group := ButtonGroup.new()
	for role in ["Random", "Larper", "Normal"]:
		var button := Office.button(role, "Nav")
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 20)
		var index := _role_buttons.size()
		button.pressed.connect(func() -> void:
			Sfx.play("ui_click")
			Game.set_test_role(index as Game.TestRole))
		_role_row.add_child(button)
		_role_buttons.append(button)
	column.add_child(_role_row)

	# Hote : reglages de partie (+ invitations Steam) et lancement.
	_host_row = Office.hbox(12)
	_settings_button = _square_button("settings", "Game settings")
	_settings_button.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_game_settings_window.open())
	_host_row.add_child(_settings_button)
	_invite_button = _square_button("user-plus", "Invite")
	_invite_button.pressed.connect(_open_invites)
	_host_row.add_child(_invite_button)
	_start = Office.button("Start game", "Primary", load(_ICONS % "play"))
	_start.custom_minimum_size.y = 72
	_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start.add_theme_font_size_override("font_size", 24)
	_start.add_theme_constant_override("icon_max_width", 24)
	_start.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Game.toggle_start_countdown())
	_host_row.add_child(_start)
	column.add_child(_host_row)

	# Invites : "I'm ready", blanc borde de vert une fois pret.
	_ready_button = Office.button("", "Primary", load(_ICONS % "check"))
	_ready_button.toggle_mode = true
	_ready_button.custom_minimum_size.y = 72
	_ready_button.add_theme_font_size_override("font_size", 24)
	_ready_button.add_theme_constant_override("icon_max_width", 27)
	var ready_on := Office.box(Office.WHITE, 12, Office.GREEN, 2, Vector2(27, 12))
	_ready_button.add_theme_stylebox_override("pressed", ready_on)
	_ready_button.add_theme_stylebox_override("hover_pressed", ready_on)
	_ready_button.toggled.connect(func(on: bool) -> void:
		Sfx.play("ui_click")
		Net.send_ready(on))
	column.add_child(_ready_button)

	_wait = Office.label("", 18, 400, Office.MUTED)
	_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_wait)
	return _meeting


func _square_button(glyph: String, tooltip: String) -> Button:
	var button := Office.button("", "", load(_ICONS % glyph))
	button.tooltip_text = tooltip
	button.custom_minimum_size = Vector2(72, 72)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", 30)
	return button


## Une place : avatar a pastille d'etat, pseudo, etat, boutons d'exclusion (hote) ; ou
## "Empty seat" en pointilles.
func _build_seat() -> Control:
	var holder := Control.new()
	holder.custom_minimum_size.y = 60
	var taken := Office.panel(Office.box(Color.TRANSPARENT, 12, Color.TRANSPARENT, 0, Vector2(12, 0)))
	taken.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(taken)
	var row := Office.hbox(15)
	taken.add_child(row)
	var avatar := Office.dot(Office.GREEN, 39)
	var state := Office.dot(Office.GREEN, 15)
	state.position = Vector2(27, 27)
	avatar.add_child(state)
	row.add_child(avatar)
	var nick := Office.label("", 22, 600)
	nick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	nick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nick.clip_text = true
	row.add_child(nick)
	var speaking := TextureRect.new()
	speaking.texture = load(_ICONS % "volume-2")
	speaking.modulate = Office.GREEN_TEXT
	speaking.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	speaking.custom_minimum_size = Vector2(24, 24)
	speaking.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(speaking)
	var status := Office.caption("", Office.GREEN_TEXT, 17)
	status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	status.custom_minimum_size.x = 96
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(status)
	var kick := _seat_button("log-out", "Kick")
	row.add_child(kick)
	var ban := _seat_button("ban", "Ban")
	row.add_child(ban)

	var empty := Office.label("Empty seat", 20, 400, Office.GREY)
	empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.add_theme_stylebox_override("normal", Office.box(Color.TRANSPARENT, 12, Office.SWITCH_OFF, 2, Vector2(18, 0)))
	holder.add_child(empty)

	var seat := {"holder": holder, "taken": taken, "avatar": avatar, "state": state, "nick": nick,
		"speaking": speaking, "status": status, "kick": kick, "ban": ban, "empty": empty, "id": 0}
	kick.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Net.kick(seat.id))
	# Premier clic : "Ban?" ; deuxieme clic dans les 3 s : banni (garde d'une partie a l'autre).
	ban.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		if ban.text.is_empty():
			ban.text = tr("Ban?")
			var target: int = seat.id
			get_tree().create_timer(3.0).timeout.connect(func() -> void:
				if seat.id == target:
					ban.text = "")
			return
		ban.text = ""
		Net.kick(seat.id, true))
	_seats.append(seat)
	return holder


func _seat_button(glyph: String, tooltip: String) -> Button:
	var button := Office.button("", "", load(_ICONS % glyph))
	button.tooltip_text = tooltip
	button.custom_minimum_size = Vector2(42, 42)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", 21)
	button.add_theme_font_size_override("font_size", 17)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "font_color", "font_hover_color"]:
		button.add_theme_color_override(state, Office.RED_TEXT)
	for state in ["normal", "hover", "pressed"]:
		var style: StyleBoxFlat = Office.theme().get_stylebox(state, &"Button").duplicate()  # pas encore dans l'arbre
		style.border_color = Office.RULE
		style.set_corner_radius_all(9)
		style.content_margin_left = 6
		style.content_margin_right = 6
		button.add_theme_stylebox_override(state, style)
	return button


## Panneau "Your look" : pastilles de la palette (prises : ternies et barrees), chapeau, tete.
## Chaque choix part a l'hote (Net.request_look), qui refuse une couleur deja portee.
func _build_look() -> Control:
	var window := OfficeWindow.new("Your look", Office.GREEN)
	window.icon.visible = false
	window.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	window.grow_vertical = Control.GROW_DIRECTION_BEGIN
	window.offset_left = 24
	window.offset_right = 24 + 450
	window.offset_bottom = -93  # pastilles chat / micro coupe en dessous (ChatOverlay)
	var pad := Office.margin(18, 18)
	window.body.add_child(pad)
	var column := Office.vbox(15)
	pad.add_child(column)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 9)
	column.add_child(grid)
	for i in Net.PLAYER_COLORS.size():
		var swatch := Office.button("")
		swatch.custom_minimum_size = Vector2(42, 42)
		swatch.add_theme_font_size_override("font_size", 18)
		swatch.add_theme_font_override("font", Office.font(700))
		swatch.pressed.connect(_on_color_picked.bind(i))
		grid.add_child(swatch)
		_swatches.append(swatch)

	_hat_option = _look_option(column, "Hat")
	_hat_option.item_selected.connect(func(index: int) -> void:
		Sfx.play("ui_click")
		Profile.set_hat(_hat_ids[index])
		Net.request_look(-1, Profile.hat, Profile.emoji))
	_face_option = _look_option(column, "Face")
	for emoji_id: String in Emojis.FACES:
		_face_option.add_icon_item(Emojis.texture(emoji_id), tr(Emojis.emoji_name(emoji_id)))
		_face_option.get_popup().set_item_icon_max_width(_face_option.item_count - 1, 30)
	_face_option.add_theme_constant_override("icon_max_width", 30)
	# Le theme teinte les icones en encre (pictos au trait) : les visages gardent leurs couleurs.
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		_face_option.add_theme_color_override("icon_%s_color" % state, Color.WHITE)
	_face_option.select(Emojis.FACES.keys().find(Profile.emoji))
	_face_option.item_selected.connect(func(index: int) -> void:
		Sfx.play("ui_click")
		Profile.set_emoji(Emojis.FACES.keys()[index])
		Net.request_look(-1, Profile.hat, Profile.emoji))
	return window


func _look_option(column: VBoxContainer, text: String) -> OptionButton:
	var row := Office.hbox(12)
	var label := Office.label(text, 20, 400, Office.MUTED)
	label.custom_minimum_size.x = 60
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var option := OptionButton.new()
	option.custom_minimum_size.y = 51
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.focus_mode = Control.FOCUS_NONE
	option.clip_text = true
	option.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(option)
	column.add_child(row)
	return option


## Pastille cochee tout de suite (pas d'attente de l'hote) ; la liste des joueurs qui revient
## la remet en place si l'hote a refuse (un autre l'a prise au meme moment).
func _on_color_picked(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_color_index(index)
	_paint_swatches(index)
	Net.request_look(index, Profile.hat, Profile.emoji)


func _show_look() -> void:
	if not Net.is_active() or not Net.players.has(Net.local_id()):
		return
	_paint_swatches(Net.player_color_index(Net.local_id()))


func _paint_swatches(selected: int) -> void:
	var taken: Array[int] = []
	for id: int in Net.players:
		if id != Net.local_id():
			taken.append(Net.player_color_index(id))
	for i in _swatches.size():
		var swatch := _swatches[i]
		var is_taken := i in taken
		var style := Office.box(Net.PLAYER_COLORS[i], 9, Office.INK if i == selected else Color(0, 0, 0, 0.12), 4 if i == selected else 2)
		for state in ["normal", "hover", "pressed", "disabled"]:
			swatch.add_theme_stylebox_override(state, style)
		swatch.disabled = is_taken
		swatch.text = "×" if is_taken else ""
		swatch.add_theme_color_override("font_disabled_color", Color.WHITE)
		swatch.modulate.a = 0.35 if is_taken else 1.0
		swatch.tooltip_text = tr("Color taken") if is_taken else ""


func _fill_hats() -> void:
	_hat_ids = [""]
	_hat_option.clear()
	_hat_option.add_item(tr("No hat"))
	# Tous les chapeaux sont listes ; ceux d'un niveau superieur sont grises.
	for hat_id: String in Cosmetics.HATS:
		_hat_ids.append(hat_id)
		var owned := Profile.owns_hat(hat_id)
		var detail := tr(Cosmetics.RARITY_NAMES[Cosmetics.hat_rarity(hat_id)]) if owned \
				else tr("locked, level %d") % Cosmetics.hat_level(hat_id)
		_hat_option.add_item("%s (%s)" % [tr(Cosmetics.hat_name(hat_id)), detail])
		_hat_option.set_item_disabled(_hat_ids.size() - 1, not owned)
	_hat_option.select(maxi(_hat_ids.find(Profile.hat), 0))


func _refresh() -> void:
	if not Net.is_active():
		return
	var ids := Net.player_ids()
	var is_host := Net.is_host()
	var me := Net.local_id()
	_bar.set_status(tr("%d / %d online") % [ids.size(), Net.MAX_PLAYERS])
	_seat_count.text = "%d/%d" % [ids.size(), Net.MAX_PLAYERS]
	_notify(ids)

	var ready := 0
	for i in _seats.size():
		var seat: Dictionary = _seats[i]
		var used := i < ids.size()
		(seat.taken as Control).visible = used
		(seat.empty as Control).visible = not used
		if not used:
			seat.id = 0
			continue
		var id := ids[i]
		if id != seat.id:
			(seat.ban as Button).text = ""  # la place montre un autre joueur : plus de ban en attente
		seat.id = id
		var host := id == 1
		var player_ready := host or Net.is_ready(id)
		if player_ready:
			ready += 1
		(seat.avatar as Panel).add_theme_stylebox_override("panel", Office.box(Net.player_color(id), 39))
		PlayerPicture.put(seat.avatar, id)
		var state_style := Office.box(Office.GREEN if player_ready else Office.AMBER, 15, Office.PANEL, 3)
		(seat.state as Panel).add_theme_stylebox_override("panel", state_style)
		(seat.nick as Label).text = Net.player_name(id) + (" (%s)" % tr("you") if id == me else "")
		var status: Label = seat.status
		status.text = tr("HOST") if host else tr("Ready") if player_ready else tr("Not ready")
		status.add_theme_color_override("font_color", Office.INK if host else Office.GREEN_TEXT if player_ready else Office.AMBER_TEXT)
		(seat.taken as PanelContainer).add_theme_stylebox_override("panel",
			Office.box(Office.GREEN_SOFT if id == me else Color.TRANSPARENT, 12, Color.TRANSPARENT, 0, Vector2(12, 0)))
		var moderate := is_host and id != 1
		(seat.kick as Button).visible = moderate
		(seat.ban as Button).visible = moderate and not bool(Net.players.get(id, {}).get("bot", false))
	_ready_count.text = "%d/%d" % [ready, ids.size()]

	# Bandeau : reglable par l'hote seulement, les autres le voient.
	OfficeBand.button_value(_mode).text = tr(MODES[Game.game_mode()])
	OfficeBand.button_value(_rounds).text = str(Game.rounds_total)
	OfficeBand.button_value(_slides).text = tr("On") if Game.slides_on() else tr("Off")
	_slides.get_parent().visible = not Game.accomplice_mode_on()
	OfficeBand.button_value(_lang).text = str(SettingsWindow.LANGUAGE_NAMES.get(Net.lobby_lang, Net.lobby_lang))
	for cell: Button in [_mode, _rounds, _slides, _lang]:
		OfficeBand.set_editable(cell, is_host)
	_notify_settings()

	var counting := Game.start_countdown > 0.0
	_host_row.visible = is_host
	_start.disabled = not counting and not Game.can_start()
	_start.text = tr("Cancel") if counting else tr("Start game")
	_invite_button.visible = Net.transport == Net.Transport.STEAM
	_ready_button.visible = not is_host
	var me_ready := Net.is_ready(me)
	_ready_button.set_pressed_no_signal(me_ready)
	_ready_button.text = tr("Ready! (click to undo)") if me_ready else tr("I'm ready")
	# Choisir son role n'a de sens que pour tester : seulement pour l'hote, avec des bots.
	_role_row.visible = is_host and Net.has_bots()
	for role in _role_buttons.size():
		_role_buttons[role].set_pressed_no_signal(role == Game.test_role)

	var missing := Game.rules.min_players - ids.size()
	if missing > 0:
		_wait.text = tr("1 more player needed") if missing == 1 else tr("%d more players needed") % missing
	elif counting:
		_wait.text = tr("Starting in %d...") % ceili(Game.start_countdown)
	elif is_host:
		_wait.text = "" if Game.all_ready() else tr("Waiting for everyone to be ready")
	elif me_ready:
		_wait.text = tr("Waiting for the host to start")
	else:
		_wait.text = tr("The host starts when everyone is ready")
	_wait.visible = _wait.text != ""


## Notifications : qui arrive, qui part, qui se dit pret (pas au premier affichage).
func _notify(ids: Array[int]) -> void:
	var first := _known_ids.is_empty()
	for id in ids:
		if not first and id not in _known_ids and id != Net.local_id():
			_toasts.push(Net.player_name(id), tr("joined the meeting"))
		var player_ready := Net.is_ready(id)
		if not first and player_ready and not _known_ready.get(id, false) and id != Net.local_id():
			_toasts.push(Net.player_name(id), tr("is ready"))
		_known_ready[id] = player_ready
	_known_ids = ids.duplicate()


## Notification quand l'hote change le mode, les manches, les diapositives ou la langue (pas au premier affichage).
func _notify_settings() -> void:
	var host := Net.player_name(1)
	var cells: Array[Button] = [_mode, _rounds, _slides, _lang]
	var formats: Array[String] = [tr("changed the mode to %s"), tr("set the rounds to %s"), tr("set the slides to %s"), tr("changed the language to %s")]
	# Valeurs brutes : changer la langue de l'interface ne doit pas declencher de notification.
	var values: Array[String] = [str(Game.game_mode()), str(Game.rounds_total), str(Game.slides_on()), Net.lobby_lang]
	for i in cells.size():
		if not _known_settings.is_empty() and values[i] != _known_settings[i]:
			_toasts.push(host, formats[i] % OfficeBand.button_value(cells[i]).text)
	_known_settings = values


## Les themes proposes dependent de la langue : la fenetre des reglages se refait si ouverte.
func _on_lobby_lang_changed() -> void:
	_refresh()
	if _game_settings_window.visible:
		_game_settings_window.open()


func _process(_delta: float) -> void:
	for seat in _seats:
		(seat.speaking as Control).visible = seat.id != 0 and Voice.is_speaking(seat.id)
	if Game.start_countdown <= 0.0:
		_last_count_second = -1
		return
	var second := ceili(Game.start_countdown)
	if second != _last_count_second:
		_last_count_second = second
		Sfx.play("countdown_tick", -6.0)
		_refresh()


func _open_invites() -> void:
	Sfx.play("ui_click")
	_friends_list.fill(SteamService.get_online_friends(), "id", "No friends online")
	_invite_window.open()


func _invite_selected_friend() -> void:
	for index in _friends_list.get_selected_items():
		var friend_id: Variant = _friends_list.get_item_metadata(index)
		if friend_id is int and SteamService.invite_friend(int(friend_id)):
			var invited_mark := " " + tr("(invited)")
			_friends_list.set_item_text(index, _friends_list.get_item_text(index).trim_suffix(invited_mark) + invited_mark)
			Sfx.play("notify")
