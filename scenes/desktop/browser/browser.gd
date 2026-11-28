class_name Browser
extends VBoxContainer
## "Internet Exploseur" : le faux navigateur. Les recherches et les pages viennent du
## vrai internet (voir WebSearch et HtmlReader), mais tout est reaffiche avec nos
## propres pages : accueil, resultats, article en mode lecture, messages.
##
## Adresses internes :
##   glouglou://accueil, glouglou://recherche?q=...   moteur des experts
##   wiki://accueil, wiki://recherche?q=...           Wikipedia, reserve au larpeur
## Tout le reste est une vraie adresse http(s).

signal page_changed(url: String)

## Langue de la partie -> [region DuckDuckGo, langue BCP 47]. Inconnue : anglais.
const SEARCH_REGIONS := {
	"en": ["us-en", "en-US"], "fr": ["fr-fr", "fr-FR"], "zh_CN": ["cn-zh", "zh-CN"],
	"ru": ["ru-ru", "ru-RU"], "es": ["es-es", "es-ES"], "pt_BR": ["br-pt", "pt-BR"],
	"de": ["de-de", "de-DE"], "ja": ["jp-jp", "ja-JP"], "pl": ["pl-pl", "pl-PL"], "ko": ["kr-kr", "ko-KR"],
}
const GLOUGLOU_HOME := "glouglou://accueil"
const GLOUGLOU_SEARCH := "glouglou://recherche?q="
const WIKI_HOME := "wiki://accueil"
const WIKI_SEARCH := "wiki://recherche?q="

const GLOUGLOU_LOGO := "[color=#3366cc]G[/color][color=#dc3912]l[/color][color=#ff9900]o[/color][color=#3366cc]u[/color][color=#109618]g[/color][color=#dc3912]l[/color][color=#ff9900]o[/color][color=#3366cc]u[/color]"
const WIKI_LOGO := "[color=#222222]Wikipedia[/color]"
## En dessous de cette quantite de texte, on considere que la page est illisible
## (site en JavaScript pur, mur de cookies, page vide).
const MIN_READABLE_TEXT := 300

## Mode du larpeur : Wikipedia est accessible et devient la page d'accueil.
var wikipedia_unlocked := false:
	set(value):
		wikipedia_unlocked = value
		if is_node_ready():
			_apply_branding()
var desktop: Desktop
var current_url := ""
var current_title := ""

var _history: Array[String] = []
var _history_index := -1
var _token := 0
var _cache: Dictionary = {}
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


func _ready() -> void:
	_back.pressed.connect(go_back)
	_forward.pressed.connect(go_forward)
	_reload.pressed.connect(reload)
	_home.pressed.connect(go_home)
	_go.pressed.connect(func() -> void: open_typed(_address.text))
	_address.text_submitted.connect(open_typed)
	_page_home.search_requested.connect(search)
	_page_home.lucky_requested.connect(_feeling_lucky)
	_page_results.search_requested.connect(search)
	_page_results.page_requested.connect(_on_results_page_requested)
	_page_results.link_clicked.connect(navigate)
	_page_article.link_clicked.connect(navigate)
	_apply_branding()
	go_home()


# =============================================================================
# Navigation
# =============================================================================

func home_url() -> String:
	return WIKI_HOME if wikipedia_unlocked else GLOUGLOU_HOME


func go_home() -> void:
	navigate(home_url())


func search(query: String) -> void:
	query = query.strip_edges()
	if query.is_empty():
		return
	navigate(_search_url(query, 0))


