class_name Browser
extends VBoxContainer
## "Internet Exploseur" : le faux navigateur. Les recherches et les pages viennent du
## vrai internet (voir WebSearch et HtmlReader), mais tout est reaffiche avec nos
## propres pages : accueil, resultats, article en mode lecture, messages.
##
## Adresses internes :
##   glouglou://accueil, glouglou://recherche?q=...   moteur des experts
##   glouglou://images?q=...                          recherche d'images (pour les diapositives)
##   wiki://accueil, wiki://recherche?q=...           Wikipedia, reserve au larpeur
## Tout le reste est une vraie adresse http(s).

signal page_changed(url: String)
## Une navigation commence (lien, recherche, precedent, accueil...) : l'ordinateur partage du
## mode equipes la refait chez les coequipiers (Desktop).
signal navigation_started(url: String)
## Une image des resultats d'images est choisie : elle va dans la diapositive en cours (Desktop).
signal image_picked(url: String, thumb: String)

## Langue de la partie -> [region DuckDuckGo, langue BCP 47]. Inconnue : anglais.
const SEARCH_REGIONS := {
	"en": ["us-en", "en-US"], "fr": ["fr-fr", "fr-FR"], "zh_CN": ["cn-zh", "zh-CN"],
	"ru": ["ru-ru", "ru-RU"], "es": ["es-es", "es-ES"], "pt_BR": ["br-pt", "pt-BR"],
	"de": ["de-de", "de-DE"], "ja": ["jp-jp", "ja-JP"], "pl": ["pl-pl", "pl-PL"], "ko": ["kr-kr", "ko-KR"],
}
const GLOUGLOU_HOME := "glouglou://accueil"
const GLOUGLOU_SEARCH := "glouglou://recherche?q="
const GLOUGLOU_IMAGES := "glouglou://images?q="
## Vignettes au plus sur une page de resultats d'images.
const MAX_IMAGE_RESULTS := 24
const WIKI_HOME := "wiki://accueil"
const WIKI_SEARCH := "wiki://recherche?q="

const GLOUGLOU_LOGO := "[color=#3366cc]G[/color][color=#dc3912]l[/color][color=#ff9900]o[/color][color=#3366cc]u[/color][color=#109618]g[/color][color=#dc3912]l[/color][color=#ff9900]o[/color][color=#3366cc]u[/color]"
const WIKI_LOGO := "[color=#eeeeee]Wikipedia[/color]"
## En dessous de cette quantite de texte, on considere que la page est illisible
## (site en JavaScript pur, mur de cookies, page vide).
const MIN_READABLE_TEXT := 300
## Temps maximal d'analyse d'une page telechargee, en millisecondes.
const PARSE_TIMEOUT_MS := 6000
## Nombre de resultats par page affichee, une fois tries.
const RESULTS_PER_PAGE := 8
## Nombre maximal de demandes au moteur pour remplir une page de resultats.
const MAX_FETCHES_PER_PAGE := 3

## Sites a retirer des resultats (rien a lire) et sites interdits. Voir data/web_filter.tres.
@export var filter: WebFilter
## Mode miroir (console du larpeur, ScreenMirror) : le navigateur ne fait que reafficher
## l'ecran d'un autre joueur (show_remote_page). Pas d'historique, pas de cache, aucune
## requete reseau, pas de hack de page, aucune entree.
@export var remote_view: bool = false

## Sites que les joueurs ont trouves illisibles pendant cette session de jeu : ils ne sont
## plus proposes dans les resultats suivants (partage entre les manches).
static var _dead_hosts: Dictionary = {}
## Adresses de resultats qui n'ont rien donne : retirees des listes de resultats.
static var _dead_urls: Dictionary = {}

## Mode du larpeur : tout internet, Wikipedia compris (retour du test du 2026-12-06 : des
## sujets n'ont pas de page Wikipedia, il cherchait dans le vide).
var wikipedia_unlocked := false:
	set(value):
		wikipedia_unlocked = value
		if is_node_ready():
			_apply_branding()
var desktop: Desktop
var current_url := ""
var current_title := ""
## Connexion coupee (hacks "Unplugged" et "Router crash", voir set_offline).
var offline := false
## Ce qui coupe la connexion en ce moment (raison -> vrai) : elle revient quand plus rien ne la coupe.
var _offline_by: Dictionary = {}

