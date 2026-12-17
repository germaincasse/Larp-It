extends "res://tests/test_case.gd"
## Calcul des points d'une manche (Game._finish_vote) et classement, avec les valeurs de
## data/game_rules.tres. La fonction est privee et pilotee par l'etat de l'hote : on pose cet
## etat sur l'autoload Game, on l'appelle (hors ligne, les RPC "call_local" s'executent sur
## place), puis on remet tout comme avant.

const STATE := ["phase", "scores", "round_event", "results", "rules", "_votes", "_larper_id", "_buzz_points",
	"_challenge_points", "_stats", "_game_parts", "_larper_history", "_assignments", "_round_theme", "chosen_event",
	"debate", "_accomplice_id", "_debate_parts", "_debate_suspects", "speaker_id", "_answers", "_answers_done",
	"_round_question", "accomplice_round", "question", "theme", "subject", "is_larper", "accomplice_of", "larper_topic"]

var _saved := {}
var _saved_players := {}
var _rules: GameRules


func _begin(ids: Array, larper: int, votes: Dictionary, event_id: StringName = &"") -> void:
	var game := autoload("Game")
	var net := autoload("Net")
	_saved.clear()
	for name in STATE:
		_saved[name] = game.get(name)
		if _saved[name] is Dictionary or _saved[name] is Array:
			_saved[name] = _saved[name].duplicate(true)
	_saved_players = net.players
	_rules = (load(game.RULES_PATH) as GameRules).duplicate()
	game.rules = _rules
	var players := {}
	for id in ids:
		players[id] = {"id": id, "name": "P%d" % id, "bot": true}
	net.players = players
	game.scores = {}
	game._larper_id = larper
	game._votes = votes
	game._buzz_points = {}
	game._challenge_points = {}
	game._stats = {}
	game._game_parts = {}
	game._larper_history = []
	game._assignments = {}
	game.chosen_event = -1
	game.debate = false
	game.round_event = 0
	for index in preload("res://scripts/world/talk_events.gd").DEFS.size():
		if preload("res://scripts/world/talk_events.gd").DEFS[index]["id"] == event_id:
			game.round_event = index
	game.phase = game.Phase.VOTE


func _end() -> void:
	var game := autoload("Game")
	for name in STATE:
		game.set(name, _saved[name])
	autoload("Net").players = _saved_players


## Points de vote attendus d'un joueur, recalcules a part depuis les bulletins et le bareme.
func _expected_talk_points(id: int, votes: Dictionary) -> int:
	var total := 0
	for voter in votes:
		var ranking: Array = votes[voter]["ranking"]
		for i in ranking.size():
			if ranking[i] == id and i < _rules.rank_points.size():
				total += _rules.rank_points[i]
		if votes[voter]["suspect"] == id:
			total += _rules.rank_points[_rules.rank_points.size() - 1]
	return total


func _vote(ranking: Array, suspect: int) -> Dictionary:
	return {"ranking": ranking, "suspect": suspect}


func test_default_rules_are_what_the_tests_assume() -> void:
	var rules := load("res://data/game_rules.tres") as GameRules
	ok(rules != null and rules.rank_points.size() >= 2, "bareme rank_points : au moins 2 places (une pour le vote, une pour l'accuse)")


func test_larper_caught_by_everyone() -> void:
	var votes := {2: _vote([3], 1), 3: _vote([2], 1), 1: _vote([2, 3], 2)}
	_begin([1, 2, 3], 1, votes)
	var game := autoload("Game")
	game._finish_vote()
	var results: Dictionary = game.results
	ok(game.phase == game.Phase.RESULTS, "la phase doit passer a RESULTS")
	eq(results.get("finders"), [2, 3], "ceux qui ont trouve le larpeur")
	eq(results.get("survived"), false, "le larpeur n'a pas survecu")
	for id in [1, 2, 3]:
		var expected := _expected_talk_points(id, votes)
		if id in [2, 3]:
			expected += _rules.found_larper_points
		if id == 1:
			expected += 0 * _rules.larper_fooled_points  # tout le monde l'a trouve : personne dupe
		eq(game.score_of(id), expected, "score du joueur %d" % id)
		eq(results["gains"][id], expected, "gain du joueur %d" % id)
	_end()


