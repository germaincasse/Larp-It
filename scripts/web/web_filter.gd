class_name WebFilter
extends Resource
## Tri des sites pour le faux navigateur : ce qu'on retire des resultats de recherche et
## ce qu'on refuse d'ouvrir. Les listes se reglent dans data/web_filter.tres.
##
## Deux raisons d'ecarter un site :
##   - UNREADABLE : rien a lire dedans pour preparer un expose (videos, reseaux sociaux,
##     banques d'images, boutiques, fichiers a telecharger) ;
##   - BLOCKED : site pour adultes, choquant ou de jeux d'argent. Jamais affiche, meme si
##     le joueur tape l'adresse a la main.
##
## Ecriture d'un site dans les listes :
##   "youtube.com"   le site et tous ses sous-domaines (m.youtube.com, music.youtube.com)
##   "amazon.*"      le nom, quel que soit le pays (amazon.fr, www.amazon.co.uk)

enum Verdict { OK, UNREADABLE, BLOCKED }

## Moteurs de recherche : parametre de recherche sure ajoute (ou remplace) sur toute adresse du
## moteur, meme tapee a la main ou suivie depuis une page (voir safe_search_url).
## Site (meme ecriture que les listes ci-dessous) -> [parametre, valeur].
const SAFE_SEARCH := {
	"google.*": ["safe", "active"],
	"bing.com": ["adlt", "strict"],
	"duckduckgo.com": ["kp", "1"],
	"search.brave.com": ["safesearch", "strict"],
	"search.yahoo.com": ["vm", "r"],
}

@export_group("Rien a lire")
## Sites retires des resultats parce qu'ils n'ont pas de texte explicatif.
@export var unreadable_hosts: PackedStringArray = PackedStringArray()
## Fins d'adresse qui designent un fichier et pas une page (".pdf", ".zip"...).
@export var unreadable_extensions: PackedStringArray = PackedStringArray()

@export_group("Toujours permis")
## Sites que les regles ci-dessous attraperaient a tort ("pornic.fr" est une ville, pas un
## site pour adultes). Ils passent avant toutes les autres listes.
@export var allowed_hosts: PackedStringArray = PackedStringArray()

@export_group("Interdit")
## Sites pour adultes, choquants ou de jeux d'argent.
@export var blocked_hosts: PackedStringArray = PackedStringArray()
## Bouts de nom de domaine qui suffisent a interdire un site ("porn" interdit
## "superporn.example"). A reserver aux mots sans ambiguite.
@export var blocked_host_fragments: PackedStringArray = PackedStringArray()
## Mots entiers du nom de domaine, separes par des points ou des tirets, qui interdisent un
## site ("sex" interdit "sex.example" mais pas "essex.example").
@export var blocked_host_words: PackedStringArray = PackedStringArray()
## Extensions de domaine interdites en entier ("xxx" pour tous les sites en .xxx).
@export var blocked_tlds: PackedStringArray = PackedStringArray()
## Mots qui, dans le titre d'un resultat, le font retirer.
@export var blocked_title_words: PackedStringArray = PackedStringArray()


func check_url(url: String) -> Verdict:
	var verdict := check_host(HtmlReader.host_of(url))
	if verdict != Verdict.OK:
		return verdict
	var path := url.get_slice("?", 0).get_slice("#", 0).to_lower()
	for extension in unreadable_extensions:
		if path.ends_with(extension):
			return Verdict.UNREADABLE
	return Verdict.OK


## `host` : nom de domaine sans "www." (voir HtmlReader.host_of).
func check_host(host: String) -> Verdict:
	host = host.to_lower().trim_prefix("www.")
	if host.is_empty():
		return Verdict.OK
	if not host.contains("."):
		return _check_site_name(host)
	var labels := host.split(".")
	if _in_list(host, labels, allowed_hosts):
		return Verdict.OK
	if labels[labels.size() - 1] in blocked_tlds:
		return Verdict.BLOCKED
	if _in_list(host, labels, blocked_hosts):
		return Verdict.BLOCKED
	for fragment in blocked_host_fragments:
		if host.contains(fragment):
			return Verdict.BLOCKED
	for word in host.replace("-", ".").split(".", false):
		if word in blocked_host_words:
			return Verdict.BLOCKED
	if _in_list(host, labels, unreadable_hosts):
		return Verdict.UNREADABLE
	return Verdict.OK


