class_name ScreenState
extends RefCounted
## Etat de l'ecran d'un expert tel qu'il part vers la console du larpeur. Aucune image ne
## voyage : le larpeur reconstruit l'ecran avec les vraies fenetres du jeu (ScreenMirror).
##
## Deux messages :
##   disposition ("layout") : les quatre fenetres (visible, place, taille, ordre), le
##     defilement du navigateur et le numero de la page affichee. Change souvent, envoyee
##     sans garantie d'arrivee, une centaine d'octets (MAX_LAYOUT_BYTES).
##   page : barre d'adresse, contenu raccourci de la page, bloc-notes et consigne. Change a
##     la navigation ou quand les notes changent, MAX_PAGE_BYTES au plus.
## Tout ce qui arrive du reseau repasse par read_layout ou clean_page : rien n'est cru tel quel.

## OFFLINE : page "pas de connexion" du hack Unplugged (rien d'autre ne voyage avec elle).
enum PageKind { HOME, RESULTS, ARTICLE, MESSAGE, LOADING, OFFLINE }
## Type d'un bloc de texte d'article (les images ne voyagent pas).
enum BlockKind { HEADING, TEXT, LIST_ITEM }

## Fenetres decrites, dans cet ordre : navigateur, bloc-notes, consigne, diapositives (Slides :
## seulement pour les coequipiers du mode equipes, le miroir du larpeur ne l'a pas).
const WINDOW_COUNT := 4
const LAYOUT_VERSION := 2
## En-tete : version, largeur et hauteur de la zone des fenetres, page, defilement.
const _HEADER := 5
## Par fenetre : visible, rang dans la pile, x, y, largeur, hauteur.
const _PER_WINDOW := 6
const LAYOUT_SIZE := _HEADER + WINDOW_COUNT * _PER_WINDOW
const MAX_LAYOUT_BYTES := 200
const MAX_PAGE_BYTES := 4096
## Le numero de page tourne sur 16 bits.
const PAGE_ID_MODULO := 65536
## Defilement transmis en millemes.
const SCROLL_STEPS := 1000
## Zone des fenetres acceptee, en pixels (d'un petit ecran a un ecran ultra-large).
const MIN_AREA := Vector2i(640, 360)
const MAX_AREA := Vector2i(4096, 2160)

const MAX_RESULTS := 8
const MAX_RESULT_TITLE := 80
const MAX_RESULT_SITE := 60
const MAX_RESULT_SNIPPET := 160
const MAX_ADDRESS := 200
const MAX_QUERY := 120
const MAX_TITLE := 160
const MAX_HOST := 80
const MAX_BODY := 300
const MAX_BLOCKS := 60
const MAX_ARTICLE_TEXT := 2500
const MAX_NOTES := 500
const MAX_BRIEF := 120

## Type des blocs d'HtmlReader -> BlockKind, et retour.
const _BLOCK_KINDS := {"h": BlockKind.HEADING, "p": BlockKind.TEXT, "li": BlockKind.LIST_ITEM}
const _BLOCK_TYPES := ["h", "p", "li"]
const _PAGE_KINDS := {
	"home": PageKind.HOME, "results": PageKind.RESULTS, "article": PageKind.ARTICLE,
	"message": PageKind.MESSAGE, "loading": PageKind.LOADING, "offline": PageKind.OFFLINE,
}

static var _tag_regex: RegEx


# =============================================================================
# Disposition des fenetres
# =============================================================================

## Disposition a partir des vraies fenetres (navigateur, bloc-notes, consigne) et de la
## zone qui les contient. `scroll_ratio` : defilement du navigateur, de 0 a 1.
static func make_layout(area: Vector2, windows: Array[Control], scroll_ratio: float, page_id: int) -> PackedInt32Array:
	var states: Array[Dictionary] = []
	for window in windows:
		states.append({
			"visible": window.visible, "rank": window.get_index(),
			"rect": Rect2(window.position, window.size),
		})
	return pack_layout(Vector2i(area), states, scroll_ratio, page_id)


## `windows` : WINDOW_COUNT entrees { "visible": bool, "rank": int, "rect": Rect2 }.
static func pack_layout(area: Vector2i, windows: Array[Dictionary], scroll_ratio: float, page_id: int) -> PackedInt32Array:
	var data := PackedInt32Array([LAYOUT_VERSION, area.x, area.y, posmod(page_id, PAGE_ID_MODULO),
		roundi(clampf(scroll_ratio, 0.0, 1.0) * SCROLL_STEPS)])
	for i in WINDOW_COUNT:
		var state: Dictionary = windows[i] if i < windows.size() else {}
		var rect: Rect2 = state.get("rect", Rect2())
		data.append_array(PackedInt32Array([1 if bool(state.get("visible", false)) else 0, int(state.get("rank", i)),
			roundi(rect.position.x), roundi(rect.position.y), roundi(rect.size.x), roundi(rect.size.y)]))
	return data


