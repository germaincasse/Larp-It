extends "res://tests/test_case.gd"
## Donnees du jeu (reglages, themes, hacks, chapeaux, succes, etoiles bonus) : coherence entre
## elles et avec les traductions. Rien n'est ecrit en dur : tout est relu des fichiers du jeu.

const Helpers := preload("res://tests/helpers.gd")

var _ui_cache := {}
var _hack_cache := {}


func _ui_keys() -> Dictionary:
	if _ui_cache.is_empty():
		_ui_cache = Helpers.index_by_key(Helpers.read_csv(Helpers.UI_CSV))
	return _ui_cache


func _hack_keys() -> Dictionary:
	if _hack_cache.is_empty():
		_hack_cache = Helpers.index_by_key(Helpers.read_csv(Helpers.HACKS_CSV))
	return _hack_cache


func _is_translated(text: String) -> bool:
	return _ui_keys().has(text) or _hack_keys().has(text)


# --- Reglages de partie -------------------------------------------------------

func test_game_rules_defaults_are_sane() -> void:
	var r := load("res://data/game_rules.tres") as GameRules
	if not ok(r != null, "game_rules.tres ne se charge pas"):
		return
	var max_players: int = autoload("Net").MAX_PLAYERS
	ok(r.rounds >= 1 and r.rounds <= 10, "rounds hors de 1..10 : %d" % r.rounds)
	ok(r.min_players >= 2 and r.min_players <= max_players, "min_players hors de 2..%d : %d" % [max_players, r.min_players])
	for rule in autoload("Game").TIMER_RULES:
		ok(r.get(rule) != null, "TIMER_RULES contient %s, qui n'existe pas dans GameRules" % rule)
		ok(float(r.get(rule)) >= autoload("Game").rule_minimum(rule), "%s sous son minimum : %s" % [rule, r.get(rule)])
	ok(r.rank_points.size() >= 2, "rank_points : au moins 2 places")
	for i in range(1, r.rank_points.size()):
		ok(r.rank_points[i] <= r.rank_points[i - 1], "rank_points doit decroitre (place %d)" % (i + 1))
	for points in ["found_larper_points", "larper_fooled_points", "larper_survive_bonus", "challenge_vote_points"]:
		ok(int(r.get(points)) > 0, "%s doit etre positif" % points)
	ok(r.hack_delay_min <= r.hack_delay_max, "hack_delay_min > hack_delay_max")
	ok(r.hack_delay_min >= 0.0, "hack_delay_min negatif")


func test_rule_minimums() -> void:
	var game := autoload("Game")
	eq(game.rule_minimum("talk_time"), 1.0, "une phase de 0 s ne finirait jamais")
	eq(game.rule_minimum("larper_window"), 0.0, "fenetre du larpeur : 0 permis")
	eq(game.rule_minimum("hack_global_cooldown"), 0.0, "delai entre hacks : 0 permis")


func test_topic_key() -> void:
	var game := autoload("Game")
	eq(game.topic_key("space"), "space", "theme seul")
	eq(game.topic_key("space", "Mars"), "space/Mars", "sujet")


func test_parse_custom_topics() -> void:
	var game := autoload("Game")
	var text := "# commentaire\nsujet orphelin\n[Memes]\n@fr Mèmes\nDoge | Doge (meme)\n  Nyan Cat  \n\n[Autre]\nA\n"
	var en: Array = game.parse_custom_topics(text, "en")
	eq(en.size(), 2, "deux themes")
	eq(en[0]["name"], "Memes", "nom anglais")
	eq(en[0]["id"], "custom:Memes", "id")
	eq(en[0]["subjects"], [{"name": "Doge", "wiki": "Doge (meme)"}, {"name": "Nyan Cat", "wiki": "Nyan Cat"}], "sujets et titre wiki")
	var fr: Array = game.parse_custom_topics(text, "fr")
	eq(fr[0]["name"], "Mèmes", "nom francais")
	eq(fr[1]["name"], "Autre", "theme sans nom traduit")


