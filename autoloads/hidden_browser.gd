extends Node
## Micro-navigateur integre : un vrai moteur de navigateur, cache, pilote par le jeu.
##
## Le jeu lance le navigateur Chromium installe sur le PC (Chrome, Edge, Brave ou Chromium)
## SANS FENETRE, avec un profil vierge et isole (aucun acces aux favoris, mots de passe ou
## historique du joueur), puis le pilote par le protocole DevTools : "va a cette adresse",
## "execute ce script et rends-moi le resultat". Pour les sites, c'est un vrai navigateur :
## Google repond normalement, les pages en JavaScript s'affichent.
##
## Le faux navigateur du jeu (Browser) s'en sert pour :
##   - `search_google` : les vrais resultats Google, relus puis reaffiches a notre sauce ;
##   - `read_page` : le contenu d'une page, converti en blocs lisibles.
## S'il n'y a aucun navigateur compatible sur le PC, ou si Google se braque, `available`
## reste faux ou la demande echoue : Browser retombe alors sur l'ancienne methode
## (WebSearch et HtmlReader, par simples requetes HTTP).
##
## Une seule page est ouverte : les demandes passent l'une apres l'autre, et une demande
## plus recente annule celles qui attendaient.

signal ready_changed

## Temps maximal de chargement d'une page, en secondes.
@export var load_timeout: float = 10.0
## Une fois le texte de la page arrive, temps laisse a ses images et a ses pubs pour finir
## de charger, en secondes. Beaucoup de sites n'en finissent jamais : on n'attend pas plus.
@export var dom_grace: float = 1.5
## Temps laisse a une verification anti-robot ("Just a moment...") pour se resoudre, en secondes.
@export var challenge_timeout: float = 8.0
## Une page lue avec moins de texte que ca (en caracteres) est relue une fois, apres
## `retry_delay` secondes : certains sites n'affichent leur texte qu'apres coup.
@export var retry_below: int = 300
@export var retry_delay: float = 2.0
## Pause apres le chargement, pour laisser les scripts de la page finir d'afficher.
@export var settle_time: float = 0.5
## Temps maximal pour suivre le lien de redirection d'un resultat Google, en secondes.
@export var redirect_timeout: float = 9.0
## Temps de repos de Google apres une page "trafic exceptionnel", en secondes.
@export var google_cooldown: float = 120.0
## Langue demandee aux sites.
@export var language: String = "en-US"
## Tri des sites (WebFilter) : une page d'un site interdit n'est jamais chargee par le
## navigateur cache, meme au bout d'une redirection (lien de resultat Google). Type
## Resource et appel par nom : les class_name des autoloads ne sont pas toujours resolus.
@export var filter: Resource = preload("res://data/web_filter.tres")

## Vrai quand le navigateur cache tourne et repond.
var available := false
## Nom du navigateur utilise ("Chrome", "Edge"...), pour information.
var engine_name := ""

var _pid := 0
var _profile_dir := ""
var _socket: WebSocketPeer
var _starting := false
var _next_id := 0
var _replies: Dictionary = {}  ## id de commande -> reponse
var _load_events := 0
var _dom_events := 0
var _ticket := 0
var _busy := false
var _google_blocked_until := 0
## Derniere page d'un site interdit que le navigateur a voulu charger (et qu'on a refusee).
var _blocked_url := ""
## Identifiant du cadre principal de l'onglet (les autres sont des cadres dans la page).
var _main_frame := ""


func _ready() -> void:
	set_process(false)
	_clean_stale_profiles()


func _exit_tree() -> void:
	stop()


# =============================================================================
# Demarrage et arret
# =============================================================================

## Lance le navigateur cache s'il ne tourne pas deja. Sans effet si aucun navigateur
## compatible n'est installe. Peut etre appele plusieurs fois.
func start() -> void:
	if available or _starting:
		return
	_starting = true
	var ok := await _launch()
	_starting = false
	if not ok:
		stop()
	ready_changed.emit()


func stop() -> void:
	available = false
	set_process(false)
	if _socket != null:
		if _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_socket.send_text(JSON.stringify({"id": 0, "method": "Browser.close"}))
			_socket.poll()
		_socket.close()
		_socket = null
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = 0
	_replies.clear()


