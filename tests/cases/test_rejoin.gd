extends "res://tests/test_case.gd"
## Retour d'un joueur deconnecte en pleine partie (Net._register, Game.on_player_rejoined) :
## qui peut revenir, ce qu'il retrouve, et qu'il ne compte pas dans la manche en cours.
## Hors ligne : on pose l'etat de l'hote sur les autoloads, on appelle, puis on remet tout.
## Le parcours complet (bot tue puis relance) est dans slow_rejoin_game.gd.

const GAME_STATE := ["phase", "scores", "_stats", "_game_parts", "_larper_history", "_votes", "_larper_id", "speaker_id"]

var _saved := {}
var _saved_players := {}
var _saved_departed := {}


func _begin(players: Dictionary) -> void:
	var game := autoload("Game")
	var net := autoload("Net")
	_saved.clear()
	for name in GAME_STATE:
		_saved[name] = game.get(name)
		if _saved[name] is Dictionary or _saved[name] is Array:
			_saved[name] = _saved[name].duplicate(true)
	_saved_players = net.players
	_saved_departed = net._departed.duplicate(true)
	net.players = players


func _end() -> void:
	var game := autoload("Game")
	for name in GAME_STATE:
		game.set(name, _saved[name])
	var net := autoload("Net")
	net.players = _saved_players
	net._departed = _saved_departed


func _player(id: int, name: String, slot: int, spectator: bool = false) -> Dictionary:
	var info := {"id": id, "name": name, "bot": true, "slot": slot, "color_index": slot}
	if spectator:
		info["spectator"] = true
	return info


## Seuls les joueurs partis en route (pas renvoyes par l'hote) sont attendus, par leur pseudo
## en partie locale.
func test_only_departed_players_may_return() -> void:
	var net := autoload("Net")
	_begin({1: _player(1, "Host", 0), 2: _player(2, "Ann", 1)})
	net._departed = {net._return_key({"name": "Bob"}): {"id": 3, "color_index": 4, "slot": 2}}
	ok(net._may_return({"name": "Bob"}, 9), "Bob est parti en route : il peut revenir")
	ok(not net._may_return({"name": "Eve"}, 9), "Eve n'etait pas dans la partie")
	eq(net._return_key({"name": "  Bob​ "}), net._return_key({"name": "Bob"}), "pseudo nettoye comme a l'affichage")
	var back: Dictionary = net._take_return({"name": "Bob"}, 9)
	eq(int(back.get("id", 0)), 3, "ancien id retrouve")
	ok(not net._may_return({"name": "Bob"}, 10), "un retour ne se reprend pas deux fois")
	_end()


## Le joueur revenu reprend sa couleur et sa place, et regarde jusqu'a la manche suivante.
func test_restore_color_slot_and_spectate_until_next_round() -> void:
	var game := autoload("Game")
	var net := autoload("Net")
	_begin({1: _player(1, "Host", 0), 2: _player(2, "Ann", 1), 9: _player(9, "Bob", 3)})
	game.phase = game.Phase.RESEARCH
	net._restore_returning(9, {"id": 3, "color_index": 6, "slot": 2})
	eq(net.player_slot(9), 2, "place d'avant, libre")
	eq(net.player_color_index(9), 6, "couleur d'avant, libre")
	ok(game.is_spectator(9), "spectateur pendant la manche en cours")
	eq(game.active_ids(), [1, 2] as Array[int], "seuls les autres jouent la manche")
	game.speaker_id = 1
	eq(game.audience(), [2] as Array[int], "le spectateur ne buzze ni ne juge")
	# Place deja prise : il garde celle qu'on lui a donnee en arrivant.
	net._restore_returning(9, {"id": 3, "color_index": 6, "slot": 1})
	eq(net.player_slot(9), 2, "place d'avant prise par un autre : pas de doublon")
	net.end_spectating()
	ok(not game.is_spectator(9), "manche suivante : il joue")
	eq(game.active_ids(), [1, 2, 9] as Array[int], "tout le monde joue")
	_end()


## Un spectateur ne vote pas et ne peut pas etre designe comme larpeur.
func test_spectator_neither_votes_nor_is_suspected() -> void:
	var game := autoload("Game")
	var me: int = game.multiplayer.get_unique_id()
	_begin({me: _player(me, "Host", 0, true), 2: _player(2, "Ann", 1), 3: _player(3, "Bob", 2)})
	game.phase = game.Phase.VOTE
	game._votes = {}
	game._req_vote([2], 3)
	ok(game._votes.is_empty(), "vote d'un spectateur ignore")
	(autoload("Net").players[me] as Dictionary).erase("spectator")
	autoload("Net").players[3]["spectator"] = true
	game._larper_id = 2
	game._req_vote([], 3)
	eq(int((game._votes.get(me, {}) as Dictionary).get("suspect", -1)), 0, "un spectateur designe ne compte pas")
	_end()


## Ses points, stats et sa place dans l'historique des larpeurs passent a son nouvel id.
func test_points_follow_the_new_peer_id() -> void:
	var game := autoload("Game")
	_begin({1: _player(1, "Host", 0), 9: _player(9, "Bob", 1)})
	game.scores = {1: 4, 3: 7}
	game._stats = {3: {"roses": 2.0}}
	game._game_parts = {3: {"votes": 7}}
	game._larper_history = [{"larper": 3, "subject": "x", "suspect_votes": {1: 3, 3: 1}}]
	game.transfer_player(3, 9)
	eq(game.score_of(9), 7, "points gardes")
	ok(not game.scores.has(3), "plus rien sous l'ancien id")
	eq(float((game._stats.get(9, {}) as Dictionary).get("roses", 0.0)), 2.0, "stats gardees")
	eq(int((game._game_parts.get(9, {}) as Dictionary).get("votes", 0)), 7, "detail des points garde")
	var entry: Dictionary = game._larper_history[0]
	eq(int(entry["larper"]), 9, "historique : larpeur")
	eq(entry["suspect_votes"], {1: 9, 9: 1}, "historique : votes")
	_end()