var _history: Array[String] = []
var _history_index := -1
var _token := 0
var _cache: Dictionary = {}
## requete -> reserve de resultats tries { "items", "seen", "next", "more", "google", "notice" }.
var _result_pools: Dictionary = {}
## Analyses de page abandonnees en cours de route : a recuperer en quittant (une tache
## de thread jamais recuperee fait planter le jeu a la fermeture).
var _abandoned_tasks: Array[int] = []
var _page_hacks: Dictionary = {}  ## adresse -> [{ "def": HackDef, "seed": int }]

@onready var page_hack_layer: Control = %PageHackLayer
@onready var scroll: ScrollContainer = %Scroll

@onready var _search: WebSearch = %Search
@onready var _web: WebClient = %Web
@onready var _back: Button = %BackButton
@onready var _forward: Button = %ForwardButton
@onready var _reload: Button = %ReloadButton
@onready var _home: Button = %HomeButton
@onready var _address: LineEdit = %AddressBar
@onready var _go: Button = %GoButton
@onready var _status: Label = %StatusLabel
@onready var _progress: ProgressBar = %LoadingBar
@onready var _page_home: PageHome = %PageHome
@onready var _page_results: PageResults = %PageResults
@onready var _page_article: PageArticle = %PageArticle
@onready var _page_message: PageMessage = %PageMessage
@onready var _page_offline: Control = %PageOffline


func _ready() -> void:
	if remote_view:
		# Les boutons lateraux de la souris ne doivent pas faire naviguer un miroir.
		set_process_input(false)
		_apply_branding()
		_show_only(_page_home)
		return
	_back.pressed.connect(go_back)
	_forward.pressed.connect(go_forward)
	_reload.pressed.connect(reload)
	_home.pressed.connect(go_home)
	_go.pressed.connect(func() -> void: open_typed(_address.text))
	_address.text_submitted.connect(open_typed)
	_page_home.search_requested.connect(search)
	_page_home.images_requested.connect(search_images)
	_page_results.web = _web
	_page_results.image_clicked.connect(image_picked.emit)
	# Depuis une page d'images, la barre de recherche cherche encore des images.
	_page_results.search_requested.connect(func(query: String) -> void:
		if current_url.begins_with(GLOUGLOU_IMAGES):
			search_images(query)
		else:
			search(query))
	_page_results.page_requested.connect(_on_results_page_requested)
	_page_results.link_clicked.connect(navigate)
	_page_article.link_clicked.connect(navigate)
	_apply_branding()
	go_home()


func _exit_tree() -> void:
	for task in _abandoned_tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_abandoned_tasks.clear()


func _input(event: InputEvent) -> void:
	# Boutons lateraux de la souris : page precedente et page suivante, comme dans un
	# vrai navigateur, tant que le curseur est sur la fenetre du navigateur.
	var mouse := event as InputEventMouseButton
	if mouse == null or not mouse.pressed or not is_visible_in_tree():
		return
	if mouse.button_index != MOUSE_BUTTON_XBUTTON1 and mouse.button_index != MOUSE_BUTTON_XBUTTON2:
		return
	if not get_global_rect().has_point(mouse.global_position):
		return
	if mouse.button_index == MOUSE_BUTTON_XBUTTON1:
		go_back()
	else:
		go_forward()
	get_viewport().set_input_as_handled()


# =============================================================================
# Navigation
# =============================================================================

## Adresse recue d'un coequipier (mode equipes) qu'on accepte d'ouvrir : nos pages internes, ou un
## site par son nom de domaine. Pas d'adresse IP ni de nom local : un autre joueur ne doit pas
## pouvoir faire visiter le reseau local de quelqu'un (box, imprimante...).
static func is_shareable_url(url: String) -> bool:
	if url.begins_with("glouglou://") or url.begins_with("wiki://"):
		return true
	if not url.begins_with("https://") and not url.begins_with("http://"):
		return false
	var host := url.get_slice("://", 1).get_slice("/", 0).get_slice("?", 0).get_slice("#", 0)
	host = host.get_slice("@", host.count("@")).get_slice(":", 0).to_lower()  # sans identifiant ni port
	var tld := host.get_slice(".", host.count("."))
	# Le dernier mot doit etre un vrai domaine : ecarte 127.0.0.1, 0x7f.1, [::1], localhost, routeur...
	return host.count(".") >= 1 and tld not in ["localhost", "local", "lan", "internal", "home"] \
		and (tld.is_valid_identifier() or tld.begins_with("xn--"))