## Adresse interne d'une page de resultats (page 0 = la premiere).
func _search_url(query: String, page: int) -> String:
	var url := (WIKI_SEARCH if wikipedia_unlocked else GLOUGLOU_SEARCH) + query.uri_encode()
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
	_token += 1
	var token := _token
	_clear_page_hacks()
	if push_history:
		_history.resize(_history_index + 1)
		_history.append(url)
		_history_index = _history.size() - 1
	_address.text = _display_address(url)
	_update_nav_buttons()
	if url == GLOUGLOU_HOME or url == WIKI_HOME:
		_page_home.focus_query.call_deferred()
		_display(_page_home, url, "Home")
		return
	if _cache.has(url):
		_display_cached(url)
		return
	_set_loading(true, tr("Connecting to %s...") % _display_address(url).left(60))
	if url.begins_with(GLOUGLOU_SEARCH) or url.begins_with(WIKI_SEARCH):
		await _load_search(url)
	elif WebSearch.is_wikipedia(url):
		await _load_wikipedia(url)
	else:
		await _load_web_page(url)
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
	var results: Array[Dictionary] = []
	if on_wikipedia:
		results = await _search.search_wikipedia(query, page)
	else:
		# D'abord le vrai Google, par le navigateur cache. S'il n'est pas disponible ou
		# s'il se braque, on retombe sur le meta-moteur par requetes simples.
		var googled := await HiddenBrowser.search_google(query, page)
		if googled["aborted"]:
			return
		if googled["ok"]:
			results.assign(googled["results"])
			_cache[url] = {
				"kind": "results", "query": query, "page": page, "results": results,
				"notice": "", "has_more": googled["has_more"],
			}
			return
		results = await _search.search(query, page)
	_cache[url] = {
		"kind": "results", "query": query, "page": page, "results": results,
		"notice": _search.last_notice, "has_more": _search.last_has_more,
	}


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
	# D'abord le navigateur cache : il affiche la page comme un vrai navigateur (scripts
	# compris) et on en relit le contenu. Sinon, simple telechargement de la page.
	var read := await HiddenBrowser.read_page(url)
	if read["aborted"]:
		return
	var reached := str(read["url"])
	if read["ok"] and not wikipedia_unlocked and WebSearch.is_wikipedia(reached):
		# Un resultat Google peut mener a Wikipedia : on ne le sait qu'une fois arrive.
		_cache[url] = {
			"kind": "message", "icon": PageMessage.Kind.BLOCKED,
			"title": "Wikipedia is blocked", "body": "Look somewhere else.", "address": reached,
		}
		return
	if read["ok"] and int(read["text_length"]) >= MIN_READABLE_TEXT:
		_cache[url] = {
			"kind": "article", "title": read["title"], "host": HtmlReader.host_of(reached),
			"blocks": read["blocks"], "image": "", "footer": "", "address": reached,
		}
		return
	# Repli : simple telechargement. Si le navigateur cache a au moins suivi la redirection,
	# on telecharge l'adresse reellement atteinte. `url` reste la cle du cache.
	var target := url
	if reached.begins_with("http") and not reached.contains("google."):
		target = reached
	elif url.contains("google.com/goto"):
		_cache[url] = _error_page("Unreadable page", "Try another result.")
		return
	var reply := await _web.fetch(target)
	if not reply["ok"]:
		var code := int(reply["code"])
		_cache[url] = _error_page("Page not found", tr("Error %d") % code if code > 0 else "")
		return
	var content_type := WebClient.header_value(reply["headers"], "content-type")
	if not content_type.is_empty() and content_type.find("html") < 0 and content_type.find("text") < 0:
		_cache[url] = _error_page("Unsupported format", content_type.get_slice(";", 0))
		return
	var page := await _parse_in_thread(reply["body"], target, content_type)
	if int(page.get("text_length", 0)) < MIN_READABLE_TEXT:
		_cache[url] = _error_page("Unreadable page", "Try another result.")
		return
	_cache[url] = {
		"kind": "article", "title": page["title"], "host": HtmlReader.host_of(target),
		"blocks": page["blocks"], "image": "", "footer": "", "address": target if target != url else "",
	}


## Lance l'analyse de la page dans un thread pour ne pas figer le jeu.
func _parse_in_thread(body: PackedByteArray, url: String, content_type: String) -> Dictionary:
	var output := {}
	var task := WorkerThreadPool.add_task(func() -> void:
		output["page"] = HtmlReader.parse(body, url, content_type))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return output.get("page", {})


func _error_page(title: String, body: String) -> Dictionary:
	return {"kind": "message", "icon": PageMessage.Kind.ERROR, "title": title, "body": body}


func _feeling_lucky(query: String) -> void:
	query = query.strip_edges()
	if query.is_empty():
		return
	_token += 1
	var token := _token
	_set_loading(true, tr("Searching..."))
	var results: Array[Dictionary] = []
	if wikipedia_unlocked:
		results = await _search.search_wikipedia(query)
	else:
		results = await _search.search(query)
	if token != _token:
		return
	_set_loading(false)
	for result in results:
		var site := "https://%s/" % str(result.get("host", ""))
		if wikipedia_unlocked or not (WebSearch.is_wikipedia(str(result["url"])) or WebSearch.is_wikipedia(site)):
			navigate(str(result["url"]))
			return
	search(query)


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
			_page_article.show_article(str(entry["title"]), str(entry["host"]), entry["blocks"], str(entry["footer"]), str(entry["image"]))
			_display(_page_article, url, str(entry["title"]))
		"message":
			_page_message.show_message(entry["icon"], str(entry["title"]), str(entry["body"]))
			_display(_page_message, url, str(entry["title"]))


func _display(page: Control, url: String, title: String) -> void:
	for candidate: Control in [_page_home, _page_results, _page_article, _page_message]:
		candidate.visible = candidate == page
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
		for candidate: Control in [_page_home, _page_results, _page_article, _page_message]:
			candidate.visible = candidate == _page_message


func _apply_branding() -> void:
	if wikipedia_unlocked:
		_page_home.set_branding(WIKI_LOGO, "", "Search", "Wikipedia unlocked")
		_page_results.set_branding(WIKI_LOGO)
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


## La page actuellement affichee (accueil, resultats, article ou message).
func get_active_page() -> Control:
	for candidate: Control in [_page_home, _page_results, _page_article, _page_message]:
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
