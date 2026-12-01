class_name Profanity
extends RefCounted
## Masque les gros mots (res://data/profanity.txt, format en tete du fichier, plus la liste
## libre res://data/profanity_ldnoobw.txt) par des `*`. TextFilter l'applique aux textes des
## joueurs quand le filtre de Steam n'est pas la (et que l'hote a laisse le filtre actif), et
## toujours au texte des pages du navigateur.
##
## Le texte est normalise caractere pour caractere (meme longueur : minuscules, accents,
## leetspeak) ; on cherche dans la copie et on masque les memes positions dans l'original.
## Les mots latins et cyrilliques ne comptent qu'entiers (pas de "Scunthorpe"), les mots
## chinois, japonais et coreens partout. Verifie par res://tools/check_profanity.gd.

const PATH := "res://data/profanity.txt"
## Liste libre LDNOOBW (CC BY 4.0), lue en plus de PATH : entrees prises telles quelles,
## en mots entiers (chinois, japonais, coreen : partout), sauf celles marquees "-" dans PATH.
const LDNOOBW_PATH := "res://data/profanity_ldnoobw.txt"

## Lettre ou chiffre : ce qui forme un mot.
const _W := "[\\p{L}\\p{N}]"
const _PLURAL := "(?:s|es|z)?"
## Accents retires. n tilde, l barre et i bref restent : "coño" n'est pas "cono".
const _FOLD := {
	"à": "a", "á": "a", "â": "a", "ã": "a", "ä": "a", "å": "a", "ą": "a",
	"ç": "c", "ć": "c", "è": "e", "é": "e", "ê": "e", "ë": "e", "ę": "e",
	"ì": "i", "í": "i", "î": "i", "ï": "i", "ò": "o", "ó": "o", "ô": "o", "õ": "o", "ö": "o",
	"ù": "u", "ú": "u", "û": "u", "ü": "u", "ý": "y", "ÿ": "y", "ß": "s", "ś": "s",
	"ź": "z", "ż": "z", "ń": "n", "ё": "е",
}
## Leetspeak, toujours lu comme une lettre.
const _LEET := {"0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "8": "b", "9": "g", "@": "a", "$": "s"}
## Leetspeak lu comme une lettre seulement devant une lettre ("b!tch", mais pas "shit!").
const _LEET_BEFORE_LETTER := {"!": "i", "|": "i", "+": "t"}
## Ce qui separe les lettres de "f u c k", "f.u.c.k", "f-u-c-k".
const _SPACERS := " ._-*"

## Les listes sont compilees en arbre (voir _tree_pattern) : une lettre essayee a la fois, et
## pas mille mots a chaque position du texte (les pages web sont longues).
static var _words: RegEx  ## mots entiers (latin, cyrillique)
static var _anywhere: RegEx  ## chinois, japonais, coreen
static var _allowed: RegEx  ## mots d'exception (!mot)
static var _phrases: RegEx  ## expressions d'exception (!deux mots)
static var _spaced: RegEx  ## au moins 3 lettres seules a la suite
static var _split: RegEx  ## bouts de mot courts a la suite : "fu ck"
static var _piece: RegEx
static var _strict: RegEx  ## un mot de la liste exactement, sans lettres repetees en plus
static var _to_map: RegEx  ## un caractere que normalize remplace
static var _before_letter: RegEx  ## "!", "|" ou "+" devant une lettre

## Bouts recolles au plus, et longueur maximale d'un bout ("fuc king", "a ss hole").
const MAX_SPLIT_PIECES := 4
const MAX_PIECE_LENGTH := 4
const _WORD_OK := 1
const _PHRASE_OK := 2
const _PHRASE_START := 4


## `text` avec chaque gros mot remplace par des `*` (les espaces restent).
## `disguised` : cherche aussi les mots deguises en lettres ou bouts espaces ("f u c k",
## "fu ck"), ce que font les joueurs ; inutile (et plus lent) sur le texte d'une page web.
static func clean(text: String, disguised: bool = true) -> String:
	if text.is_empty() or not _load():
		return text
	var norm := normalize(text)
	if norm.length() != text.length():
		return text  # ne devrait pas arriver : to_lower et les tables gardent la longueur
	# Exceptions, par position : _WORD_OK, _PHRASE_OK, et _PHRASE_START au debut d'une expression.
	var allowed := PackedByteArray()
	allowed.resize(norm.length())
	for regex: RegEx in [_allowed, _phrases]:
		if regex != null:
			for m in regex.search_all(norm):
				for i in range(m.get_start(), m.get_end()):
					allowed[i] |= _WORD_OK if regex == _allowed else _PHRASE_OK
				if regex == _phrases:
					allowed[m.get_start()] |= _PHRASE_START
	var hit := PackedByteArray()
	hit.resize(norm.length())
	for regex: RegEx in [_words, _anywhere]:
		if regex != null:
			for m in regex.search_all(norm):
				_mark(hit, allowed, range(m.get_start(), m.get_end()))
	if disguised:
		_mark_disguised(norm, hit, allowed)
	if not hit.has(1):
		return text  # le cas courant : rien a masquer
	var out := PackedStringArray()
	for i in text.length():
		out.append("*" if hit[i] == 1 and text[i] != " " and text[i] != "\n" else text[i])
	return "".join(out)


## Mots deguises dans le texte normalise `norm`, marques dans `hit`.
static func _mark_disguised(norm: String, hit: PackedByteArray, allowed: PackedByteArray) -> void:
	# "f u c k" : les lettres seules sont recollees, puis cherchees comme un mot.
	for m in _spaced.search_all(norm):
		var indices: Array = []
		var joined := ""
		for i in range(m.get_start(), m.get_end()):
			if not norm[i] in _SPACERS:
				indices.append(i)
				joined += norm[i]
		for regex: RegEx in [_words, _anywhere]:
			if regex != null:
				for sub in regex.search_all(joined):
					_mark(hit, allowed, indices.slice(sub.get_start(), sub.get_end()))
	# "fu ck", "sh.it" : des bouts courts voisins recolles doivent former un mot de la liste
	# en entier, lettres comptees exactement ("an all" ne fait pas "anal").
	for run in _split.search_all(norm) if _strict != null else []:
		var pieces := _piece.search_all(norm, run.get_start(), run.get_end())
		for first in pieces.size():
			if allowed[pieces[first].get_start()] & _PHRASE_START:
				continue  # "por nada" : une vraie expression commence ici
			if _strict.search(pieces[first].get_string()) != null:
				continue  # "fuck yeah" : le premier bout est deja un mot de la liste, "yeah" reste
			var joined := ""
			var indices: Array = []
			for last in range(first, mini(first + MAX_SPLIT_PIECES, pieces.size())):
				joined += pieces[last].get_string()
				indices.append_array(range(pieces[last].get_start(), pieces[last].get_end()))
				# 3 lettres au moins ("P. D." n'est pas "pd"), sauf en chinois, japonais, coreen.
				var long_enough := joined.length() >= 3 or joined.unicode_at(0) >= 0x2E80
				if last > first and long_enough and _strict.search(joined) != null:
					_mark(hit, allowed, indices.duplicate())


## Vrai si `text` contient au moins un gros mot.
static func has_profanity(text: String) -> bool:
	return clean(text) != text


## Expression qui reconnait chacune des suites de morceaux `sequences` (voir _atoms), rangees
## en arbre : ["a+", "s{2,}"] et ["a+", "s{2,}", "h+", ...] donnent "a+s{2,}(?:h+...|)".
## A chaque position, le moteur n'essaie que les premieres lettres distinctes de la liste.
static func _tree_pattern(sequences: Array) -> String:
	var root := {}
	for atoms: PackedStringArray in sequences:
		var node := root
		for atom in atoms:
			if not node.has(atom):
				node[atom] = {}
			node = node[atom]
		node[""] = {}  # une entree finit ici
	return _node_pattern(root)


static func _node_pattern(node: Dictionary) -> String:
	var branches := PackedStringArray()
	for atom: String in node:
		if not atom.is_empty():
			branches.append(atom + _node_pattern(node[atom]))
	if branches.is_empty():
		return ""
	if node.has(""):
		branches.append("")  # en dernier : le mot le plus long est essaye d'abord
	return branches[0] if branches.size() == 1 else "(?:%s)" % "|".join(branches)


## Minuscules, sans accents, leetspeak lu comme des lettres. Meme longueur que `text`.
static func normalize(text: String) -> String:
	_load()  # compile _to_map et _before_letter
	var out := text.to_lower()
	if _to_map.search(out) == null:
		return out  # le cas courant pour une longue page : rien a remplacer
	# Un caractere devient un autre : la longueur ne change pas. "!" devant une lettre d'abord,
	# lu dans le texte d'origine ("!$" reste tel quel, comme avant le remplacement du "$").
	for m in _before_letter.search_all(out):
		var i := m.get_start()
		out = out.left(i) + str(_LEET_BEFORE_LETTER[out[i]]) + out.substr(i + 1)
	for table: Dictionary in [_FOLD, _LEET]:
		for c: String in table:
			out = out.replace(c, table[c])
	return out


## Masque les positions `indices`, sauf si l'une d'elles est dans un mot d'exception, ou si
## toutes sont dans une expression d'exception ("cum laude", mais pas le "nigger" de "por nigger").
static func _mark(hit: PackedByteArray, allowed: PackedByteArray, indices: Array) -> void:
	var in_phrase := true
	for i: int in indices:
		if allowed[i] & _WORD_OK:
			return
		in_phrase = in_phrase and bool(allowed[i] & _PHRASE_OK)
	if in_phrase and not indices.is_empty():
		return
	for i: int in indices:
		hit[i] = 1


## Entrees de la liste LDNOOBW (toutes langues), sans les commentaires.
static func ldnoobw_terms() -> PackedStringArray:
	var terms := PackedStringArray()
	if not FileAccess.file_exists(LDNOOBW_PATH):
		push_warning("Liste LDNOOBW introuvable : %s" % LDNOOBW_PATH)
		return terms
	for raw: String in FileAccess.get_file_as_string(LDNOOBW_PATH).split("\n"):
		var line := raw.strip_edges()
		if not line.is_empty() and not line.begins_with("#"):
			terms.append(line)
	return terms


## Lit la liste et compile les expressions, une seule fois.
static func _load() -> bool:
	if _spaced != null:
		return true
	var mapped := PackedStringArray(_FOLD.keys() + _LEET.keys() + _LEET_BEFORE_LETTER.keys())
	_to_map = RegEx.create_from_string("[%s]" % "".join(mapped))
	_before_letter = RegEx.create_from_string("[%s](?=%s)" % ["".join(PackedStringArray(_LEET_BEFORE_LETTER.keys())), _W])
	_spaced = RegEx.create_from_string("(?<!%s)%s(?:[ ._\\-*]{1,2}%s){2,}(?!%s)" % [_W, _W, _W, _W])
	var piece := "%s{1,%d}" % [_W, MAX_PIECE_LENGTH]
	_split = RegEx.create_from_string("(?<!%s)%s(?:[ ._\\-*]{1,3}%s)+(?!%s)" % [_W, piece, piece, _W])
	_piece = RegEx.create_from_string("%s+" % _W)
	if not FileAccess.file_exists(PATH):
		push_warning("Liste de gros mots introuvable : %s" % PATH)
		return true
	var cjk := RegEx.create_from_string("[\\p{Han}\\p{Hiragana}\\p{Katakana}\\p{Hangul}]")
	var words: Array[PackedStringArray] = []  ## morceaux (_atoms) de chaque mot, fin comprise
	var inside_words: Array[PackedStringArray] = []  ## "*mot" : le mot peut commencer avant
	var anywhere: Array[PackedStringArray] = []
	var allowed := PackedStringArray()
	var phrases := PackedStringArray()
	var strict: Array[PackedStringArray] = []
	var skipped := {}  ## entrees LDNOOBW ignorees ("-mot"), normalisees
	for raw: String in FileAccess.get_file_as_string(PATH).split("\n"):
		var line := raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with("-"):
			skipped[normalize(line.substr(1).strip_edges())] = true
			continue
		if line.begins_with("!"):
			var exception := normalize(line.substr(1))
			if " " in exception:
				phrases.append(_body(exception))
			else:
				allowed.append(_body(exception))
			continue
		var term := normalize(line.trim_prefix("*").trim_suffix("*"))
		if cjk.search(line) != null:
			anywhere.append(_atoms(term))
			strict.append(_atoms(term, true))
			continue
		var tail := "%s*" % _W if line.ends_with("*") else _PLURAL
		var atoms := _atoms(term)
		atoms.append(tail)
		(inside_words if line.begins_with("*") else words).append(atoms)
		if not " " in term:
			var exact := _atoms(term, true)
			exact.append(tail)
			strict.append(exact)  # recolle : le mot doit commencer au premier bout
	# LDNOOBW : pas de jokers ni de recollage ("fu ck"), seulement le mot tel quel.
	for term: String in ldnoobw_terms():
		var norm := normalize(term)
		if skipped.has(norm):
			continue
		if cjk.search(term) != null:
			anywhere.append(_atoms(norm))
		else:
			var atoms := _atoms(norm)
			atoms.append(_PLURAL)
			words.append(atoms)
	var word_patterns := PackedStringArray()
	if not words.is_empty():
		word_patterns.append(_tree_pattern(words))
	if not inside_words.is_empty():
		word_patterns.append("%s*%s" % [_W, _tree_pattern(inside_words)])
	if not word_patterns.is_empty():
		_words = RegEx.create_from_string("(?<!%s)(?:%s)(?!%s)" % [_W, "|".join(word_patterns), _W])
	if not anywhere.is_empty():
		_anywhere = RegEx.create_from_string(_tree_pattern(anywhere))
	if not allowed.is_empty():
		_allowed = RegEx.create_from_string("|".join(allowed))
	if not phrases.is_empty():
		_phrases = RegEx.create_from_string("(?<!%s)(?:%s)" % [_W, "|".join(phrases)])
	_strict = RegEx.create_from_string("^(?:%s)$" % _tree_pattern(strict))
	return true


## Expression d'un mot normalise : chaque lettre peut etre repetee ("fuuuck"), mais pas
## moins que dans la liste ("ass" demande deux s), et une espace vaut tout separateur.
## `exact` : chaque lettre autant de fois que dans la liste, ni plus ni moins.
static func _body(term: String, exact: bool = false) -> String:
	return "".join(_atoms(term, exact))


## Meme expression que _body, en morceaux : un par suite de lettres identiques ("a+", "s{2,}").
static func _atoms(term: String, exact: bool = false) -> PackedStringArray:
	var out := PackedStringArray()
	var i := 0
	while i < term.length():
		var c := term[i]
		var count := 1
		while i + count < term.length() and term[i + count] == c:
			count += 1
		if c == " ":
			out.append("[^\\p{L}\\p{N}]+")
		else:
			out.append(("\\" + c if c in "\\.^$|?*+()[]{}-/" else c) \
					+ ("{%d}" % count if exact else "+" if count == 1 else "{%d,}" % count))
		i += count
	return out