func home_url() -> String:
	return GLOUGLOU_HOME


func go_home() -> void:
	navigate(home_url())


func search(query: String) -> void:
	query = query.strip_edges()
	if query.is_empty():
		return
	navigate(_search_url(query, 0))


## Recherche d'images (bouton "Search images" de l'accueil) : des vignettes a mettre dans ses diapositives.
func search_images(query: String) -> void:
	query = query.strip_edges()
	if not query.is_empty():
		navigate(GLOUGLOU_IMAGES + query.uri_encode())


## Adresse interne d'une page de resultats (page 0 = la premiere).
func _search_url(query: String, page: int) -> String:
	var url := GLOUGLOU_SEARCH + query.uri_encode()
	return url if page <= 0 else "%s&p=%d" % [url, page]


func _on_results_page_requested(page: int) -> void:
	var entry: Dictionary = _cache.get(current_url, {})
	if entry.has("query"):
		navigate(_search_url(str(entry["query"]), maxi(page, 0)))


## Ce que le joueur a tape dans la barre d'adresse : une adresse ou une recherche.
func open_typed(text: String) -> void:
	text = text.strip_edges()
	if text.is_empty():
		return
	if text.begins_with("http://") or text.begins_with("https://"):
		navigate(text)
	elif text.find(" ") < 0 and text.find(".") > 0:
		navigate("https://" + text)
	else:
		search(text)


func go_back() -> void:
	if _history_index > 0:
		_history_index -= 1
		navigate(_history[_history_index], false)


func go_forward() -> void:
	if _history_index < _history.size() - 1:
		_history_index += 1
		navigate(_history[_history_index], false)


func reload() -> void:
	if not current_url.is_empty():
		_cache.erase(current_url)
		navigate(current_url, false)


## Retour a l'accueil en oubliant tout l'historique (hack "retour a zero").
func reset() -> void:
	_history.clear()
	_history_index = -1
	go_home()


func navigate(url: String, push_history: bool = true) -> void:
	navigation_started.emit(url)
	_token += 1
	var token := _token
	_clear_page_hacks()
	if push_history:
		_history.resize(_history_index + 1)
		_history.append(url)
		_history_index = _history.size() - 1
	_address.text = _display_address(url)
	_update_nav_buttons()
	if offline:
		# Meme une page deja vue (cache) echoue : precedent et suivant aussi.
		_show_offline(url)
		return
	if url == GLOUGLOU_HOME or url == WIKI_HOME:
		_page_home.focus_query.call_deferred()
		_display(_page_home, url, "Home")
		return
	if _cache.has(url):
		_display_cached(url)
		return
	_set_loading(true, tr("Connecting to %s...") % _display_address(url).left(60))
	if url.begins_with(GLOUGLOU_IMAGES):
		await _load_images(url)
	elif url.begins_with(GLOUGLOU_SEARCH) or url.begins_with(WIKI_SEARCH):
		await _load_search(url)
	elif WebSearch.is_wikipedia(url):
		await _load_wikipedia(url)
	else:
		await _load_web_page(url)
	if _cache.has(url) and not (_cache[url] as Dictionary).has("filtered"):
		# Gros mots masques dans le texte des pages et des resultats (TextFilter), une fois.
		_cache[url] = TextFilter.clean_browser_entry(_cache[url])
		_cache[url]["filtered"] = true
	if token != _token or not _cache.has(url):
		return  # le joueur est deja parti ailleurs
	_set_loading(false)
	_display_cached(url)


## Regle la langue de la recherche sur celle de la partie (celle de l'hote).
func _apply_content_language() -> void:
	var region: Array = SEARCH_REGIONS.get(Game.content_lang, SEARCH_REGIONS["en"])
	var wiki := Game.content_lang.get_slice("_", 0)  # "zh_CN" -> zh.wikipedia.org
	_search.wiki_lang = wiki if Game.content_lang in SEARCH_REGIONS else "en"
	_search.search_region = region[0]
	_web.accept_language = "%s,%s;q=0.9,en;q=0.5" % [region[1], _search.wiki_lang]
	HiddenBrowser.language = region[1]


