extends Node
## Chats Twitch en lecture seule et sans compte (connexion IRC anonyme, pseudo justinfan) :
## en partie, ceux des chaines de tous les joueurs (Parametres, partagees par Net) ; au menu,
## celle du profil. Chaque machine lit elle-meme les chaines : rien ne passe par le reseau du jeu.
## Les emotes Twitch, FrankerFaceZ, BetterTTV et 7TV s'affichent en image ; les animees sont
## prises en GIF et jouees (GifDecoder -> AnimatedTexture), le moteur ne lisant pas les GIF.
## Avec plusieurs chaines, l'image de profil de la chaine precede les pseudos (channel_icon).

## Un message du chat, une fois ses emotes chargees. `emotes` : mot -> url (voir texture()).
signal message_received(author: String, text: String, color: Color, emotes: Dictionary, channel: String)
## La liste des spectateurs recents (chatters) a change.
signal chatters_changed
## Une image de profil de chaine vient d'arriver.
signal channel_icons_changed

const IRC_URL := "wss://irc-ws.chat.twitch.tv:443"
const RECONNECT_DELAY := 5.0
## Spectateurs gardes (les derniers a avoir ecrit), assis en arrivant dans la salle.
const MAX_CHATTERS := 500
## Les images fixes plus hautes (images de profil) sont reduites a cette hauteur, en pixels.
const MAX_STATIC_HEIGHT := 64
## Un message attend au moins tant de ms avant d'etre affiche : le temps de charger ses
## emotes, et aux modos (ou a l'automod) de le supprimer ou de bannir son auteur.
const MESSAGE_DELAY_MS := 2000
## Filtre de gros mots, charge par son chemin (un autoload ne depend pas du cache des class_name).
const _TEXT_FILTER := preload("res://scripts/text_filter.gd")

## Pseudo -> { "color": Color, "channel": String }, du moins recent au plus recent a avoir ecrit.
var chatters: Dictionary = {}

var _socket := WebSocketPeer.new()
## Chaines lues (minuscules, sans #, triees) ; vide = pas de connexion.
var _channels := PackedStringArray()
var _joined := false
var _retry := 0.0
## Chaine -> { "id": id Twitch, "emotes": code -> url (FFZ, BTTV, 7TV), "icon": url }.
var _rooms: Dictionary = {}
## Emotes globales FFZ, BTTV et 7TV : code -> url (celles d'une chaine passent devant).
var _global_emotes: Dictionary = {}
var _globals_requested := false
## url -> Texture2D, ou null si le chargement a echoue.
var _textures: Dictionary = {}
var _loading: Dictionary = {}
## Messages en attente (delai, emotes), envoyes dans l'ordre :
## [auteur, texte, couleur, emotes, chaine, id du message, login de l'auteur, a afficher a (ms)].
var _queue: Array = []


## Nom de chaine propre : minuscules, sans espaces, sans # ni lien twitch.tv/.
static func clean_channel(raw: String) -> String:
	var channel := raw.strip_edges().to_lower().trim_suffix("/").trim_prefix("#")
	return channel.substr(channel.rfind("/") + 1)


## Image d'une emote, ou null (pas encore chargee, ou introuvable).
func texture(url: String) -> Texture2D:
	return _textures.get(url) as Texture2D


## Image de profil d'une chaine, seulement quand plusieurs chaines sont lues (sinon null :
## tout le monde vient de la meme). Null aussi tant qu'elle n'est pas chargee.
func channel_icon(channel: String) -> Texture2D:
	if _channels.size() < 2:
		return null
	return texture(str(_rooms.get(channel, {}).get("icon", "")))


func is_reading(channel: String) -> bool:
	return channel in _channels


func is_connected_to_chat() -> bool:
	return _joined and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN


## Chaines a lire : celles des joueurs de la partie, sinon celle du profil (menu).
func _wanted_channels() -> PackedStringArray:
	var wanted := PackedStringArray()
	if Args.has("bot"):
		return wanted
	var all: Array[String] = []
	if Net.is_active():
		for id in Net.player_ids():
			all.append(Net.player_twitch(id))
	else:
		all.append(clean_channel(Profile.active_twitch_channel()))
	for channel in all:
		if not channel.is_empty() and not channel in wanted:
			wanted.append(channel)
	wanted.sort()
	return wanted


