extends "res://tests/test_case.gd"
## Calcul des points d'une manche (Game._finish_vote) et classement, avec les valeurs de
## data/game_rules.tres. La fonction est privee et pilotee par l'etat de l'hote : on pose cet
## etat sur l'autoload Game, on l'appelle (hors ligne, les RPC "call_local" s'executent sur
## place), puis on remet tout comme avant.

const STATE := ["phase", "scores", "round_event", "results", "rules", "_votes", "_larper_id", "_buzz_points",
	"_challenge_points", "_stats", "_game_parts", "_larper_history", "_assignments", "_round_theme", "chosen_event"]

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
