class_name WebSearch
extends Node
## Recherche sur le vrai internet pour le faux navigateur.
##
## Deux services :
##   - `search` : moteur generaliste, pour les experts.
##   - `search_wikipedia` / `fetch_wikipedia_article` : API officielle de Wikipedia.
##
## `search` est un meta-moteur : il interroge plusieurs sources EN MEME TEMPS et melange
## leurs resultats, pour qu'il y ait toujours de quoi lire meme quand une source se braque.
##   - `relay_url` s'il est renseigne : un petit serveur a nous qui interroge une vraie API
##     de recherche. C'est la solution a viser pour la sortie du jeu, et quand il repond
##     on n'utilise que lui.
##   - DuckDuckGo et Brave Search (pages HTML sans JavaScript) : les deux seuls moteurs qui
##     repondent correctement a un programme. Ils bloquent si on enchaine trop vite : une
##     source bloquee est mise au repos `engine_cooldown` secondes.
##   - Les actualites de Bing (flux RSS) : toujours disponible, mais ce sont des articles
##     de presse. (La recherche web de Bing, elle, ne garde que le premier mot.)
##   - Vikidia, encyclopedie pour les 8-13 ans, par son API : filet de secours.
##   - Wikipedia, par son API (ouverte a tous depuis le playtest du 2026-12-18) : rapide et sure.
## On n'attend pas la source la plus lente : passe `early_wait` secondes avec au moins
## `early_results` resultats (ou `max_wait` dans tous les cas), on montre ce qui est arrive.
##
## Tous les resultats ont le meme format : { "title", "url", "host", "snippet" }.
## Les pages suivantes se demandent avec `page` (0 = premiere page).

## Adresse d'un relais de recherche maison (optionnel). Le jeu appelle
## `<relay_url>?q=<requete>&lang=<langue>&page=<n>` et attend du JSON :
## { "results": [ { "title": "...", "url": "...", "snippet": "..." } ], "has_more": true }
@export var relay_url: String = ""
## Edition de Wikipedia et de Vikidia utilisee (code de langue).
@export var wiki_lang: String = "en"
## Region des resultats (format "langue-pays", ex. "fr-fr").
@export var search_region: String = "us-en"
## Temps de repos d'un moteur qui vient de bloquer (captcha, erreur 429), en secondes.
@export var engine_cooldown: float = 60.0
## Nombre maximal de resultats affiches sur une page.
@export var max_results: int = 30
## Attente des sources (secondes) : au plus max_wait ; des early_wait, si early_results
## resultats sont deja la, on n'attend plus les retardataires.
@export var early_wait: float = 1.5
@export var early_results: int = 8
@export var max_wait: float = 5.0

## Message a montrer au joueur avec les derniers resultats (vide si tout va bien).
var last_notice := ""
## Vrai s'il existe probablement une page suivante pour la derniere recherche.
var last_has_more := false

var _web := WebClient.new()
var _blocked_until: Dictionary = {}  ## nom du moteur -> instant (ms) ou on le reessaie
var _ddg_next_forms: Dictionary = {}  ## "requete|page" -> corps du formulaire de cette page


func _ready() -> void:
	add_child(_web)


func search(query: String, page: int = 0) -> Array[Dictionary]:
	last_notice = ""
	last_has_more = false
	if not relay_url.is_empty():
		var relayed := await _search_relay(query, page)
		if not relayed.is_empty():
			return relayed
	# Toutes les sources partent en meme temps ; les retardataires sont laissees (voir early_wait).
	var buckets: Array = [[], [], [], [], []]
	var pending := [0]
	_collect(buckets, 0, pending, _search_mediawiki.bind("https://%s.wikipedia.org" % wiki_lang, query, page))
	_collect(buckets, 1, pending, _search_duckduckgo.bind(query, page))
	_collect(buckets, 2, pending, _search_brave.bind(query, page))
	if page == 0:
		_collect(buckets, 3, pending, _search_bing_news.bind(query))
	_collect(buckets, 4, pending, _search_mediawiki.bind("https://%s.vikidia.org" % wiki_lang, query, page))
	var started := Time.get_ticks_msec()
	while pending[0] > 0:
		var waited := (Time.get_ticks_msec() - started) / 1000.0
		var arrived := 0
		for bucket: Array in buckets:
			arrived += bucket.size()
		if waited >= max_wait or (waited >= early_wait and arrived >= early_results):
			break
		await get_tree().process_frame
	# Copie : une source en retard qui repond apres coup ne touche plus a ce qu'on affiche.
	buckets = buckets.duplicate(true)
	var web_count: int = (buckets[1] as Array).size() + (buckets[2] as Array).size()
	var results := _merge(buckets)
	last_has_more = last_has_more or web_count >= 8
	if results.is_empty():
		last_notice = "Glouglou is overloaded. Try again in a moment."
	return results