func _process(delta: float) -> void:
	var wanted := _wanted_channels()
	if wanted != _channels:
		_set_channels(wanted)
	_flush_queue()
	if _channels.is_empty():
		return
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _joined:
				_joined = true
				_socket.send_text("CAP REQ :twitch.tv/tags twitch.tv/commands")
				_socket.send_text("NICK justinfan%d" % randi_range(10000, 99999))
				_socket.send_text("JOIN #" + ",#".join(_channels))
			while _socket.get_available_packet_count() > 0:
				for line in _socket.get_packet().get_string_from_utf8().split("\r\n", false):
					_on_line(line)
		WebSocketPeer.STATE_CLOSED:
			_retry -= delta
			if _retry <= 0.0:
				_open()


## Change les chaines lues : on garde ce qui concerne celles qui restent, puis on se reconnecte.
func _set_channels(wanted: PackedStringArray) -> void:
	for channel: String in _rooms.keys():
		if not channel in wanted:
			_rooms.erase(channel)
	for author: String in chatters.keys():
		if not chatters[author]["channel"] in wanted:
			chatters.erase(author)
	_queue = _queue.filter(func(entry: Array) -> bool: return entry[4] in wanted)
	_channels = wanted
	chatters_changed.emit()
	channel_icons_changed.emit()  # une seule chaine : plus d'images de profil, ou l'inverse
	_socket.close()
	if not _channels.is_empty():
		_open()


func _open() -> void:
	_joined = false
	_retry = RECONNECT_DELAY
	_socket = WebSocketPeer.new()
	_socket.connect_to_url(IRC_URL)


## Une ligne IRC : "@tags :nick!nick@nick.tmi.twitch.tv PRIVMSG #chaine :texte".
func _on_line(line: String) -> void:
	if line.begins_with("PING"):
		_socket.send_text("PONG" + line.substr(4))
		return
	var tags := {}
	if line.begins_with("@"):
		var space := line.find(" ")
		for pair in line.substr(1, space - 1).split(";"):
			var eq := pair.find("=")
			tags[pair.left(eq)] = pair.substr(eq + 1)
		line = line.substr(space + 1)
	var parts := line.split(" ", false, 3)
	if parts.size() < 3 or not parts[2].begins_with("#"):
		return
	var channel := parts[2].trim_prefix("#")
	# ROOMSTATE (a l'arrivee) et chaque message donnent l'id de la chaine : ses emotes, son image.
	var room := str(tags.get("room-id", ""))
	if not room.is_empty() and str(_rooms.get(channel, {}).get("id", "")) != room:
		_rooms[channel] = {"id": room, "emotes": {}, "icon": ""}
		_load_room(channel, room)
	if parts[1] == "CLEARMSG":  # un modo supprime un message
		var target := str(tags.get("target-msg-id", ""))
		_queue = _queue.filter(func(entry: Array) -> bool: return entry[5] != target or entry[4] != channel)
		return
	if parts[1] == "CLEARCHAT":  # timeout / ban d'un pseudo, ou chat vide en entier
		var login := parts[3].trim_prefix(":").to_lower() if parts.size() >= 4 else ""
		_queue = _queue.filter(func(entry: Array) -> bool:
			return entry[4] != channel or (not login.is_empty() and entry[6] != login))
		return
	if parts[1] != "PRIVMSG" or parts.size() < 4:
		return
	var text := parts[3].trim_prefix(":")
	if text.begins_with("\u0001ACTION "):  # /me
		text = text.substr(8).trim_suffix("\u0001")
	var login := parts[0].trim_prefix(":").get_slice("!", 0).to_lower()
	var author := str(tags.get("display-name", ""))
	if author.is_empty():
		author = login
	var color := Color.from_string(str(tags.get("color", "")),
		Color.from_hsv(float(posmod(author.hash(), 360)) / 360.0, 0.6, 1.0))
	var emotes := _native_emotes(str(tags.get("emotes", "")), text)
	var room_emotes: Dictionary = _rooms.get(channel, {}).get("emotes", {})
	for word in text.split(" ", false):
		if emotes.has(word):
			continue
		if room_emotes.has(word):
			emotes[word] = room_emotes[word]
		elif _global_emotes.has(word):
			emotes[word] = _global_emotes[word]
	for url: String in emotes.values():
		_fetch(url)
	_queue.append([author, text, color, emotes, channel, str(tags.get("id", "")), login,
		Time.get_ticks_msec() + MESSAGE_DELAY_MS])


