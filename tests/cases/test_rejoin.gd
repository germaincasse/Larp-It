extends "res://tests/test_case.gd"
## Retour d'un joueur deconnecte en pleine partie (Net._register, Game.on_player_rejoined) :
## qui peut revenir, ce qu'il retrouve, et qu'il ne compte pas dans la manche en cours.
## Hors ligne : on pose l'etat de l'hote sur les autoloads, on appelle, puis on remet tout.
## Le parcours complet (bot tue puis relance) est dans slow_rejoin_game.gd.

const GAME_STATE := ["phase", "scores", "_stats", "_game_parts", "_larper_history", "_votes", "_larper_id", "speaker_id",
	"_seats", "_talk_order", "talk_order", "talk_index", "_assignments", "_accomplice_id", "talks", "results",
	"debate", "accomplice_round", "_answers", "_answers_done", "_debate_parts", "_debate_suspects", "voted_out",
	"_round_question", "_round_theme", "is_larper", "subject", "theme", "question", "time_left", "phase_duration",
	"teams", "rules"]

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


## Parti pendant la manche : il la reprend avec son role et son sujet, larpeur compris.
func test_larper_gets_the_round_back() -> void:
	var game := autoload("Game")
	var net := autoload("Net")
	_begin({1: _player(1, "Host", 0), 2: _player(2, "Ann", 1), 4: _player(4, "Cid", 3)})
	game.rules = (load(game.RULES_PATH) as GameRules).duplicate()  # larper_window a 0 : sujet cache
	game.teams = []
	game.phase = game.Phase.RESEARCH
	game.accomplice_round = false
	game._seats = {}
	game._larper_id = 3
	game._talk_order.assign([1, 3, 2, 4])
	game.talk_index = 2  # reste de la manche d'avant : ne compte pas en recherche
	game._assignments = {1: {"name": "a", "wiki": "a"}, 2: {"name": "b", "wiki": "b"},
		3: {"name": "Emu War", "wiki": "Emu War"}, 4: {"name": "d", "wiki": "d"}}
	game.on_player_left(3)
	ok(game.can_resume(3), "sa place est gardee")
	net.players[9] = _player(9, "Bob", 2)
	net._restore_returning(9, {"id": 3, "color_index": 2, "slot": 2})
	ok(not game.is_spectator(9), "il rejoue tout de suite, comme n'importe quel autre")
	var seat: Dictionary = game._seats[3]
	game.transfer_player(3, 9)
	game._restore_talk(9, seat)
	eq(game._larper_id, 9, "toujours larpeur")
	eq(game._talk_order, [1, 9, 2, 4] as Array[int], "il retrouve son tour de parole")
	var mine: Dictionary = game._private_state(9)
	ok(mine["larper"] and mine["subject"] == "", "son role lui revient, pas son sujet pendant la recherche")
	ok(not game._private_state(2)["larper"], "un autre joueur ne recoit rien du larpeur")
	game.phase = game.Phase.TALK
	game.talk_index = 0
	eq(game._private_state(9)["subject"], "", "toujours rien avant l'annonce de son expose")
	game.talk_index = 1
	eq(game._private_state(9)["subject"], "Emu War", "son sujet une fois son expose annonce")
	game.teams = [[9, 2], [1, 4]]
	game.phase = game.Phase.RESEARCH
	eq(game._private_state(9)["subject"], "Emu War", "en equipe, son coequipier le connait : lui aussi")
	_end()


## Elimine du mode complice, ou parti a une manche d'avant : spectateur, comme avant.
func test_no_seat_for_spectators() -> void:
	var game := autoload("Game")
	_begin({1: _player(1, "Host", 0), 2: _player(2, "Ann", 1), 4: _player(4, "Cid", 3)})
	game.phase = game.Phase.RESEARCH
	game._seats = {}
	game.on_player_left(3, true)
	ok(not game.can_resume(3), "un spectateur n'a pas de place a reprendre")
	_end()


## Pendant les exposes : l'orateur en cours ne change pas, et qui n'a pas parle parlera.
func test_talk_order_after_a_return() -> void:
	var game := autoload("Game")
	_begin({1: _player(1, "Host", 0), 2: _player(2, "Ann", 1), 9: _player(9, "Bob", 2)})
	game.phase = game.Phase.TALK
	game._talk_order.assign([1, 2])
	game.talk_index = 1
	game._restore_talk(9, {"order": 0, "spoken": true})
	eq(game._talk_order[game.talk_index], 2, "deja passe : l'orateur en cours reste le meme")
	eq(game.talk_index, 2, "et personne ne parle deux fois")
	game._talk_order.assign([1, 2])
	game.talk_index = 0
	game._restore_talk(9, {"order": 0, "spoken": false})
	eq(game._talk_order, [1, 9, 2] as Array[int], "pas encore passe : il parle ensuite")
	_end()


