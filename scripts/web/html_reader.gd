class_name HtmlReader
extends RefCounted
## Transforme une vraie page web en une liste de blocs simples (titres, paragraphes,
## elements de liste, images) que le faux navigateur sait afficher.
## C'est un "mode lecture" tolerant : pas de CSS, pas de JavaScript.
##
## Toutes les fonctions sont statiques et sans acces a l'arbre de scene :
## `parse` peut tourner dans un thread (WorkerThreadPool).
##
## Format d'un bloc :
##   { "type": "h", "level": 1..6, "text": bbcode }
##   { "type": "p" | "li" | "quote", "text": bbcode }
##   { "type": "img", "src": url absolue, "alt": String }
## Le navigateur cache (WebExtractors.READ_PAGE) ajoute des tableaux, des legendes et des
## puces numerotees : voir sa documentation.

const MAX_BLOCKS := 140
const MAX_IMAGES := 10
## Au-dela de cette taille, la fin de la page n'est pas analysee (caracteres de HTML).
const MAX_HTML_LENGTH := 1_500_000
## Temps maximal passe a decouper une page en blocs, en millisecondes. Passe ce delai,
## on garde ce qui est deja lu : mieux vaut un article coupe qu'un chargement sans fin.
const PARSE_BUDGET_MS := 3000

## Balises supprimees avec tout leur contenu.
const _DROPPED_TAGS: PackedStringArray = [
	"script", "style", "noscript", "svg", "head", "nav", "footer", "form",
	"iframe", "select", "button", "template", "aside", "canvas", "video", "audio",
]
## Parmi elles, celles dont le contenu est du code ou des donnees, jamais du texte.
const _CODE_TAGS: PackedStringArray = ["script", "style", "noscript", "svg", "template", "head"]
## Balises qui terminent le bloc de texte en cours.
const _BLOCK_TAGS: PackedStringArray = [
	"p", "div", "section", "article", "main", "ul", "ol", "table", "tr", "blockquote",
	"figure", "figcaption", "dl", "dt", "dd", "header", "hr", "pre", "center", "details", "summary",
]
## Octets de Windows-1252 qui different du Latin-1 (guillemets, tirets, euro...).
const _WINDOWS_1252: Dictionary = {
	0x80: 8364, 0x85: 8230, 0x8C: 338, 0x91: 8216, 0x92: 8217, 0x93: 8220,
	0x94: 8221, 0x95: 8226, 0x96: 8211, 0x97: 8212, 0x9C: 339,
}
## Entites HTML nommees courantes -> point de code Unicode.
const _ENTITIES: Dictionary = {
	"nbsp": 32, "amp": 38, "lt": 60, "gt": 62, "quot": 34, "apos": 39,
	"eacute": 233, "egrave": 232, "ecirc": 234, "euml": 235, "agrave": 224, "acirc": 226,
	"auml": 228, "ccedil": 231, "ugrave": 249, "ucirc": 251, "uuml": 252, "ocirc": 244,
	"ouml": 246, "icirc": 238, "iuml": 239, "Eacute": 201, "Egrave": 200, "Ecirc": 202,
	"Agrave": 192, "Ccedil": 199, "oelig": 339, "OElig": 338, "aelig": 230, "szlig": 223,
	"ntilde": 241, "laquo": 171, "raquo": 187, "lsquo": 8216, "rsquo": 8217, "ldquo": 8220,
	"rdquo": 8221, "hellip": 8230, "ndash": 8211, "mdash": 8212, "euro": 8364, "copy": 169,
	"reg": 174, "deg": 176, "times": 215, "middot": 183, "bull": 8226, "trade": 8482,
	"rarr": 8594, "larr": 8592, "thinsp": 32, "ensp": 32, "emsp": 32, "shy": 0, "zwnj": 0,
}


# Motifs compiles une seule fois : ils servent a chaque bout de texte d'une page.
static var _whitespace: RegEx
static var _entity: RegEx