func _launch() -> bool:
	var executable := _find_browser()
	if executable.is_empty():
		push_warning("Aucun navigateur Chromium trouve : le jeu utilisera la recherche par requetes simples.")
		return false
	_profile_dir = ProjectSettings.globalize_path("user://hidden_browser/%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_profile_dir)
	_pid = OS.create_process(executable, PackedStringArray([
		"--headless=new",
		"--remote-debugging-port=0",
		"--remote-allow-origins=*",
		"--user-data-dir=" + _profile_dir,
		"--no-first-run",
		"--no-default-browser-check",
		"--disable-extensions",
		"--disable-sync",
		"--disable-blink-features=AutomationControlled",
		"--mute-audio",
		"--window-size=1366,900",
		"--lang=" + language,
		"about:blank",
	]))
	if _pid <= 0:
		return false
	_write_text(_profile_dir.path_join("larp_browser.pid"), str(_pid))

	# Le navigateur ecrit son port DevTools dans son dossier de profil.
	var port := 0
	var deadline := Time.get_ticks_msec() + 10_000
	while port == 0 and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.15).timeout
		var port_file := _profile_dir.path_join("DevToolsActivePort")
		if FileAccess.file_exists(port_file):
			port = FileAccess.get_file_as_string(port_file).get_slice("\n", 0).strip_edges().to_int()
	if port == 0:
		return false

	var version: Variant = await _http_json("http://127.0.0.1:%d/json/version" % port)
	var targets: Variant = await _http_json("http://127.0.0.1:%d/json/list" % port)
	if not version is Dictionary or not targets is Array:
		return false
	var page_socket := ""
	for target: Variant in targets:
		if target is Dictionary and str(target.get("type", "")) == "page":
			page_socket = str(target.get("webSocketDebuggerUrl", ""))
			break
	if page_socket.is_empty():
		return false

	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 16 * 1024 * 1024
	_socket.outbound_buffer_size = 2 * 1024 * 1024
	_socket.max_queued_packets = 4096
	if _socket.connect_to_url(page_socket) != OK:
		return false
	set_process(true)
	deadline = Time.get_ticks_msec() + 5_000
	while _socket.get_ready_state() == WebSocketPeer.STATE_CONNECTING and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false

	# Se presenter comme un navigateur normal : sans cela Google refuse le mode sans fenetre.
	var agent := str((version as Dictionary).get("User-Agent", "")).replace("HeadlessChrome", "Chrome")
	engine_name = "Edge" if agent.contains("Edg/") else "Chrome"
	var major := agent.get_slice("Chrome/", 1).get_slice(".", 0)
	await _command("Page.enable")
	var tree := await _command("Page.getFrameTree")
	_main_frame = str(tree.get("result", {}).get("frameTree", {}).get("frame", {}).get("id", ""))
	await _command("Emulation.setUserAgentOverride", {
		"userAgent": agent,
		"acceptLanguage": "%s,%s;q=0.9" % [language, language.get_slice("-", 0)],
		"platform": "Win32",
		"userAgentMetadata": {
			"brands": [
				{"brand": "Chromium", "version": major},
				{"brand": "Microsoft Edge" if engine_name == "Edge" else "Google Chrome", "version": major},
				{"brand": "Not?A_Brand", "version": "99"},
			],
			"fullVersion": agent.get_slice("Chrome/", 1).get_slice(" ", 0),
			"platform": "Windows", "platformVersion": "10.0.0",
			"architecture": "x86", "model": "", "mobile": false,
		},
	})
	# Jamais de telechargement de fichier par le navigateur cache.
	await _command("Browser.setDownloadBehavior", {"behavior": "deny"})
	# Sans les regles de securite de contenu des sites, le navigateur peut relire leurs
	# images pour le jeu (voir fetch_image).
	await _command("Page.setBypassCSP", {"enabled": true})
	# Chaque page demandee passe par _on_request_paused (sites interdits). Videos et polices
	# n'apportent rien au mode lecture : refusees, la page charge plus vite.
	await _command("Fetch.enable", {"patterns": [
		{"urlPattern": "*", "resourceType": "Document", "requestStage": "Request"},
		{"urlPattern": "*", "resourceType": "Media", "requestStage": "Request"},
		{"urlPattern": "*", "resourceType": "Font", "requestStage": "Request"},
	]})
	available = true
	return true


