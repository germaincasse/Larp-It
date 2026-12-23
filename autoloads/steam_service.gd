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
##   liste  : request_lobby_list(langues) -> signal lobby_list_received (fenetre LobbyBrowser)
##   partie rapide : find_public_lobby(langues) -> signal lobby_search_done -> Net rejoint ce
##            salon, ou en cree un public dans la langue d'hote du profil s'il n'y en a aucun
##   code   : find_lobby_by_code(code) -> signal lobby_search_done -> Net rejoint ce salon
##
## --fake-steam (version de dev seulement) : amis, avatars et salons inventes (FakeSteam),
## pour voir les listes sans Steam (captures, tests).

signal lobby_created(lobby_id: int)
signal lobby_joined(lobby_id: int, owner_steam_id: int)
signal lobby_failed(reason: String)
## Le joueur a accepte une invitation ou clique "Rejoindre la partie" dans Steam.
signal join_requested(lobby_id: int)
signal lobby_members_changed
## Recherche de salon finie (find_public_lobby, find_lobby_by_code) : `found_lobby_id` vaut 0 si aucun.
signal lobby_search_done(found_lobby_id: int)
## Avatar Steam d'un joueur recu (reponse a request_avatar).
signal avatar_loaded(user_id: int, texture: Texture2D)
## Liste des salons publics recue (request_lobby_list) : voir _lobby_entry pour les champs.
signal lobby_list_received(lobbies: Array[Dictionary])

## App ID de Larp It sur Steam. Le compte doit posseder le jeu ; 480 (Spacewar, l'appli de test
## de Valve) permet de tester sans, mais ces versions ne se voient pas entre elles.
const APP_ID := 5779910
const GAME_TAG := "larp_it"
const MAX_MEMBERS := 8
## Version du protocole reseau : le matchmaking ne melange pas deux versions du jeu.
## A augmenter quand les RPC changent.
const NET_VERSION := "10"
## Liste des succes (scripts/achievements.gd). Charge par son chemin : un autoload ne doit
## pas dependre du cache des class_name.
const AchievementsScript := preload("res://scripts/achievements.gd")
## Nombre maximal de salons demandes a Steam pour la liste.
const LOBBY_LIST_MAX := 50
## Secondes avant de reessayer de publier notre position reseau (ping), pas encore mesuree.
const PING_LOCATION_RETRY := 5.0

## Code de salon : sans I, L, O, 0 ni 1, qui se confondent a l'oral et a l'ecran.
const CODE_CHARS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
const CODE_LENGTH := 6

const _LOBBY_TYPE_PUBLIC := 2
const _LOBBY_COMPARISON_EQUAL := 0
const _LOBBY_DISTANCE_WORLDWIDE := 3
const _CHAT_ROOM_ENTER_SUCCESS := 1
const _FRIEND_FLAG_IMMEDIATE := 0x04
const _AVATAR_LARGE := 3
const _VOICE_OK := 0
## Son decompresse lu au plus en une fois (secondes) : au-dela du plus long gel d'image.
const _VOICE_MAX_SECONDS := 2.0
const _FAKE := preload("res://scripts/dev/fake_steam.gd")
const _TEXT_FILTER := preload("res://scripts/text_filter.gd")

var available := false
## Le filtre de texte de Steam est pret (filter_text) : TextFilter s'en sert a la place des
## listes du jeu.
var text_filter_ready := false
var steam_id := 0
var persona_name := ""
var lobby_id := 0
## Le salon est public (ouvert au matchmaking), sinon reserve aux amis et a ceux qui ont le code.
var lobby_public := false
## Langue du salon (donnee "lang" du lobby, filtre de la liste) : reglage de l'hote (Net.lobby_lang).
var lobby_lang := ""
## Lobby a rejoindre des que le menu est pret (lancement par invitation).
var pending_join_lobby := 0
## Salons dont on a ete renvoye (exclu ou banni) : le matchmaking ne nous y remet pas.
var skipped_lobbies: Dictionary = {}
## Salon d'une partie dont la connexion a ete coupee en route (Net._end_session) : la partie
## rapide y retourne d'abord (Net.find_match). 0 si aucun.
var lost_lobby_id := 0