# --- Themes et sujets ------------------------------------------------------------

func test_topic_files() -> void:
	var max_len: int = autoload("Game").MAX_TOPIC_LENGTH
	var min_subjects: int = autoload("Net").MAX_PLAYERS
	for lang in autoload("Profile").LANGUAGES:
		var path := "res://data/topics_%s.json" % lang
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not ok(parsed is Dictionary, "%s : JSON invalide" % path):
			continue
		eq(parsed.get("lang"), lang, "%s : champ lang" % path)
		var themes: Array = parsed.get("themes", [])
		ok(themes.size() > 0, "%s : aucun theme" % path)
		var ids := {}
		for theme: Dictionary in themes:
			var tid := str(theme.get("id", ""))
			ok(not tid.is_empty() and not ids.has(tid), "%s : id de theme vide ou en double (%s)" % [path, tid])
			ids[tid] = true
			ok(not str(theme.get("name", "")).strip_edges().is_empty(), "%s : theme %s sans nom" % [path, tid])
			var subjects: Array = theme.get("subjects", [])
			ok(subjects.size() >= min_subjects, "%s : theme %s a %d sujets (< %d joueurs max, il serait ecarte)" % [path, tid, subjects.size(), min_subjects])
			var names := {}
			for subject: Dictionary in subjects:
				var sname := str(subject.get("name", ""))
				ok(not sname.is_empty() and not str(subject.get("wiki", "")).is_empty(), "%s : sujet sans nom ou sans titre wiki dans %s" % [path, tid])
				ok(sname.length() <= max_len, "%s : sujet \"%s\" plus long que %d" % [path, sname, max_len])
				ok(not names.has(sname), "%s : sujet \"%s\" en double dans %s" % [path, sname, tid])
				names[sname] = true


func test_custom_topics_file() -> void:
	var themes: Array = autoload("Game").parse_custom_topics(FileAccess.get_file_as_string(autoload("Game").CUSTOM_TOPICS_PATH), "en")
	var min_subjects: int = autoload("Net").MAX_PLAYERS
	for theme: Dictionary in themes:
		ok(theme["subjects"].size() >= min_subjects, "topics_custom.txt : theme \"%s\" a %d sujets (< %d, ecarte en jeu)" % [theme["name"], theme["subjects"].size(), min_subjects])


# --- Hacks et objets ---------------------------------------------------------------

func test_hack_catalog() -> void:
	var catalog := load(autoload("Game").CATALOG_PATH) as HackCatalog
	if not ok(catalog != null and catalog.hacks.size() > 0, "catalogue de hacks vide"):
		return
	var ids := {}
	var translated := _hack_keys()
	for hack in catalog.hacks:
		if not ok(hack != null, "entree nulle dans hack_catalog.tres"):
			continue
		ok(hack.id != &"" and not ids.has(hack.id), "id de hack vide ou en double : %s" % hack.id)
		ids[hack.id] = true
		ok(hack.scene != null, "hack %s sans scene" % hack.id)
		ok(hack.icon != null, "hack %s sans icone" % hack.id)
		ok(hack.cooldown >= 1.0, "hack %s : recharge %s" % [hack.id, hack.cooldown])
		ok(translated.has(hack.display_name) or _ui_keys().has(hack.display_name), "hack %s : nom \"%s\" absent des traductions" % [hack.id, hack.display_name])
		ok(translated.has(hack.description) or _ui_keys().has(hack.description), "hack %s : description \"%s\" absente des traductions" % [hack.id, hack.description])


func test_hack_files_are_all_in_the_catalog() -> void:
	var catalog := load(autoload("Game").CATALOG_PATH) as HackCatalog
	var listed := {}
	for hack in catalog.hacks:
		listed[hack.resource_path] = true
	for file in DirAccess.get_files_at("res://data/hacks"):
		if file.ends_with(".tres"):
			ok(listed.has("res://data/hacks/" + file), "data/hacks/%s absent de hack_catalog.tres (hack jamais propose)" % file)


