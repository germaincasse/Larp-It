extends Control
## Menu principal : le titre a gauche, une carte avec les facons de jouer a droite.
## Heberger par Steam, rejoindre un ami, ou lancer une partie locale pour tester.

## Nombre de bots lances par le bouton "Essayer en solo".
@export_range(1, 7) var solo_bot_count: int = 3

@onready var _host_steam: Button = %HostSteamButton
@onready var _join_friend: Button = %JoinFriendButton
@onready var _host_local: Button = %HostLocalButton
@onready var _join_local: Button = %JoinLocalButton
@onready var _solo: Button = %SoloButton
@onready var _address_edit: LineEdit = %AddressEdit
@onready var _quit: Button = %QuitButton
@onready var _language: Button = %LanguageButton
@onready var _status: Label = %StatusLabel
@onready var _friends_window: OsWindow = %FriendsWindow
@onready var _friends_list: ItemList = %FriendsList
@onready var _friends_join: Button = %FriendsJoinButton
@onready var _friends_refresh: Button = %FriendsRefreshButton
@onready var _island_initial: Label = %IslandInitial
@onready var _island_picture: TextureRect = %IslandPicture
@onready var _island_dot: ColorRect = %IslandDot
@onready var _island_name: Label = %IslandName
@onready var _island_status: Label = %IslandStatus
@onready var _help: Button = %HelpButton
@onready var _tutorial_window: OsWindow = %TutorialWindow
@onready var _tutorial_text: RichTextLabel = %TutorialText

const _GREY := Color(0.55, 0.55, 0.62)
## Etat Steam (SteamService.get_persona_state) -> texte et couleur de la pastille.
const _PERSONA_STATES := {
	1: ["Online", Color(0.3, 0.85, 0.45)],
	2: ["Busy", Color(0.95, 0.3, 0.35)],
	3: ["Away", Color(1, 0.72, 0.2)],
	4: ["Away", Color(1, 0.72, 0.2)],
	5: ["Online", Color(0.3, 0.85, 0.45)],
	6: ["Online", Color(0.3, 0.85, 0.45)],
	7: ["Invisible", _GREY],
}


func _ready() -> void:
	SteamService.avatar_loaded.connect(_on_avatar_loaded)
	SteamService.request_avatar(SteamService.steam_id)
	_refresh_island()
	_host_steam.pressed.connect(_on_host_steam)
	_join_friend.pressed.connect(_open_friends)
	_host_local.pressed.connect(_on_host_local)
	_join_local.pressed.connect(_on_join_local)
	_solo.pressed.connect(_on_solo)
	_address_edit.text_submitted.connect(func(_text: String) -> void: _on_join_local())
	_quit.pressed.connect(get_tree().quit)
	_language.pressed.connect(_on_language_pressed)
	_language.text = Profile.language.left(2).to_upper()
	_language.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_friends_join.pressed.connect(_on_friends_join)
	_friends_refresh.pressed.connect(_fill_friends)
	_help.pressed.connect(_open_tutorial)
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
	_status.text = text


## Ilot du bas : le compte Steam connecte, ou le pseudo local sans Steam.
func _refresh_island() -> void:
	var shown := SteamService.persona_name if SteamService.available else Profile.player_name
	if shown.strip_edges().is_empty():
		shown = tr("Player")
	_island_name.text = shown
	_island_initial.text = shown.strip_edges().left(1).to_upper()
	if SteamService.available:
		var state: Array = _PERSONA_STATES.get(SteamService.get_persona_state(), ["Offline", _GREY])
		_island_status.text = "%s · Steam" % tr(state[0])
		_island_dot.color = state[1]
	else:
		_island_status.text = tr("Steam unavailable")
		_island_dot.color = _GREY


func _on_avatar_loaded(user_id: int, texture: Texture2D) -> void:
	if user_id == SteamService.steam_id:
		_island_picture.texture = texture
		_island_picture.show()


## Passe a la langue suivante (ordre de Profile.LANGUAGES).
func _on_language_pressed() -> void:
	Sfx.play("ui_click")
	var index := Profile.LANGUAGES.find(Profile.language)
	Profile.set_language(Profile.LANGUAGES[(index + 1) % Profile.LANGUAGES.size()])
	_language.text = Profile.language.left(2).to_upper()
	_set_status("")
	_refresh_island()


func _on_host_steam() -> void:
	Sfx.play("ui_click")
	_set_status(tr("Creating lobby..."))
	Net.host_steam()


func _on_host_local() -> void:
	Sfx.play("ui_click")
	var err := Net.host_enet()
	if err != OK:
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


## Regles du jeu, avec les durees et le bareme de game_rules.tres.
const TUTORIAL := """[center][img width=520]res://assets/ui/logo.svg[/img][/center]
[img width=44 height=44]res://assets/icons/apps/brief.svg[/img]  [b]The game[/b]
[center][img width=860]res://assets/images/tutorial/intro.jpg[/img][/center]
Everyone gets the same theme and their own subject. Research it, then give a short talk about it on stage. But one player is the [b]larper[/b]: they get no subject, and spend the research time sabotaging everyone else.

[img width=44 height=44]res://assets/icons/apps/browser.svg[/img]  [b]1. Research (%d s)[/b]
[center][img width=860]res://assets/images/tutorial/research.jpg[/img][/center]
Use the browser on your PC to learn about your subject. Wikipedia is blocked, so dig with Glouglou. Write what you find in the notepad: you can reread it on your phone during your talk.

[img width=44 height=44]res://assets/icons/apps/hack.svg[/img]  [b]2. The larper[/b]
[center][img width=860]res://assets/images/tutorial/larper.jpg[/img][/center]
The larper watches everyone's screens and fires hacks at them: pop-ups, captchas, gravity... Hang in there. In the last %d seconds the larper gets their PC back, learns their subject and gets Wikipedia. Then they have to wing it.

[img width=44 height=44 color=#2b2640]res://assets/icons/lucide/presentation.svg[/img]  [b]3. Talks (%d s each)[/b]
[center][img width=860]res://assets/images/tutorial/talk.jpg[/img][/center]
One by one, everyone goes on stage to present their subject. The speaker can draw on the big screen with markers (keys 1 to 4). The audience reacts live.

[img width=44 height=44 color=#2b2640]res://assets/icons/lucide/venetian-mask.svg[/img]  [b]4. Vote[/b]
[center][img width=860]res://assets/images/tutorial/vote.jpg[/img][/center]
Rank the best talks (not your own) and point out who you think the larper was.

[img width=44 height=44 color=#2b2640]res://assets/icons/lucide/trophy.svg[/img]  [b]Points[/b]
[center][img width=860]res://assets/images/tutorial/scores.jpg[/img][/center]
• Your talk ranked 1st / 2nd / 3rd by a voter: %d / %d / %d
• Catching the larper: %d
• Larper: %d for each player fooled, +%d if fewer than half caught them

%d rounds, %d to %d players. Highest score wins."""


func _open_tutorial() -> void:
	Sfx.play("ui_click")
	var r := Game.rules
	_tutorial_text.text = tr(TUTORIAL) % [r.research_time, r.larper_window, r.talk_time,
		r.rank_points[0], r.rank_points[1], r.rank_points[2], r.found_larper_points,
		r.larper_fooled_points, r.larper_survive_bonus, r.rounds, r.min_players, Net.MAX_PLAYERS]
	_tutorial_window.open()
