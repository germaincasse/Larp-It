extends Control
## Salle d'attente, facon application de messagerie.
## Liste des joueurs, langue du salon, invitations Steam, et pour l'hote : langue du salon,
## nombre de manches, reglages de partie (GameSettingsWindow), role de test (avec des bots)
## et lancement. La couleur, le chapeau et la tete se choisissent dans le petit panneau a
## cote de l'avatar (LookPanel).

const FLAG_PATH := "res://assets/icons/flags/%s.svg"

@onready var _count: Label = %CountLabel
@onready var _players: VBoxContainer = %Players
@onready var _lang_option: OptionButton = %LangOption
@onready var _invite: Button = %InviteButton
## Mode de jeu (Game.set_accomplice_mode) : 0 classique, 1 "Larper + Accomplice".
@onready var _mode: OptionButton = %ModeOption
@onready var _rounds: HSlider = %RoundsSpin
@onready var _rounds_value: Label = %RoundsValue
@onready var _start: Button = %StartButton
@onready var _wait: Label = %WaitLabel
@onready var _leave: Button = %LeaveButton
@onready var _invite_window: OsWindow = %InviteWindow
@onready var _friends_list: FriendList = %FriendsList
@onready var _invite_selected: Button = %InviteSelectedButton
@onready var _overlay_button: Button = %OverlayButton
@onready var _role_row: Control = %RoleRow
@onready var _game_settings: Button = %GameSettingsButton
@onready var _game_settings_window: GameSettingsWindow = %GameSettingsWindow
## Meme ordre que Game.TestRole : hasard, larpeur, normal.
@onready var _role_buttons: Array[Button] = [%RoleRandom as Button, %RoleLarper as Button, %RoleNormal as Button]

## Bouton "Pret" des invites, a la place du bouton Lancer : vert avec sa coche une fois enfonce.
@onready var _ready_button: Button = %ReadyButton

var _last_count_second := -1


func _ready() -> void:
	_ready_button.toggled.connect(func(on: bool) -> void:
		Sfx.play("ui_click")
		Net.send_ready(on))
	Net.players_changed.connect(_refresh)
	Net.lobby_lang_changed.connect(_on_lobby_lang_changed)
	Game.config_changed.connect(_refresh)
	_invite.pressed.connect(_open_invites)
	_invite_selected.pressed.connect(_invite_selected_friend)
	_overlay_button.pressed.connect(SteamService.open_invite_overlay)
	_start.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Game.toggle_start_countdown())
	_game_settings.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_game_settings_window.open())
	_leave.pressed.connect(Net.leave)
	_mode.add_item("Classic")
	_mode.add_item("Larper + Accomplice")
	_mode.item_selected.connect(func(index: int) -> void:
		Sfx.play("ui_click")
		Game.set_accomplice_mode(index == 1))
	_rounds.value_changed.connect(func(value: float) -> void:
		_rounds_value.text = str(int(value))
		Game.set_rounds(int(value)))
	for role in _role_buttons.size():
		_role_buttons[role].pressed.connect(_on_role_pressed.bind(role))
	# Chaque langue ecrite dans sa langue, avec son drapeau.
	for code in Profile.LANGUAGES:
		_lang_option.add_icon_item(load(FLAG_PATH % code), str(SettingsWindow.LANGUAGE_NAMES.get(code, code)))
	_lang_option.item_selected.connect(func(index: int) -> void:
		Sfx.play("ui_click")
		Net.set_lobby_lang(Profile.LANGUAGES[index]))
	_refresh()


func _refresh() -> void:
	if not Net.is_active():
		return
	var ids := Net.player_ids()
	_count.text = tr("Players %d / %d") % [ids.size(), Net.MAX_PLAYERS]
	var rows := _players.get_children()
	for i in rows.size():
		var row := rows[i] as PlayerRow
		if i < ids.size():
			var tags: PackedStringArray = []
			if ids[i] == 1:
				tags.append(tr("host"))
			if ids[i] == Net.local_id():
				tags.append(tr("you"))
			row.set_player(ids[i], "(%s)" % ", ".join(tags) if not tags.is_empty() else "")
			row.set_moderation(Net.is_host() and ids[i] != 1)
			# l'hote lance la partie : il n'a pas a se dire pret
			row.set_ready(ids[i] != 1 and Net.is_ready(ids[i]))
		else:
			row.visible = false

	var is_host := Net.is_host()
	# Langue : reglable par l'hote seulement, les autres la voient.
	_lang_option.select(maxi(Profile.LANGUAGES.find(Net.lobby_lang), 0))
	_lang_option.disabled = not is_host
	_mode.select(1 if Game.accomplice_mode_on() else 0)
	_mode.disabled = not is_host
	_rounds.editable = is_host
	_rounds.set_value_no_signal(Game.rounds_total)
	_rounds_value.text = str(Game.rounds_total)
	_start.visible = is_host
	var counting := Game.start_countdown > 0.0
	_start.disabled = not counting and not Game.can_start()
	_start.text = "Cancel" if counting else "Start"
	_ready_button.visible = not is_host
	_ready_button.set_pressed_no_signal(Net.is_ready(Net.local_id()))
	_game_settings.visible = is_host
	_invite.visible = Net.transport == Net.Transport.STEAM
	# Choisir son role n'a de sens que pour tester : seulement pour l'hote, avec des bots.
	_role_row.visible = is_host and Net.has_bots()
	for role in _role_buttons.size():
		_role_buttons[role].set_pressed_no_signal(role == Game.test_role)
	var missing := Game.rules.min_players - ids.size()
	if missing > 0:
		_wait.text = tr("1 more player needed") if missing == 1 else tr("%d more players needed") % missing
	elif counting:
		_wait.text = tr("Starting in %d...") % ceili(Game.start_countdown)
	elif not Game.all_ready():
		_wait.text = tr("Waiting for everyone to be ready")
	elif is_host:
		_wait.text = ""
	else:
		_wait.text = tr("Waiting for the host")
	_wait.visible = _wait.text != ""


## Les themes proposes dependent de la langue : la fenetre des reglages se refait si ouverte.
func _on_lobby_lang_changed() -> void:
	_refresh()
	if _game_settings_window.visible:
		_game_settings_window.open()


func _process(_delta: float) -> void:
	if Game.start_countdown <= 0.0:
		_last_count_second = -1
		return
	var second := ceili(Game.start_countdown)
	if second != _last_count_second:
		_last_count_second = second
		Sfx.play("countdown_tick", -6.0)
		_refresh()


func _on_role_pressed(role: int) -> void:
	Sfx.play("ui_click")
	Game.set_test_role(role as Game.TestRole)


func _open_invites() -> void:
	_friends_list.fill(SteamService.get_online_friends(), "id", "No friends online")
	_invite_window.open()


func _invite_selected_friend() -> void:
	for index in _friends_list.get_selected_items():
		var friend_id: Variant = _friends_list.get_item_metadata(index)
		if friend_id is int and SteamService.invite_friend(int(friend_id)):
			var invited_mark := " " + tr("(invited)")
			_friends_list.set_item_text(index, _friends_list.get_item_text(index).trim_suffix(invited_mark) + invited_mark)
			Sfx.play("notify")