## Verdict pour un resultat de recherche { "title", "url", "host", ... }. Le lien d'un
## resultat Google est une redirection : c'est `host` qui dit ou il mene.
func check_result(result: Dictionary) -> Verdict:
	var verdict := check_host(str(result.get("host", "")))
	# `file` : le moteur a signale un fichier (PDF, document) et pas une page.
	if verdict == Verdict.OK and bool(result.get("file", false)):
		verdict = Verdict.UNREADABLE
	var url := str(result.get("url", ""))
	if verdict == Verdict.OK and not is_search_redirect(url):
		verdict = check_url(url)
	if verdict != Verdict.BLOCKED and _has_blocked_word(str(result.get("title", ""))):
		verdict = Verdict.BLOCKED
	return verdict


## Les resultats qu'on garde. `extra_unreadable` : noms de domaine en plus a ecarter
## (ceux que le joueur a deja trouves illisibles pendant la partie).
func clean_results(results: Array[Dictionary], extra_unreadable: Dictionary = {}) -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	for result in results:
		if check_result(result) != Verdict.OK:
			continue
		if extra_unreadable.has(str(result.get("host", "")).to_lower().trim_prefix("www.")):
			continue
		kept.append(result)
	return kept


## `url` avec la recherche sure forcee si c'est une adresse d'un moteur de SAFE_SEARCH
## ("https://www.google.com/search?q=x&safe=off" -> "...?q=x&safe=active"), sinon `url`.
static func safe_search_url(url: String) -> String:
	var host := HtmlReader.host_of(url).to_lower()
	if host.is_empty() or is_search_redirect(url):
		return url  # lien de resultat Google : le site vise n'est pas un moteur
	var labels := host.split(".")
	for site: String in SAFE_SEARCH:
		var matches := false
		if site.ends_with(".*"):
			matches = labels.slice(0, labels.size() - 1).has(site.trim_suffix(".*"))
		else:
			matches = host == site or host.ends_with("." + site)
		if matches:
			return _with_param(url, SAFE_SEARCH[site][0], SAFE_SEARCH[site][1])
	return url


## `url` ou le parametre `key` vaut `value` (ajoute, ou remplace les valeurs existantes).
static func _with_param(url: String, key: String, value: String) -> String:
	var fragment := ""
	var hash_at := url.find("#")
	if hash_at >= 0:
		fragment = url.substr(hash_at)
		url = url.left(hash_at)
	var query := ""
	var query_at := url.find("?")
	if query_at >= 0:
		query = url.substr(query_at + 1)
		url = url.left(query_at)
	var pairs := PackedStringArray()
	var found := PackedStringArray()
	for pair in query.split("&", false):
		if pair.get_slice("=", 0) != key:
			pairs.append(pair)
		else:
			found.append(pair)
	if found == PackedStringArray(["%s=%s" % [key, value]]):
		return url + ("?" + query if query_at >= 0 else "") + fragment  # deja sure : adresse inchangee
	pairs.append("%s=%s" % [key, value])
	return "%s?%s%s" % [url, "&".join(pairs), fragment]


## Vrai pour le lien de redirection d'un resultat Google (l'adresse du site n'y est pas lisible).
static func is_search_redirect(url: String) -> bool:
	return url.contains("google.com/goto") or url.contains("google.com/url?")


## Google designe certains sites par leur nom ("YouTube", "Facebook") et pas par leur
## adresse : on le compare au nom des sites des listes ("youtube.com", "pinterest.*").
func _check_site_name(site_name: String) -> Verdict:
	var compact := site_name.replace(" ", "")
	for entry in blocked_hosts:
		if _site_name_of(entry) == compact:
			return Verdict.BLOCKED
	for entry in unreadable_hosts:
		if _site_name_of(entry) == compact:
			return Verdict.UNREADABLE
	return Verdict.OK


## "youtube.com" et "pinterest.*" -> "youtube", "pinterest". Les sous-domaines
## ("music.apple.com") n'ont pas de nom a eux : "".
func _site_name_of(entry: String) -> String:
	var parts := entry.split(".")
	return parts[0] if parts.size() == 2 else ""


func _in_list(host: String, labels: PackedStringArray, list: PackedStringArray) -> bool:
	for entry in list:
		if entry.ends_with(".*"):
			# Le nom doit etre une des parties du domaine, hors extension.
			var site_name := entry.trim_suffix(".*")
			for i in labels.size() - 1:
				if labels[i] == site_name:
					return true
		elif host == entry or host.ends_with("." + entry):
			return true
	return false


func _has_blocked_word(text: String) -> bool:
	if blocked_title_words.is_empty():
		return false
	var lower := " %s " % text.to_lower()
	for punctuation: String in [",", ".", ":", ";", "!", "?", "(", ")", "[", "]", "|", "/", "-", "\"", "'"]:
		lower = lower.replace(punctuation, " ")
	for word in blocked_title_words:
		if lower.contains(" %s " % word):
			return true
	return false