## Relit une disposition recue du reseau. Renvoie {} si elle est invalide, sinon
## { "area": Vector2i, "page": int, "scroll": float, "windows": [{ "visible", "rank", "rect" }] }
## avec des nombres ramenes dans des bornes raisonnables.
static func read_layout(data: Variant) -> Dictionary:
	if not data is PackedInt32Array:
		return {}
	var values := data as PackedInt32Array
	if values.size() != LAYOUT_SIZE or values[0] != LAYOUT_VERSION:
		return {}
	var area := Vector2i(clampi(values[1], MIN_AREA.x, MAX_AREA.x), clampi(values[2], MIN_AREA.y, MAX_AREA.y))
	var windows: Array[Dictionary] = []
	for i in WINDOW_COUNT:
		var at := _HEADER + i * _PER_WINDOW
		var size := Vector2(clampi(values[at + 4], 1, area.x * 2), clampi(values[at + 5], 1, area.y * 2))
		var position := Vector2(clampi(values[at + 2], -area.x, area.x * 2), clampi(values[at + 3], -area.y, area.y * 2))
		windows.append({
			"visible": values[at] != 0, "rank": clampi(values[at + 1], 0, 64),
			"rect": Rect2(position, size),
		})
	return {
		"area": area, "page": posmod(values[3], PAGE_ID_MODULO),
		"scroll": clampf(float(values[4]) / SCROLL_STEPS, 0.0, 1.0), "windows": windows,
	}


# =============================================================================
# Contenu de l'ecran
# =============================================================================

## Contenu de l'ecran, raccourci pour tenir dans MAX_PAGE_BYTES.
## `view` : ce que montre le navigateur (Browser.get_screen_view) : "kind" ("home",
## "results", "article", "message", "loading", "offline"), "address", "query" et les champs de la page.
static func make_page(page_id: int, view: Dictionary, notes: String, theme: String, subject: String) -> Dictionary:
	# Texte japonais ou coreen : trois octets par caractere. On raccourcit jusqu'a ce que ca tienne.
	var share := 1.0
	for _attempt in 8:
		var page := _build_page(page_id, view, notes, theme, subject, share)
		if size_of(page) <= MAX_PAGE_BYTES:
			return page
		share *= 0.6
	return _build_page(page_id, {"kind": "home", "address": str(view.get("address", ""))}, "", theme, subject, 0.1)


## Taille du message une fois serialise, en octets.
static func size_of(message: Variant) -> int:
	return var_to_bytes(message).size()