func test_larper_survives_when_nobody_accuses() -> void:
	var votes := {2: _vote([3], 4), 3: _vote([2], 4), 4: _vote([2, 3], 3), 1: _vote([2], 0)}
	_begin([1, 2, 3, 4], 1, votes)
	var game := autoload("Game")
	game._finish_vote()
	eq(game.results.get("finders"), [], "personne n'a trouve le larpeur")
	eq(game.results.get("survived"), true, "le larpeur survit")
	var fooled := 3  # les trois autres joueurs
	var expected_larper := _expected_talk_points(1, votes) + fooled * _rules.larper_fooled_points + _rules.larper_survive_bonus
	eq(game.score_of(1), expected_larper, "score du larpeur (dupes + bonus de survie)")
	eq(game.results["larper_points"], fooled * _rules.larper_fooled_points + _rules.larper_survive_bonus, "larper_points")
	for id in [2, 3, 4]:
		eq(game.score_of(id), _expected_talk_points(id, votes), "score du joueur %d (rien d'autre que le vote)" % id)
	_end()


func test_larper_survival_threshold_is_strictly_under_half() -> void:
	# 5 joueurs, 4 autres : 2 trouvent le larpeur = exactement la moitie = pas de survie.
	var votes := {2: _vote([], 1), 3: _vote([], 1), 4: _vote([], 5), 5: _vote([], 4)}
	_begin([1, 2, 3, 4, 5], 1, votes)
	var game := autoload("Game")
	game._finish_vote()
	eq(game.results.get("survived"), false, "2 sur 4 : la moitie exactement ne compte pas comme survie")
	_end()
	# 1 sur 4 : survie.
	votes = {2: _vote([], 1), 3: _vote([], 5), 4: _vote([], 5), 5: _vote([], 4)}
	_begin([1, 2, 3, 4, 5], 1, votes)
	game = autoload("Game")
	game._finish_vote()
	eq(game.results.get("survived"), true, "1 sur 4 : survie")
	_end()


func test_bonus_event_doubles_everything() -> void:
	var votes := {2: _vote([3], 1), 3: _vote([2], 1), 1: _vote([2, 3], 2)}
	_begin([1, 2, 3], 1, votes, &"bonus")
	var game := autoload("Game")
	game._finish_vote()
	eq(game.results.get("multiplier"), 2, "multiplicateur")
	for id in [1, 2, 3]:
		var expected := _expected_talk_points(id, votes)
		if id in [2, 3]:
			expected += _rules.found_larper_points
		eq(game.score_of(id), expected * 2, "score x2 du joueur %d" % id)
	_end()


func test_buzzer_and_challenge_points_are_added() -> void:
	var votes := {2: _vote([3], 0), 3: _vote([2], 0), 1: _vote([2, 3], 0)}
	_begin([1, 2, 3], 1, votes)
	var game := autoload("Game")
	game._buzz_points = {2: 45.6, 3: 10.0}
	game._challenge_points = {3: -_rules.challenge_vote_points}
	game._finish_vote()
	eq(game.results["parts"][2]["airtime"], 46, "points de buzzers arrondis")
	eq(game.results["parts"][3]["wheel"], -_rules.challenge_vote_points, "defi rate : points perdus")
	eq(game.score_of(3), _expected_talk_points(3, votes) + 10 - _rules.challenge_vote_points, "score avec buzzers et defi")
	_end()


func test_parts_add_up_to_gains_and_accumulate() -> void:
	var votes := {2: _vote([3], 1), 3: _vote([2], 4), 4: _vote([2, 3], 1), 1: _vote([2], 3)}
	_begin([1, 2, 3, 4], 1, votes)
	var game := autoload("Game")
	game._buzz_points = {2: 20.0}
	game._challenge_points = {4: _rules.challenge_vote_points}
	game._finish_vote()
	for id in [1, 2, 3, 4]:
		var sum := 0
		for key in game.SCORE_PARTS:
			sum += int(game.results["parts"][id].get(key, 0))
		# "stars" est ajoute a la fin de partie, pas par une manche.
		eq(sum, game.results["gains"][id], "somme des parts = gain du joueur %d" % id)
		eq(game.score_of(id), game.results["gains"][id], "score = gain apres la premiere manche, joueur %d" % id)
	game.phase = game.Phase.VOTE
	game._finish_vote()
	for id in [1, 2, 3, 4]:
		eq(game.score_of(id), 2 * game.results["gains"][id], "scores cumules sur deux manches, joueur %d" % id)
	_end()