func test_throwable_catalog() -> void:
	var catalog := load(autoload("Game").THROWABLES_PATH) as ThrowableCatalog
	if not ok(catalog != null and catalog.items.size() > 0, "catalogue d'objets lancables vide"):
		return
	var ids := {}
	for item in catalog.items:
		ok(item != null and item.id != &"" and not ids.has(item.id), "objet nul, sans id ou en double")
		ids[item.id] = true
		ok(item.model != null and item.icon != null, "objet %s sans modele ou icone" % item.id)
		ok(_is_translated(item.display_name), "objet %s : nom \"%s\" absent des traductions" % [item.id, item.display_name])
	ok(catalog.items.size() <= 9, "%d objets lancables : la barre du public n'a que les touches 1 a 9" % catalog.items.size())


# --- Chapeaux, emojis, succes, etoiles ----------------------------------------------

func test_levels_are_consistent() -> void:
	var xp: PackedInt32Array = Cosmetics.LEVEL_XP
	eq(xp[0], 0, "niveau 1 a 0 xp")
	for i in range(1, xp.size()):
		ok(xp[i] > xp[i - 1], "LEVEL_XP doit croitre (niveau %d)" % (i + 1))
	eq(Cosmetics.level_for_xp(0), 1, "niveau a 0 xp")
	eq(Cosmetics.level_for_xp(xp[1] - 1), 1, "juste sous le seuil du niveau 2")
	eq(Cosmetics.level_for_xp(xp[1]), 2, "seuil du niveau 2")
	eq(Cosmetics.level_for_xp(999999999), xp.size(), "niveau maximum")
	eq(Cosmetics.next_level_xp(xp.size()), -1, "pas de niveau apres le maximum")
	eq(Cosmetics.next_level_xp(1), xp[1], "xp du niveau suivant")
	var max_level := Cosmetics.level_for_xp(999999999)
	var levels := {}
	for hat_id: String in Cosmetics.HATS:
		var level := Cosmetics.hat_level(hat_id)
		ok(level >= 1 and level <= max_level, "chapeau %s : niveau %d hors de 1..%d (jamais debloque)" % [hat_id, level, max_level])
		ok(not levels.has(level), "chapeaux %s et %s au meme niveau" % [levels.get(level), hat_id])
		levels[level] = hat_id
	eq(Cosmetics.hats_between(0, max_level).size(), Cosmetics.HATS.size(), "tous les chapeaux sont debloques au niveau max")
	eq(Cosmetics.hat_level(""), 1, "sans chapeau : niveau 1")
	ok(Cosmetics.hat_level("inconnu") > max_level, "chapeau inconnu : jamais")


func test_hats_exist_on_the_avatar_and_are_translated() -> void:
	var avatar := (load("res://scenes/world/avatar.tscn") as PackedScene).instantiate()
	var on_avatar: PackedStringArray = avatar.get_hat_ids()
	avatar.free()
	for hat_id: String in Cosmetics.HATS:
		ok(hat_id in on_avatar, "chapeau %s sans noeud Hats/%s dans avatar.tscn" % [hat_id, hat_id])
		ok(_ui_keys().has(Cosmetics.hat_name(hat_id)), "nom de chapeau \"%s\" absent de ui.csv" % Cosmetics.hat_name(hat_id))
	for hat_id in on_avatar:
		ok(Cosmetics.HATS.has(hat_id), "noeud Hats/%s de l'avatar absent de Cosmetics.HATS (inatteignable)" % hat_id)


