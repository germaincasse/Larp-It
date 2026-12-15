extends HackEffect
## Hack "Changement de langue" (hack de page) : tous les textes de la page passent dans
## une "langue" incomprehensible (verlan integral, schtroumpf, alphabet cyrillique...),
## avec un bandeau "Langue du site detectee automatiquement : ...". La langue est tiree
## au sort avec la graine du hack : la meme page reste dans la meme langue a chaque
## visite. Quand la victime quitte la page, les vrais textes reviennent.

enum Mode { VERLAN, SCHTROUMPF, JAVANAIS, CYRILLIQUE, GREC, DAHU }

## Noms affiches dans le bandeau, un par mode (dans l'ordre de Mode). Un seul mot
## (Germain veut tres peu de texte), en anglais : la traduction est dans locale/hacks.csv.
@export var language_names: PackedStringArray = PackedStringArray([
	"Backwards", "Smurf", "Gibberish", "Cyrillic", "Greek", "Yeti",
])

const CYRILLIC := {
	"a": "а", "b": "б", "c": "ц", "d": "д", "e": "є", "f": "ф", "g": "г", "h": "х",
	"i": "и", "j": "ж", "k": "к", "l": "л", "m": "м", "n": "н", "o": "о", "p": "п",
	"q": "щ", "r": "я", "s": "с", "t": "т", "u": "у", "v": "в", "w": "ш", "x": "ж",
	"y": "ы", "z": "з", "é": "э", "è": "э", "ê": "э", "à": "а", "ç": "ч",
}
const GREEK := {
	"a": "α", "b": "β", "c": "ς", "d": "δ", "e": "ε", "f": "φ", "g": "γ", "h": "η",
	"i": "ι", "j": "ξ", "k": "κ", "l": "λ", "m": "μ", "n": "ν", "o": "ο", "p": "π",
	"q": "θ", "r": "ρ", "s": "σ", "t": "τ", "u": "υ", "v": "ν", "w": "ω", "x": "χ",
	"y": "ψ", "z": "ζ", "é": "έ", "è": "ε", "ê": "ε", "à": "ά", "ç": "ς",
}
const VOWELS := "aeiouyéèêàâîïôûù"
## Terminaisons gardees par le schtroumpf, des plus longues aux plus courtes (anglais et
## francais melanges : la page peut etre dans les deux langues).
const SMURF_ENDINGS: PackedStringArray = ["ment", "ing", "ent", "ed", "er", "ly", "é", "s", "x"]

var _mode: Mode = Mode.VERLAN
var _cipher: Dictionary = {}  ## lettre -> lettre, pour la langue des dahus
## Textes d'origine des noeuds qui ne sont pas des PageBlock : noeud -> texte.
var _saved: Dictionary = {}
var _blocks: Array[PageBlock] = []

@onready var _banner_label: Label = %BannerLabel


func _start() -> void:
	var modes := Mode.values()
	_mode = modes[rng.randi() % modes.size()]
	if _mode == Mode.DAHU:
		_build_cipher()
	_banner_label.text = tr("Language: %s") % tr(language_names[_mode])
	for block in browser.get_page_blocks():
		if block is PageBlock and not (block as PageBlock).source_text.is_empty():
			var page_block := block as PageBlock
			page_block.display_text(translate(page_block.source_text))
			_blocks.append(page_block)
		else:
			_translate_node(block)


func _cleanup() -> void:
	for block in _blocks:
		if is_instance_valid(block):
			block.display_text(block.source_text)
	for node: Variant in _saved.keys():
		if is_instance_valid(node):
			(node as Object).set("text", _saved[node])


## Traduit un noeud et tous ses enfants qui affichent du texte (lignes de resultats,
## titre de l'article...). Le texte d'origine est garde pour la remise en etat.
func _translate_node(node: Node) -> void:
	if node is Label or node is RichTextLabel or node is Button or node is LinkButton:
		var text := str(node.get("text"))
		if not text.is_empty() and not _saved.has(node):
			_saved[node] = text
			node.set("text", translate(text))
	for child in node.get_children():
		_translate_node(child)


## Traduit un texte (BBCode accepte : les balises [b], [url=...] restent intactes).
func translate(text: String) -> String:
	var result := ""
	var word := ""
	var i := 0
	while i < text.length():
		var character := text[i]
		if character == "[":
			result += _translate_word(word)
			word = ""
			var close := text.find("]", i)
			if close < 0:
				close = text.length() - 1
			result += text.substr(i, close - i + 1)
			i = close + 1
			continue
		if _is_letter(character):
			word += character
		else:
			result += _translate_word(word) + character
			word = ""
		i += 1
	return result + _translate_word(word)


func _translate_word(word: String) -> String:
	if word.is_empty():
		return word
	match _mode:
		Mode.VERLAN:
			return _keep_case(word, word.to_lower().reverse())
		Mode.SCHTROUMPF:
			return _schtroumpf(word)
		Mode.JAVANAIS:
			return _javanais(word)
		Mode.CYRILLIQUE:
			return _map_letters(word, CYRILLIC)
		Mode.GREC:
			return _map_letters(word, GREEK)
		Mode.DAHU:
			return _map_letters(word, _cipher)
	return word


## Les mots de plus de 4 lettres deviennent "smurf" ("schtroumpf" en francais), en gardant
## leur terminaison : "running" donne "smurfing", "tomber" donne "schtroumpfer".
func _schtroumpf(word: String) -> String:
	if word.length() <= 4:
		return word
	var lower := word.to_lower()
	var replacement := tr("smurf")
	for ending: String in SMURF_ENDINGS:
		if lower.ends_with(ending) and lower.length() > ending.length() + 2:
			replacement += ending
			break
	return _keep_case(word, replacement)


## Javanais : "av" devant chaque groupe de voyelles qui suit une consonne.
func _javanais(word: String) -> String:
	var result := ""
	var previous_vowel := true
	for character in word:
		var is_vowel := VOWELS.contains(character.to_lower())
		if is_vowel and not previous_vowel:
			result += "AV" if character == character.to_upper() and character != character.to_lower() else "av"
		result += character
		previous_vowel = is_vowel
	return result


func _map_letters(word: String, table: Dictionary) -> String:
	var result := ""
	for character in word:
		var lower := character.to_lower()
		var mapped := str(table.get(lower, character))
		result += mapped.to_upper() if character != lower else mapped
	return result


## Langue des dahus : chaque lettre est remplacee par une autre, toujours la meme
## pour une graine donnee (le texte reste "coherent", mais illisible).
func _build_cipher() -> void:
	var letters := "abcdefghijklmnopqrstuvwxyz"
	var shuffled: Array[String] = []
	for character in letters:
		shuffled.append(character)
	for i in range(shuffled.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = swap
	for i in letters.length():
		_cipher[letters[i]] = shuffled[i]
	for accented: String in ["é", "è", "ê", "à", "ç", "ù", "ô", "î"]:
		_cipher[accented] = shuffled[rng.randi() % shuffled.size()]


## Recopie les majuscules du mot d'origine sur sa traduction.
func _keep_case(original: String, translated: String) -> String:
	if original == original.to_upper() and original.length() > 1:
		return translated.to_upper()
	if original[0] == original[0].to_upper() and original[0] != original[0].to_lower():
		return translated.left(1).to_upper() + translated.substr(1)
	return translated


func _is_letter(character: String) -> bool:
	return character.to_upper() != character.to_lower()
