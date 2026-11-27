extends Node
## Enveloppe autour de GodotSteam (addon GDExtension dans res://addons/godotsteam).
##
## Tout passe par `_steam` (un Object non type) : le projet continue de tourner si
## l'extension est absente, si Steam n'est pas lance, ou avec --no-steam (bots, tests).
##
## Deroulement d'une partie Steam :
##   hote   : create_lobby() -> signal lobby_created -> Net cree le SteamMultiplayerPeer
##   invite : invitation acceptee -> signal join_requested -> Net appelle join_lobby()
##            -> signal lobby_joined -> Net cree le peer client vers le proprietaire du lobby

signal lobby_created(lobby_id: int)
signal lobby_joined(lobby_id: int, owner_steam_id: int)
signal lobby_failed(reason: String)
## Le joueur a accepte une invitation ou clique "Rejoindre la partie" dans Steam.
signal join_requested(lobby_id: int)
signal lobby_members_changed
## Avatar Steam d'un joueur recu (reponse a request_avatar).
signal avatar_loaded(user_id: int, texture: Texture2D)

## 480 = Spacewar, l'appli de test de Valve. A remplacer par l'App ID du jeu
## quand la page Steam existe (et dans steam_appid.txt pour les builds).
const APP_ID := 480
const GAME_TAG := "larp_it"
const MAX_MEMBERS := 8

const _LOBBY_TYPE_FRIENDS_ONLY := 1
const _CHAT_ROOM_ENTER_SUCCESS := 1
const _FRIEND_FLAG_IMMEDIATE := 0x04
const _AVATAR_LARGE := 3

var available := false
var steam_id := 0
var persona_name := ""
var lobby_id := 0
## Lobby a rejoindre des que le menu est pret (lancement par invitation).
var pending_join_lobby := 0

var _steam: Object = null


func _ready() -> void:
	if Args.has("no-steam") or DisplayServer.get_name() == "headless":
		return
	if not Engine.has_singleton("Steam"):
		push_warning("GodotSteam introuvable : le jeu tourne sans Steam.")
		return
	_steam = Engine.get_singleton("Steam")
	OS.set_environment("SteamAppId", str(APP_ID))
	OS.set_environment("SteamGameId", str(APP_ID))
	var result: Dictionary = _steam.steamInitEx(APP_ID, true)
	if int(result.get("status", 1)) != 0:
		push_warning("Steam indisponible : %s" % str(result.get("verbal", "?")))
		_steam = null
		return
	available = true
	steam_id = _steam.getSteamID()
	persona_name = _steam.getPersonaName()
	_steam.lobby_created.connect(_on_lobby_created)
	_steam.lobby_joined.connect(_on_lobby_joined)
	_steam.join_requested.connect(_on_join_requested)
	_steam.lobby_chat_update.connect(_on_lobby_chat_update)
	_steam.avatar_loaded.connect(_on_avatar_loaded)
	_read_launch_arguments()
	print("Steam pret.")


## Steam lance le jeu avec `+connect_lobby <id>` quand on accepte une invitation
## alors que le jeu est ferme.
func _read_launch_arguments() -> void:
	var args := OS.get_cmdline_args()
	for i in args.size() - 1:
		if args[i] == "+connect_lobby" and args[i + 1].is_valid_int():
			pending_join_lobby = int(args[i + 1])


# --- Lobby ------------------------------------------------------------------

func create_lobby() -> void:
	if not available:
		lobby_failed.emit("Steam unavailable")
		return
	_steam.createLobby(_LOBBY_TYPE_FRIENDS_ONLY, MAX_MEMBERS)


func join_lobby(target_lobby_id: int) -> void:
	if not available:
		lobby_failed.emit("Steam unavailable")
		return
	_steam.joinLobby(target_lobby_id)


func leave_lobby() -> void:
	if available and lobby_id != 0:
		_steam.leaveLobby(lobby_id)
		_steam.setRichPresence("connect", "")
	lobby_id = 0


## Ferme ou rouvre le lobby aux nouveaux arrivants (ferme pendant une partie).
func set_lobby_joinable(joinable: bool) -> void:
	if available and lobby_id != 0:
		_steam.setLobbyJoinable(lobby_id, joinable)


func _on_lobby_created(connect_result: int, new_lobby_id: int) -> void:
	if connect_result != 1:
		lobby_failed.emit(tr("Steam refused to create the lobby (code %d)") % connect_result)
		return
	lobby_id = new_lobby_id
	_steam.setLobbyJoinable(lobby_id, true)
	_steam.setLobbyData(lobby_id, "game", GAME_TAG)
	_steam.setLobbyData(lobby_id, "name", "%s's game" % persona_name)
	_steam.setRichPresence("connect", "+connect_lobby %d" % lobby_id)
	lobby_created.emit(lobby_id)