## Tag "emotes" de Twitch, ex. "25:0-4,12-16/1902:6-10" -> { "Kappa": url, ... }.
func _native_emotes(tag: String, text: String) -> Dictionary:
	var emotes := {}
	for group in tag.split("/", false):
		var span := group.get_slice(":", 1).get_slice(",", 0)
		var from := span.get_slice("-", 0).to_int()
		var to := span.get_slice("-", 1).to_int()
		emotes[text.substr(from, to - from + 1)] = \
			"https://static-cdn.jtvnw.net/emoticons/v2/%s/default/dark/1.0" % group.get_slice(":", 0)  # GIF si animee
	return emotes


## Envoie les messages assez vieux (MESSAGE_DELAY_MS) dont toutes les emotes sont chargees (ou
## ont echoue), dans l'ordre. L'auteur ne rejoint les spectateurs qu'a ce moment.
func _flush_queue() -> void:
	while not _queue.is_empty():
		var entry: Array = _queue[0]
		if Time.get_ticks_msec() < int(entry[7]):
			return
		for url: String in (entry[3] as Dictionary).values():
			if not _textures.has(url):
				return
		_queue.pop_front()
		# Pseudo et message d'inconnus : filtre de gros mots du joueur local (TextFilter).
		var author := _TEXT_FILTER.clean(str(entry[0]), _TEXT_FILTER.Context.NAME)
		var text := _TEXT_FILTER.clean(str(entry[1]), _TEXT_FILTER.Context.CHAT)
		chatters.erase(author)
		chatters[author] = {"color": entry[2], "channel": entry[4]}
		while chatters.size() > MAX_CHATTERS:
			chatters.erase(chatters.keys()[0])
		chatters_changed.emit()
		message_received.emit(author, text, entry[2], entry[3], entry[4])


func _fetch(url: String) -> void:
	if _textures.has(url) or _loading.has(url):
		return
	_loading[url] = true
	var body := await _download(url)
	var texture: Texture2D = await _decode(body)
	_loading.erase(url)
	_textures[url] = texture


