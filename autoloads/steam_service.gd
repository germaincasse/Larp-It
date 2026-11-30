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
##   matchmaking : find_public_lobby(langue) -> signal lobby_search_done -> Net rejoint ce
##            salon, ou en cree un public dans cette langue s'il n'y en a aucun

signal lobby_created(lobby_id: int)
signal lobby_joined(lobby_id: int, owner_steam_id: int)
signal lobby_failed(reason: String)
## Le joueur a accepte une invitation ou clique "Rejoindre la partie" dans Steam.
signal join_requested(lobby_id: int)
signal lobby_members_changed
## Recherche de salon public finie (find_public_lobby) : `found_lobby_id` vaut 0 si aucun.
signal lobby_search_done(found_lobby_id: int)
## Avatar Steam d'un joueur recu (reponse a request_avatar).
signal avatar_loaded(user_id: int, texture: Texture2D)

## 480 = Spacewar, l'appli de test de Valve. A remplacer par l'App ID du jeu
## quand la page Steam existe (et dans steam_appid.txt pour les builds).
const APP_ID := 480
const GAME_TAG := "larp_it"
const MAX_MEMBERS := 8
## Version du protocole reseau : le matchmaking ne melange pas deux versions du jeu.
## A augmenter quand les RPC changent.
const NET_VERSION := "2"

const _LOBBY_TYPE_FRIENDS_ONLY := 1
const _LOBBY_TYPE_PUBLIC := 2
const _LOBBY_COMPARISON_EQUAL := 0
const _LOBBY_DISTANCE_WORLDWIDE := 3
const _CHAT_ROOM_ENTER_SUCCESS := 1
const _FRIEND_FLAG_IMMEDIATE := 0x04
const _AVATAR_LARGE := 3

var available := false
var steam_id := 0
var persona_name := ""
var lobby_id := 0
## Le salon est public (ouvert au matchmaking), sinon reserve aux amis.
var lobby_public := false
## Langue du salon (donnee "lang" du lobby, filtre du matchmaking) : celle choisie en cherchant
## une partie, sinon celle du jeu de l hote. La partie (sujets, recherche) se joue dans cette langue.
var lobby_lang := ""
## Lobby a rejoindre des que le menu est pret (lancement par invitation).
var pending_join_lobby := 0
## Salons dont on a ete renvoye (exclu ou banni) : le matchmaking ne nous y remet pas.
var skipped_lobbies: Dictionary = {}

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
	_steam.lobby_match_list.connect(_on_lobby_match_list)
	_force_relay()
	_read_launch_arguments()
	print("Steam pret.")


## Connexions par les relais de Valve seulement : pas de connexion directe (ICE), donc les
## autres joueurs, inconnus du matchmaking compris, ne voient jamais notre adresse IP.
## A faire avant de creer le moindre SteamMultiplayerPeer : le reglage vaut pour tout le jeu.
func _force_relay() -> void:
	var ice_enable := _steam_constant("NETWORKING_CONFIG_P2P_TRANSPORT_ICE_ENABLE", 104)
	var ice_disable := _steam_constant("NETWORKING_CONFIG_P2P_TRANSPORT_ICE_DISABLE", 0)
	if not bool(_steam.setGlobalConfigValueInt32(ice_enable, ice_disable)):
		push_warning("Steam : impossible de couper les connexions directes (ICE).")
	_steam.initRelayNetworkAccess()  # prepare les relais tout de suite : premiere connexion plus rapide


static func _steam_constant(constant: String, fallback: int) -> int:
	if ClassDB.class_has_integer_constant(&"Steam", constant):
		return ClassDB.class_get_integer_constant(&"Steam", constant)
	return fallback


## Steam lance le jeu avec `+connect_lobby <id>` quand on accepte une invitation
## alors que le jeu est ferme.
func _read_launch_arguments() -> void:
	var args := OS.get_cmdline_args()
	for i in args.size() - 1:
		if args[i] == "+connect_lobby" and args[i + 1].is_valid_int():
			pending_join_lobby = int(args[i + 1])


# --- Lobby ------------------------------------------------------------------

## `public` : ouvert au matchmaking, sinon reserve aux amis (et aux invites).
## `lang` : langue du salon (Profile.LANGUAGES), celle du jeu par defaut.
func create_lobby(public: bool = false, lang: String = "") -> void:
	if not available:
		lobby_failed.emit("Steam unavailable")
		return
	lobby_public = public
	lobby_lang = lang if lang in Profile.LANGUAGES else Profile.language
	_steam.createLobby(_LOBBY_TYPE_PUBLIC if public else _LOBBY_TYPE_FRIENDS_ONLY, MAX_MEMBERS)


## (hote) ouvre le salon au matchmaking, ou le reserve de nouveau aux amis.
func set_lobby_public(public: bool) -> void:
	lobby_public = public
	if available and lobby_id != 0:
		_steam.setLobbyType(lobby_id, _LOBBY_TYPE_PUBLIC if public else _LOBBY_TYPE_FRIENDS_ONLY)


## Cherche un salon public du jeu, de la meme version, avec une place libre. Les salons en
## partie sont fermes (set_lobby_joinable) et Steam ne les renvoie pas. Seulement les salons
## de la langue `lang`. Reponse : lobby_search_done.
func find_public_lobby(lang: String) -> void:
	if not available:
		lobby_failed.emit("Steam unavailable")
		return
	_steam.addRequestLobbyListStringFilter("game", GAME_TAG, _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListStringFilter("version", NET_VERSION, _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListStringFilter("lang", lang, _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListFilterSlotsAvailable(1)
	_steam.addRequestLobbyListDistanceFilter(_LOBBY_DISTANCE_WORLDWIDE)
	_steam.requestLobbyList()


## Steam trie les salons du plus proche au plus loin : on prend le premier qui ne nous a pas renvoye.
func _on_lobby_match_list(lobbies: Array) -> void:
	for found: Variant in lobbies:
		if not skipped_lobbies.has(int(found)):
			lobby_search_done.emit(int(found))
			return
	lobby_search_done.emit(0)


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
	lobby_public = false
	lobby_lang = ""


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
	_steam.setLobbyData(lobby_id, "version", NET_VERSION)
	_steam.setLobbyData(lobby_id, "lang", lobby_lang)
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


## Compte Steam du pair `peer_id`, d'apres la connexion Steam elle-meme. 0 si inconnu,
## -1 si `peer` n'est pas un SteamMultiplayerPeer (ou si l'extension n'a pas cette fonction).
func peer_steam_id(peer: MultiplayerPeer, peer_id: int) -> int:
	if peer == null or not peer.has_method(&"get_steam_id_for_peer_id"):
		return -1
	return int(peer.call(&"get_steam_id_for_peer_id", peer_id))


## Vrai si le compte `user_id` est dans notre salon Steam.
func is_lobby_member(user_id: int) -> bool:
	if not available or lobby_id == 0 or user_id <= 0:
		return false
	for i in int(_steam.getNumLobbyMembers(lobby_id)):
		if int(_steam.getLobbyMemberByIndex(lobby_id, i)) == user_id:
			return true
	return false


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
