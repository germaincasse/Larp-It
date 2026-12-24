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
## La langue du salon a change (reglage de l'hote, ou recue en arrivant).
signal lobby_lang_changed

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
const HOST_LEFT_REASON := "The host left the game"
## Hote parti en pleine partie : secondes pour retrouver la partie chez le nouvel hote. Longues,
## car Steam met du temps a donner le salon a un autre quand l'hote plante.
const MIGRATION_TIME := 60.0
## Secondes laissees a un essai de connexion au nouvel hote, et attente avant le suivant.
const MIGRATION_ATTEMPT := 8.0
const MIGRATION_RETRY := 1.5
## (nouvel hote) id sous lequel on garde les points de l'ancien hote : l'id 1 est maintenant le notre.
const OLD_HOST_ID := -1
const KICKED_REASON := "You were kicked by the host"
const BANNED_REASON := "You are banned from this game"

## Palette des joueurs, une couleur par joueur. Partout (profil, reseau, pastilles du lobby et
## du menu) une couleur se designe par son index ici : le color picker libre a ete retire
## (retour de Germain, trop de choix pour rien), on garde des couleurs franches.
## Trois rangees de 8 teintes rangees par teinte (vives, claires, profondes) : c'est l'ordre
## des pastilles de ColorGrid. Toutes ecartees d'au moins 0.1 dans l'espace Oklab (sinon on
## les confond sur les avatars et les etiquettes) et assez claires pour se lire en texte sur
## les fenetres sombres. Ni blanc ni gris : ils servent aux noms caches (VPN).
## Garder la scene scenes/lobby/color_grid.tscn alignee (une pastille par couleur).
const PLAYER_COLORS: Array[Color] = [
	Color("ff4d4d"), Color("ff8a3d"), Color("ffcc33"), Color("4dd964"),
	Color("33d6d6"), Color("4d8dff"), Color("b266ff"), Color("ff6fb5"),
	Color("ffaaa0"), Color("c8a078"), Color("fff09a"), Color("b8f040"),
	Color("70f0b8"), Color("a8dcff"), Color("a4a0ff"), Color("eaa8ff"),
	Color("c42a3c"), Color("a2622e"), Color("9a9420"), Color("249a4c"),
	Color("128c98"), Color("3a5ee0"), Color("8438e0"), Color("cc3399"),
]
## Les premieres couleurs de la palette (rangee des vives) : l'hote les donne en priorite a
## ceux qui n'ont rien choisi, bots compris. Il y en a autant que de places dans une partie.
const VIVID_COLORS := 8

var transport := Transport.NONE
## id de pair -> { "id", "name", "color_index" (index dans PLAYER_COLORS), "color" (la Color
## correspondante, pour le code qui la lit directement), "hat", "emoji", "steam_id", "bot", "twitch" }
var players: Dictionary = {}
var connecting := false
## Langue du salon (Profile.LANGUAGES) : reglage de l'hote, garde dans son profil, et recu par
## les autres en arrivant. Les sujets et la recherche de la partie sont dans cette langue (Game).
var lobby_lang := ""

var _own_id := 0  ## (invite) notre id dans la partie, pour quand la connexion est deja fermee (local_id)
var _connect_time_left := 0.0
## (hote) pairs connectes mais pas (ou plus) admis -> instant (ms) ou on les deconnecte.
var _kick_at: Dictionary = {}
var _verifying: Dictionary = {}  ## (hote) pairs dont on verifie le compte Steam (_register)
var _banned_steam: Dictionary = {}  ## (hote) compte Steam banni -> son nom au moment du ban
var _banned_addresses: Dictionary = {}  ## (hote) adresses IP bannies en partie locale (ENet)
## (hote) joueurs partis en pleine partie (connexion perdue, pas renvoyes par l'hote) : cle de
## _return_key -> { "id" (ancien id de pair), "color_index", "slot" }. Eux seuls peuvent revenir
## dans la partie en cours (retour de test : un joueur deconnecte ne pouvait plus revenir).
var _departed: Dictionary = {}
## (partie rapide) on retente le salon d'une partie perdue en route : s'il n'existe plus, on
## cherche un salon comme d'habitude (_on_steam_lobby_failed).
var _retrying_lost_lobby := false
## Recherche par code en cours : sans resultat, on s'arrete au lieu d'ouvrir un salon.
var _joining_by_code := false
## Partie a reprendre apres le depart de l'hote (_migrate) : { "game" (Game.match_snapshot),
## "players", "id" (notre ancien id), "lang", "until", "attempt_until", "next_try" (ms),
## "target" (_next_host) }. Vide le reste du temps.
var _migration: Dictionary = {}
var _enet_port := DEFAULT_PORT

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
	if is_migrating():
		_process_migration()
		return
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