func _load_search(url: String) -> void:
	_apply_content_language()
	var on_wikipedia := url.begins_with(WIKI_SEARCH)
	var rest := url.substr((WIKI_SEARCH if on_wikipedia else GLOUGLOU_SEARCH).length())
	# La requete est encodee (un "&" y devient "%26") : "&p=" ne peut etre que le numero de page.
	var page := 0
	var page_marker := rest.rfind("&p=")
	if page_marker >= 0 and rest.substr(page_marker + 3).is_valid_int():
		page = int(rest.substr(page_marker + 3))
		rest = rest.substr(0, page_marker)
	var query := rest.uri_decode()
	if on_wikipedia:
		_cache[url] = {
			"kind": "results", "query": query, "page": page, "results": await _search.search_wikipedia(query, page),
			"notice": _search.last_notice, "has_more": _search.last_has_more,
		}
		return
	# Les resultats tries d'une recherche sont mis bout a bout dans une reserve, et chaque
	# page affichee en prend RESULTS_PER_PAGE. Comme le tri retire beaucoup de resultats
	# (videos, reseaux sociaux...), on redemande au moteur tant que la page n'est pas pleine.
	if not _result_pools.has(query):
		_result_pools[query] = {"items": [], "seen": {}, "next": 0, "more": true, "google": true, "notice": ""}
	var pool: Dictionary = _result_pools[query]
	var items: Array = pool["items"]
	var wanted := (page + 1) * RESULTS_PER_PAGE
	var fetches := 0
	while items.size() < wanted and bool(pool["more"]) and fetches < MAX_FETCHES_PER_PAGE:
		fetches += 1
		var batch: Array[Dictionary] = []
		if bool(pool["google"]):
			# D'abord le vrai Google, par le navigateur cache. S'il n'est pas disponible ou
			# s'il se braque, on retombe sur le meta-moteur par requetes simples.
			var googled := await HiddenBrowser.search_google(query, int(pool["next"]))
			if googled["aborted"]:
				return
			if googled["ok"]:
				batch.assign(googled["results"])
				pool["more"] = bool(googled["has_more"])
			elif int(pool["next"]) == 0:
				pool["google"] = false
			else:
				pool["more"] = false
		if not bool(pool["google"]):
			batch = await _search.search(query, int(pool["next"]))
			pool["more"] = _search.last_has_more
			pool["notice"] = _search.last_notice
		pool["next"] = int(pool["next"]) + 1
		for result in _keep_readable(batch):
			var key := "%s|%s" % [str(result.get("host", "")), str(result.get("title", ""))]
			if not (pool["seen"] as Dictionary).has(key):
				(pool["seen"] as Dictionary)[key] = true
				items.append(result)
	var shown: Array[Dictionary] = []
	shown.assign(items.slice(page * RESULTS_PER_PAGE, wanted))
	_cache[url] = {
		"kind": "results", "query": query, "page": page, "results": shown,
		"notice": str(pool["notice"]) if shown.is_empty() else "",
		"has_more": items.size() > wanted or bool(pool["more"]),
	}


## Retire des resultats les sites interdits, ceux ou il n'y a rien a lire (videos, reseaux
## sociaux, boutiques...) et ceux que les joueurs ont deja trouves illisibles.
func _keep_readable(results: Array[Dictionary]) -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	for result in (filter.clean_results(results, _dead_hosts) if filter != null else results):
		if not _dead_urls.has(str(result.get("url", ""))):
			kept.append(result)
	return kept


## Cette adresse n'a rien donne : elle disparait des resultats deja affiches, et de ceux a
## venir. `whole_site` : tout le site est inutilisable (mur de cookies, acces refuse).
func _mark_unreadable(url: String, reached: String, whole_site: bool) -> void:
	_dead_urls[url] = true
	var host := HtmlReader.host_of(reached)
	if whole_site and not host.is_empty() and not host.contains("google."):
		_dead_hosts[host] = true
	for pool: Dictionary in _result_pools.values():
		var kept: Array[Dictionary] = []
		kept.assign(pool["items"])
		pool["items"] = Array(_keep_readable(kept))
	for key: String in _cache:
		var entry: Dictionary = _cache[key]
		if str(entry.get("kind", "")) == "results":
			var results: Array[Dictionary] = []
			results.assign(entry["results"])
			entry["results"] = _keep_readable(results)


