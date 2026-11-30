extends Node
## Session reseau : transport (Steam ou ENet local) et registre des joueurs.
##
## L'hote est toujours le pair 1 et fait autorite. Chaque client s'annonce avec
## `_register`, l'hote tient `players` a jour et le rediffuse a tout le monde.
## Le reste du jeu ne connait que `Net.players` et les identifiants de pairs :
## il ne sait pas si on passe par Steam ou par ENet.

signal players_changed
signal session_started
## La session s'est terminee (depart volontaire, hote parti, connexion refusee).
## `reason` est vide pour un depart volontaire.
signal session_ended(reason: String)

enum Transport { NONE, ENET, STEAM }

const DEFAULT_PORT := 24815
const MAX_PLAYERS := 8
const CONNECT_TIMEOUT := 15.0
## Secondes laissees a Steam pour ajouter un nouvel arrivant a la liste du salon.
const LOBBY_LIST_DELAY := 2.0
## Delai entre un refus et la deconnexion du pair, pour que le message de refus arrive.
const REFUSE_LINGER_MS := 1000
## Comptes Steam bannis par l'hote, gardes d'une partie a l'autre.
const BANS_PATH := "user://bans.cfg"
const KICKED_REASON := "You were kicked by the host"
const BANNED_REASON := "You are banned from this game"

## Couleurs des joueurs, une par joueur dans la session.
const PLAYER_COLORS: Array[Color] = [
	Color("ff4d4d"), Color("4d8dff"), Color("4dd964"), Color("ffcc33"),
	Color("b266ff"), Color("ff8a3d"), Color("33d6d6"), Color("ff6fb5"),
]

var transport := Transport.NONE
## id de pair -> { "id", "name", "color", "hat", "emoji", "steam_id", "bot", "twitch" }
var players: Dictionary = {}
var connecting := false

var _connect_time_left := 0.0
var _match_lang := ""  ## langue choisie pour le matchmaking (find_match)
## (hote) pairs connectes mais pas (ou plus) admis -> instant (ms) ou on les deconnecte.
var _kick_at: Dictionary = {}
var _verifying: Dictionary = {}  ## (hote) pairs dont on verifie le compte Steam (_register)
var _banned_steam: Dictionary = {}  ## (hote) compte Steam banni -> son nom au moment du ban
var _banned_addresses: Dictionary = {}  ## (hote) adresses IP bannies en partie locale (ENet)

## Caracteres invisibles ou qui retournent le texte (U+202E...) : un nom pourrait imiter un autre.
const _NAME_JUNK := "[\\p{Cc}\\x{200B}-\\x{200F}\\x{202A}-\\x{202E}\\x{2060}-\\x{2069}\\x{FEFF}]"
static var _name_junk := RegEx.create_from_string(_NAME_JUNK)


func _ready() -> void:
	# Tout passe par l'hote : un client n'a pas a parler directement aux autres clients.
	(multiplayer as SceneMultiplayer).server_relay = false
	_load_bans()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	SteamService.lobby_created.connect(_on_steam_lobby_created)
	SteamService.lobby_joined.connect(_on_steam_lobby_joined)
	SteamService.lobby_failed.connect(_on_steam_lobby_failed)
	SteamService.lobby_search_done.connect(_on_steam_lobby_search_done)
	SteamService.join_requested.connect(join_steam)


func _process(delta: float) -> void:
	if not _kick_at.is_empty() and multiplayer.is_server():
		var now := Time.get_ticks_msec()
		for id: int in _kick_at.keys():
			if now >= int(_kick_at[id]):
				_kick_at.erase(id)
				if id in multiplayer.get_peers():
					multiplayer.multiplayer_peer.disconnect_peer(id)
	if not connecting:
		return
	_connect_time_left -= delta
	if _connect_time_left <= 0.0:
		_end_session("The host is not responding")


# --- Etat --------------------------------------------------------------------

func is_active() -> bool:
	return transport != Transport.NONE and not connecting


func is_host() -> bool:
	return is_active() and multiplayer.is_server()


func local_id() -> int:
	return multiplayer.get_unique_id() if is_active() else 0


## Vrai si au moins un joueur automatique (bot) est dans la partie.
func has_bots() -> bool:
	for id: int in players:
		if bool(players[id].get("bot", false)):
			return true
	return false


func player_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(players.keys())
	ids.sort()
	return ids


func player_name(id: int) -> String:
	return Game.clean_text(clean_name(str(players.get(id, {}).get("name", "???"))))


func player_color(id: int) -> Color:
	var index := int(players.get(id, {}).get("color", 0))
	return PLAYER_COLORS[index % PLAYER_COLORS.size()]