## Renvoie { "title": String, "blocks": Array[Dictionary], "text_length": int }.
static func parse(body: PackedByteArray, base_url: String, content_type: String = "") -> Dictionary:
	var html := decode_text(body, content_type)
	var title := ""
	var title_match := RegEx.create_from_string("(?is)<title[^>]*>(.*?)</title>").search(html)
	if title_match != null:
		title = collapse_whitespace(decode_entities(title_match.get_string(1))).strip_edges()

	var deadline := Time.get_ticks_msec() + PARSE_BUDGET_MS
	html = _strip_between(html.left(MAX_HTML_LENGTH), "<!--", "-->")
	html = _strip_dropped_tags(html)
	html = _main_content(html)

	var blocks: Array[Dictionary] = []
	var state := _ParseState.new()
	state.base_url = base_url
	var tag_pattern := RegEx.create_from_string("<(/?)([a-zA-Z][a-zA-Z0-9]*)\\b([^>]*)>")
	var cursor := 0
	var out_of_time := false
	var handled := 0
	# Une balise a la fois (et pas search_all) : on s'arrete des qu'on a assez de blocs,
	# ou quand le temps accorde est ecoule.
	var found := tag_pattern.search(html)
	while found != null:
		state.add_text(html.substr(cursor, found.get_start() - cursor))
		cursor = found.get_end()
		_handle_tag(state, blocks, found.get_string(1) == "/", found.get_string(2).to_lower(), found.get_string(3))
		handled += 1
		if blocks.size() >= MAX_BLOCKS:
			break
		if handled % 256 == 0 and Time.get_ticks_msec() > deadline:
			out_of_time = true
			break
		found = tag_pattern.search(html, cursor)
	if blocks.size() < MAX_BLOCKS:
		if not out_of_time:
			state.add_text(html.substr(cursor))
		state.flush(blocks)

	blocks = _drop_empty_sections(blocks)
	var text_length := 0
	for block in blocks:
		text_length += int(block.get("length", 0))
	return {"title": title, "blocks": blocks, "text_length": text_length}


## Texte brut vers blocs, pour les extraits de Wikipedia (titres au format "== Titre ==").
static func parse_wiki_extract(extract: String) -> Array[Dictionary]:
	var blocks: Array[Dictionary] = []
	for raw_line in extract.split("\n"):
		var line := raw_line.strip_edges()
		if line.is_empty():
			continue
		if line.begins_with("==") and line.ends_with("=="):
			var level := 0
			while level < line.length() and line[level] == "=":
				level += 1
			var heading := line.substr(level, line.length() - 2 * level).strip_edges()
			if not heading.is_empty():
				blocks.append({"type": "h", "level": clampi(level, 2, 6), "text": escape_bbcode(heading), "length": heading.length()})
		else:
			blocks.append({"type": "p", "text": escape_bbcode(line), "length": line.length()})
		if blocks.size() >= MAX_BLOCKS:
			break
	return _drop_empty_sections(blocks)


# --- Outils de texte (aussi utilises par la recherche) -----------------------------

static func decode_text(body: PackedByteArray, content_type: String = "") -> String:
	var charset := ""
	var from_header := RegEx.create_from_string("(?i)charset=([\\w-]+)").search(content_type)
	if from_header != null:
		charset = from_header.get_string(1).to_lower()
	else:
		var head := body.slice(0, mini(body.size(), 2048)).get_string_from_ascii()
		var from_meta := RegEx.create_from_string("(?i)charset=[\"']?([\\w-]+)").search(head)
		if from_meta != null:
			charset = from_meta.get_string(1).to_lower()
	if charset in ["iso-8859-1", "iso-8859-15", "windows-1252", "latin1", "cp1252"]:
		# Un octet = un caractere. On passe par de l'UTF-32 pour eviter une
		# concatenation caractere par caractere.
		var codes := PackedInt32Array()
		codes.resize(body.size())
		for i in body.size():
			var byte := body[i]
			codes[i] = _WINDOWS_1252.get(byte, byte)
		return codes.to_byte_array().get_string_from_utf32()
	return body.get_string_from_utf8()


