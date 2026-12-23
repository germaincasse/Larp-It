extends "res://tests/test_case.gd"
## Tutoriel (scenes/menu/tutorial_window.gd) : meme nombre de pages dans les 10 langues, et le
## formatage avec les regles par defaut ne plante pas.

const Helpers := preload("res://tests/helpers.gd")
const MENU := "res://scenes/menu/tutorial_window.gd"


func _menu_script() -> GDScript:
	return load(MENU) as GDScript


## Le nombre de pages que le jeu exige (assert de show_rules), lu dans tutorial_window.gd.
func _expected_pages() -> int:
	var found := RegEx.create_from_string(r"_tutorial_pages\.size\(\) == (\d+)").search(Helpers.source_of(MENU))
	return int(found.get_string(1)) if found != null else -1


## Memes arguments que show_rules, avec les valeurs de data/game_rules.tres (pas les
## reglages de l'utilisateur).
func _format_args() -> Array:
	var r := load("res://data/game_rules.tres") as GameRules
	return [r.write_time, r.challenge_vote_points,
		r.research_time, r.talk_time, r.buzz_points_per_second,
		r.rank_points[0], r.rank_points[1], r.rank_points[2],
		r.found_larper_points, r.larper_fooled_points, r.larper_survive_bonus, BonusStars.POINTS,
		r.rounds, r.min_players, autoload("Net").MAX_PLAYERS]


func test_source_text_is_a_translation_key() -> void:
	var tutorial: String = _menu_script().get_script_constant_map()["TUTORIAL"]
	var index: Dictionary = Helpers.index_by_key(Helpers.read_csv(Helpers.UI_CSV))
	ok(index.has(tutorial), "le texte TUTORIAL de tutorial_window.gd n'est pas une cle de ui.csv (traduction perdue)")


func test_format_args_match_the_source_text() -> void:
	var tutorial: String = _menu_script().get_script_constant_map()["TUTORIAL"]
	eq(Helpers.format_specifiers(tutorial).size(), _format_args().size(),
		"specificateurs du TUTORIAL anglais vs arguments de show_rules (le test recopie leur liste)")


func test_page_count_in_every_language() -> void:
	var script := _menu_script()
	var tutorial: String = script.get_script_constant_map()["TUTORIAL"]
	var expected := _expected_pages()
	ok(expected > 0, "assert du nombre de pages introuvable dans tutorial_window.gd")
	var previous := TranslationServer.get_locale()
	for lang in autoload("Profile").LANGUAGES:
		TranslationServer.set_locale(lang)
		var text: String = TranslationServer.translate(tutorial)
		if lang != "en":
			ok(text != tutorial, "[%s] TUTORIAL non traduit" % lang)
		var formatted := ""
		var args := _format_args()
		# `%` plante (erreur de script) si une traduction a trop ou pas assez de specificateurs.
		if not ok(Helpers.format_specifiers(text).size() == args.size(),
				"[%s] %d specificateurs au lieu de %d" % [lang, Helpers.format_specifiers(text).size(), args.size()]):
			continue
		formatted = text % args
		ok(not formatted.is_empty() and not "%d" in formatted, "[%s] formatage incomplet" % lang)
		var pages: PackedStringArray = script.tutorial_pages(formatted)
		eq(pages.size(), expected, "[%s] nombre de pages du tutoriel" % lang)
		for i in pages.size():
			ok(not pages[i].strip_edges().is_empty(), "[%s] page %d vide" % [lang, i + 1])
	TranslationServer.set_locale(previous)


func test_tutorial_pages_splits_on_blank_lines() -> void:
	var script := _menu_script()
	var pages: PackedStringArray = script.tutorial_pages("a\n\nb\n\nc\n\nlast")
	# La derniere ligne rejoint la page precedente, en italique.
	eq(pages.size(), 3, "pages")
	ok(pages.size() == 3 and pages[2].begins_with("c") and pages[2].ends_with("[i]last[/i]"), "derniere ligne rattachee a la page des points")
	eq(script.tutorial_pages("seul").size(), 1, "texte sans ligne vide")