func _load_wikipedia(url: String) -> void:
	if not wikipedia_unlocked:
		_cache[url] = {
			"kind": "message", "icon": PageMessage.Kind.BLOCKED,
			"title": "Wikipedia is blocked",
			"body": "Look somewhere else.",
		}
		return
	var article := await _search.fetch_wikipedia_article(url)
	if not article.get("ok", false):
		_cache[url] = _error_page("Wikipedia is not responding", "")
		return
	_cache[url] = {
		"kind": "article", "title": article["title"], "host": HtmlReader.host_of(url),
		"blocks": article["blocks"], "image": article["image"],
		"footer": "Source: Wikipedia (CC BY-SA 4.0)",
	}


func _load_web_page(url: String) -> void:
	if not url.begins_with("http://") and not url.begins_with("https://"):
		push_warning("Navigateur : adresse sans protocole ignoree (%s)" % url.left(120))
		_cache[url] = _error_page("Page not found", "")
		return
	# Adresse tapee a la main ou lien dans un article : les sites interdits ne s'ouvrent
	# jamais, et on ne perd pas de temps sur ceux ou il n'y a rien a lire.
	if _refuse(url, url):
		return
	# D'abord le navigateur cache : il affiche la page comme un vrai navigateur (scripts
	# compris) et on en relit le contenu. Sinon, simple telechargement de la page.
	var started := Time.get_ticks_msec()
	var read := await HiddenBrowser.read_page(url)
	if read["aborted"]:
		return
	var reached := str(read["url"])
	_log_read(reached, started, read)
	if read["ok"] and not wikipedia_unlocked and WebSearch.is_wikipedia(reached):
		# Un resultat Google peut mener a Wikipedia : on ne le sait qu'une fois arrive.
		_cache[url] = {
			"kind": "message", "icon": PageMessage.Kind.BLOCKED,
			"title": "Wikipedia is blocked", "body": "Look somewhere else.", "address": reached,
		}
		return
	# Un resultat Google ne dit pas toujours ou il mene : on reverifie une fois arrive.
	if read["ok"] and _refuse(url, reached):
		return
	var wall := str(read.get("wall", ""))
	if read["ok"] and wall.is_empty() and int(read["text_length"]) >= MIN_READABLE_TEXT:
		# Le grand titre de la page est plus propre que celui de l'onglet ("X | Site | Fandom").
		var headline := str(read.get("headline", ""))
		_cache[url] = {
			"kind": "article", "title": headline if headline.length() >= 3 else read["title"],
			"host": HtmlReader.host_of(reached), "blocks": read["blocks"], "image": "", "footer": "",
			"address": reached, "nav": read.get("nav", []),
		}
		return
	if wall == "consent":
		# Le site a servi son mur de cookies a la place de la page : rien a en tirer.
		_cache[url] = _unreadable_page(url, reached, true)
		return
	# Repli : simple telechargement. Si le navigateur cache a au moins suivi la redirection,
	# on telecharge l'adresse reellement atteinte. `url` reste la cle du cache.
	var target := url
	if reached.begins_with("http") and not reached.contains("google."):
		target = reached
	elif WebFilter.is_search_redirect(url):
		_cache[url] = _unreadable_page(url, "", false)
		return
	var reply := await _web.fetch(WebFilter.safe_search_url(target))  # moteur de recherche : recherche sure
	if not reply["ok"]:
		var code := int(reply["code"])
		_mark_unreadable(url, target, code == 401 or code == 403 or code == 429)
		_cache[url] = _error_page("Page not found", tr("Error %d") % code if code > 0 else "")
		return
	var content_type := WebClient.header_value(reply["headers"], "content-type")
	if not content_type.is_empty() and content_type.find("html") < 0 and content_type.find("text") < 0:
		_mark_unreadable(url, target, false)
		_cache[url] = _error_page("Unsupported format", content_type.get_slice(";", 0))
		return
	var page := await _parse_in_thread(reply["body"], target, content_type)
	print("[web] repli HTTP %s : %d ms, %d blocs, %d caracteres" % [HtmlReader.host_of(target),
		Time.get_ticks_msec() - started, (page.get("blocks", []) as Array).size(), int(page.get("text_length", 0))])
	if int(page.get("text_length", 0)) < MIN_READABLE_TEXT:
		_cache[url] = _unreadable_page(url, target, wall == "blocked")
		return
	_cache[url] = {
		"kind": "article", "title": page["title"], "host": HtmlReader.host_of(target),
		"blocks": page["blocks"], "image": "", "footer": "", "address": target if target != url else "",
	}