func _on_lobby_joined(joined_lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if response != _CHAT_ROOM_ENTER_SUCCESS:
		lobby_failed.emit(tr("Could not join the lobby (code %d)") % response)
		return
	lobby_id = joined_lobby_id
	var owner_id: int = _steam.getLobbyOwner(lobby_id)
	if owner_id == steam_id:
		return  # on vient de creer ce lobby : _on_lobby_created s'en occupe
	_steam.setRichPresence("connect", "+connect_lobby %d" % lobby_id)
	lobby_joined.emit(lobby_id, owner_id)


func _on_join_requested(target_lobby_id: int, _friend_id: int) -> void:
	join_requested.emit(target_lobby_id)


func _on_lobby_chat_update(_lobby_id: int, _changed_id: int, _making_change_id: int, _chat_state: int) -> void:
	lobby_members_changed.emit()


# --- Transport ----------------------------------------------------------------

func create_host_peer() -> MultiplayerPeer:
	var peer: MultiplayerPeer = ClassDB.instantiate(&"SteamMultiplayerPeer")
	var err: int = peer.call(&"create_host", 0)
	return peer if err == OK else null


func create_client_peer(host_steam_id: int) -> MultiplayerPeer:
	var peer: MultiplayerPeer = ClassDB.instantiate(&"SteamMultiplayerPeer")
	var err: int = peer.call(&"create_client", host_steam_id, 0)
	return peer if err == OK else null


# --- Profil ------------------------------------------------------------------

## Etat du joueur dans Steam : 0 hors ligne, 1 en ligne, 2 occupe, 3 absent,
## 4 somnolent, 5 echange, 6 cherche a jouer, 7 invisible.
func get_persona_state() -> int:
	return int(_steam.getPersonaState()) if available else 0


## Demande l'avatar (184 px) ; il arrive par le signal avatar_loaded.
func request_avatar(user_id: int) -> void:
	if available:
		_steam.getPlayerAvatar(_AVATAR_LARGE, user_id)


func _on_avatar_loaded(user_id: int, size: int, data: PackedByteArray) -> void:
	if size <= 0 or data.size() != size * size * 4:
		return
	var image := Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)
	avatar_loaded.emit(user_id, ImageTexture.create_from_image(image))


# --- Amis et invitations --------------------------------------------------------

## Ouvre la fenetre d'invitation de l'overlay Steam (ne marche pas toujours depuis l'editeur).
func open_invite_overlay() -> void:
	if available and lobby_id != 0:
		_steam.activateGameOverlayInviteDialog(lobby_id)


func invite_friend(friend_steam_id: int) -> bool:
	if not available or lobby_id == 0:
		return false
	return _steam.inviteUserToLobby(lobby_id, friend_steam_id)


## Amis qui sont en ce moment dans un salon du jeu : [{ "id", "name", "lobby" }].
func get_friends_in_game() -> Array[Dictionary]:
	var friends: Array[Dictionary] = []
	if not available:
		return friends
	var count: int = _steam.getFriendCount(_FRIEND_FLAG_IMMEDIATE)
	for i in count:
		var friend_id: int = _steam.getFriendByIndex(i, _FRIEND_FLAG_IMMEDIATE)
		var played: Dictionary = _steam.getFriendGamePlayed(friend_id)
		if int(played.get("id", 0)) != APP_ID or int(played.get("lobby", 0)) == 0:
			continue
		friends.append({
			"id": friend_id,
			"name": str(_steam.getFriendPersonaName(friend_id)),
			"lobby": int(played["lobby"]),
		})
	return friends


## Amis actuellement en ligne : [{ "id": int, "name": String }], tries par nom.
func get_online_friends() -> Array[Dictionary]:
	var friends: Array[Dictionary] = []
	if not available:
		return friends
	var count: int = _steam.getFriendCount(_FRIEND_FLAG_IMMEDIATE)
	for i in count:
		var friend_id: int = _steam.getFriendByIndex(i, _FRIEND_FLAG_IMMEDIATE)
		if int(_steam.getFriendPersonaState(friend_id)) == 0:
			continue  # hors ligne
		friends.append({"id": friend_id, "name": str(_steam.getFriendPersonaName(friend_id))})
	friends.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	return friends