func _process(_delta: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED:
		if available:
			push_warning("Le navigateur cache s'est ferme.")
			stop()
			ready_changed.emit()
		return
	while _socket.get_available_packet_count() > 0:
		var message: Variant = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
		if not message is Dictionary:
			continue
		if message.has("id"):
			_replies[int(message["id"])] = message
		elif str(message.get("method", "")) == "Page.loadEventFired":
			_load_events += 1
		elif str(message.get("method", "")) == "Page.domContentEventFired":
			_dom_events += 1
		elif str(message.get("method", "")) == "Page.javascriptDialogOpening":
			# Une page ouvre une boite "alert" ou "confirm" : on la referme aussitot.
			_send("Page.handleJavaScriptDialog", {"accept": false})
		elif str(message.get("method", "")) == "Fetch.requestPaused":
			_on_request_paused(message.get("params", {}))


## Une requete interceptee attend notre verdict (voir Fetch.enable dans _launch).
func _on_request_paused(params: Dictionary) -> void:
	var request_id := str(params.get("requestId", ""))
	var url := str((params.get("request", {}) as Dictionary).get("url", ""))
	var refused := str(params.get("resourceType", "")) != "Document"
	if not refused and filter != null and url.begins_with("http") \
			and int(filter.call("check_url", url)) == WebFilter.Verdict.BLOCKED:
		refused = true
		# Un cadre de pub d'un site interdit dans une page normale ne condamne pas la page.
		if str(params.get("frameId", "")) == _main_frame:
			_blocked_url = url
	# Page d'un moteur de recherche (tapee, ou suivie depuis une page) : recherche sure forcee.
	var safe_url := WebFilter.safe_search_url(url) if not refused and url.begins_with("http") else url
	if refused:
		_send("Fetch.failRequest", {"requestId": request_id, "errorReason": "BlockedByClient"})
	elif safe_url != url:
		# Vraie redirection : la requete suivante repasse ici, deja sure.
		_send("Fetch.fulfillRequest", {"requestId": request_id, "responseCode": 302,
			"responseHeaders": [{"name": "Location", "value": safe_url}]})
	else:
		_send("Fetch.continueRequest", {"requestId": request_id})


# =============================================================================
# Services pour le faux navigateur du jeu
# =============================================================================

## Vrais resultats Google. Renvoie { "ok", "results": [{title, url, host, snippet}],
## "has_more", "aborted" }. `ok` est faux si Google bloque ou si le navigateur est absent.
func search_google(query: String, page: int = 0) -> Dictionary:
	var failure := {"ok": false, "results": [], "has_more": false, "aborted": false}
	if _starting:
		await ready_changed  # il demarre : on l'attend plutot que de passer par le repli
	if not available or Time.get_ticks_msec() < _google_blocked_until:
		return failure
	var ticket := await _take_turn()
	if ticket < 0:
		failure["aborted"] = true
		return failure
	var lang := language.get_slice("-", 0)
	# safe=active : Google retire lui-meme les resultats pour adultes.
	# oq, sourceid et ie : l'adresse exacte d'une recherche tapee dans Chrome. Sans eux, des la
	# deuxieme recherche de la session Google ne cherche plus qu'un des mots ("Mari Lwyd
	# tradition" donnait des dictionnaires et des fusils "Traditions").
	var encoded := query.uri_encode().replace("%20", "+")
	var url := "https://www.google.com/search?q=%s&oq=%s&sourceid=chrome&ie=UTF-8&hl=%s&gl=%s&safe=active" \
		% [encoded, encoded, lang, language.get_slice("-", 1).to_lower()]
	if page > 0:
		url += "&start=%d" % (page * 10)
	var loaded := await _navigate(url, ticket)
	var data: Variant = null
	if loaded:
		# Premiere visite : Google affiche sa fenetre de cookies par-dessus les resultats.
		if str(await _evaluate(WebExtractors.GOOGLE_REJECT_CONSENT)) == "clicked":
			await get_tree().create_timer(1.2).timeout
		data = JSON.parse_string(str(await _evaluate(WebExtractors.GOOGLE_RESULTS)))
	_busy = false
	if ticket != _ticket:
		failure["aborted"] = true
		return failure
	if not data is Dictionary:
		return failure
	if bool(data.get("blocked", false)):
		_google_blocked_until = Time.get_ticks_msec() + int(google_cooldown * 1000.0)
		return failure
	var results: Array[Dictionary] = []
	for entry: Variant in data.get("results", []):
		if entry is Dictionary:
			results.append({
				"title": str(entry.get("title", "")), "url": str(entry.get("url", "")),
				"display": str(entry.get("display", "")), "host": str(entry.get("host", "")),
				"snippet": str(entry.get("snippet", "")), "file": bool(entry.get("file", false)),
			})
	return {"ok": not results.is_empty(), "results": results, "has_more": bool(data.get("has_more", false)), "aborted": false}


## Contenu lisible d'une page. Renvoie { "ok", "title", "headline", "url", "blocks", "nav",
## "text_length", "wall", "aborted" } avec des blocs au format de HtmlReader (voir
## WebExtractors.READ_PAGE). `url` est l'adresse reellement atteinte, apres redirections
## (les liens des resultats Google en sont) : pour un site interdit, c'est la sienne, et la
## page n'a pas ete chargee. `headline` : titre principal de la page. `nav` : son menu.
## `wall` : "" pour une vraie page, sinon ce qui a ete servi a la place ("consent" : mur de
## cookies, "blocked" : acces refuse, "challenge" : verification anti-robot jamais resolue).
func read_page(url: String) -> Dictionary:
	var failure := {"ok": false, "title": "", "headline": "", "url": url, "blocks": [], "nav": [],
		"text_length": 0, "wall": "", "aborted": false}
	if _starting:
		await ready_changed
	if not available:
		return failure
	var ticket := await _take_turn()
	if ticket < 0:
		failure["aborted"] = true
		return failure
	_blocked_url = ""
	var loaded := await _navigate(url, ticket)
	var data: Variant = null
	if loaded and _is_google_redirect(url):
		# Lien de resultat Google : la redirection est parfois precedee d'une page de
		# verification de quelques secondes. On attend d'etre arrive sur le vrai site.
		var deadline := Time.get_ticks_msec() + int(redirect_timeout * 1000.0)
		loaded = false
		while Time.get_ticks_msec() < deadline and ticket == _ticket and available:
			if not _is_google_redirect(str(await _evaluate("location.href"))):
				loaded = true
				break
			await get_tree().create_timer(0.4).timeout
		if loaded:
			# On vient d'arriver sur le vrai site : il lui faut le temps d'afficher son texte.
			await _wait_document(ticket)
	if loaded:
		data = JSON.parse_string(str(await _evaluate(WebExtractors.READ_PAGE)))
		# Verification anti-robot : elle se resout souvent seule, on relit jusqu'a ce qu'elle passe.
		var challenge_deadline := Time.get_ticks_msec() + int(challenge_timeout * 1000.0)
		while data is Dictionary and str(data.get("wall", "")) == "challenge" \
				and Time.get_ticks_msec() < challenge_deadline and ticket == _ticket and available:
			await get_tree().create_timer(1.0).timeout
			data = JSON.parse_string(str(await _evaluate(WebExtractors.READ_PAGE)))
		# Presque rien a lire : la page finissait peut-etre de s'afficher. Une seconde chance.
		if data is Dictionary and str(data.get("wall", "")).is_empty() and int(data.get("text_length", 0)) < retry_below \
				and ticket == _ticket and available:
			await get_tree().create_timer(retry_delay).timeout
			var again: Variant = JSON.parse_string(str(await _evaluate(WebExtractors.READ_PAGE)))
			if again is Dictionary and int(again.get("text_length", 0)) > int(data.get("text_length", 0)):
				data = again
	_busy = false
	if ticket != _ticket:
		failure["aborted"] = true
		return failure
	if not _blocked_url.is_empty():
		# Site interdit refuse en route : le jeu affiche sa page de refus a partir de `url`.
		failure["ok"] = true
		failure["url"] = _blocked_url
		return failure
	if not data is Dictionary:
		return failure
	var blocks: Array[Dictionary] = []
	for block: Variant in data.get("blocks", []):
		if block is Dictionary:
			for key: String in ["level", "depth", "w", "h"]:
				if block.has(key):
					block[key] = int(block[key])
			blocks.append(block)
	var nav: Array[Dictionary] = []
	for link: Variant in data.get("nav", []):
		if link is Dictionary:
			nav.append({"text": str(link.get("text", "")), "url": str(link.get("url", ""))})
	return {
		"ok": true, "title": str(data.get("title", "")), "headline": str(data.get("headline", "")),
		"url": str(data.get("url", url)), "blocks": HtmlReader.clean_blocks(blocks), "nav": nav,
		"text_length": int(data.get("text_length", 0)), "wall": str(data.get("wall", "")), "aborted": false,
	}


## Telecharge une image par le navigateur cache et la convertit en JPEG (voir
## WebExtractors.FETCH_IMAGE), puis appelle `done` avec les octets (vides en cas d'echec).
## Ne prend pas le tour des pages : l'image est lue depuis la page affichee, quelle qu'elle
## soit. `done` n'est pas appele si son objet a disparu entre-temps (page quittee).
func fetch_image(url: String, done: Callable) -> void:
	var bytes := PackedByteArray()
	if available and url.begins_with("http"):
		var data: Variant = await _evaluate(WebExtractors.FETCH_IMAGE.replace("__URL__", JSON.stringify(url)))
		if data is String and not (data as String).is_empty():
			bytes = Marshalls.base64_to_raw(data)
	if done.is_valid():
		done.call(bytes)


func _is_google_redirect(url: String) -> bool:
	return WebFilter.is_search_redirect(url)


## Attend que le document affiche soit pret a etre lu : charge en entier, ou son texte
## arrive depuis `dom_grace` secondes. Sert apres une redirection, quand la page change
## toute seule sans que le jeu l'ait demande.
func _wait_document(ticket: int) -> void:
	var deadline := Time.get_ticks_msec() + int(load_timeout * 1000.0)
	var interactive_since := 0
	while Time.get_ticks_msec() < deadline and ticket == _ticket and available:
		var state := str(await _evaluate("document.readyState"))
		if state == "complete":
			break
		if state == "interactive":
			if interactive_since == 0:
				interactive_since = Time.get_ticks_msec()
			elif Time.get_ticks_msec() - interactive_since > int(dom_grace * 1000.0):
				break
		await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(settle_time).timeout


# =============================================================================
# Pilotage du navigateur (protocole DevTools)
# =============================================================================

## Attend que le navigateur soit libre. Renvoie le numero de la demande, ou -1 si une
## demande plus recente est arrivee entre-temps (celle-ci est alors abandonnee).
func _take_turn() -> int:
	_ticket += 1
	var ticket := _ticket
	while _busy:
		await get_tree().process_frame
		if ticket != _ticket:
			return -1
	if not available:
		return -1
	_busy = true
	return ticket


## Charge une adresse et attend la fin du chargement (ou `load_timeout`).
func _navigate(url: String, ticket: int) -> bool:
	var loads_before := _load_events
	var doms_before := _dom_events
	var reply := await _command("Page.navigate", {"url": url})
	if reply.has("error") or (reply.get("result", {}) as Dictionary).has("errorText"):
		return false
	var deadline := Time.get_ticks_msec() + int(load_timeout * 1000.0)
	var dom_deadline := 0
	while _load_events == loads_before and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if ticket != _ticket or not available:
			return false
		# Le texte de la page est arrive : on n'attend plus ses images et ses pubs bien longtemps.
		if _dom_events != doms_before:
			if dom_deadline == 0:
				dom_deadline = Time.get_ticks_msec() + int(dom_grace * 1000.0)
			elif Time.get_ticks_msec() > dom_deadline:
				break
	if _load_events == loads_before and _dom_events == doms_before:
		_send("Page.stopLoading")  # page trop lente : on lit ce qui est deja affiche
	await get_tree().create_timer(settle_time).timeout
	return available and ticket == _ticket


## Execute du JavaScript dans la page et renvoie sa valeur (null en cas d'erreur).
func _evaluate(script: String) -> Variant:
	var reply := await _command("Runtime.evaluate", {
		"expression": script, "returnByValue": true, "awaitPromise": true,
	})
	var result: Dictionary = reply.get("result", {})
	if reply.has("error") or result.has("exceptionDetails"):
		return null
	return (result.get("result", {}) as Dictionary).get("value")


func _send(method: String, params: Dictionary = {}) -> int:
	_next_id += 1
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify({"id": _next_id, "method": method, "params": params}))
	return _next_id