## Lance une source sans l'attendre et range sa reponse dans `buckets[index]`.
func _collect(buckets: Array, index: int, pending: Array, source: Callable) -> void:
	pending[0] += 1
	buckets[index] = await source.call()
	pending[0] -= 1


## Melange les reponses : un resultat de chaque source a tour de role, sans doublon.
func _merge(buckets: Array) -> Array[Dictionary]:
	var merged: Array[Dictionary] = []
	var seen := {}
	var rank := 0
	var added := true
	while added and merged.size() < max_results:
		added = false
		for bucket: Array in buckets:
			if rank >= bucket.size():
				continue
			added = true
			var result: Dictionary = bucket[rank]
			var key := str(result["url"]).trim_prefix("https://").trim_prefix("http://").trim_prefix("www.").trim_suffix("/").to_lower()
			if not seen.has(key) and merged.size() < max_results:
				seen[key] = true
				merged.append(result)
		rank += 1
	return merged


func _is_blocked(engine: String) -> bool:
	return Time.get_ticks_msec() < int(_blocked_until.get(engine, 0))


func _block(engine: String) -> void:
	_blocked_until[engine] = Time.get_ticks_msec() + int(engine_cooldown * 1000.0)


# --- Relais maison ----------------------------------------------------------------------

func _search_relay(query: String, page: int) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var separator := "&" if relay_url.contains("?") else "?"
	var reply := await _web.fetch("%s%sq=%s&lang=%s&page=%d" % [relay_url, separator, query.uri_encode(), wiki_lang, page])
	if not reply["ok"]:
		return results
	var parsed: Variant = JSON.parse_string((reply["body"] as PackedByteArray).get_string_from_utf8())
	if not parsed is Dictionary:
		return results
	for entry: Variant in (parsed as Dictionary).get("results", []):
		if entry is Dictionary and str(entry.get("url", "")).begins_with("http"):
			results.append(_make_result(str(entry.get("title", "")), str(entry["url"]), str(entry.get("snippet", ""))))
	last_has_more = bool((parsed as Dictionary).get("has_more", results.size() >= 10))
	return results


# --- DuckDuckGo (version HTML sans JavaScript) ---------------------------------------------

func _search_duckduckgo(query: String, page: int) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if _is_blocked("duckduckgo"):
		return results
	# La page suivante se demande en renvoyant le formulaire "Next" de la page d'avant.
	var form := ""
	if page > 0:
		form = str(_ddg_next_forms.get("%s|%d" % [query, page], ""))
		if form.is_empty():
			return results
	var reply: Dictionary
	if form.is_empty():
		# kp=1 : filtre strict des contenus pour adultes.
		reply = await _web.fetch("https://html.duckduckgo.com/html/?q=%s&kl=%s&kp=1" % [query.uri_encode(), search_region])
	else:
		reply = await _web.fetch("https://html.duckduckgo.com/html/", 10.0, 3_000_000, form)
	var html := (reply["body"] as PackedByteArray).get_string_from_utf8()
	if int(reply["code"]) == 202 or html.contains("anomaly-modal") or html.contains("challenge-form"):
		_block("duckduckgo")
		return results
	if not reply["ok"]:
		return results
	var title_pattern := RegEx.create_from_string("(?is)<a[^>]*class=\"result__a\"[^>]*href=\"([^\"]*)\"[^>]*>(.*?)</a>")
	var snippet_pattern := RegEx.create_from_string("(?is)<a[^>]*class=\"result__snippet\"[^>]*>(.*?)</a>")
	# Chaque resultat est un bloc "result results_links".
	var chunks := html.split("class=\"result results_links")
	for i in range(1, chunks.size()):
		var chunk := chunks[i]
		var ad_marker := chunk.find("result--ad")
		if ad_marker >= 0 and ad_marker < 200:
			continue
		var title_match := title_pattern.search(chunk)
		if title_match == null:
			continue
		var url := _decode_duckduckgo_link(title_match.get_string(1))
		if url.is_empty():
			continue
		var snippet_match := snippet_pattern.search(chunk)
		results.append(_make_result(
			HtmlReader.to_plain_text(title_match.get_string(2)), url,
			HtmlReader.to_plain_text(snippet_match.get_string(1)) if snippet_match != null else ""))
	var next_form := _duckduckgo_next_form(html)
	if not next_form.is_empty():
		_ddg_next_forms["%s|%d" % [query, page + 1]] = next_form
		last_has_more = true
	return results