func test_vote_for_nobody_does_not_crash_or_score() -> void:
	var votes := {2: _vote([], 0), 3: _vote([], 0)}
	_begin([1, 2, 3], 1, votes)
	var game := autoload("Game")
	game._finish_vote()
	eq(game.phase, game.Phase.RESULTS, "phase")
	for id in [1, 2, 3]:
		var expected: int = 0
		if id == 1:
			expected = 2 * _rules.larper_fooled_points + _rules.larper_survive_bonus
		eq(game.score_of(id), expected, "score du joueur %d" % id)
	_end()


func test_finish_vote_ignored_outside_vote_phase() -> void:
	_begin([1, 2, 3], 1, {2: _vote([3], 1)})
	var game := autoload("Game")
	game.phase = game.Phase.TALK
	game._finish_vote()
	eq(game.scores.size(), 0, "aucun score hors de la phase de vote")
	_end()


func test_ranking_sorts_by_score_and_score_of_defaults_to_zero() -> void:
	_begin([1, 2, 3, 4], 1, {})
	var game := autoload("Game")
	game.scores = {1: 100, 2: 700, 3: 300}
	eq(game.score_of(4), 0, "joueur sans score")
	eq(game.ranking(), [2, 3, 1, 4], "classement")
	_end()


## Mode complice : 1 larpeur, 2 complice. `votes` : votant -> suspect.
func _begin_debate(ids: Array, votes: Dictionary) -> void:
	var ballots := {}
	for voter in votes:
		ballots[voter] = _vote([], votes[voter])
	_begin(ids, 1, ballots)
	var game := autoload("Game")
	game.debate = true
	game._accomplice_id = 2
	game._debate_parts = {}
	game._debate_suspects = {}


func test_debate_misses_then_catches_the_larper() -> void:
	# 5 joueurs. Vote 1 : 4 est elimine, le larpeur trouve son complice, 3 le designe.
	_begin_debate([1, 2, 3, 4, 5], {1: 2, 2: 4, 3: 1, 4: 5, 5: 4})
	var game := autoload("Game")
	game._finish_vote()
	ok(game.phase == game.Phase.DEBATE, "le larpeur tient : nouveau debat")
	eq(game.voted_out, 4, "le plus designe est elimine")
	ok(game.is_spectator(4) and not game.is_spectator(3), "l'elimine devient spectateur")
	# Fin du debat : vote entre les 4 restants.
	game._on_phase_timeout()
	ok(game.phase == game.Phase.VOTE and game.debate, "puis le vote")
	eq(game.talks.size(), 4, "l'elimine n'est plus dans le vote")
	# Vote 2 : le larpeur tombe (le vote du larpeur ne compte pas).
	game._votes = {1: _vote([], 2), 2: _vote([], 5), 3: _vote([], 1), 5: _vote([], 1)}
	game._finish_vote()
	ok(game.phase == game.Phase.RESULTS, "larpeur demasque : resultats")
	var results: Dictionary = game.results
	eq(results.get("survived"), false, "le larpeur n'a pas tenu")
	eq(results.get("accomplice"), 2, "le complice est revele")
	ok(not game.is_spectator(4), "les elimines reviennent pour les resultats")
	var survive: int = _rules.accomplice_survive_points
	var found: int = _rules.found_larper_points
	eq(game.score_of(1), survive + _rules.accomplice_found_points, "larpeur : un vote tenu + complice trouve (une fois)")
	eq(game.score_of(2), survive, "complice : un vote tenu")
	eq(game.score_of(3), found * 2, "3 a designe le larpeur deux fois")
	eq(game.score_of(5), found, "5 l'a designe au deuxieme vote")
	eq(game.score_of(4), 0, "4 rien")
	eq(results.get("finders"), [3, 5], "ceux qui l'ont designe")
	_end()