static func decode_entities(text: String) -> String:
	if text.find("&") < 0:
		return text
	if _entity == null:
		_entity = RegEx.create_from_string("&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[a-zA-Z]{2,8});")
	var out := ""
	var cursor := 0
	for found in _entity.search_all(text):
		out += text.substr(cursor, found.get_start() - cursor)
		cursor = found.get_end()
		var entity := found.get_string(1)
		var code := -1
		if entity.begins_with("#x") or entity.begins_with("#X"):
			code = entity.substr(2).hex_to_int()
		elif entity.begins_with("#"):
			code = entity.substr(1).to_int()
		elif _ENTITIES.has(entity):
			code = _ENTITIES[entity]
		if code < 0:
			out += found.get_string(0)
		elif code > 0:
			out += char(code)
	return out + text.substr(cursor)


static func collapse_whitespace(text: String) -> String:
	if _whitespace == null:
		_whitespace = RegEx.create_from_string("\\s+")
	return _whitespace.sub(text, " ", true)


static func strip_tags(html: String) -> String:
	return RegEx.create_from_string("(?s)<[^>]*>").sub(html, "", true)


## Texte HTML court (titre, extrait de resultat) vers texte brut propre.
static func to_plain_text(html: String) -> String:
	return collapse_whitespace(decode_entities(strip_tags(html))).strip_edges()


static func escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]")


## Resout une adresse relative par rapport a l'adresse de la page.
static func resolve_url(href: String, base_url: String) -> String:
	href = decode_entities(href.strip_edges())
	if href.is_empty() or href.begins_with("#") or href.begins_with("javascript:") \
			or href.begins_with("mailto:") or href.begins_with("data:") or href.begins_with("tel:"):
		return ""
	if href.begins_with("http://") or href.begins_with("https://"):
		return href
	var scheme_end := base_url.find("://")
	if scheme_end < 0:
		return ""
	var scheme := base_url.substr(0, scheme_end)
	if href.begins_with("//"):
		return scheme + ":" + href
	var path_start := base_url.find("/", scheme_end + 3)
	var origin := base_url if path_start < 0 else base_url.substr(0, path_start)
	if href.begins_with("/"):
		return origin + href
	var path := "/" if path_start < 0 else base_url.substr(path_start)
	var query_start := path.find("?")
	if query_start >= 0:
		path = path.substr(0, query_start)
	return origin + path.substr(0, path.rfind("/") + 1) + href


## Nom de domaine d'une adresse, sans "www." : "https://www.exemple.fr/page" -> "exemple.fr".
static func host_of(url: String) -> String:
	var start := url.find("://")
	if start < 0:
		return ""
	var rest := url.substr(start + 3)
	for separator: String in ["/", "?", "#"]:
		var cut := rest.find(separator)
		if cut >= 0:
			rest = rest.substr(0, cut)
	return rest.to_lower().trim_prefix("www.")


# --- Cuisine interne ------------------------------------------------------------------

## Retire tout ce qui se trouve entre `open_mark` et `close_mark`, marques comprises.
## Parcours d'un bout a l'autre : jamais plus lent que la taille de la page.
static func _strip_between(html: String, open_mark: String, close_mark: String) -> String:
	if html.find(open_mark) < 0:
		return html
	var kept := PackedStringArray()
	var cursor := 0
	while true:
		var start := html.find(open_mark, cursor)
		if start < 0:
			break
		kept.append(html.substr(cursor, start - cursor))
		var end := html.find(close_mark, start + open_mark.length())
		if end < 0:
			cursor = html.length()
			break
		cursor = end + close_mark.length()
	kept.append(html.substr(cursor))
	return " ".join(kept)


