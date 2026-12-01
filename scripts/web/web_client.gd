class_name WebClient
extends Node
## Petit client HTTP : `var reply := await client.fetch(url)`.
## Chaque requete utilise son propre HTTPRequest, on peut donc en lancer plusieurs
## en parallele. Le noeud doit etre dans l'arbre de scene.

const USER_AGENT := "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"
## Les API des wikis (Wikipedia, Wikimedia Commons, Vikidia) refusent les programmes qui se
## font passer pour un navigateur : il faut s'annoncer avec un nom de client et un moyen de
## contact. A FAIRE avant la sortie : remplacer le contact par l'adresse ou le site du studio.
const WIKI_USER_AGENT := "LarpIt/0.1 (jeu video multijoueur; contact a renseigner) Godot/4.7"
const WIKI_HOSTS: PackedStringArray = ["wikipedia.org", "wikimedia.org", "vikidia.org"]

## Langue demandee aux sites (en-tete Accept-Language).
@export var accept_language: String = "fr-FR,fr;q=0.9,en;q=0.5"


## Renvoie { "ok": bool, "code": int, "headers": PackedStringArray, "body": PackedByteArray }.
## `form_body` non vide : la requete part en POST, comme un formulaire web
## (corps du type "q=mots&page=2"). `extra_headers` : en-tetes en plus ("Referer: ..."),
## un "Accept: ..." y remplace celui par defaut.
func fetch(url: String, timeout: float = 10.0, max_bytes: int = 3_000_000, form_body: String = "",
		extra_headers: PackedStringArray = PackedStringArray()) -> Dictionary:
	var failure := {"ok": false, "code": 0, "headers": PackedStringArray(), "body": PackedByteArray()}
	if not is_inside_tree():
		return failure
	var http := HTTPRequest.new()
	http.timeout = timeout
	http.body_size_limit = max_bytes
	http.max_redirects = 6
	# Surtout pas de thread ici. Avec use_threads, la requete attend la reponse du site en
	# mode bloquant : si le site accepte la connexion puis ne repond jamais (ca arrive avec
	# les protections anti-robot), l'expiration du delai attend la fin du thread, qui ne
	# vient pas, et tout le jeu se fige. Sans thread, le delai coupe proprement.
	http.use_threads = false
	add_child(http)
	var agent := USER_AGENT
	for wiki_host in WIKI_HOSTS:
		if url.get_slice("/", 2).ends_with(wiki_host):
			agent = WIKI_USER_AGENT
	var headers := PackedStringArray(["User-Agent: " + agent, "Accept-Language: " + accept_language])
	if not Array(extra_headers).any(func(line: String) -> bool: return line.to_lower().begins_with("accept:")):
		headers.append("Accept: text/html,application/xhtml+xml,application/json;q=0.9,image/webp,image/*;q=0.8,*/*;q=0.5")
	headers.append_array(extra_headers)
	var method := HTTPClient.METHOD_GET
	if not form_body.is_empty():
		method = HTTPClient.METHOD_POST
		var origin := "/".join(url.split("/").slice(0, 3))
		headers.append_array(PackedStringArray([
			"Content-Type: application/x-www-form-urlencoded",
			"Origin: " + origin,
			"Referer: " + origin + "/",
		]))
	if http.request(url, headers, method, form_body) != OK:
		http.queue_free()
		return failure
	var reply: Array = await http.request_completed
	http.queue_free()
	var code := int(reply[1])
	return {
		"ok": int(reply[0]) == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300,
		"code": code,
		"headers": reply[2],
		"body": reply[3],
	}


## Valeur d'un en-tete de reponse (insensible a la casse), ou "" s'il est absent.
static func header_value(headers: PackedStringArray, header_name: String) -> String:
	var prefix := header_name.to_lower() + ":"
	for line in headers:
		if line.to_lower().begins_with(prefix):
			return line.substr(prefix.length()).strip_edges()
	return ""


## Decode une image telechargee en devinant son format (JPEG, PNG, WebP, BMP).
## Renvoie null si le format n'est pas pris en charge (GIF, SVG, AVIF...).
static func decode_image(bytes: PackedByteArray) -> Image:
	if bytes.size() < 12:
		return null
	var image := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if bytes[0] == 0xFF and bytes[1] == 0xD8:
		err = image.load_jpg_from_buffer(bytes)
	elif bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47:
		err = image.load_png_from_buffer(bytes)
	elif bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = image.load_webp_from_buffer(bytes)
	elif bytes[0] == 0x42 and bytes[1] == 0x4D:
		err = image.load_bmp_from_buffer(bytes)
	if err != OK or image.is_empty():
		return null
	return image
