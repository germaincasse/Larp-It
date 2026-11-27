extends Control
## Menu principal : le titre a gauche, une carte avec les facons de jouer a droite.
## Heberger par Steam, rejoindre un ami, ou lancer une partie locale pour tester.

## Nombre de bots lances par le bouton "Essayer en solo".
@export_range(1, 7) var solo_bot_count: int = 3

@onready var _name_edit: LineEdit = %NameEdit
@onready var _host_steam: Button = %HostSteamButton
@onready var _join_friend: Button = %JoinFriendButton
@onready var _host_local: Button = %HostLocalButton
@onready var _join_local: Button = %JoinLocalButton
@onready var _solo: Button = %SoloButton
@onready var _solo_larper: Button = %SoloLarperButton
@onready var _address_edit: LineEdit = %AddressEdit
@onready var _quit: Button = %QuitButton
@onready var _language: Button = %LanguageButton
@onready var _status: Label = %StatusLabel
@onready var _friends_window: OsWindow = %FriendsWindow
@onready var _friends_list: ItemList = %FriendsList
@onready var _friends_join: Button = %FriendsJoinButton
@onready var _friends_refresh: Button = %FriendsRefreshButton


func _ready() -> void:
	_name_edit.text = Profile.player_name
	_name_edit.text_changed.connect(func(text: String) -> void: Profile.set_player_name(text))
	_host_steam.pressed.connect(_on_host_steam)
	_join_friend.pressed.connect(_open_friends)
	_host_local.pressed.connect(_on_host_local)
	_join_local.pressed.connect(_on_join_local)
	_solo.pressed.connect(_on_solo)
	_solo_larper.pressed.connect(_on_solo.bind(true))
	Game.solo_larper = false
	_address_edit.text_submitted.connect(func(_text: String) -> void: _on_join_local())
	_quit.pressed.connect(get_tree().quit)
	_language.pressed.connect(_on_language_pressed)
	_language.text = Profile.language.to_upper()
	_language.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_friends_join.pressed.connect(_on_friends_join)
	_friends_refresh.pressed.connect(_fill_friends)
	_host_steam.disabled = not SteamService.available
	_join_friend.disabled = not SteamService.available
	_set_status("")
	# Jeu lance depuis une invitation Steam : on rejoint tout de suite.
	if SteamService.pending_join_lobby != 0:
		var lobby_id := SteamService.pending_join_lobby
		SteamService.pending_join_lobby = 0
		_set_status(tr("Connecting..."))
		Net.join_steam(lobby_id)


func _process(_delta: float) -> void:
	if Net.connecting:
		_status.text = tr("Connecting...")


func _set_status(text: String) -> void:
	if not text.is_empty():
		_status.text = text
	elif SteamService.available:
		_status.text = tr("Steam: %s") % SteamService.persona_name
	else:
		_status.text = tr("Steam unavailable")


## Passe a la langue suivante (anglais, francais).
func _on_language_pressed() -> void:
	Sfx.play("ui_click")
	var index := Profile.LANGUAGES.find(Profile.language)
	Profile.set_language(Profile.LANGUAGES[(index + 1) % Profile.LANGUAGES.size()])
	_language.text = Profile.language.to_upper()
	_set_status("")


func _on_host_steam() -> void:
	Sfx.play("ui_click")
	_set_status(tr("Creating lobby..."))
	Net.host_steam()


func _on_host_local() -> void:
	Sfx.play("ui_click")
	var err := Net.host_enet()
	if err != OK:
		_set_status(tr("Port %d already in use") % Net.DEFAULT_PORT)


func _on_solo(as_larper: bool = false) -> void:
	Sfx.play("ui_click")
	Game.solo_larper = as_larper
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
	_friends_list.clear()
	for friend in SteamService.get_friends_in_game():
		var index := _friends_list.add_item(str(friend["name"]))
		_friends_list.set_item_metadata(index, int(friend["lobby"]))
	if _friends_list.item_count == 0:
		_friends_list.add_item(tr("No friends in game"))
		_friends_list.set_item_disabled(0, true)


func _on_friends_join() -> void:
	var selected := _friends_list.get_selected_items()
	if selected.is_empty():
		return
	var lobby_id: Variant = _friends_list.get_item_metadata(selected[0])
	if lobby_id is int and int(lobby_id) != 0:
		_friends_window.close()
		_set_status(tr("Connecting..."))
		Net.join_steam(int(lobby_id))
