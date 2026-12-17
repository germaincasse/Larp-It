extends "res://tests/test_case.gd"
## Mode equipes : paires (trio si impair), salles vocales privees pendant l'annonce et la
## recherche, valeurs de l'ecran partage relues, adresses partagees sans reseau local.

const BrowserScript := preload("res://scenes/desktop/browser/browser.gd")


func test_teams_are_pairs_with_a_trio_when_odd() -> void:
	var game := autoload("Game")
	for count in range(2, 9):
		var ids: Array[int] = []
		for i in count:
			ids.append(10 + i)
		var made: Array = game.make_teams(ids)
		var seen: Array[int] = []
		for team: Array in made:
			seen.append_array(team)
			ok(team.size() == 2 or (team.size() == 3 and count % 2 == 1), "%d joueurs : equipe de %d" % [count, team.size()])
		seen.sort()
		eq(seen, ids, "%d joueurs : chacun dans une seule equipe" % count)
		eq(made.size(), count / 2, "%d joueurs : nombre d'equipes" % count)


func test_voice_stays_in_the_team_room_only_before_the_talks() -> void:
	var game := autoload("Game")
	var saved_phase = game.phase
	var saved_teams: Array = game.teams
	game.teams = [[1, 2], [3, 4, 5]]
	game.phase = game.Phase.RESEARCH
	ok(game.can_hear(1, 2) and game.can_hear(4, 5), "coequipiers : on s'entend")
	ok(not game.can_hear(1, 3) and not game.can_hear(5, 2), "autre equipe : on ne s'entend pas")
	ok(not game.can_hear(9, 1), "hors equipe (revenu en spectateur) : rien")
	eq(game.teammates(3), [4, 5] as Array[int], "coequipiers du trio")
	game.phase = game.Phase.TALK
	ok(game.can_hear(1, 3), "pendant les exposes, tout le monde s'entend")
	game.teams = []
	game.phase = game.Phase.RESEARCH
	ok(game.can_hear(1, 3), "hors mode equipes, tout le monde s'entend")
	game.phase = saved_phase
	game.teams = saved_teams


func test_shared_screen_values_are_checked() -> void:
	var game := autoload("Game")
	eq(game.team_value("cursor", Vector2(0.5, 2.0)), Vector2(0.5, 1.0), "souris ramenee sur l'ecran")
	eq(game.team_value("cursor", Vector2(NAN, 0.0)), null, "souris invalide")
	eq(game.team_value("cursor", "x"), null, "souris d'un autre type")
	eq(game.team_value("url", "x".repeat(game.MAX_TEAM_URL + 1)), null, "adresse trop longue")
	eq(game.team_value("layout", PackedInt32Array([1, 2, 3])), null, "disposition invalide")
	eq(game.team_value("other", 1), null, "type inconnu")


func test_shared_urls_never_reach_the_local_network() -> void:
	for url in ["glouglou://recherche?q=chat", "wiki://accueil", "https://fr.wikipedia.org/wiki/Chat",
			"http://www.example.co.uk:8080/a?b#c", "https://xn--e1afmkfd.xn--p1ai/"]:
		ok(BrowserScript.is_shareable_url(url), "refusee a tort : %s" % url)
	for url in ["http://127.0.0.1/", "http://192.168.1.1/admin", "http://[::1]/", "http://localhost:8000/",
			"http://routeur/", "http://0x7f.1/", "http://evil.com@10.0.0.1/", "https://printer.local/",
			"file:///C:/Windows/win.ini", "javascript:alert(1)", ""]:
		ok(not BrowserScript.is_shareable_url(url), "acceptee a tort : %s" % url)