func player_hat(id: int) -> String:
	return str(players.get(id, {}).get("hat", ""))


func player_emoji(id: int) -> String:
	return Emojis.valid(str(players.get(id, {}).get("emoji", "")))


## Chaine Twitch du joueur (Parametres), "" s'il n'en a pas.
func player_twitch(id: int) -> String:
	return str(players.get(id, {}).get("twitch", ""))


## Envoie a l'hote la chaine Twitch du joueur local, si elle a change (Parametres en partie).
func send_twitch_channel() -> void:
	if is_active() and not connecting and player_twitch(local_id()) != _clean_twitch(Profile.active_twitch_channel()):
		_set_twitch.rpc_id(1, Profile.active_twitch_channel())


## Rang stable du joueur (0..7), utilise pour lui attribuer un poste et un siege.
func player_slot(id: int) -> int:
	return int(players.get(id, {}).get("slot", 0))


# --- Demarrer / rejoindre / quitter ---------------------------------------------

func host_enet(port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	transport = Transport.ENET
	_start_as_host(peer)
	return OK


func join_enet(address: String, port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	transport = Transport.ENET
	_start_connecting(peer)
	return OK


func host_steam() -> void:
	leave()
	transport = Transport.STEAM
	connecting = true
	_connect_time_left = CONNECT_TIMEOUT
	SteamService.create_lobby()


## Matchmaking : rejoint un salon public de la langue `lang` au hasard, ou en cree un s'il
## n'y en a aucun.
func find_match(lang: String) -> void:
	leave()
	transport = Transport.STEAM
	connecting = true
	_connect_time_left = CONNECT_TIMEOUT
	_match_lang = lang
	SteamService.find_public_lobby(lang)


func join_steam(lobby_id: int) -> void:
	leave()
	transport = Transport.STEAM
	connecting = true
	_connect_time_left = CONNECT_TIMEOUT
	SteamService.join_lobby(lobby_id)


func leave() -> void:
	if transport == Transport.NONE:
		return
	_end_session("")


func _start_as_host(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	connecting = false
	players = {1: _sanitize(_local_info(), 1)}
	session_started.emit()
	players_changed.emit()


func _start_connecting(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	connecting = true
	_connect_time_left = CONNECT_TIMEOUT


func _end_session(reason: String) -> void:
	var was_active := transport != Transport.NONE
	if transport == Transport.STEAM:
		SteamService.leave_lobby()
	transport = Transport.NONE
	connecting = false
	players = {}
	_kick_at.clear()
	_verifying.clear()
	_banned_addresses.clear()  # bans locaux : le temps de la session
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if was_active:
		session_ended.emit(reason)


# --- Steam ----------------------------------------------------------------------

func _on_steam_lobby_created(_lobby_id: int) -> void:
	if transport != Transport.STEAM:
		return
	var peer := SteamService.create_host_peer()
	if peer == null:
		_end_session("Steam server unavailable")
		return
	_start_as_host(peer)


func _on_steam_lobby_joined(_lobby_id: int, owner_steam_id: int) -> void:
	if transport != Transport.STEAM:
		return
	var peer := SteamService.create_client_peer(owner_steam_id)
	if peer == null:
		_end_session("Cannot reach the host")
		return
	_start_connecting(peer)


func _on_steam_lobby_search_done(found_lobby_id: int) -> void:
	if transport != Transport.STEAM or not connecting or SteamService.lobby_id != 0:
		return
	if found_lobby_id != 0:
		SteamService.join_lobby(found_lobby_id)
		return
	# Personne n'attend : on ouvre un salon public, filtre de gros mots actif (sans l'enregistrer).
	Game.set_profanity_filter(true, false)
	SteamService.create_lobby(true, _match_lang)


func _on_steam_lobby_failed(reason: String) -> void:
	if transport == Transport.STEAM:
		_end_session(reason)


# --- Signaux du MultiplayerAPI ----------------------------------------------------

func _on_connected_to_server() -> void:
	_register.rpc_id(1, _local_info())


func _on_connection_failed() -> void:
	_end_session("Connection failed")


func _on_server_disconnected() -> void:
	_end_session("The host left the game")


## (hote) un pair qui ne s'annonce pas (_register) a temps est deconnecte.
func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		_kick_at[id] = Time.get_ticks_msec() + int(CONNECT_TIMEOUT * 1000.0)


func _on_peer_disconnected(id: int) -> void:
	_kick_at.erase(id)
	if not multiplayer.is_server() or not players.has(id):
		return
	players.erase(id)
	_sync_players.rpc(players)
	Game.on_player_left(id)


# --- Registre des joueurs -----------------------------------------------------------

func _local_info() -> Dictionary:
	return {
		"name": Profile.player_name,
		"color": Profile.color_index,
		"hat": Profile.hat,
		"level": Profile.level(),
		"emoji": Profile.emoji,
		"steam_id": SteamService.steam_id,
		"bot": Args.has("bot"),
		"twitch": Profile.active_twitch_channel(),
	}


@rpc("any_peer", "call_remote", "reliable")
func _register(info: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id) or _verifying.has(id):
		return
	var refusal := ""
	if not Game.accepts_new_players():
		refusal = "Game already started"
	elif players.size() >= MAX_PLAYERS:
		refusal = "Game is full"
	elif transport == Transport.STEAM:
		# Le compte Steam vient de la connexion, pas de ce que le client annonce : il doit
		# etre dans notre salon (sinon on pourrait entrer sans invitation, ou usurper un avatar).
		_verifying[id] = true
		var steam_id := SteamService.peer_steam_id(multiplayer.multiplayer_peer, id)
		if steam_id > 0 and not SteamService.is_lobby_member(steam_id):
			await get_tree().create_timer(LOBBY_LIST_DELAY).timeout  # la liste du salon peut arriver apres
		_verifying.erase(id)
		if not multiplayer.is_server() or id not in multiplayer.get_peers() or players.has(id):
			return
		if steam_id > 0 and not SteamService.is_lobby_member(steam_id):
			refusal = "Not in the lobby"
		elif not Game.accepts_new_players():
			refusal = "Game already started"  # pendant l'attente
		elif players.size() >= MAX_PLAYERS:
			refusal = "Game is full"
		if steam_id >= 0:
			info["steam_id"] = steam_id
	if refusal.is_empty() and _is_banned(id, int(info.get("steam_id", 0)) if transport == Transport.STEAM else 0):
		refusal = BANNED_REASON
	if not refusal.is_empty():
		_refuse.rpc_id(id, refusal)
		_kick_at[id] = Time.get_ticks_msec() + REFUSE_LINGER_MS  # le temps que le refus arrive
		return
	_kick_at.erase(id)
	players[id] = _sanitize(info, id)
	_sync_players.rpc(players)
	Game.on_player_joined(id)


## (hote) renvoie un joueur. `ban` : il ne peut plus revenir ; par son compte Steam (garde
## d'une partie a l'autre, BANS_PATH), ou par son adresse en partie locale (jusqu'a la fin
## de la session). Les bots ne se bannissent pas : ils partagent l'adresse de l'hote.
func kick(id: int, ban: bool = false) -> void:
	if not is_host() or id == 1 or not players.has(id):
		return
	if ban and not bool(players[id].get("bot", false)):
		var steam_id := int(players[id].get("steam_id", 0))
		if transport == Transport.STEAM and steam_id > 0:
			_banned_steam[steam_id] = str(players[id].get("name", ""))
			_save_bans()
		elif not _peer_address(id).is_empty():
			_banned_addresses[_peer_address(id)] = true
	_refuse.rpc_id(id, BANNED_REASON if ban else KICKED_REASON)
	_kick_at[id] = Time.get_ticks_msec() + REFUSE_LINGER_MS
	players.erase(id)
	_sync_players.rpc(players)
	Game.on_player_left(id)


## Nombre de joueurs bannis par l'hote (fenetre des reglages de partie).
func ban_count() -> int:
	return _banned_steam.size() + _banned_addresses.size()


func clear_bans() -> void:
	_banned_steam.clear()
	_banned_addresses.clear()
	_save_bans()


func _is_banned(id: int, steam_id: int) -> bool:
	if steam_id > 0 and _banned_steam.has(steam_id):
		return true
	var address := _peer_address(id)
	return not address.is_empty() and _banned_addresses.has(address)


## Adresse IP d'un pair ENet (partie locale) ; "" par Steam, qui ne la donne jamais.
func _peer_address(id: int) -> String:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return ""
	var packet_peer := enet.get_peer(id)
	return packet_peer.get_remote_address() if packet_peer != null else ""


func _load_bans() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(BANS_PATH) != OK:
		return
	for key: String in cfg.get_section_keys("steam") if cfg.has_section("steam") else PackedStringArray():
		if key.is_valid_int():
			_banned_steam[int(key)] = str(cfg.get_value("steam", key, ""))


func _save_bans() -> void:
	var cfg := ConfigFile.new()
	for steam_id: int in _banned_steam:
		cfg.set_value("steam", str(steam_id), _banned_steam[steam_id])  # valeur : nom, pour s'y retrouver
	cfg.save(BANS_PATH)


## Le joueur local change de couleur, de chapeau ou d'emoji (dans le lobby).
func request_look(color: int, hat: String, emoji: String) -> void:
	_set_look.rpc_id(1, color, hat, emoji, Profile.level())


@rpc("any_peer", "call_local", "reliable")
func _set_look(color: int, hat: String, emoji: String, level: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = multiplayer.get_unique_id()
	if not players.has(id):
		return
	var info: Dictionary = players[id]
	if color >= 0 and color < PLAYER_COLORS.size() and not _color_taken(color, id):
		info["color"] = color
	info["hat"] = _allowed_hat(hat, level)
	info["emoji"] = Emojis.valid(emoji)
	_sync_players.rpc(players)


func is_ready(id: int) -> bool:
	return bool(players.get(id, {}).get("ready", false))


## Le joueur local se dit pret (ou plus) dans le lobby.
func send_ready(value: bool) -> void:
	_set_ready.rpc_id(1, value)


@rpc("any_peer", "call_local", "reliable")
func _set_ready(value: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = multiplayer.get_unique_id()
	if multiplayer.is_server() and players.has(id) and Game.phase == Game.Phase.LOBBY:
		players[id]["ready"] = value
		_sync_players.rpc(players)


## (hote) retour au lobby : chacun doit se redire pret, sauf les bots.
func reset_ready() -> void:
	for info: Dictionary in players.values():
		info["ready"] = bool(info.get("bot", false))
	_sync_players.rpc(players)


@rpc("authority", "call_local", "reliable")
func _sync_players(new_players: Dictionary) -> void:
	players = new_players
	if connecting:
		connecting = false
		session_started.emit()
	players_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _refuse(reason: String) -> void:
	if reason in [KICKED_REASON, BANNED_REASON] and SteamService.lobby_id != 0:
		SteamService.skipped_lobbies[SteamService.lobby_id] = true  # le matchmaking ne nous y remet pas
	_end_session(reason)


func _sanitize(info: Dictionary, id: int) -> Dictionary:
	var shown := clean_name(str(info.get("name", "")))
	if shown.is_empty():
		shown = "Player %d" % (players.size() + 1)
	var color := int(info.get("color", -1))
	if color < 0 or color >= PLAYER_COLORS.size() or _color_taken(color, id):
		color = _first_free_color()
	return {
		"id": id,
		"name": shown,
		"color": color,
		"hat": _allowed_hat(str(info.get("hat", "")), int(info.get("level", 1))),
		"emoji": Emojis.valid(str(info.get("emoji", ""))),
		"steam_id": int(info.get("steam_id", 0)),
		"bot": bool(info.get("bot", false)),
		"twitch": _clean_twitch(str(info.get("twitch", ""))),
		"ready": bool(info.get("bot", false)),  # les bots sont prets d'office
		"slot": _first_free_slot(),
	}


## Chaine Twitch d'un joueur : un nom de chaine valide (lettres, chiffres, _ ; 25 au plus) ou "".
func _clean_twitch(raw: String) -> String:
	var channel := Twitch.clean_channel(raw)
	var regex := RegEx.create_from_string("^[a-z0-9_]{1,25}$")
	return channel if regex.search(channel) != null else ""


## Le joueur local a change de chaine Twitch (Parametres) pendant une partie.
@rpc("any_peer", "call_local", "reliable")
func _set_twitch(channel: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = multiplayer.get_unique_id()
	if players.has(id) and players[id].get("twitch", "") != _clean_twitch(channel):
		players[id]["twitch"] = _clean_twitch(channel)
		_sync_players.rpc(players)


## Le chapeau demande, ou aucun s'il n'est pas encore debloque au niveau annonce.
## shortcut: le niveau vient du client (cosmetique seulement), a verifier via Steam si besoin.
func _allowed_hat(hat: String, level: int) -> String:
	return hat if Cosmetics.hat_level(hat) <= level else ""


func _color_taken(color: int, except_id: int) -> bool:
	for id: int in players:
		if id != except_id and int(players[id]["color"]) == color:
			return true
	return false


func _first_free_color() -> int:
	for color in PLAYER_COLORS.size():
		if not _color_taken(color, 0):
			return color
	return 0


func _first_free_slot() -> int:
	var used: Array[int] = []
	for id: int in players:
		used.append(int(players[id]["slot"]))
	for slot in MAX_PLAYERS:
		if slot not in used:
			return slot
	return 0


## Nom affichable : sans caracteres de controle ni invisibles, 20 caracteres au plus.
## Aussi applique a l'affichage : dans un salon public, l'hote peut etre un inconnu.
static func clean_name(raw: String) -> String:
	return _name_junk.sub(raw, "", true).strip_edges().left(20)