## Corps du formulaire "Next" d'une page de resultats DuckDuckGo, ou "" s'il n'y en a pas.
func _duckduckgo_next_form(html: String) -> String:
	var form_pattern := RegEx.create_from_string("(?is)<form[^>]*action=\"/html/\"[^>]*>(.*?)</form>")
	var field_pattern := RegEx.create_from_string("(?is)<input[^>]*type=\"hidden\"[^>]*name=\"([^\"]*)\"[^>]*value=\"([^\"]*)\"")
	for form_match in form_pattern.search_all(html):
		var inner := form_match.get_string(1)
		if inner.find("name=\"s\"") < 0 or inner.find("name=\"vqd\"") < 0:
			continue
		var is_previous := false
		var pairs := PackedStringArray()
		for field in field_pattern.search_all(inner):
			var field_name := field.get_string(1)
			var value := HtmlReader.decode_entities(field.get_string(2))
			pairs.append("%s=%s" % [field_name.uri_encode(), value.uri_encode()])
		# Le formulaire "Previous" a la meme forme : on le reconnait a son bouton.
		is_previous = inner.to_lower().find("value=\"previous\"") >= 0
		if not is_previous and not pairs.is_empty():
			var body := "&".join(pairs)
			return body if body.contains("kl=") else "%s&kl=%s" % [body, search_region]
	return ""


## Les liens DuckDuckGo passent par une redirection : //duckduckgo.com/l/?uddg=<adresse encodee>&rut=...
func _decode_duckduckgo_link(href: String) -> String:
	href = href.replace("&amp;", "&")
	var marker := href.find("uddg=")
	if marker < 0:
		return href if href.begins_with("http") and href.find("duckduckgo.com") < 0 else ""
	var encoded := href.substr(marker + 5)
	var end := encoded.find("&")
	if end >= 0:
		encoded = encoded.substr(0, end)
	var url := encoded.uri_decode()
	return url if url.begins_with("http") else ""


# --- Brave Search (page HTML) -----------------------------------------------------------------

func _search_brave(query: String, page: int) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if _is_blocked("brave") or page > 9:
		return results
	var url := "https://search.brave.com/search?q=%s&source=web&safesearch=strict" % query.uri_encode()
	if page > 0:
		url += "&offset=%d&spellcheck=0" % page
	var reply := await _web.fetch(url)
	if not reply["ok"]:
		if int(reply["code"]) == 429 or int(reply["code"]) == 403:
			_block("brave")
		return results
	var html := (reply["body"] as PackedByteArray).get_string_from_utf8()
	var link_pattern := RegEx.create_from_string("(?is)<a[^>]*href=\"(https?://[^\"]+)\"")
	var title_pattern := RegEx.create_from_string("(?is)class=\"title[^\"]*\"[^>]*>(.*?)</div>")
	var snippet_pattern := RegEx.create_from_string("(?is)class=\"(?:content|snippet-description)[^\"]*\"[^>]*>(.*?)</div>")
	# Chaque resultat web est un bloc marque data-type="web".
	var chunks := html.split("data-type=\"web\"")
	for i in range(1, chunks.size()):
		var chunk := chunks[i].left(6000)
		var link_match := link_pattern.search(chunk)
		var title_match := title_pattern.search(chunk)
		if link_match == null or title_match == null:
			continue
		var target := HtmlReader.decode_entities(link_match.get_string(1))
		if HtmlReader.host_of(target).ends_with("brave.com"):
			continue
		var snippet_match := snippet_pattern.search(chunk)
		results.append(_make_result(
			HtmlReader.to_plain_text(title_match.get_string(1)), target,
			HtmlReader.to_plain_text(snippet_match.get_string(1)) if snippet_match != null else ""))
	return results


# --- Actualites de Bing (flux RSS) --------------------------------------------------------------

func _search_bing_news(query: String) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var reply := await _web.fetch("https://www.bing.com/news/search?q=%s&format=rss&setlang=%s&adlt=strict" % [query.uri_encode(), wiki_lang])
	if not reply["ok"]:
		return results
	var xml := (reply["body"] as PackedByteArray).get_string_from_utf8()
	var item_pattern := RegEx.create_from_string("(?is)<item>(.*?)</item>")
	for item in item_pattern.search_all(xml):
		var inner := item.get_string(1)
		var url := _bing_news_target(HtmlReader.decode_entities(_xml_field(inner, "link")))
		if url.is_empty():
			continue
		results.append(_make_result(
			HtmlReader.to_plain_text(HtmlReader.decode_entities(_xml_field(inner, "title"))), url,
			HtmlReader.to_plain_text(HtmlReader.decode_entities(_xml_field(inner, "description")))))
	return results