## Si `address` mene a un site interdit ou sans rien a lire, range la page de refus dans
## le cache (sous la cle `url`) et renvoie vrai.
func _refuse(url: String, address: String) -> bool:
	if filter == null or not address.begins_with("http"):
		return false
	match filter.check_url(address):
		WebFilter.Verdict.BLOCKED:
			_dead_urls[url] = true
			_cache[url] = {"kind": "message", "icon": PageMessage.Kind.BLOCKED, "title": "Blocked site", "body": ""}
			return true
		WebFilter.Verdict.UNREADABLE:
			_cache[url] = _unreadable_page(url, address, false)
			return true
	return false


## Page "illisible", et l'adresse est retiree des resultats (voir _mark_unreadable).
func _unreadable_page(url: String, reached: String, whole_site: bool) -> Dictionary:
	_mark_unreadable(url, reached, whole_site)
	return _error_page("Unreadable page", "Try another result.")


## Lance l'analyse de la page dans un thread pour ne pas figer le jeu. Renvoie {} si
## l'analyse depasse PARSE_TIMEOUT_MS (page enorme) : elle finira seule, sans personne.
func _parse_in_thread(body: PackedByteArray, url: String, content_type: String) -> Dictionary:
	var output := {}
	var task := WorkerThreadPool.add_task(func() -> void:
		output["page"] = HtmlReader.parse(body, url, content_type))
	var deadline := Time.get_ticks_msec() + PARSE_TIMEOUT_MS
	while not WorkerThreadPool.is_task_completed(task):
		if Time.get_ticks_msec() > deadline:
			_abandoned_tasks.append(task)
			return {}
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return output.get("page", {})


## Une ligne par page lue dans le journal du jeu (godot.log) : de quoi retrouver les sites
## lents, vides ou bloques apres une partie.
func _log_read(reached: String, started: int, read: Dictionary) -> void:
	var images := 0
	for block: Dictionary in read.get("blocks", []):
		if str(block.get("type", "")) == "img":
			images += 1
	var verdict := "ok" if read["ok"] else "echec"
	if not str(read.get("wall", "")).is_empty():
		verdict = str(read["wall"])
	print("[web] %s : %s, %d ms, %d blocs, %d images, %d caracteres" % [HtmlReader.host_of(reached), verdict,
		Time.get_ticks_msec() - started, (read.get("blocks", []) as Array).size(), images, int(read.get("text_length", 0))])


func _error_page(title: String, body: String) -> Dictionary:
	return {"kind": "message", "icon": PageMessage.Kind.ERROR, "title": title, "body": body}


func _load_images(url: String) -> void:
	_apply_content_language()
	var query := url.substr(GLOUGLOU_IMAGES.length()).uri_decode()
	var reply := await _web.fetch(SubjectImageFetcher.bing_images_url(query))
	var images: Array[Dictionary] = []
	if reply["ok"]:
		images = SubjectImageFetcher.parse_bing_images((reply["body"] as PackedByteArray).get_string_from_utf8())
	_cache[url] = {"kind": "images", "query": query, "images": images.slice(0, MAX_IMAGE_RESULTS)}


# =============================================================================
# Affichage
# =============================================================================

func _display_cached(url: String) -> void:
	var entry: Dictionary = _cache[url]
	match str(entry["kind"]):
		"results":
			var results: Array[Dictionary] = []
			results.assign(entry["results"])
			_page_results.show_results(str(entry["query"]), results, str(entry.get("notice", "")),
				int(entry.get("page", 0)), bool(entry.get("has_more", false)))
			_display(_page_results, url, "Search: %s" % str(entry["query"]))
		"article":
			_page_article.show_article(str(entry["title"]), str(entry["host"]), entry["blocks"], str(entry["footer"]),
				str(entry["image"]), entry.get("nav", []), str(entry.get("address", url)))
			_display(_page_article, url, str(entry["title"]))
		"images":
			_page_results.show_images(str(entry["query"]), entry["images"])
			_display(_page_results, url, "Images: %s" % str(entry["query"]))
		"message":
			_page_message.show_message(entry["icon"], str(entry["title"]), str(entry["body"]))
			_display(_page_message, url, str(entry["title"]))