var _steam: Object = null
## Clavier a l'ecran de Steam ouvert (show_keyboard).
var keyboard_open := false
## Succes deja debloques dans Steam (nom d'API -> vrai) : on ne les redemande pas.
var _achieved: Dictionary = {}
## Recherche en cours : partie rapide (lobby_search_done) ou liste (lobby_list_received).
var _quick_search := false
## Code cherche par la recherche en cours ("" = pas une recherche par code).
var _search_code := ""
## Langues voulues par la recherche en cours (vide = toutes).
var _search_langs: PackedStringArray = []
## Avatars deja recus : compte Steam -> Texture2D (les listes d'amis se rouvrent souvent).
var _avatars: Dictionary = {}
var _voice_recording := false
## Donnees inventees (--fake-steam, version de dev) a la place de Steam.
var _fake := false


func _ready() -> void:
	_fake = OS.is_debug_build() and Args.has("fake-steam")
	_watch_level.call_deferred()  # Profile est un autoload charge apres celui-ci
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
	_steam.user_stats_received.connect(_on_user_stats_received)
	_steam.floating_gamepad_text_input_dismissed.connect(func() -> void: keyboard_open = false)
	_force_relay()
	_read_launch_arguments()
	_init_text_filter()
	print("Steam pret.")


## Clavier a l'ecran de Steam (Steam Deck, Big Picture), pose a cote de `area` (pixels de la fenetre).
## Ailleurs, Steam repond non et rien ne s'ouvre.
func show_keyboard(area: Rect2, multiline: bool) -> void:
	if available:
		keyboard_open = _steam.showFloatingGamepadTextInput(int(multiline), int(area.position.x), int(area.position.y),
			int(area.size.x), int(area.size.y))


# --- Filtre de texte ----------------------------------------------------------

## ISteamUtils::InitFilterText : a faire une fois avant FilterText. Sans lui (ancienne
## extension, Steam qui refuse), TextFilter retombe sur les listes du jeu.
func _init_text_filter() -> void:
	if not _steam.has_method(&"initFilterText") or not _steam.has_method(&"filterText"):
		push_warning("Steam : pas de filtre de texte dans cette version de GodotSteam.")
		return
	text_filter_ready = bool(_steam.initFilterText())  # GodotSteam 4.24 : sans argument
	if not text_filter_ready:
		push_warning("Steam : le filtre de texte n'a pas pu demarrer, listes du jeu a la place.")


## Texte filtre par Steam selon les reglages de l'utilisateur (ISteamUtils::FilterText).
## `context` : TextFilter.Context (memes valeurs que ETextFilteringContext). `source_steam_id` :
## compte de l'auteur, 0 si inconnu. Les lettres masquees deviennent des coeurs (U+2665).
func filter_text(text: String, context: int, source_steam_id: int) -> String:
	if not text_filter_ready or text.is_empty():
		return text
	return str(_steam.filterText(context, source_steam_id, text))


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


# --- Micro --------------------------------------------------------------------

## Enregistrement du micro par Steam : secours de Voice pour les micros que Godot ne lit pas.
## Steam choisit l'appareil (ses Parametres > Voix) et ne rend du son que quand on parle.
func set_voice_recording(on: bool) -> void:
	if not available or on == _voice_recording:
		return
	_voice_recording = on
	if on:
		_steam.startVoiceRecording()
	else:
		_steam.stopVoiceRecording()


## Son enregistre depuis le dernier appel, a `rate` Hz ; vide si on se tait.
func read_voice(rate: int) -> PackedVector2Array:
	if not available:
		return PackedVector2Array()
	var waiting: Dictionary = _steam.getAvailableVoice()
	if int(waiting.get("result", -1)) != _VOICE_OK or int(waiting.get("size", 0)) <= 0:
		return PackedVector2Array()
	var packed: Dictionary = _steam.getVoice(int(waiting["size"]))
	if int(packed.get("result", -1)) != _VOICE_OK:
		return PackedVector2Array()
	var sound: Dictionary = _steam.decompressVoice(packed["buffer"], rate, int(rate * 2 * _VOICE_MAX_SECONDS))
	if int(sound.get("result", -1)) != _VOICE_OK:
		return PackedVector2Array()
	return pcm16_to_frames(sound["uncompressed"], int(sound["size"]))