func test_debate_larper_escapes_when_two_are_left() -> void:
	# 3 joueurs : 3 est elimine (3 ne designe personne : pas d'egalite), restent larpeur et complice.
	_begin_debate([1, 2, 3], {2: 3, 3: 0})
	var game := autoload("Game")
	game._finish_vote()
	ok(game.phase == game.Phase.RESULTS, "deux joueurs restants : fin de manche")
	eq(game.results.get("survived"), true, "le larpeur s'en sort")
	var survive: int = _rules.accomplice_survive_points
	eq(game.score_of(1), survive + _rules.larper_survive_bonus, "larpeur : vote tenu + bonus de survie")
	eq(game.score_of(2), survive, "complice : vote tenu")
	_end()


func test_buzzers_speed_up_the_debate_clock() -> void:
	_begin_debate([1, 2, 3, 4], {})
	var game := autoload("Game")
	game.phase = game.Phase.DEBATE
	game.speaker_id = 0
	game.buzzed.clear()
	near(game.debate_speed(), 1.0, 0.001, "sans buzz : vitesse normale")
	game.buzzed.assign([2, 3])
	near(game.debate_speed(), lerpf(1.0, _rules.debate_max_speed, 0.5), 0.001, "la moitie a buzze")
	game.buzzed.assign([1, 2, 3, 4])
	near(game.debate_speed(), _rules.debate_max_speed, 0.001, "tout le monde : vitesse max")
	game.phase = game.Phase.TALK
	near(game.debate_speed(), 1.0, 0.001, "hors debat : vitesse normale")
	game.buzzed.clear()
	_end()


func test_answers_become_subjects_and_pick_the_accomplice() -> void:
	# 1 larpeur ; 2 et 3 ont repondu, 4 rien. Tirage au hasard : on rejoue plusieurs fois.
	_begin([1, 2, 3, 4], 1, {})
	var game := autoload("Game")
	game._round_theme = "Pokemon"
	game._round_question = "Favorite Pokemon?"
	var answers := {2: ["Falinks", "Torterra"], 3: ["Piplup"], 4: []}
	for attempt in 12:
		game.phase = game.Phase.ANSWERS
		game._answers = answers.duplicate(true)
		game._assignments = {}
		game._debate_parts = {}
		game._finish_answers()
		var accomplice: int = game._accomplice_id
		var fake := str(game._assignments[1]["name"])
		ok(accomplice in [2, 3], "le complice a repondu")
		ok(fake in answers[accomplice], "le larpeur recoit une reponse de son complice")
		for id in [2, 3, 4]:
			ok(str(game._assignments[id]["name"]) != fake, "personne d'autre n'a le sujet du larpeur")
		ok(str(game._assignments[2]["name"]) in answers[2], "2 recoit une de ses reponses")
		if accomplice == 2:
			eq(str(game._assignments[3]["name"]), "Piplup", "3 recoit sa reponse")
		ok(game.phase == game.Phase.INTRO, "puis les roles")
		ok(game.is_larper and game.question.is_empty() and game.theme.is_empty(), "le larpeur (1, joueur local) ne recoit pas la question")
		var points: int = _rules.answer_points
		eq(game._debate_parts.get(2, {}).get("answers", 0), 2 * points, "2 : deux reponses")
		eq(game._debate_parts.get(3, {}).get("answers", 0), points, "3 : une reponse")
		ok(not game._debate_parts.has(4) and not game._debate_parts.has(1), "rien sans reponse, ni pour le larpeur")
	_end()


func test_fallback_questions_exist_for_each_language() -> void:
	var game := autoload("Game")
	for lang in ["en", "fr", "ja"]:  # ja : pas de liste, repli sur l'anglais
		ok(not str(game.fallback_question(lang)).is_empty(), "une question (%s)" % lang)


func test_catch_row() -> void:
	var game := autoload("Game")
	eq(game.catch_row("2026-12-17T21:00:00", 7, 2, "classic", 5, 4, 1, 700),
		"2026-12-17T21:00:00,7,2,classic,5,4,1,0.25,0.25,700", "1 accusation juste sur 4, 1 chance sur 4 au hasard")
	eq(str(game.catch_row("d", 1, 1, "teams", 6, 0, 0, 0)).get_slice(",", 7), "0.00", "personne n'accuse : pas de division par zero")
	eq(game.CATCH_LOG_HEADER.split(",").size(), str(game.catch_row("d", 1, 1, "classic", 3, 2, 2, 9)).split(",").size(),
		"autant de colonnes que l'en-tete")