func _display(page: Control, url: String, title: String) -> void:
	_show_only(page)
	scroll.set_deferred("scroll_vertical", 0)
	current_url = url
	current_title = title
	# Adresse reellement atteinte (les liens des resultats Google sont des redirections).
	var reached := str((_cache.get(url, {}) as Dictionary).get("address", ""))
	if not reached.is_empty():
		_address.text = reached
	_status.text = "Done"
	_progress.visible = false
	for entry: Dictionary in _page_hacks.get(url, []):
		_spawn_page_hack(entry["def"], int(entry["seed"]))
	page_changed.emit(url)


func _set_loading(loading: bool, status: String = "") -> void:
	_progress.visible = loading
	if loading:
		_status.text = status
		_page_message.show_message(PageMessage.Kind.LOADING, "Loading...", "")
		_show_only(_page_message)


func _show_only(page: Control) -> void:
	for candidate: Control in [_page_home, _page_results, _page_article, _page_message, _page_offline]:
		candidate.visible = candidate == page


# =============================================================================
# Ecran reconstruit chez le larpeur (voir ScreenState et ScreenMirror)
# =============================================================================

## Ce que montre le navigateur, pour ScreenState.make_page : "kind", "address", "query"
## et les champs de la page affichee (ceux du cache, non copies : ne pas les modifier).
func get_screen_view() -> Dictionary:
	var view: Dictionary = {}
	var page := get_active_page()
	if is_loading():
		view["kind"] = "loading"
	elif page == _page_home:
		view["kind"] = "home"
		view["query"] = _page_home.get_query()
	elif page == _page_offline:
		view["kind"] = "offline"
	else:
		view = (_cache.get(current_url, {}) as Dictionary).duplicate()
		if view.get("kind") == "images":  # le miroir n'affiche pas d'images : la recherche, sans resultats
			view = {"kind": "results", "query": view["query"], "results": []}
		if view.is_empty():
			view["kind"] = "home"
	view["address"] = _address.text
	return view


## (mode miroir) affiche une page recue, deja nettoyee par ScreenState.clean_page.
func show_remote_page(page: Dictionary) -> void:
	_address.text = str(page.get("address", ""))
	_progress.visible = false
	_status.text = "Done"
	match int(page.get("kind", ScreenState.PageKind.HOME)):
		ScreenState.PageKind.RESULTS:
			_page_results.show_results(str(page.get("query", "")), ScreenState.results_of(page))
			_show_only(_page_results)
		ScreenState.PageKind.ARTICLE:
			_page_article.show_article(str(page.get("title", "")), str(page.get("host", "")), ScreenState.blocks_of(page), "")
			_show_only(_page_article)
		ScreenState.PageKind.MESSAGE:
			_page_message.show_message(int(page.get("icon", 0)) as PageMessage.Kind, str(page.get("title", "")), str(page.get("body", "")))
			_show_only(_page_message)
		ScreenState.PageKind.LOADING:
			_set_loading(true, tr("Loading..."))
		ScreenState.PageKind.OFFLINE:
			_status.text = "Offline"
			_show_only(_page_offline)
		_:
			_page_home.set_query(str(page.get("query", "")))
			_show_only(_page_home)


func _apply_branding() -> void:
	if wikipedia_unlocked:
		_page_home.set_branding(GLOUGLOU_LOGO, "", "Search", "Wikipedia unlocked")
		_page_results.set_branding(GLOUGLOU_LOGO)
	else:
		_page_home.set_branding(GLOUGLOU_LOGO, "", "Search", "Wikipedia is blocked")
		_page_results.set_branding(GLOUGLOU_LOGO)