## PCM 16 bits mono -> images stereo (entree de VoiceDsp). `size` : octets utiles, le tampon
## rendu par GodotSteam garde sa taille d'origine et finit par du vide.
static func pcm16_to_frames(data: PackedByteArray, size: int) -> PackedVector2Array:
	var frames := PackedVector2Array()
	frames.resize(mini(size, data.size()) / 2)
	for i in frames.size():
		var s := data.decode_s16(i * 2) / 32768.0
		frames[i] = Vector2(s, s)
	return frames


# --- Lobby ------------------------------------------------------------------

## `public` : ouvert au matchmaking, sinon reserve aux amis, aux invites et a ceux qui ont le code.
## Pour Steam, le salon est toujours public : la recherche par code ne trouve pas les autres
## types. C'est la donnee "open" qui le montre, ou non, au matchmaking (_request_lobbies).
## `lang` : langue du salon (Profile.LANGUAGES), celle d'hote du profil par defaut.
func create_lobby(public: bool = false, lang: String = "") -> void:
	if not available:
		lobby_failed.emit("Steam unavailable")
		return
	lobby_public = public
	lobby_lang = lang if lang in Profile.LANGUAGES else Profile.host_language()
	_steam.createLobby(_LOBBY_TYPE_PUBLIC, MAX_MEMBERS)


## (hote) ouvre le salon au matchmaking, ou l'en retire.
func set_lobby_public(public: bool) -> void:
	lobby_public = public
	if available and lobby_id != 0:
		_steam.setLobbyData(lobby_id, "open", "1" if public else "0")


## (hote) change la langue du salon, celle que montre la liste des salons.
func set_lobby_lang(code: String) -> void:
	if code not in Profile.LANGUAGES:
		return
	lobby_lang = code
	if available and lobby_id != 0:
		_steam.setLobbyData(lobby_id, "lang", code)


static func make_code() -> String:
	var code := ""
	for i in CODE_LENGTH:
		code += CODE_CHARS[randi() % CODE_CHARS.length()]
	return code


## Code tape par un joueur : minuscules, espaces et tirets acceptes. "" s'il ne peut pas exister.
static func clean_code(text: String) -> String:
	var code := text.to_upper().replace(" ", "").replace("-", "").strip_edges()
	if code.length() != CODE_LENGTH:
		return ""
	for letter in code:
		if letter not in CODE_CHARS:
			return ""
	return code


## Code de notre salon, a donner a qui veut le rejoindre ("" hors d'un salon Steam).
func lobby_code() -> String:
	if _fake:
		return "K7M2QX"
	return str(_steam.getLobbyData(lobby_id, "code")) if available and lobby_id != 0 else ""