## L'hote est parti : on cherche la partie chez le nouvel hote (ou on le devient).
func is_migrating() -> bool:
	return not _migration.is_empty()


## Hote parti : la connexion est deja fermee quand server_disconnected arrive, et ne connait plus
## notre id. Sans _own_id, _can_migrate refusait toujours de continuer la partie.
func local_id() -> int:
	if not is_active():
		return 0
	if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return _own_id
	return multiplayer.get_unique_id()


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


## Pseudo affichable, passe par le filtre de gros mots du joueur local (TextFilter).
func player_name(id: int) -> String:
	var info: Dictionary = players.get(id, {})
	return Game.clean_text(clean_name(str(info.get("name", "???"))), Game.TextFilterScript.Context.NAME,
		int(info.get("steam_id", 0)))


func player_color(id: int) -> Color:
	return PLAYER_COLORS[player_color_index(id)]


## Couleur du joueur pour du texte sur les panneaux (voir Office.readable).
func player_text_color(id: int) -> Color:
	return DarkMode.Kit.readable(player_color(id))


## Index de la couleur du joueur dans PLAYER_COLORS (0 s'il n'est pas dans la partie).
func player_color_index(id: int) -> int:
	var index: Variant = players.get(id, {}).get("color_index", 0)
	return int(index) if index is int and is_palette_index(int(index)) else 0


## Joueur qui porte la couleur `index`, 0 si elle est libre.
func color_owner(index: int) -> int:
	for id: int in players:
		if player_color_index(id) == index:
			return id
	return 0


static func is_palette_index(index: int) -> bool:
	return index >= 0 and index < PLAYER_COLORS.size()


## Couleur de la palette la plus proche de `color` (anciens profils a couleur libre).
static func nearest_color_index(color: Color) -> int:
	var best := 0
	for index in PLAYER_COLORS.size():
		if color_distance(PLAYER_COLORS[index], color) < color_distance(PLAYER_COLORS[best], color):
			best = index
	return best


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
	_enet_port = port
	_start_as_host(peer)
	return OK


