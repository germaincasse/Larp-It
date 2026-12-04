extends "res://tests/test_case.gd"
## Filtre de gros mots (scripts/profanity.gd, scripts/text_filter.gd). Les listes de cas
## detaillees sont dans tools/check_profanity.gd (relance par test_existing_checks.gd) ;
## ici : la liste LDNOOBW dans son ensemble et le point d'entree TextFilter.


func test_ldnoobw_terms_are_masked() -> void:
	var terms := Profanity.ldnoobw_terms()
	if not ok(terms.size() > 100, "liste LDNOOBW vide ou introuvable"):
		return
	# Entrees ignorees a dessein : "-mot" dans profanity.txt.
	var skipped := {}
	for raw in FileAccess.get_file_as_string(Profanity.PATH).split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("-"):
			skipped[line.substr(1).strip_edges().to_lower()] = true
	var missed := PackedStringArray()
	for term in terms:
		if skipped.has(term.to_lower()):
			continue
		if not Profanity.has_profanity(term):
			missed.append(term)
	ok(missed.is_empty(), "%d termes LDNOOBW non masques sur %d : %s" % [missed.size(), terms.size(), ", ".join(missed.slice(0, 15))])


func test_clean_keeps_length_and_spaces() -> void:
	var cleaned := Profanity.clean("what the fuck!")
	eq(cleaned.length(), "what the fuck!".length(), "meme longueur")
	ok(cleaned.begins_with("what the "), "les mots propres ne bougent pas")
	ok(cleaned.contains("*") and not cleaned.contains("fuck"), "le gros mot est masque")
	eq(Profanity.clean("Hello world, nice talk"), "Hello world, nice talk", "texte propre")
	eq(Profanity.clean(""), "", "texte vide")


func test_bbcode_tags_survive() -> void:
	var cleaned := TextFilter.clean_bbcode("[b]fuck[/b] [color=red]ok[/color]")
	ok(cleaned.begins_with("[b]") and cleaned.contains("[/b]") and cleaned.contains("[color=red]ok[/color]"), "balises conservees : %s" % cleaned)
	ok(not cleaned.contains("fuck"), "mot masque dans la balise : %s" % cleaned)


func test_text_filter_follows_the_host_setting() -> void:
	var game := autoload("Game")
	var before: bool = game.rules.profanity_filter
	game.rules.profanity_filter = true
	ok(not TextFilter.clean("shit happens").contains("shit"), "filtre actif : masque")
	game.rules.profanity_filter = false
	eq(TextFilter.clean("shit happens"), "shit happens", "filtre coupe par l'hote : texte inchange")
	ok(not TextFilter.clean_web("shit happens").contains("shit"), "les pages web sont toujours filtrees")
	game.rules.profanity_filter = before
	eq(TextFilter.clean(""), "", "texte vide")