## Cherche le salon qui porte ce code, public ou non, meme en pleine partie (un joueur coupe
## peut y revenir). Reponse : lobby_search_done.
func find_lobby_by_code(code: String) -> void:
	if not available:
		lobby_failed.emit("Steam unavailable")
		return
	_quick_search = false
	_search_code = code
	_steam.addRequestLobbyListStringFilter("game", GAME_TAG, _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListStringFilter("version", NET_VERSION, _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListStringFilter("code", code, _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListDistanceFilter(_LOBBY_DISTANCE_WORLDWIDE)
	_steam.requestLobbyList()


## Vrai si les listes (amis, salons) peuvent se remplir : Steam, ou les donnees de dev.
func has_lists() -> bool:
	return available or _fake


## Partie rapide : cherche un salon public du jeu dans une des langues `langs` (vide = toutes).
## Reponse : lobby_search_done.
func find_public_lobby(langs: PackedStringArray) -> void:
	if not available:
		lobby_failed.emit("Steam unavailable")
		return
	_quick_search = true
	_request_lobbies(langs)


## Liste des salons publics du jeu dans une des langues `langs` (vide = toutes).
## Reponse : lobby_list_received.
func request_lobby_list(langs: PackedStringArray) -> void:
	_search_langs = langs
	if _fake:
		lobby_list_received.emit.call_deferred(_filter_langs(_FAKE.lobbies()))
		return
	if not available:
		var none: Array[Dictionary] = []
		lobby_list_received.emit.call_deferred(none)
		return
	_quick_search = false
	_request_lobbies(langs)


## Salons publics du jeu, de la meme version, avec une place libre, pas en pleine partie (donnee
## "playing", voir set_lobby_playing). Steam ne sait filtrer qu'une valeur par cle : avec
## plusieurs langues, le tri se fait a la reception (_filter_langs).
func _request_lobbies(langs: PackedStringArray) -> void:
	_search_langs = langs
	_search_code = ""
	_steam.addRequestLobbyListStringFilter("game", GAME_TAG, _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListStringFilter("version", NET_VERSION, _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListStringFilter("open", "1", _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListStringFilter("playing", "0", _LOBBY_COMPARISON_EQUAL)
	if langs.size() == 1:
		_steam.addRequestLobbyListStringFilter("lang", langs[0], _LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListFilterSlotsAvailable(1)
	_steam.addRequestLobbyListDistanceFilter(_LOBBY_DISTANCE_WORLDWIDE)
	_steam.addRequestLobbyListResultCountFilter(LOBBY_LIST_MAX)
	_steam.requestLobbyList()


## Steam trie les salons du plus proche au plus loin. Partie rapide : le premier de la bonne
## langue qui ne nous a pas renvoye. Liste : tous ceux de la bonne langue.
func _on_lobby_match_list(lobbies: Array) -> void:
	if not _search_code.is_empty():
		var code := _search_code
		_search_code = ""
		for found: Variant in lobbies:
			if str(_steam.getLobbyData(int(found), "code")) == code:
				lobby_search_done.emit(int(found))
				return
		lobby_search_done.emit(0)
		return
	var entries: Array[Dictionary] = []
	for found: Variant in lobbies:
		entries.append(_lobby_entry(int(found)))
	entries = _filter_langs(entries)
	if not _quick_search:
		lobby_list_received.emit(entries)
		return
	_quick_search = false
	for entry in entries:
		if not skipped_lobbies.has(int(entry["id"])):
			lobby_search_done.emit(int(entry["id"]))
			return
	lobby_search_done.emit(0)


func _filter_langs(entries: Array[Dictionary]) -> Array[Dictionary]:
	if _search_langs.is_empty():
		return entries
	var kept: Array[Dictionary] = []
	for entry in entries:
		if str(entry["lang"]) in _search_langs:
			kept.append(entry)
	return kept


## Un salon de la liste : { "id", "host" (nom de l'hote), "owner" (son compte Steam),
## "players", "max", "lang", "region" (code pays de l'hote, "" si inconnu), "ping" (ms
## estimees, -1 si inconnu) }.
## Le nom vient d'un inconnu : il est nettoye a l'affichage (Net.clean_name, Game.clean_text).
func _lobby_entry(id: int) -> Dictionary:
	var host := str(_steam.getLobbyData(id, "host"))
	if host.is_empty():
		host = str(_steam.getLobbyData(id, "name"))
	return {
		"id": id,
		"host": host,
		"owner": int(_steam.getLobbyOwner(id)),
		"players": int(_steam.getNumLobbyMembers(id)),
		"max": maxi(int(_steam.getLobbyMemberLimit(id)), 1),
		"lang": str(_steam.getLobbyData(id, "lang")),
		"region": str(_steam.getLobbyData(id, "region")).left(2).to_upper(),
		"ping": _ping_to(str(_steam.getLobbyData(id, "ping_loc"))),
	}


## Ping estime (ms) jusqu'a la position reseau publiee par l'hote, par les relais de Valve.
func _ping_to(location_text: String) -> int:
	if location_text.is_empty() or not _steam.has_method(&"parsePingLocationString"):
		return -1
	var location := _bytes_in(_steam.parsePingLocationString(location_text))
	if location.is_empty():
		return -1
	return int(_steam.estimatePingTimeFromLocalHost(location))


## Notre position reseau, en texte pour la donnee "ping_loc" du salon ("" pas encore mesuree).
func _local_ping_location() -> String:
	if not _steam.has_method(&"getLocalPingLocation"):
		return ""
	var location := _bytes_in(_steam.getLocalPingLocation())
	return str(_steam.convertPingLocationToString(location)) if not location.is_empty() else ""


## GodotSteam rend les positions reseau dans un Dictionary dont le nom de cle varie selon
## les versions : on prend le premier tableau d'octets non vide.
static func _bytes_in(result: Variant) -> PackedByteArray:
	if result is PackedByteArray:
		return result
	if result is Dictionary:
		for value: Variant in (result as Dictionary).values():
			if value is PackedByteArray and not (value as PackedByteArray).is_empty():
				return value
	return PackedByteArray()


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


## Ferme ou rouvre le lobby aux nouveaux arrivants.
func set_lobby_joinable(joinable: bool) -> void:
	if available and lobby_id != 0:
		_steam.setLobbyJoinable(lobby_id, joinable)


## (hote) Partie en cours ou non. Le salon reste ouvert pendant la partie (un joueur coupe
## doit pouvoir y revenir : invitation, "Rejoindre" de la liste d'amis, partie rapide qui
## retente son salon), mais la liste et la partie rapide ne le proposent plus (_request_lobbies).
## L'hote refuse ensuite qui n'etait pas dans la partie (Net._register).
func set_lobby_playing(playing: bool) -> void:
	if available and lobby_id != 0:
		_steam.setLobbyData(lobby_id, "playing", "1" if playing else "0")


func _on_lobby_created(connect_result: int, new_lobby_id: int) -> void:
	if connect_result != 1:
		lobby_failed.emit(tr("Steam refused to create the lobby (code %d)") % connect_result)
		return
	lobby_id = new_lobby_id
	_steam.setLobbyJoinable(lobby_id, true)
	_steam.setLobbyData(lobby_id, "game", GAME_TAG)
	_steam.setLobbyData(lobby_id, "version", NET_VERSION)
	_steam.setLobbyData(lobby_id, "code", make_code())
	_steam.setLobbyData(lobby_id, "open", "1" if lobby_public else "0")
	_steam.setLobbyData(lobby_id, "playing", "0")
	_steam.setLobbyData(lobby_id, "lang", lobby_lang)
	_publish_host()
	_steam.setRichPresence("connect", "+connect_lobby %d" % lobby_id)
	lobby_created.emit(lobby_id)


## Compte Steam du proprietaire du salon, 0 hors d'un salon.
func lobby_owner() -> int:
	return int(_steam.getLobbyOwner(lobby_id)) if available and lobby_id != 0 else 0


## L'hote est parti et Steam nous a donne son salon (Net._become_host) : code, langue et "playing"
## y sont toujours, seul ce qui decrit l'hote change.
func take_over_lobby(public: bool, lang: String) -> void:
	lobby_public = public
	lobby_lang = lang
	_publish_host()


func _publish_host() -> void:
	_steam.setLobbyData(lobby_id, "name", "%s's game" % persona_name)
	_steam.setLobbyData(lobby_id, "host", persona_name)
	# Region : le pays de notre connexion (Steam le deduit de l'IP, qui n'est jamais publiee).
	_steam.setLobbyData(lobby_id, "region", str(_steam.getIPCountry()))
	_publish_ping_location(lobby_id)


## Position reseau de l'hote, pour que la liste estime le ping. Les relais peuvent ne pas
## l'avoir encore mesuree juste apres le lancement : on reessaie une fois un peu plus tard.
func _publish_ping_location(for_lobby: int, retry: bool = true) -> void:
	if lobby_id != for_lobby or not available:
		return
	var location := _local_ping_location()
	if not location.is_empty():
		_steam.setLobbyData(for_lobby, "ping_loc", location)
	elif retry:
		get_tree().create_timer(PING_LOCATION_RETRY, true, false, true).timeout.connect(
				_publish_ping_location.bind(for_lobby, false))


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


## Demande l'avatar (184 px) ; il arrive par le signal avatar_loaded, a l'image suivante
## s'il a deja ete recu (les listes d'amis se rouvrent souvent).
func request_avatar(user_id: int) -> void:
	if _avatars.has(user_id):
		avatar_loaded.emit.call_deferred(user_id, _avatars[user_id])
	elif _fake and user_id != steam_id:
		_avatars[user_id] = _FAKE.avatar(user_id)
		avatar_loaded.emit.call_deferred(user_id, _avatars[user_id])
	elif available:
		_steam.getPlayerAvatar(_AVATAR_LARGE, user_id)


func _on_avatar_loaded(user_id: int, size: int, data: PackedByteArray) -> void:
	if size <= 0 or data.size() != size * size * 4:
		return
	var image := Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)
	image.generate_mipmaps()  # reduit a une petite pastille dans les listes : sans mipmaps, il crenele
	_avatars[user_id] = ImageTexture.create_from_image(image)
	avatar_loaded.emit(user_id, _avatars[user_id])


# --- Succes ----------------------------------------------------------------------

## Debloque le succes `api_name` (scripts/achievements.gd) du joueur local, une seule fois.
## Sans Steam, pour un bot ou pour un nom inconnu, ne fait rien.
func unlock_achievement(api_name: String) -> void:
	print_verbose("Succes demande : %s" % api_name)
	if _steam == null or Args.has("bot") or not api_name in AchievementsScript.ALL or _achieved.has(api_name):
		return
	var state: Dictionary = _steam.getAchievement(api_name)
	if bool(state.get("achieved", false)):
		_achieved[api_name] = true
		return
	# Refus (succes absent de Steamworks, stats pas encore chargees) : on retentera plus tard.
	if bool(_steam.setAchievement(api_name)):
		_achieved[api_name] = true
		_steam.storeStats()


## HAT_COLLECTOR vient de l'XP locale : relu a chaque enregistrement du profil (Profile.add_xp).
func _watch_level() -> void:
	Profile.changed.connect(_check_level)
	_check_level()


func _check_level() -> void:
	if Profile.level() >= AchievementsScript.HAT_LEVEL:
		unlock_achievement(AchievementsScript.HAT_COLLECTOR)


## Steam charge les succes du joueur peu apres le lancement : un setAchievement refuse avant
## (niveau deja atteint au demarrage) est retente ici.
func _on_user_stats_received(_game_id: int, _result: int, user_id: int) -> void:
	if user_id == steam_id:
		_check_level()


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
	if _fake:
		for friend: Dictionary in _FAKE.friends():
			if int(friend["lobby"]) != 0:
				friends.append(friend)
		return friends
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
			"name": _friend_name(friend_id),
			"lobby": int(played["lobby"]),
		})
	return friends


## Amis actuellement en ligne : [{ "id": int, "name": String }], tries par nom.
func get_online_friends() -> Array[Dictionary]:
	var friends: Array[Dictionary] = []
	if _fake:
		for friend: Dictionary in _FAKE.friends():
			friends.append({"id": friend["id"], "name": friend["name"]})
	elif not available:
		return friends
	else:
		var count: int = _steam.getFriendCount(_FRIEND_FLAG_IMMEDIATE)
		for i in count:
			var friend_id: int = _steam.getFriendByIndex(i, _FRIEND_FLAG_IMMEDIATE)
			if int(_steam.getFriendPersonaState(friend_id)) == 0:
				continue  # hors ligne
			friends.append({"id": friend_id, "name": _friend_name(friend_id)})
	friends.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	return friends


## Pseudo Steam d'un ami, passe par le filtre de texte (contexte "nom").
func _friend_name(friend_id: int) -> String:
	return _TEXT_FILTER.clean(str(_steam.getFriendPersonaName(friend_id)), _TEXT_FILTER.Context.NAME, friend_id)