func join_enet(address: String, port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	transport = Transport.ENET
	_enet_port = port
	_start_connecting(peer)
	return OK


func host_steam() -> void:
	leave()
	SteamService.lost_lobby_id = 0
	transport = Transport.STEAM
	connecting = true
	_connect_time_left = CONNECT_TIMEOUT
	SteamService.create_lobby()


## Partie rapide : rejoint le salon public le plus proche dans une des langues du filtre de la
## liste des salons (Profile.lobby_filter, vide = toutes), ou en ouvre un s'il n'y en a aucun.
func find_match() -> void:
	leave()
	transport = Transport.STEAM
	connecting = true
	_connect_time_left = CONNECT_TIMEOUT
	# Connexion perdue en pleine partie : on retente d'abord ce salon-la. Il est cache de la
	# liste pendant la partie (SteamService.set_lobby_playing), mais reste ouvert a qui y revient.
	var lost := SteamService.lost_lobby_id
	SteamService.lost_lobby_id = 0
	_retrying_lost_lobby = lost != 0
	if lost != 0:
		SteamService.join_lobby(lost)
	else:
		SteamService.find_public_lobby(Profile.lobby_filter)


func join_steam(lobby_id: int) -> void:
	leave()
	SteamService.lost_lobby_id = 0
	transport = Transport.STEAM
	connecting = true
	_connect_time_left = CONNECT_TIMEOUT
	SteamService.join_lobby(lobby_id)


## Rejoint le salon qui porte ce code (SteamService.clean_code), sans etre ami avec l'hote.
func join_code(code: String) -> void:
	leave()
	SteamService.lost_lobby_id = 0
	transport = Transport.STEAM
	connecting = true
	_joining_by_code = true
	_connect_time_left = CONNECT_TIMEOUT
	SteamService.find_lobby_by_code(code)


func leave() -> void:
	if transport == Transport.NONE:
		return
	_end_session("")


## `lang` et `back` (_restore_returning) : reprise d'une partie dont l'hote est parti.
func _start_as_host(peer: MultiplayerPeer, lang: String = "", back: Dictionary = {}) -> void:
	multiplayer.multiplayer_peer = peer
	connecting = false
	lobby_lang = lang if lang in Profile.LANGUAGES else Profile.host_language()
	SteamService.set_lobby_lang(lobby_lang)
	players = {1: _sanitize(_local_info(), 1)}
	if not back.is_empty():
		_restore_returning(1, back)
	session_started.emit()
	players_changed.emit()


func _start_connecting(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	connecting = true
	_connect_time_left = CONNECT_TIMEOUT


## `keep_lobby` : on reste dans le salon Steam, pour y retrouver le nouvel hote (_migrate).
func _end_session(reason: String, keep_lobby: bool = false) -> void:
	var was_active := transport != Transport.NONE
	if was_active:
		# Trace dans le journal (user://logs) : un joueur sorti de la partie dit pourquoi.
		print("[net] fin de session (phase %s) : %s" % [Game.Phase.keys()[Game.phase], reason if not reason.is_empty() else "depart volontaire"])
	# Invite coupe de l'hote en pleine partie (sa connexion, ou l'hote parti : on ne sait pas
	# lequel) : la partie rapide retentera ce salon (find_match).
	_retrying_lost_lobby = false
	_joining_by_code = false
	var cut := not connecting and local_id() != 1 and Game.phase != Game.Phase.LOBBY
	if transport == Transport.STEAM and (cut or is_migrating()) and reason == HOST_LEFT_REASON:
		SteamService.lost_lobby_id = SteamService.lobby_id
	if not keep_lobby:
		_migration = {}
		if transport == Transport.STEAM:
			SteamService.leave_lobby()
	transport = Transport.NONE
	connecting = false
	players = {}
	lobby_lang = ""
	_kick_at.clear()
	_verifying.clear()
	_departed.clear()
	_banned_addresses.clear()  # bans locaux : le temps de la session
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if was_active:
		session_ended.emit(reason)


# --- L'hote est parti ---------------------------------------------------------------

## Vrai si la partie peut continuer sans l'hote : en pleine manche, avec au moins deux joueurs.
## shortcut: une partie locale (ENet) s'arrete toujours, faute de salon pour designer le nouvel
## hote ; --keep-match (tests) prend le plus petit id, ce qui suffit sur une seule machine.
func _can_migrate() -> bool:
	return is_active() and players.has(local_id()) and players.size() >= 3 \
		and Game.phase not in [Game.Phase.LOBBY, Game.Phase.FINAL] \
		and (transport == Transport.STEAM or Args.has("keep-match"))


## Hote parti, ou notre connexion coupee (on ne sait pas lequel) : la session se ferme, sans
## quitter le salon Steam, puis _process_migration retrouve la partie.
func _migrate() -> void:
	var was := transport
	var now := Time.get_ticks_msec()
	_migration = {"game": Game.match_snapshot(), "players": players.duplicate(true), "id": local_id(),
		"lang": lobby_lang, "until": now + int(MIGRATION_TIME * 1000.0), "attempt_until": 0, "next_try": now, "target": 0}
	print("[net] hote parti (phase %s) : on cherche le nouvel hote" % Game.Phase.keys()[Game.phase])
	_end_session("", true)
	transport = was
	connecting = true


## Compte Steam (ou id en partie locale) de celui qui doit heberger la suite. Steam donne le
## salon a un autre membre des que l'hote le quitte ; s'il est toujours la, c'est encore lui.
func _next_host() -> int:
	if transport == Transport.STEAM:
		return SteamService.lobby_owner()
	return int((_migration["players"] as Dictionary).keys().filter(func(id: int) -> bool: return id != 1).min())


func _process_migration() -> void:
	var now := Time.get_ticks_msec()
	if now >= int(_migration["until"]):
		_end_session(HOST_LEFT_REASON)
		return
	var target := _next_host()
	var trying := int(_migration["attempt_until"]) > 0
	if trying and (now >= int(_migration["attempt_until"]) or target != int(_migration["target"])):
		_retry_migration()
		return
	if trying or now < int(_migration["next_try"]) or target == 0:
		return
	_migration["target"] = target
	var steam := transport == Transport.STEAM
	if target == (SteamService.steam_id if steam else int(_migration["id"])):
		_become_host()
		return
	var peer: MultiplayerPeer = null
	if steam:
		peer = SteamService.create_client_peer(target)
	else:
		var enet := ENetMultiplayerPeer.new()
		if enet.create_client("127.0.0.1", _enet_port) == OK:
			peer = enet
	if peer == null:
		_retry_migration()
		return
	_migration["attempt_until"] = now + int(MIGRATION_ATTEMPT * 1000.0)
	multiplayer.multiplayer_peer = peer


func _retry_migration() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_migration["attempt_until"] = 0
	_migration["next_try"] = Time.get_ticks_msec() + int(MIGRATION_RETRY * 1000.0)


## On est le nouvel hote : tous les autres joueurs de la partie sont attendus (_departed), et
## Game reprend la manche quand ils sont la.
func _become_host() -> void:
	var peer: MultiplayerPeer = null
	if transport == Transport.STEAM:
		peer = SteamService.create_host_peer()
	else:
		var enet := ENetMultiplayerPeer.new()
		if enet.create_server(_enet_port, MAX_PLAYERS - 1) == OK:
			peer = enet
	if peer == null:
		_retry_migration()
		return
	var saved := _migration
	_migration = {}
	var me: Dictionary = {}
	for id: int in saved["players"]:
		var info: Dictionary = saved["players"][id]
		var place := {"id": OLD_HOST_ID if id == 1 else id, "color_index": int(info.get("color_index", 0)), "slot": int(info.get("slot", 0))}
		if id == int(saved["id"]):
			me = place
		else:
			_departed[_return_key(info)] = place
	print("[net] nouvel hote de la partie")
	Game.prepare_resume(saved["game"], int(saved["id"]))
	if transport == Transport.STEAM:
		SteamService.take_over_lobby(Game.is_lobby_public(), str(saved["lang"]))
	_start_as_host(peer, str(saved["lang"]), me)


## (nouvel hote) Il manque encore des joueurs de la partie, sans compter l'ancien hote.
func awaits_players() -> bool:
	return _departed.values().any(func(place: Dictionary) -> bool: return int(place["id"]) != OLD_HOST_ID)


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
	_retrying_lost_lobby = false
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
	if _joining_by_code:
		_end_session("No open lobby with this code")
		return
	# Personne n'attend : on ouvre un salon public dans notre langue d'hote, filtre de gros mots
	# actif (sans l'enregistrer).
	Game.set_profanity_filter(true, false)
	SteamService.create_lobby(true)


func _on_steam_lobby_failed(reason: String) -> void:
	if transport == Transport.STEAM and connecting and _retrying_lost_lobby:
		_retrying_lost_lobby = false  # le salon perdu n'existe plus : partie rapide normale
		SteamService.find_public_lobby(Profile.lobby_filter)
		return
	if transport == Transport.STEAM:
		_end_session(reason)


# --- Signaux du MultiplayerAPI ----------------------------------------------------

func _on_connected_to_server() -> void:
	_register.rpc_id(1, _local_info())


func _on_connection_failed() -> void:
	if is_migrating():
		_retry_migration()
		return
	_end_session("Connection failed")


func _on_server_disconnected() -> void:
	if is_migrating():
		_retry_migration()
	elif _can_migrate():
		_migrate()
	else:
		_end_session(HOST_LEFT_REASON)


## (hote) un pair qui ne s'annonce pas (_register) a temps est deconnecte.
func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		_kick_at[id] = Time.get_ticks_msec() + int(CONNECT_TIMEOUT * 1000.0)


func _on_peer_disconnected(id: int) -> void:
	_kick_at.erase(id)
	if not multiplayer.is_server() or not players.has(id):
		return
	print("[net] joueur deconnecte (phase %s) : %s" % [Game.Phase.keys()[Game.phase], players[id].get("name", id)])
	if not Game.accepts_new_players():
		_departed[_return_key(players[id])] = {"id": id, "color_index": player_color_index(id), "slot": player_slot(id)}
	var spectator := Game.is_spectator(id)
	players.erase(id)
	_sync_players.rpc(players)
	Game.on_player_left(id, spectator)


# --- Registre des joueurs -----------------------------------------------------------

func _local_info() -> Dictionary:
	return {
		"name": Profile.player_name,
		"color_index": Profile.color_index(),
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
	if not Game.accepts_new_players() and not _may_return(info, id):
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
		# Avant les verifications : le retour en partie se reconnait au compte Steam verifie.
		if steam_id >= 0:
			info["steam_id"] = steam_id
		if steam_id > 0 and not SteamService.is_lobby_member(steam_id):
			refusal = "Not in the lobby"
		elif not Game.accepts_new_players() and not _may_return(info, id):
			refusal = "Game already started"  # pendant l'attente
		elif players.size() >= MAX_PLAYERS:
			refusal = "Game is full"
	if refusal.is_empty() and _is_banned(id, int(info.get("steam_id", 0)) if transport == Transport.STEAM else 0):
		refusal = BANNED_REASON
	if not refusal.is_empty():
		_refuse.rpc_id(id, refusal)
		_kick_at[id] = Time.get_ticks_msec() + REFUSE_LINGER_MS  # le temps que le refus arrive
		return
	_kick_at.erase(id)
	var back := {} if Game.accepts_new_players() else _take_return(info, id)
	players[id] = _sanitize(info, id)
	if not back.is_empty():
		_restore_returning(id, back)
	_sync_lobby_lang.rpc_id(id, lobby_lang)  # avant la liste : son lobby s'affiche deja dans la bonne langue
	if not back.is_empty():
		Game.on_player_rejoined(id, int(back["id"]))  # avant la liste : il arrive dans la bonne phase
	_sync_players.rpc(players)
	Game.on_player_joined(id)


## (hote) Ce qui reconnait un joueur qui revient : son compte Steam (verifie par la connexion,
## voir _register), ou son pseudo en partie locale. L'id de pair, lui, change a chaque connexion.
func _return_key(info: Dictionary) -> String:
	var steam_id := int(info.get("steam_id", 0))
	if transport == Transport.STEAM and steam_id > 0:
		return "steam:%d" % steam_id
	return "name:%s" % clean_name(str(info.get("name", "")))


## Cle d'un joueur dans Profile.player_volumes : la meme d'une partie a l'autre.
func voice_key(id: int) -> String:
	return _return_key(players.get(id, {}))


## (hote) Joueur deja present sous la meme identite, sans doute une connexion morte que
## l'hote n'a pas encore declaree perdue (il attend plusieurs secondes) : meme compte Steam, ou
## meme pseudo depuis la meme adresse en partie locale. 0 s'il n'y en a pas.
func _ghost_of(info: Dictionary, id: int) -> int:
	var key := _return_key(info)
	for other: int in players:
		if other == id or other == 1 or _return_key(players[other]) != key:
			continue
		if key.begins_with("steam:") or (not _peer_address(other).is_empty() and _peer_address(other) == _peer_address(id)):
			return other
	return 0


## (hote, partie en cours) L'arrivant peut revenir : parti en route (_departed), ou deja la
## sous une connexion morte (_ghost_of). Les joueurs renvoyes par l'hote (kick) n'y sont jamais.
func _may_return(info: Dictionary, id: int) -> bool:
	return _departed.has(_return_key(info)) or _ghost_of(info, id) != 0


## (hote, partie en cours) Accepte le retour : ferme la connexion morte s'il y en a une (elle
## compte comme un depart), et rend ce qu'on savait du joueur ({} s'il n'est pas attendu).
func _take_return(info: Dictionary, id: int) -> Dictionary:
	var ghost := _ghost_of(info, id)
	if ghost != 0:
		_on_peer_disconnected(ghost)
		if ghost in multiplayer.get_peers():
			# Retiree tout de suite des deux cotes : de la liste des pairs du jeu (SceneMultiplayer),
			# puis du transport (force). Sinon les envois qui suivent (liste des joueurs...) partent
			# encore vers cette connexion a moitie fermee, et le moteur s'en plaint.
			(multiplayer as SceneMultiplayer).disconnect_peer(ghost)
			if multiplayer.multiplayer_peer != null:
				multiplayer.multiplayer_peer.disconnect_peer(ghost, true)
	var key := _return_key(info)
	var back: Dictionary = _departed.get(key, {})
	_departed.erase(key)
	return back


## (hote) Le joueur revenu retrouve sa couleur et sa place si elles sont libres. Parti pendant la
## manche en cours, il la reprend avec son role et son sujet (Game.can_resume) ; sinon il en
## regarde la fin (spectateur, voir Game.is_spectator).
func _restore_returning(id: int, back: Dictionary) -> void:
	var info: Dictionary = players[id]
	var color := int(back.get("color_index", -1))
	if is_palette_index(color) and color_owner(color) in [0, id]:
		_give_color(info, color)
	var slot := int(back.get("slot", -1))
	var slot_taken := players.keys().any(func(other: int) -> bool: return other != id and player_slot(other) == slot)
	if slot >= 0 and slot < MAX_PLAYERS and not slot_taken:
		info["slot"] = slot
	if Game.phase != Game.Phase.FINAL and not Game.can_resume(int(back.get("id", 0))):
		info["spectator"] = true
	print("[net] joueur reconnecte (phase %s) : %s, ancien id %d, score %d" % [Game.Phase.keys()[Game.phase],
		info.get("name", id), int(back.get("id", 0)), Game.score_of(int(back.get("id", 0)))])


## (hote) Elimine d'un vote (Game, mode complice) : spectateur jusqu'a la fin de la manche.
func set_spectator(id: int) -> void:
	if players.has(id):
		players[id]["spectator"] = true
		_sync_players.rpc(players)


## (hote) Debut de manche, FINAL ou retour au lobby : les joueurs revenus en cours de manche
## jouent de nouveau. Avant le changement de phase, pour que leur ecran le sache deja.
func end_spectating() -> void:
	var changed := false
	for info: Dictionary in players.values():
		if info.has("spectator"):
			info.erase("spectator")
			changed = true
	if changed:
		_sync_players.rpc(players)


## (hote) Fin de partie : plus personne a attendre.
func forget_departed() -> void:
	_departed.clear()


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
	var spectator := Game.is_spectator(id)
	players.erase(id)
	_sync_players.rpc(players)
	Game.on_player_left(id, spectator)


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
## `color_index` : index dans PLAYER_COLORS, -1 pour garder sa couleur actuelle.
func request_look(color_index: int, hat: String, emoji: String) -> void:
	_set_look.rpc_id(1, color_index, hat, emoji, Profile.level())


@rpc("any_peer", "call_local", "reliable")
func _set_look(color_index: int, hat: String, emoji: String, level: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = multiplayer.get_unique_id()
	if not players.has(id):
		return
	var info: Dictionary = players[id]
	# Une couleur deja portee par un autre est refusee : il garde la sienne. La liste part
	# quand meme a tous, pour que sa pastille cochee d'avance (LookPanel) revienne en place.
	if is_palette_index(color_index) and color_owner(color_index) in [0, id]:
		_give_color(info, color_index)
	info["hat"] = _allowed_hat(hat, level)
	info["emoji"] = Emojis.valid(emoji)
	_sync_players.rpc(players)


## (hote) change la langue du salon, la garde pour les prochains salons, et la dit a tous.
func set_lobby_lang(code: String) -> void:
	if not is_host() or code not in Profile.LANGUAGES or code == lobby_lang:
		return
	if Game.phase != Game.Phase.LOBBY:
		return  # les sujets de la partie en cours sont deja tires dans l'ancienne langue
	Profile.set_host_lang(code)
	SteamService.set_lobby_lang(code)
	_sync_lobby_lang.rpc(code)


@rpc("authority", "call_local", "reliable")
func _sync_lobby_lang(code: String) -> void:
	if code not in Profile.LANGUAGES:
		return
	lobby_lang = code
	lobby_lang_changed.emit()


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
		_migration = {}  # de retour dans la partie, chez le nouvel hote
		connecting = false
		_own_id = multiplayer.get_unique_id()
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
	var wanted: Variant = info.get("color_index", -1)
	var color_index := _allowed_color_index(int(wanted) if wanted is int else -1, id)
	return {
		"id": id,
		"name": shown,
		"color_index": color_index,
		"color": PLAYER_COLORS[color_index],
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


func _give_color(info: Dictionary, color_index: int) -> void:
	info["color_index"] = color_index
	info["color"] = PLAYER_COLORS[color_index]


## (hote) La couleur demandee par un arrivant si elle existe et que personne ne la porte,
## sinon une couleur libre. `wanted` vient du client : jamais prise telle quelle.
func _allowed_color_index(wanted: int, id: int) -> int:
	if is_palette_index(wanted) and color_owner(wanted) in [0, id]:
		return wanted
	return _free_color_index(id)


## (hote) Couleur pour qui n'en a pas choisi (bots compris) : parmi les vives libres, la plus
## eloignee de celles deja portees, pour que les joueurs restent faciles a distinguer. Si les
## vives sont toutes prises, meme regle sur toute la palette.
func _free_color_index(id: int) -> int:
	for count: int in [VIVID_COLORS, PLAYER_COLORS.size()]:
		var best := -1
		var best_gap := -1.0
		for index in count:
			var holder := color_owner(index)
			if holder != 0 and holder != id:
				continue
			var gap := INF
			for other: int in players:
				if other != id:
					gap = minf(gap, color_distance(PLAYER_COLORS[index], player_color(other)))
			if gap > best_gap:
				best = index
				best_gap = gap
		if best >= 0:
			return best
	return 0  # plus de joueurs que de couleurs : impossible tant que MAX_PLAYERS <= taille


## Ecart percu entre deux couleurs : distance dans l'espace Oklab (0 = identiques).
static func color_distance(a: Color, b: Color) -> float:
	return _oklab(a).distance_to(_oklab(b))


static func _oklab(color: Color) -> Vector3:
	var lin := color.srgb_to_linear()
	var l := pow(maxf(0.4122214708 * lin.r + 0.5363325363 * lin.g + 0.0514459929 * lin.b, 0.0), 1.0 / 3.0)
	var m := pow(maxf(0.2119034982 * lin.r + 0.6806995451 * lin.g + 0.1073969566 * lin.b, 0.0), 1.0 / 3.0)
	var s := pow(maxf(0.0883024619 * lin.r + 0.2817188376 * lin.g + 0.6299787005 * lin.b, 0.0), 1.0 / 3.0)
	return Vector3(
		0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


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