## Retire les balises de _DROPPED_TAGS avec leur contenu (scripts, styles, menus...).
## Pas d'expression reguliere ici : sur une grosse page aux balises mal fermees, un motif
## du genre "<svg>.*?</svg>" repart du debut a chaque balise et peut tourner des minutes.
static func _strip_dropped_tags(html: String) -> String:
	for tag in _DROPPED_TAGS:
		var open_mark := "<" + tag
		var close_mark := "</" + tag
		if html.findn(open_mark) < 0:
			continue
		var kept := PackedStringArray()
		var cursor := 0
		var has_closing := true
		while true:
			var start := html.findn(open_mark, cursor)
			if start < 0:
				break
			var after := start + open_mark.length()
			# "<head" ne doit pas attraper "<header" : la balise s'arrete ici, ou ce n'est pas elle.
			if after < html.length() and not html[after] in [" ", ">", "/", "\n", "\t", "\r"]:
				kept.append(html.substr(cursor, after - cursor))
				cursor = after
				continue
			kept.append(html.substr(cursor, start - cursor))
			var open_end := html.find(">", after)
			if open_end < 0:
				cursor = html.length()
				break
			cursor = open_end + 1
			# Balise fermee sur elle-meme ("<svg ... />") ou jamais fermee : on ne retire qu'elle.
			if html[open_end - 1] == "/" or not has_closing:
				continue
			var close_start := html.findn(close_mark, cursor)
			if close_start < 0:
				# Jamais refermee. Pour un script ou un style, c'est que la page a ete coupee
				# en plein milieu : tout ce qui suit est du code, pas du texte a lire.
				if tag in _CODE_TAGS:
					cursor = html.length()
					break
				has_closing = false
				continue
			var close_end := html.find(">", close_start)
			cursor = html.length() if close_end < 0 else close_end + 1
		kept.append(html.substr(cursor))
		html = " ".join(kept)
	return html


## Garde la zone d'article si la page en declare une, sinon le corps de la page.
static func _main_content(html: String) -> String:
	for tag: String in ["article", "main"]:
		var open_match := RegEx.create_from_string("(?i)<%s\\b[^>]*>" % tag).search(html)
		if open_match == null:
			continue
		var close_at := html.rfindn("</%s" % tag)
		if close_at > open_match.get_end():
			var inner := html.substr(open_match.get_end(), close_at - open_match.get_end())
			if inner.length() > 1500:
				return inner
	var body_match := RegEx.create_from_string("(?i)<body\\b[^>]*>").search(html)
	if body_match != null:
		return html.substr(body_match.get_end())
	return html


static func _handle_tag(state: _ParseState, blocks: Array[Dictionary], closing: bool, tag: String, attributes: String) -> void:
	if tag.length() == 2 and tag[0] == "h" and tag[1].is_valid_int():
		state.flush(blocks)
		state.kind = "p" if closing else "h"
		state.level = int(tag[1])
	elif tag == "li":
		state.flush(blocks)
		state.kind = "p" if closing else "li"
	elif tag == "blockquote":
		state.flush(blocks)
		state.kind = "p" if closing else "quote"
	elif tag in _BLOCK_TAGS:
		state.flush(blocks)
		if state.kind != "p":
			state.kind = "p"
	elif tag == "br":
		state.add_raw("\n")
	elif tag == "td" or tag == "th":
		state.add_raw(" ")
	elif tag == "a":
		if closing:
			state.close_inline("url")
		else:
			var url := resolve_url(_attribute(attributes, "href"), state.base_url)
			if not url.is_empty():
				state.open_inline("url", "[url=%s]" % url.replace("[", "%5B").replace("]", "%5D"))
	elif tag == "b" or tag == "strong":
		if closing:
			state.close_inline("b")
		else:
			state.open_inline("b", "[b]")
	elif tag == "i" or tag == "em":
		if closing:
			state.close_inline("i")
		else:
			state.open_inline("i", "[i]")
	elif tag == "img" and not closing:
		var url := resolve_url(_image_source(attributes), state.base_url)
		if _is_content_image(url, attributes) and state.image_count < MAX_IMAGES:
			state.flush(blocks)
			state.image_count += 1
			blocks.append({"type": "img", "src": url, "alt": to_plain_text(_attribute(attributes, "alt"))})


static func _attribute(attributes: String, attribute_name: String) -> String:
	var found := RegEx.create_from_string("(?is)\\b%s\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s\"'>]+))" % attribute_name).search(attributes)
	if found == null:
		return ""
	for group in [1, 2, 3]:
		if not found.get_string(group).is_empty():
			return found.get_string(group)
	return ""