## Image d'apres ses premiers octets : GIF (anime ou pas, GifDecoder, sur un thread), PNG, JPEG
## ou WebP fixe.
func _decode(body: PackedByteArray) -> Texture2D:
	if body.size() < 12:
		return null
	if body.slice(0, 4).get_string_from_ascii() == "GIF8":
		var out := []
		var task := WorkerThreadPool.add_task(func() -> void: out.append(GifDecoder.decode(body)))
		while not WorkerThreadPool.is_task_completed(task):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(task)
		return GifDecoder.to_texture(out[0])
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	if body[0] == 0x89:
		error = image.load_png_from_buffer(body)
	elif body[0] == 0xFF and body[1] == 0xD8:
		error = image.load_jpg_from_buffer(body)
	elif body.slice(8, 12).get_string_from_ascii() == "WEBP":
		error = image.load_webp_from_buffer(body)
	if error != OK:
		return null
	if image.get_height() > MAX_STATIC_HEIGHT:
		image.resize(maxi(1, image.get_width() * MAX_STATIC_HEIGHT / image.get_height()), MAX_STATIC_HEIGHT,
			Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


## Emotes globales FFZ puis BTTV puis 7TV (les suivantes gagnent sur un meme code).
func _load_globals() -> void:
	var found := {}
	var ffz: Variant = await _json("https://api.frankerfacez.com/v1/set/global")
	var bttv: Variant = await _json("https://api.betterttv.net/3/cached/emotes/global")
	var seventv: Variant = await _json("https://7tv.io/v3/emote-sets/global")
	if ffz is Dictionary:
		_add_ffz(found, ffz, ffz.get("default_sets"))
	_add_bttv(found, bttv)
	_add_7tv(found, seventv)
	_global_emotes = found


## Emotes d'une chaine (FFZ puis BTTV puis 7TV) et son image de profil : celle de BTTV, sinon
## celle donnee par decapi.me (marche pour toute chaine).
## Emotes globales puis leurs images, une seule fois : lance par l'ecran de chargement (ou la
## premiere chaine), pour que les messages n'attendent plus leurs emotes en partie.
func preload_emotes() -> void:
	if _globals_requested:
		return
	_globals_requested = true
	await _load_globals()
	var urls: Array = _global_emotes.values()
	for lane in 4:  # 4 telechargements a la fois : pas des centaines de connexions d'un coup
		_fetch_lane(urls, lane, 4)


func _fetch_lane(urls: Array, first: int, step: int) -> void:
	for i in range(first, urls.size(), step):
		await _fetch(urls[i])


func _load_room(channel: String, room: String) -> void:
	preload_emotes()
	var found := {}
	var ffz: Variant = await _json("https://api.frankerfacez.com/v1/room/id/" + room)
	var bttv: Variant = await _json("https://api.betterttv.net/3/cached/users/twitch/" + room)
	var seventv: Variant = await _json("https://7tv.io/v3/users/twitch/" + room)
	if ffz is Dictionary:
		_add_ffz(found, ffz)
	var icon := ""
	if bttv is Dictionary:
		_add_bttv(found, bttv.get("channelEmotes"))
		_add_bttv(found, bttv.get("sharedEmotes"))
		icon = str(bttv.get("avatar", ""))
	if seventv is Dictionary:
		_add_7tv(found, seventv.get("emote_set"))
	if not icon.begins_with("https://"):
		icon = (await _download("https://decapi.me/twitch/avatar/" + channel)).get_string_from_utf8().strip_edges()
	if not icon.begins_with("https://"):
		icon = ""
	icon = icon.replace("300x300", "70x70")  # images de profil Twitch : la petite taille suffit
	var entry: Dictionary = _rooms.get(channel, {})
	if str(entry.get("id", "")) != room:  # on a pu changer de chaines pendant le chargement
		return
	entry["emotes"] = found
	entry["icon"] = icon
	if not icon.is_empty():
		await _fetch(icon)
		channel_icons_changed.emit()


## FrankerFaceZ : { "sets": { id: { "emoticons": [{ name, urls: { "1": url }, animated? }] } } }.
## Pour les globales, seulement les sets de `only` (default_sets). urls : image fixe (PNG) ;
## animated : WebP anime, que le moteur ne lit pas, mais FFZ sert aussi le GIF en ajoutant .gif.
func _add_ffz(found: Dictionary, response: Dictionary, only: Variant = null) -> void:
	var sets: Variant = response.get("sets")
	if not sets is Dictionary:
		return
	for set_id: Variant in sets:
		if only is Array and not (only as Array).has(float(set_id)) and not (only as Array).has(int(set_id)):
			continue
		var emoticons: Variant = sets[set_id].get("emoticons") if sets[set_id] is Dictionary else null
		if not emoticons is Array:
			continue
		for emote: Variant in emoticons:
			if not emote is Dictionary or not emote.get("urls") is Dictionary:
				continue
			var url := str(emote["urls"].get("1", ""))
			# Animee : la meme adresse avec .gif sert un GIF (GifDecoder) au lieu du WebP anime.
			if emote.get("animated") is Dictionary and emote["animated"].has("1"):
				url = str(emote["animated"]["1"]) + ".gif"
			if not url.is_empty():
				found[str(emote.get("name", ""))] = "https:" + url if url.begins_with("//") else url


func _add_bttv(found: Dictionary, list: Variant) -> void:
	if not list is Array:
		return
	for emote: Variant in list:
		if emote is Dictionary and emote.has("code") and emote.has("id"):
			# Animee : 1x est un GIF (GifDecoder) ; sinon 1x.png.
			var file := "1x" if bool(emote.get("animated", false)) else "1x.png"
			found[str(emote["code"])] = "https://cdn.betterttv.net/emote/%s/%s" % [emote["id"], file]


func _add_7tv(found: Dictionary, emote_set: Variant) -> void:
	if not emote_set is Dictionary or not emote_set.get("emotes") is Array:
		return
	for emote: Variant in emote_set["emotes"]:
		if not emote is Dictionary or not emote.get("data") is Dictionary:
			continue
		var data: Dictionary = emote["data"]
		var host: Variant = data.get("host")
		if not host is Dictionary or not host.has("url"):
			continue
		# Animee : 1x.gif (GifDecoder) ; sinon 1x.webp fixe.
		var file := "/1x.gif" if bool(data.get("animated", false)) else "/1x.webp"
		found[str(emote.get("name", ""))] = "https:" + str(host["url"]) + file


func _json(url: String) -> Variant:
	var body := await _download(url)
	return JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null


func _download(url: String) -> PackedByteArray:
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	var body := PackedByteArray()
	if http.request(url) == OK:
		var result: Array = await http.request_completed
		if result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200:
			body = result[3]
	http.queue_free()
	return body