## Mode complice : le larpeur coupe au moment du depouillement ne met pas fin a la manche.
func test_debate_goes_on_while_the_larper_may_return() -> void:
	var game := autoload("Game")
	var me: int = game.multiplayer.get_unique_id()
	var table := {me: _player(me, "Host", 0)}
	for i in range(2, 6):
		table[i] = _player(i, "P%d" % i, i - 1)
	for away_ms: int in [1000, int(game.RETURN_GRACE * 1000.0) + 1000]:
		_begin(table.duplicate(true))
		game.phase = game.Phase.VOTE
		game.debate = true
		game.accomplice_round = true
		game._larper_id = 8
		game._accomplice_id = 2
		game._debate_parts = {}
		game._debate_suspects = {}
		game._assignments = {}
		game._seats = {8: {"order": -1, "spoken": false, "left_at": Time.get_ticks_msec() - away_ms}}
		game._votes = {me: {"ranking": [], "suspect": 4}, 2: {"ranking": [], "suspect": 4}}
		game._finish_vote()
		if away_ms < game.RETURN_GRACE * 1000.0:
			ok(game.phase == game.Phase.DEBATE, "absent depuis peu : on continue, rien ne le designe")
		else:
			ok(game.phase == game.Phase.RESULTS, "absent depuis trop longtemps : la manche finit")
		_end()


## Ce que les autres affichent (vote, resultats) suit le nouvel id, sans toucher aux points.
func test_public_state_follows_the_new_id() -> void:
	var game := autoload("Game")
	_begin({1: _player(1, "Host", 0), 9: _player(9, "Bob", 1)})
	game._votes = {1: {"ranking": [3], "suspect": 3}}
	game.talks = [{"id": 1, "subject": "a"}, {"id": 3, "subject": "b"}]
	game.talk_order.assign([3, 1])
	game.results = {"larper": 3, "gains": {1: 3, 3: 300}, "suspect_votes": {1: 3}}
	game.transfer_player(3, 9)
	eq(game._votes, {1: {"ranking": [9], "suspect": 9}}, "les votes contre lui comptent toujours")
	eq(int(game.talks[1]["id"]), 9, "liste du vote")
	eq(game.talk_order, [9, 1] as Array[int], "ordre de passage affiche")
	eq(game.results, {"larper": 9, "gains": {1: 3, 9: 300}, "suspect_votes": {1: 9}}, "resultats : ids renommes, pas les points")
	_end()


## Retour pendant le telechargement des images des sujets (le 2026-12-14, mock en plein expose :
## "Out of bounds get index" dans _fetch_images, le jeu s'arretait) : l'image suit le nouvel id.
func test_subject_image_follows_a_return_during_download() -> void:
	var game := autoload("Game")
	_begin({1: _player(1, "Host", 0), 9: _player(9, "Bob", 1)})
	var saved_fetcher: SubjectImageFetcher = game._image_fetcher
	var saved_images: Dictionary = game._images.duplicate()
	var slow := SlowFetcher.new()
	game._image_fetcher = slow
	game._images = {}
	game.phase = game.Phase.RESEARCH
	game._assignments = {1: {"name": "Dahu", "wiki": "Dahu"}, 3: {"name": "Emu War", "wiki": "Emu War"}}
	game._fetch_images()  # attend la premiere image
	game.transfer_player(3, 9)  # Bob revient sous l'id 9 pendant ce temps
	for i in 2:
		slow.go.emit()
	eq(game._images.keys(), [1, 9], "images rangees sous les ids actuels")
	eq(game._images.get(9), PackedByteArray([2]), "Bob a l'image de son sujet")
	game._image_fetcher = saved_fetcher
	game._images = saved_images
	slow.free()
	_end()


## Sujets echanges par le larpeur pendant le telechargement, et meme sujet ecrit par deux joueurs :
## chacun a l'image du sujet qu'il va presenter.
func test_subject_image_goes_to_whoever_has_the_subject() -> void:
	var game := autoload("Game")
	_begin({1: _player(1, "Host", 0), 9: _player(9, "Bob", 1), 10: _player(10, "Zoe", 2)})
	var saved_fetcher: SubjectImageFetcher = game._image_fetcher
	var saved_images: Dictionary = game._images.duplicate()
	var slow := SlowFetcher.new()
	game._image_fetcher = slow
	game._images = {}
	game.phase = game.Phase.RESEARCH
	game._assignments = {1: {"name": "Dahu", "wiki": "Dahu"}, 9: {"name": "Emu War", "wiki": "Emu War"},
		10: {"name": "Dahu", "wiki": "Dahu", "written": true}}
	game._fetch_images()
	game._assignments[1] = {"name": "Emu War", "wiki": "Emu War", "prepared": "Dahu"}
	game._assignments[9] = {"name": "Dahu", "wiki": "Dahu", "prepared": "Emu War"}
	slow.go.emit()
	eq(game._images, {9: PackedByteArray([1]), 10: PackedByteArray([1])}, "Dahu : chez les deux qui l'ont maintenant")
	slow.go.emit()
	eq(game._images.get(1), PackedByteArray([2]), "Emu War : chez celui qui l'a recu")
	slow.go.emit()
	game._image_fetcher = saved_fetcher
	game._images = saved_images
	slow.free()
	_end()


## Telechargement qui attend le signal `go` ; rend 1 octet, numero de l'appel.
class SlowFetcher extends SubjectImageFetcher:
	signal go
	var calls := 0

	func fetch(_subject: Dictionary, _theme: String = "") -> PackedByteArray:
		calls += 1
		var mine := calls
		await go
		return PackedByteArray([mine])