func _xml_field(xml: String, tag: String) -> String:
	var found := RegEx.create_from_string("(?is)<%s>(.*?)</%s>" % [tag, tag]).search(xml)
	if found == null:
		return ""
	return found.get_string(1).replace("<![CDATA[", "").replace("]]>", "").strip_edges()


## Les liens du flux passent par un compteur de clics : ...apiclick.aspx?...&url=<adresse encodee>&...
func _bing_news_target(link: String) -> String:
	var marker := link.find("url=")
	if link.find("bing.com") < 0 or marker < 0:
		return link if link.begins_with("http") else ""
	var encoded := link.substr(marker + 4)
	var end := encoded.find("&")
	if end >= 0:
		encoded = encoded.substr(0, end)
	var url := encoded.uri_decode()
	# L'adresse est parfois encodee deux fois ("https%3a%2f%2f...") : on decode encore.
	for i in 2:
		if url.containsn("%3a%2f%2f"):
			url = url.uri_decode()
	return url if url.begins_with("http://") or url.begins_with("https://") else ""


# --- Wikis (API MediaWiki) -------------------------------------------------------------------

func search_wikipedia(query: String, page: int = 0) -> Array[Dictionary]:
	last_notice = ""
	last_has_more = false
	var results := await _search_mediawiki("https://%s.wikipedia.org" % wiki_lang, query, page, true)
	if results.is_empty():
		last_notice = "No results"
	return results


## Recherche sur un site MediaWiki (Wikipedia, Vikidia...). `site` : "https://fr.wikipedia.org".
## `sets_has_more` : cette source decide a elle seule s'il y a une page suivante.
func _search_mediawiki(site: String, query: String, page: int = 0, sets_has_more: bool = false) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var reply := await _web.fetch(
		"%s/w/api.php?action=query&format=json&list=search&srlimit=10&sroffset=%d&srsearch=%s"
		% [site, page * 10, query.uri_encode()])
	if not reply["ok"]:
		return results
	var parsed: Variant = JSON.parse_string((reply["body"] as PackedByteArray).get_string_from_utf8())
	if not parsed is Dictionary:
		return results
	for entry: Dictionary in (parsed as Dictionary).get("query", {}).get("search", []):
		var title := str(entry.get("title", ""))
		var url := "%s/wiki/%s" % [site, title.replace(" ", "_").uri_encode()]
		results.append(_make_result(title, url, HtmlReader.to_plain_text(str(entry.get("snippet", "")))))
	if sets_has_more:
		last_has_more = (parsed as Dictionary).has("continue")
	return results


## Article Wikipedia en blocs lisibles.
## Renvoie { "ok", "title", "blocks", "image": url de l'illustration ou "" }.
func fetch_wikipedia_article(url: String) -> Dictionary:
	var marker := url.find("/wiki/")
	if marker < 0:
		return {"ok": false}
	var title := url.substr(marker + 6).uri_decode().replace("_", " ")
	var fragment := title.find("#")
	if fragment >= 0:
		title = title.substr(0, fragment)
	var reply := await _web.fetch(
		"https://%s/w/api.php?action=query&format=json&redirects=1&prop=extracts|pageimages&explaintext=1&exsectionformat=wiki&piprop=thumbnail&pithumbsize=480&titles=%s"
		% [_full_host(url), title.uri_encode()])
	if not reply["ok"]:
		return {"ok": false}
	var parsed: Variant = JSON.parse_string((reply["body"] as PackedByteArray).get_string_from_utf8())
	if not parsed is Dictionary:
		return {"ok": false}
	var pages: Dictionary = (parsed as Dictionary).get("query", {}).get("pages", {})
	for page: Dictionary in pages.values():
		var extract := str(page.get("extract", ""))
		if extract.is_empty():
			continue
		return {
			"ok": true,
			"title": str(page.get("title", title)),
			"blocks": HtmlReader.parse_wiki_extract(extract),
			"image": str(page.get("thumbnail", {}).get("source", "")),
		}
	return {"ok": false}


## Vrai pour Wikipedia et ses miroirs directs (bloques sur les postes des experts).
static func is_wikipedia(url: String) -> bool:
	var host := HtmlReader.host_of(url)
	return host.ends_with("wikipedia.org") or host.ends_with("wikimedia.org") or host.ends_with("wikiwand.com")


## Nom d'hote complet d'une adresse ("https://fr.wikipedia.org/wiki/X" -> "fr.wikipedia.org").
func _full_host(url: String) -> String:
	var start := url.find("://")
	var rest := url.substr(start + 3) if start >= 0 else url
	var end := rest.find("/")
	return rest.substr(0, end) if end >= 0 else rest


func _make_result(title: String, url: String, snippet: String) -> Dictionary:
	return {"title": title, "url": url, "host": HtmlReader.host_of(url), "snippet": snippet}