func _display_address(url: String) -> String:
	# Lien de resultat Google pas encore suivi : on n'affiche pas son adresse technique.
	if url.contains("google.com/goto") or url.contains("google.com/url?"):
		return "glouglou.com/link"
	if url == GLOUGLOU_HOME:
		return "glouglou.com"
	if url == WIKI_HOME:
		return "http://%s.wikipedia.org" % _search.wiki_lang
	if url.begins_with(GLOUGLOU_IMAGES):
		return "glouglou.com/images?q=" + url.substr(GLOUGLOU_IMAGES.length())
	if url.begins_with(GLOUGLOU_SEARCH):
		return "glouglou.com/search?q=" + url.substr(GLOUGLOU_SEARCH.length())
	if url.begins_with(WIKI_SEARCH):
		return "http://%s.wikipedia.org/search?q=" % _search.wiki_lang + url.substr(WIKI_SEARCH.length())
	return url


func _update_nav_buttons() -> void:
	_back.disabled = _history_index <= 0
	_forward.disabled = _history_index >= _history.size() - 1


# =============================================================================
# Pour les hacks
# =============================================================================

func is_loading() -> bool:
	return _progress.visible


## Coupe (ou rend) la connexion pour `reason` (un hack ; un autre peut encore la couper). Coupee : toute navigation tombe sur la
## page hors ligne, meme vers une page deja vue ; la page deja affichee reste utilisable,
## mais celle qui etait en train de charger echoue. Rendue : la page hors ligne affichee se
## recharge seule, comme dans un vrai navigateur.
func set_offline(value: bool, reason: StringName = &"unplugged") -> void:
	if value:
		_offline_by[reason] = true
	else:
		_offline_by.erase(reason)
	if offline == not _offline_by.is_empty():
		return
	offline = not _offline_by.is_empty()
	if offline and is_loading():
		_token += 1  # le chargement en cours n'arrivera jamais
		_show_offline(_history[_history_index] if _history_index >= 0 else current_url)
	elif not offline and _page_offline.visible and not current_url.is_empty():
		# En differe : si le bureau entier est en train de partir (fin de manche), rien ne charge.
		navigate.call_deferred(current_url, false)


func _show_offline(url: String) -> void:
	_show_only(_page_offline)
	scroll.set_deferred("scroll_vertical", 0)
	current_url = url
	current_title = "No internet"
	_address.text = _display_address(url)
	_status.text = "Offline"
	_progress.visible = false
	page_changed.emit(url)


## La page actuellement affichee (accueil, resultats, article, message ou hors ligne).
func get_active_page() -> Control:
	for candidate: Control in [_page_home, _page_results, _page_article, _page_message, _page_offline]:
		if candidate.visible:
			return candidate
	return _page_home


## Les blocs de contenu visibles de la page affichee : lignes de resultats, ou titre,
## paragraphes et images d'un article. Les blocs de texte d'un article sont des PageBlock.
func get_page_blocks() -> Array[Control]:
	var page := get_active_page()
	if page == _page_article:
		return _page_article.get_blocks()
	if page == _page_results:
		return _page_results.get_rows()
	var blocks: Array[Control] = []
	for child: Control in page.get_children():
		if child.visible:
			blocks.append(child)
	return blocks


## Colle un hack de page a l'adresse affichee. Il reviendra a chaque visite de cette adresse.
func add_page_hack(definition: HackDef, hack_seed: int) -> void:
	if not _page_hacks.has(current_url):
		_page_hacks[current_url] = []
	(_page_hacks[current_url] as Array).append({"def": definition, "seed": hack_seed})
	_spawn_page_hack(definition, hack_seed)


func _spawn_page_hack(definition: HackDef, hack_seed: int) -> void:
	if definition.scene == null:
		return
	var effect := definition.scene.instantiate() as HackEffect
	if effect == null:
		return
	effect.setup(desktop, self, definition, hack_seed)
	page_hack_layer.add_child(effect)


func _clear_page_hacks() -> void:
	for effect in page_hack_layer.get_children():
		if effect is HackEffect:
			(effect as HackEffect).finish()
		else:
			effect.queue_free()


## Oublie les pages Wikipedia deja lues : quand la cle USB est retiree, revenir en arriere
## ne doit pas les rouvrir.
func forget_wikipedia() -> void:
	for url: String in _cache.keys():
		if WebSearch.is_wikipedia(url):
			_cache.erase(url)