## Relit un contenu recu du reseau : seules les cles connues sont gardees, aux bons types,
## et chaque texte est recoupe. Renvoie {} s'il est invalide ou trop gros.
static func clean_page(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var source := raw as Dictionary
	var kind: Variant = source.get("kind", -1)
	if not kind is int or int(kind) < 0 or int(kind) >= PageKind.size():
		return {}
	var page := {
		"id": posmod(_int(source, "id"), PAGE_ID_MODULO), "kind": kind,
		"address": _text(source, "address", MAX_ADDRESS), "query": _text(source, "query", MAX_QUERY),
		"notes": _text(source, "notes", MAX_NOTES, true), "theme": _text(source, "theme", MAX_BRIEF),
		"subject": _text(source, "subject", MAX_BRIEF),
	}
	match int(kind):
		PageKind.RESULTS:
			page["results"] = _clean_results(source.get("results", null))
		PageKind.ARTICLE:
			page["title"] = _text(source, "title", MAX_TITLE)
			page["host"] = _text(source, "host", MAX_HOST)
			_clean_blocks(source, page)
		PageKind.MESSAGE:
			page["title"] = _text(source, "title", MAX_TITLE)
			page["body"] = _text(source, "body", MAX_BODY)
			page["icon"] = clampi(_int(source, "icon"), 0, PageMessage.Kind.size() - 1)
	return page if size_of(page) <= MAX_PAGE_BYTES else {}


## Resultats d'une page "results" au format de SearchResultRow.set_result.
static func results_of(page: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var flat: PackedStringArray = page.get("results", PackedStringArray())
	for i in range(0, flat.size() - 2, 3):
		rows.append({"title": flat[i], "display": flat[i + 1], "snippet": flat[i + 2], "url": ""})
	return rows


## Blocs d'une page "article" au format d'HtmlReader (texte echappe pour le BBCode).
static func blocks_of(page: Dictionary) -> Array:
	var blocks: Array = []
	var texts: PackedStringArray = page.get("blocks", PackedStringArray())
	var kinds: PackedByteArray = page.get("types", PackedByteArray())
	for i in mini(texts.size(), kinds.size()):
		blocks.append({"type": _BLOCK_TYPES[clampi(kinds[i], 0, _BLOCK_TYPES.size() - 1)],
			"text": HtmlReader.escape_bbcode(texts[i])})
	return blocks


static func _build_page(page_id: int, view: Dictionary, notes: String, theme: String, subject: String, share: float) -> Dictionary:
	var kind: int = _PAGE_KINDS.get(str(view.get("kind", "home")), PageKind.HOME)
	var page := {
		"id": posmod(page_id, PAGE_ID_MODULO), "kind": kind,
		"address": str(view.get("address", "")).left(MAX_ADDRESS),
		"query": str(view.get("query", "")).left(MAX_QUERY),
		"notes": notes.right(_cap(MAX_NOTES, share)),
		"theme": theme.left(MAX_BRIEF), "subject": subject.left(MAX_BRIEF),
	}
	match kind:
		PageKind.RESULTS:
			page["results"] = _pack_results(view.get("results", []), share)
		PageKind.ARTICLE:
			page["title"] = _plain(str(view.get("title", ""))).left(MAX_TITLE)
			page["host"] = str(view.get("host", "")).left(MAX_HOST)
			_pack_blocks(view.get("blocks", []), _cap(MAX_ARTICLE_TEXT, share), page)
		PageKind.MESSAGE:
			page["title"] = str(view.get("title", "")).left(MAX_TITLE)
			page["body"] = str(view.get("body", "")).left(MAX_BODY)
			page["icon"] = clampi(int(view.get("icon", 0)), 0, PageMessage.Kind.size() - 1)
	return page


## Resultats a plat : titre, site, extrait, titre, site, extrait... (bien plus leger qu'un
## tableau de dictionnaires une fois serialise).
static func _pack_results(results: Variant, share: float) -> PackedStringArray:
	var flat := PackedStringArray()
	if not results is Array:
		return flat
	for result: Variant in (results as Array).slice(0, MAX_RESULTS):
		if not result is Dictionary:
			continue
		var entry := result as Dictionary
		var site := str(entry.get("display", entry.get("host", "")))
		flat.append_array(PackedStringArray([_line(str(entry.get("title", ""))).left(_cap(MAX_RESULT_TITLE, share)),
			_line(site).left(_cap(MAX_RESULT_SITE, share)),
			_line(str(entry.get("snippet", ""))).left(_cap(MAX_RESULT_SNIPPET, share))]))
	return flat


## Blocs de texte de l'article, sans BBCode ni images, `budget` caracteres en tout.
static func _pack_blocks(blocks: Variant, budget: int, page: Dictionary) -> void:
	var texts := PackedStringArray()
	var kinds := PackedByteArray()
	if blocks is Array:
		for block: Variant in blocks:
			if not block is Dictionary or texts.size() >= MAX_BLOCKS or budget <= 0:
				continue
			var kind: Variant = _BLOCK_KINDS.get(str((block as Dictionary).get("type", "")))
			var text := _plain(str((block as Dictionary).get("text", ""))).left(budget)
			if kind == null or text.is_empty():
				continue
			texts.append(text)
			kinds.append(int(kind))
			budget -= text.length()
	page["blocks"] = texts
	page["types"] = kinds


static func _clean_results(raw: Variant) -> PackedStringArray:
	var flat := PackedStringArray()
	if not raw is PackedStringArray:
		return flat
	var source := raw as PackedStringArray
	var limits := [MAX_RESULT_TITLE, MAX_RESULT_SITE, MAX_RESULT_SNIPPET]
	for i in mini(source.size() - source.size() % 3, MAX_RESULTS * 3):
		flat.append(_line(source[i]).left(limits[i % 3]))
	return flat


static func _clean_blocks(source: Dictionary, page: Dictionary) -> void:
	var texts := PackedStringArray()
	var kinds := PackedByteArray()
	var raw_texts: Variant = source.get("blocks", null)
	var raw_kinds: Variant = source.get("types", null)
	if raw_texts is PackedStringArray and raw_kinds is PackedByteArray:
		var budget := MAX_ARTICLE_TEXT
		var count := mini(mini((raw_texts as PackedStringArray).size(), (raw_kinds as PackedByteArray).size()), MAX_BLOCKS)
		for i in count:
			var text := (raw_texts as PackedStringArray)[i].left(budget)
			if budget <= 0 or text.is_empty():
				break
			texts.append(text)
			kinds.append(clampi((raw_kinds as PackedByteArray)[i], 0, BlockKind.size() - 1))
			budget -= text.length()
	page["blocks"] = texts
	page["types"] = kinds


static func _text(source: Dictionary, key: String, limit: int, keep_end: bool = false) -> String:
	var value: Variant = source.get(key, "")
	if not value is String:
		return ""
	return (value as String).right(limit) if keep_end else (value as String).left(limit)


static func _int(source: Dictionary, key: String) -> int:
	var value: Variant = source.get(key, 0)
	return int(value) if value is int else 0


## Une ligne de resultat ne passe pas a la ligne.
static func _line(text: String) -> String:
	return text.replace("\n", " ")


static func _cap(limit: int, share: float) -> int:
	return maxi(int(limit * share), 1)


## Texte brut d'un texte BBCode d'HtmlReader : balises retirees, "[lb]" redevient "[".
static func _plain(bbcode: String) -> String:
	if _tag_regex == null:
		_tag_regex = RegEx.create_from_string("\\[[^\\[\\]]*\\]")
	var marker := char(1)
	return _tag_regex.sub(bbcode.replace("[lb]", marker), "", true).replace(marker, "[")