func _command(method: String, params: Dictionary = {}, timeout: float = 15.0) -> Dictionary:
	var id := _send(method, params)
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not _replies.has(id):
		if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN or Time.get_ticks_msec() > deadline:
			return {"error": "pas de reponse"}
		await get_tree().process_frame
	var reply: Dictionary = _replies[id]
	_replies.erase(id)
	return reply


func _http_json(url: String) -> Variant:
	var http := HTTPRequest.new()
	http.timeout = 5.0
	add_child(http)
	if http.request(url) != OK:
		http.queue_free()
		return null
	var reply: Array = await http.request_completed
	http.queue_free()
	if int(reply[0]) != HTTPRequest.RESULT_SUCCESS:
		return null
	return JSON.parse_string((reply[3] as PackedByteArray).get_string_from_utf8())


# =============================================================================
# Trouver un navigateur, faire le menage
# =============================================================================

## Chemin d'un navigateur Chromium installe sur le PC, ou "".
func _find_browser() -> String:
	var candidates := PackedStringArray()
	match OS.get_name():
		"Windows":
			for executable: String in ["chrome.exe", "msedge.exe", "brave.exe"]:
				var output: Array = []
				OS.execute("reg", ["query", "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths\\" + executable, "/ve"], output)
				for line: String in "\n".join(output).split("\n"):
					var marker := line.find("REG_SZ")
					if marker >= 0:
						candidates.append(line.substr(marker + 6).strip_edges().trim_prefix("\"").trim_suffix("\""))
			for root: String in [OS.get_environment("ProgramFiles"), OS.get_environment("ProgramFiles(x86)"), OS.get_environment("LOCALAPPDATA")]:
				if root.is_empty():
					continue
				candidates.append(root.path_join("Google/Chrome/Application/chrome.exe"))
				candidates.append(root.path_join("Microsoft/Edge/Application/msedge.exe"))
				candidates.append(root.path_join("BraveSoftware/Brave-Browser/Application/brave.exe"))
				candidates.append(root.path_join("Chromium/Application/chrome.exe"))
		"macOS":
			candidates.append("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
			candidates.append("/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge")
			candidates.append("/Applications/Brave Browser.app/Contents/MacOS/Brave Browser")
			candidates.append("/Applications/Chromium.app/Contents/MacOS/Chromium")
		_:
			for executable: String in ["google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "microsoft-edge", "brave-browser"]:
				for folder: String in ["/usr/bin", "/usr/local/bin", "/snap/bin"]:
					candidates.append(folder.path_join(executable))
	for candidate in candidates:
		if FileAccess.file_exists(candidate):
			return candidate
	return ""


## Supprime les profils laisses par une session precedente (et tue un navigateur cache
## reste orphelin apres un plantage du jeu).
func _clean_stale_profiles() -> void:
	var root := ProjectSettings.globalize_path("user://hidden_browser")
	var dir := DirAccess.open(root)
	if dir == null:
		return
	for folder in dir.get_directories():
		if folder.is_valid_int() and OS.is_process_running(folder.to_int()) and folder.to_int() != OS.get_process_id():
			continue  # une autre instance du jeu s'en sert
		var pid_file := root.path_join(folder).path_join("larp_browser.pid")
		if FileAccess.file_exists(pid_file):
			var orphan := FileAccess.get_file_as_string(pid_file).to_int()
			if orphan > 0 and OS.is_process_running(orphan):
				OS.kill(orphan)
		_remove_dir(root.path_join(folder))


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(path)


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
