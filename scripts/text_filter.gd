class_name TextFilter
extends RefCounted
## Point d'entree unique du filtre de gros mots, applique a l'affichage, chez celui qui lit.
##
## Texte ecrit par un joueur (pseudo, sujet, notes, chat Twitch...) : `clean(texte, contexte, compte)`.
##   - Avec Steam : le filtre officiel de Steam (ISteamUtils::FilterText), qui suit les
##     reglages de texte de l'utilisateur dans Steam (masquer les injures, tout, ou rien).
##     Ses coeurs (U+2665) deviennent des `*`.
##   - Sans Steam (ou s'il refuse de s'initialiser) : les listes du jeu (Profanity), si
##     l'hote a laisse le filtre actif (Game.filters_profanity).
## Pages du navigateur (texte venu du web, que Steam ne couvre pas) : `clean_web` et
## `clean_bbcode`, toujours avec les listes du jeu.
##
## Classe statique : utilisable dans un thread ou un script d'outil. Steam et Game sont
## cherches dans l'arbre a l'appel ; absents, on passe directement aux listes.

## Meme valeurs que ETextFilteringContext de Steam.
enum Context {
	UNKNOWN = 0,
	GAME_CONTENT = 1,  ## contenu du jeu : seul le filtrage exige par la loi
	CHAT = 2,  ## ce qu'un autre joueur a ecrit
	NAME = 3,  ## pseudo, nom de salon
}

## Caractere que Steam met a la place des lettres masquees.
const STEAM_MASK := "♥"
const MASK := "*"

static var _tag_regex: RegEx


## `text` ecrit par un joueur, tel que le joueur local doit le voir. `source_steam_id` :
## compte Steam de l'auteur (0 si inconnu, ou s'il ne vient pas de Steam).
static func clean(text: String, context: int = Context.CHAT, source_steam_id: int = 0) -> String:
	if text.is_empty():
		return text
	var steam := _node("SteamService")
	if steam != null and bool(steam.get("text_filter_ready")):
		return steam_result(text, str(steam.call("filter_text", text, context, source_steam_id)))
	var game := _node("Game")
	if game != null and game.is_node_ready() and not bool(game.call("filters_profanity")):
		return text
	return Profanity.clean(text)


## Texte d'une page web (titre, extrait, legende...). Toujours filtre par les listes du jeu,
## sans chercher les mots deguises ("f u c k") : un vrai texte n'en contient pas.
static func clean_web(text: String) -> String:
	return Profanity.clean(text, false)


## Texte BBCode d'une page web (HtmlReader) : les mots sont masques, les balises ([b], [url=...],
## [lb]...) restent intactes et coupent les mots (pas d'expression a cheval sur une balise).
static func clean_bbcode(bbcode: String) -> String:
	if bbcode.is_empty() or not "[" in bbcode:
		return Profanity.clean(bbcode, false)
	if _tag_regex == null:
		_tag_regex = RegEx.create_from_string("\\[[^\\[\\]]*\\]")
	# Copie de meme longueur ou chaque balise est remplacee par des retours a la ligne.
	var plain := bbcode
	var tags := _tag_regex.search_all(bbcode)
	for tag in tags:
		plain = plain.left(tag.get_start()) + "\n".repeat(tag.get_end() - tag.get_start()) + plain.substr(tag.get_end())
	var cleaned := Profanity.clean(plain, false)
	if cleaned == plain:
		return bbcode
	var out := PackedStringArray()
	var next_tag := 0
	var i := 0
	while i < bbcode.length():
		if next_tag < tags.size() and i == tags[next_tag].get_start():
			out.append(tags[next_tag].get_string())
			i = tags[next_tag].get_end()
			next_tag += 1
			continue
		out.append(cleaned[i])
		i += 1
	return "".join(out)


## Entree du cache du navigateur ({ "kind": "results" | "article" | "message", ... }), texte
## des pages masque. Renvoie une copie ; la requete tapee par le joueur reste telle quelle.
static func clean_browser_entry(entry: Dictionary) -> Dictionary:
	var out := entry.duplicate()
	match str(entry.get("kind", "")):
		"results":
			var results: Array[Dictionary] = []
			for result: Dictionary in entry.get("results", []):
				var copy := result.duplicate()
				for key: String in ["title", "snippet"]:
					if copy.has(key):
						copy[key] = clean_web(str(copy[key]))
				results.append(copy)
			out["results"] = results
		"article":
			out["title"] = clean_web(str(entry.get("title", "")))
			var blocks: Array = []
			for block: Variant in entry.get("blocks", []):
				blocks.append(_clean_block(block) if block is Dictionary else block)
			out["blocks"] = blocks
			var nav: Array = []
			for link: Variant in entry.get("nav", []):
				if link is Dictionary:
					var copy := (link as Dictionary).duplicate()
					copy["text"] = clean_web(str(copy.get("text", "")))
					nav.append(copy)
			if entry.has("nav"):
				out["nav"] = nav
	return out


## Ecran d'un autre joueur recu par le larpeur (ScreenState.clean_page) : ce que le joueur a
## ecrit (notes, recherche) passe par `clean` avec son compte Steam, le texte des pages par les
## listes du jeu.
static func clean_screen_page(page: Dictionary, source_steam_id: int = 0) -> Dictionary:
	var out := page.duplicate()
	for key: String in ["notes", "query", "subject"]:
		if out.has(key):
			out[key] = clean(str(out[key]), Context.CHAT, source_steam_id)
	for key: String in ["title", "body"]:
		if out.has(key):
			out[key] = clean_web(str(out[key]))
	for key: String in ["results", "blocks"]:
		var texts: Variant = out.get(key)
		if texts is PackedStringArray:
			var cleaned := PackedStringArray()
			for text: String in texts:
				cleaned.append(clean_web(text))
			out[key] = cleaned
	return out


## Resultat de Steam ramene a notre convention : les coeurs de Steam deviennent des `*`, sans
## toucher aux coeurs deja ecrits par le joueur.
static func steam_result(original: String, filtered: String) -> String:
	if not STEAM_MASK in filtered or filtered == original:
		return filtered
	if filtered.length() != original.length():
		return filtered if STEAM_MASK in original else filtered.replace(STEAM_MASK, MASK)
	var out := PackedStringArray()
	for i in filtered.length():
		var masked := filtered[i] == STEAM_MASK and original[i] != STEAM_MASK
		out.append(MASK if masked else filtered[i])
	return "".join(out)


static func _clean_block(block: Dictionary) -> Dictionary:
	var copy := block.duplicate()
	if copy.has("text"):
		copy["text"] = clean_bbcode(str(copy["text"]))
	for key: String in ["alt", "caption"]:
		if copy.has(key):
			copy[key] = clean_web(str(copy[key]))
	var rows: Variant = copy.get("rows")
	if rows is Array:
		var cleaned_rows: Array = []
		for row: Variant in rows:
			if row is Array:
				var cells: Array = []
				for cell: Variant in row:
					cells.append(clean_bbcode(str(cell)))
				cleaned_rows.append(cells)
			else:
				cleaned_rows.append(row)
		copy["rows"] = cleaned_rows
	return copy


## Autoload `name` s'il tourne (absent dans un script d'outil ou un thread sans arbre).
static func _node(name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(NodePath(name))
