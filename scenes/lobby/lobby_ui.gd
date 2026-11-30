extends Control
## Salle d'attente, facon application de messagerie.
## Liste des joueurs, choix de la couleur, du chapeau et de l'emoji, invitations Steam,
## et pour l'hote : nombre de manches, reglages de partie (GameSettingsWindow), role de test
## (avec des bots) et lancement.

@onready var _count: Label = %CountLabel
@onready var _players: VBoxContainer = %Players
@onready var _colors: HBoxContainer = %Colors
@onready var _hat_option: OptionButton = %HatOption
@onready var _emoji_option: OptionButton = %EmojiOption
@onready var _invite: Button = %InviteButton
@onready var _rounds: HSlider = %RoundsSpin
@onready var _rounds_value: Label = %RoundsValue
@onready var _start: Button = %StartButton
@onready var _wait: Label = %WaitLabel
@onready var _leave: Button = %LeaveButton
@onready var _invite_window: OsWindow = %InviteWindow
@onready var _friends_list: ItemList = %FriendsList
@onready var _invite_selected: Button = %InviteSelectedButton
@onready var _overlay_button: Button = %OverlayButton
@onready var _role_row: Control = %RoleRow
@onready var _game_settings: Button = %GameSettingsButton
@onready var _game_settings_window: GameSettingsWindow = %GameSettingsWindow
## Meme ordre que Game.TestRole : hasard, larpeur, normal.
@onready var _role_buttons: Array[Button] = [%RoleRandom as Button, %RoleLarper as Button, %RoleNormal as Button]

var _hat_ids: Array[String] = []
## Bouton "Je suis pret" des invites, copie du bouton Lancer (meme allure, meme place).
var _ready_button: Button
var _last_count_second := -1


func _ready() -> void:
	_ready_button = _start.duplicate() as Button
	_ready_button.unique_name_in_owner = false
	_ready_button.icon = null
	_ready_button.toggle_mode = true
	_ready_button.text = "I'm ready"
	_start.add_sibling(_ready_button)
	_ready_button.toggled.connect(func(on: bool) -> void:
		Sfx.play("ui_click")
		Net.send_ready(on))
	Net.players_changed.connect(_refresh)
	Game.config_changed.connect(_refresh)
	Profile.changed.connect(_fill_hats)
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
	_rounds.value_changed.connect(func(value: float) -> void:
		_rounds_value.text = str(int(value))
		Game.set_rounds(int(value)))
	_hat_option.item_selected.connect(_on_hat_selected)
	_emoji_option.item_selected.connect(_on_emoji_selected)
	for emoji_id: String in Emojis.FACES:
		_emoji_option.add_icon_item(Emojis.texture(emoji_id), tr(Emojis.emoji_name(emoji_id)))
		_emoji_option.get_popup().set_item_icon_max_width(_emoji_option.item_count - 1, 36)
	_emoji_option.select(Emojis.FACES.keys().find(Profile.emoji))
	for role in _role_buttons.size():
		_role_buttons[role].pressed.connect(_on_role_pressed.bind(role))
	var buttons := _colors.get_children()
	for i in buttons.size():
		var button := buttons[i] as Button
		(button.get_node("Color") as ColorRect).color = Net.PLAYER_COLORS[i]
		button.pressed.connect(_on_color_pressed.bind(i))
	_fill_hats()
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
			if ids[i] != 1 and Net.is_ready(ids[i]):
				tags.append(tr("ready"))
			row.set_player(ids[i], "(%s)" % ", ".join(tags) if not tags.is_empty() else "")
			row.set_moderation(Net.is_host() and ids[i] != 1)
		else:
			row.visible = false
	# Couleurs deja prises par les autres.
	var buttons := _colors.get_children()
	for i in buttons.size():
		var taken := false
		for id in ids:
			if id != Net.local_id() and int(Net.players[id]["color"]) == i:
				taken = true
		(buttons[i] as Button).disabled = taken
		(buttons[i] as Button).modulate.a = 0.25 if taken else 1.0

	var is_host := Net.is_host()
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


func _process(_delta: float) -> void:
	if Game.start_countdown <= 0.0:
		_last_count_second = -1
		return
	var second := ceili(Game.start_countdown)
	if second != _last_count_second:
		_last_count_second = second
		Sfx.play("countdown_tick", -6.0)
		_refresh()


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
	_hat_option.tooltip_text = tr("Level %d") % Profile.level() + "  ·  %d XP" % Profile.xp


func _on_color_pressed(color_index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_look(color_index, Profile.hat)
	Net.request_look(color_index, Profile.hat, Profile.emoji)


func _on_role_pressed(role: int) -> void:
	Sfx.play("ui_click")
	Game.set_test_role(role as Game.TestRole)


func _on_hat_selected(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_look(Profile.color_index, _hat_ids[index])
	Net.request_look(-1, Profile.hat, Profile.emoji)


func _on_emoji_selected(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_emoji(Emojis.FACES.keys()[index])
	Net.request_look(-1, Profile.hat, Profile.emoji)


func _open_invites() -> void:
	_friends_list.clear()
	for friend in SteamService.get_online_friends():
		var index := _friends_list.add_item(str(friend["name"]))
		_friends_list.set_item_metadata(index, int(friend["id"]))
	if _friends_list.item_count == 0:
		_friends_list.add_item(tr("No friends online"))
		_friends_list.set_item_disabled(0, true)
	_invite_window.open()


func _invite_selected_friend() -> void:
	for index in _friends_list.get_selected_items():
		var friend_id: Variant = _friends_list.get_item_metadata(index)
		if friend_id is int and SteamService.invite_friend(int(friend_id)):
			var invited_mark := " " + tr("(invited)")
			_friends_list.set_item_text(index, _friends_list.get_item_text(index).trim_suffix(invited_mark) + invited_mark)
			Sfx.play("notify")