## Vraie source d'une image : les images chargees en differe gardent la leur dans un
## attribut a part (data-src...) et n'ont dans `src` qu'une image d'attente.
static func _image_source(attributes: String) -> String:
	for attribute_name: String in ["data-src", "data-lazy-src", "data-original", "src"]:
		var value := _attribute(attributes, attribute_name)
		if not value.is_empty() and not value.begins_with("data:"):
			return value
	# Sinon la plus grande variante de srcset ("a.jpg 400w, b.jpg 800w").
	var best := ""
	var best_width := -1
	for candidate in _attribute(attributes, "srcset").split(","):
		var parts := candidate.strip_edges().split(" ", false)
		if parts.is_empty() or parts[0].begins_with("data:"):
			continue
		var width := parts[1].to_int() if parts.size() > 1 else 0
		if width > best_width:
			best_width = width
			best = parts[0]
	return best


## Ecarte les icones, logos, pixels de suivi et formats non pris en charge.
static func _is_content_image(url: String, attributes: String) -> bool:
	if url.is_empty():
		return false
	var lower := url.to_lower()
	for marker: String in [".svg", ".gif", ".avif", "sprite", "icon", "logo", "avatar", "pixel", "blank", "spacer", "badge",
			"emoji", "gravatar", "doubleclick", "/ads/", "adservice", "tracking"]:
		if lower.find(marker) >= 0:
			return false
	var width := _attribute(attributes, "width")
	if width.is_valid_int() and int(width) < 120:
		return false
	return true


## Nettoie une liste de blocs venue d'ailleurs (navigateur cache) : retire les titres
## qui ne sont suivis d'aucun contenu.
static func clean_blocks(blocks: Array[Dictionary]) -> Array[Dictionary]:
	return _drop_empty_sections(blocks)


## Retire les titres qui ne sont suivis d'aucun contenu.
static func _drop_empty_sections(blocks: Array[Dictionary]) -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	for i in blocks.size():
		var block := blocks[i]
		if block["type"] == "h":
			var has_content := false
			for j in range(i + 1, blocks.size()):
				if blocks[j]["type"] == "h" and int(blocks[j]["level"]) <= int(block["level"]):
					break
				if blocks[j]["type"] != "h":
					has_content = true
					break
			if not has_content:
				continue
		kept.append(block)
	return kept


## Accumule le texte du bloc en cours et le convertit en BBCode.
class _ParseState:
	var base_url := ""
	var kind := "p"
	var level := 0
	var image_count := 0
	var _buffer := ""
	var _plain_length := 0
	var _link_length := 0
	var _open: Array[String] = []

	func add_text(html_text: String) -> void:
		if html_text.is_empty():
			return
		var text := HtmlReader.collapse_whitespace(HtmlReader.decode_entities(html_text))
		if text == " " and (_buffer.is_empty() or _buffer.ends_with(" ")):
			return
		_plain_length += text.length()
		if "url" in _open:
			_link_length += text.length()
		_buffer += HtmlReader.escape_bbcode(text)

	func add_raw(text: String) -> void:
		if not _buffer.is_empty():
			_buffer += text

	func open_inline(tag: String, bbcode: String) -> void:
		if tag in _open:
			return
		_open.append(tag)
		_buffer += bbcode

	func close_inline(tag: String) -> void:
		if tag not in _open:
			return
		# Referme proprement les balises ouvertes apres celle-ci.
		while not _open.is_empty():
			var last: String = _open.pop_back()
			_buffer += "[/%s]" % last
			if last == tag:
				break

	func flush(blocks: Array[Dictionary]) -> void:
		while not _open.is_empty():
			_buffer += "[/%s]" % _open.pop_back()
		var text := _buffer.strip_edges()
		var plain_length := _plain_length
		var link_ratio := float(_link_length) / float(maxi(_plain_length, 1))
		_buffer = ""
		_plain_length = 0
		_link_length = 0
		if text.is_empty() or plain_length < 2:
			return
		match kind:
			"h":
				if plain_length <= 160:
					blocks.append({"type": "h", "level": level, "text": text, "length": plain_length})
			"li":
				# Les listes de liens sont presque toujours des menus.
				if plain_length >= 12 and link_ratio < 0.7:
					blocks.append({"type": "li", "text": text, "length": plain_length})
			"quote":
				if plain_length >= 20 and link_ratio < 0.6:
					blocks.append({"type": "quote", "text": text, "length": plain_length})
			_:
				if plain_length >= 40 and (link_ratio < 0.6 or plain_length > 300):
					blocks.append({"type": "p", "text": text, "length": plain_length})