func test_emojis() -> void:
	eq(Emojis.valid("inconnu"), Emojis.DEFAULT, "id inconnu devient le defaut")
	ok(Emojis.FACES.has(Emojis.DEFAULT), "l'emoji par defaut existe")
	for id: String in Emojis.FACES:
		ok(ResourceLoader.exists("res://assets/emojis/%s.png" % Emojis.FACES[id]["code"]), "image de l'emoji %s manquante" % id)
		# Un emoji entier ici dessinerait sa peau et son cercle sur les tetes 3D.
		var face := Image.load_from_file(ProjectSettings.globalize_path("res://assets/emojis/faces/%s.png" % id))
		ok(face != null and face.get_pixel(309, 112).a == 0.0, "visage 3D de l'emoji %s manquant ou pas detoure" % id)
		ok(_ui_keys().has(Emojis.emoji_name(id)), "nom d'emoji \"%s\" absent de ui.csv" % Emojis.emoji_name(id))
	ok(Emojis.random() in Emojis.FACES, "emoji aleatoire valide")


func test_achievements() -> void:
	for goal: Dictionary in Achievements.STAT_GOALS:
		ok(goal["id"] in Achievements.ALL, "succes %s absent de Achievements.ALL" % goal["id"])
		var below := float(goal["goal"]) - 1.0
		var per_talk := bool(goal.get("per_talk", false))
		eq(Achievements.for_stat(goal["stat"], below, below), "", "%s : sous l'objectif" % goal["id"])
		eq(Achievements.for_stat(goal["stat"], goal["goal"], goal["goal"]), goal["id"], "%s : objectif atteint" % goal["id"])
		if per_talk:
			eq(Achievements.for_stat(goal["stat"], 999.0, below), "", "%s : compte par expose, pas par partie" % goal["id"])
	eq(Achievements.for_stat("inconnue", 999.0, 999.0), "", "statistique inconnue")
	var unique := {}
	for id in Achievements.ALL:
		ok(not unique.has(id), "succes %s en double" % id)
		unique[id] = true


func test_bonus_stars() -> void:
	var ids: Array[int] = [1, 2, 3]
	var unique := {}
	for def in BonusStars.DEFS:
		ok(not unique.has(def["id"]), "etoile %s en double" % def["id"])
		unique[def["id"]] = true
		ok(_ui_keys().has(def["name"]) and _ui_keys().has(def["text"]), "etoile %s : nom ou texte absent de ui.csv" % def["id"])
		eq(BonusStars.find(def["id"]), def, "find(%s)" % def["id"])
		var stats := {1: {def["stat"]: 5.0}, 2: {def["stat"]: 2.0}, 3: {def["stat"]: 2.0}}
		var winners := BonusStars.winners(def, stats, ids)
		var expected: Array[int] = []
		expected.assign([2, 3] if bool(def.get("lowest", false)) else [1])
		eq(winners, expected, "gagnants de l'etoile %s" % def["id"])
		var all_equal := {1: {def["stat"]: 3.0}, 2: {def["stat"]: 3.0}, 3: {def["stat"]: 3.0}}
		ok(BonusStars.winners(def, all_equal, ids).is_empty(), "etoile %s : tous a egalite, personne ne gagne" % def["id"])
	ok(BonusStars.winners(BonusStars.DEFS[0], {1: {BonusStars.DEFS[0]["stat"]: 9.0}}, ([1] as Array[int])).is_empty(), "un seul joueur : pas d'etoile")
	var speedrunner := BonusStars.find("speedrunner")
	eq(BonusStars.winners(speedrunner, {1: {"talk_time": 90.0}, 2: {"talk_time": 40.0}}, ids), ([2] as Array[int]),
		"un joueur absent a son expose ne gagne pas Speedrunner")
	var stats := {}
	for def in BonusStars.DEFS:
		stats[1] = (stats.get(1, {}) as Dictionary).merged({def["stat"]: 10.0})
		stats[2] = (stats.get(2, {}) as Dictionary).merged({def["stat"]: 1.0})
	var awards := BonusStars.awards(stats, ids)
	eq(awards.size(), BonusStars.DEFS.size(), "une stat sans gagnant")
	eq(awards[0]["value"], 10.0, "valeur du gagnant")
	eq(BonusStars.value_text(BonusStars.find("master_larper"), 3.0), "x3", "compte")
	eq(BonusStars.value_text(BonusStars.find("filibuster"), 65.2), "1:05", "temps en secondes")
	eq(BonusStars.value_text(BonusStars.find("chatterbox"), 3250.0), "1:05", "temps en paquets de 20 ms")
	var drawn := BonusStars.draw(stats, ids)
	eq(drawn.size(), BonusStars.PER_GAME, "nombre d'etoiles tirees")
	var shown := BonusStars.highlights(stats, ids, drawn)
	eq(shown.size(), BonusStars.PER_ENDING, "nombre de stats a l'ecran de fin")
	eq(shown[0]["id"], "master_larper", "le meilleur larpeur n'est pas la premiere stat")
	for award: Dictionary in shown.slice(1):
		ok(drawn.all(func(star: Dictionary) -> bool: return star["id"] != award["id"]), "stat %s deja recompensee" % award["id"])
		eq(shown.count(award), 1, "stat %s en double" % award["id"])
	var drawn_ids := {}
	for bonus: Dictionary in drawn:
		ok(not drawn_ids.has(bonus["id"]), "etoile tiree deux fois")
		drawn_ids[bonus["id"]] = true


func test_talk_events() -> void:
	var events := preload("res://scripts/world/talk_events.gd")
	var ids := {}
	for def: Dictionary in events.DEFS:
		ok(not ids.has(def["id"]), "evenement %s en double" % def["id"])
		ids[def["id"]] = true
		ok(_ui_keys().has(def["name"]) and _ui_keys().has(def["text"]), "evenement %s : nom ou texte absent de ui.csv" % def["id"])
	eq(events.id_at(-1), &"", "index negatif")
	eq(events.id_at(events.DEFS.size()), &"", "index trop grand")
	for id: StringName in events.PROMPTS:
		var prompt: Dictionary = events.PROMPTS[id]
		ok(prompt["lines"].size() > 0, "defi %s sans lignes" % id)
		ok(_ui_keys().has(prompt["title"]) and _ui_keys().has(prompt["hint"]) and _ui_keys().has(prompt["ask"]), "defi %s : titre, aide ou question absents de ui.csv" % id)
		for line in prompt["lines"]:
			ok(_ui_keys().has(line), "defi %s : ligne \"%s\" absente de ui.csv" % [id, line.left(40)])
		var first: String = events.prompt_line(id, 0, 0)
		ok(first in prompt["lines"], "prompt_line(%s) hors de la liste" % id)


# --- Curseurs -----------------------------------------------------------------

func test_cursor_theme() -> void:
	var theme := load("res://assets/ui/cursor_theme.tres") as CursorTheme
	var seen := {}
	for entry: CursorShape in theme.shapes:
		ok(not seen.has(entry.shape), "forme de curseur %d en double" % entry.shape)
		seen[entry.shape] = entry
		# Point chaud sur du vide : un des dessins a bouge sans lui (tools/build_cursors.py).
		var alpha := entry.texture.get_image().get_pixelv(entry.hotspot).a
		ok(alpha > 0.5, "%s : point chaud hors du dessin" % entry.texture.resource_path)
		# Bleu du SVG different de CursorTheme.BLUE : la couleur du joueur ne prendrait pas.
		var tinted := CursorTheme.tinted(entry.texture, Color.MAGENTA).get_image()
		ok(entry.shape == Input.CURSOR_FORBIDDEN or tinted.get_data() != entry.texture.get_image().get_data(),
			"%s : ne prend pas la couleur du joueur" % entry.texture.resource_path)
	eq(seen.size(), Input.CURSOR_HELP + 1, "formes de curseur sans dessin")
	var mirror := preload("res://scenes/desktop/hack_console/screen_mirror.gd")
	eq(mirror.CURSOR_HOTSPOT, Vector2(seen[Input.CURSOR_ARROW].hotspot), "fleche du miroir du larpeur decalee")
