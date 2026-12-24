extends "res://tests/test_case.gd"
## L'hote s'en va en pleine partie (Net._migrate, Game.prepare_resume) : points et historique
## suivent chaque joueur sous son nouvel id, les reglages de l'hote parti sont empruntes puis rendus.
## Aussi : lancement sans attendre les absents, et manches gardees. Hors ligne ; le parcours
## complet (hote tue en pleine manche) est dans slow_host_leaves.gd.

const STATE := ["phase", "scores", "_stats", "_game_parts", "_larper_history", "round_index", "rounds_total", "rules",
	"_resume", "_resume_left", "resuming", "_borrowed_rules", "_host_rules", "_host_mode", "_host_profanity_filter",
	"_host_lobby_public", "_disabled_topics", "_talk_stats", "_achievements_sent", "_used_themes", "results"]

var _saved := {}


func _begin() -> Node:
	var game := autoload("Game")
	_saved.clear()
	for name: String in STATE:
		var value: Variant = game.get(name)
		_saved[name] = value.duplicate(true) if value is Dictionary or value is Array else value
	game.rules = (game.rules as Resource).duplicate()
	return game


func _end() -> void:
	var game := autoload("Game")
	for name: String in STATE:
		game.set(name, _saved[name])
	for hack: Resource in game.catalog.hacks:
		if hack != null:
			hack.cooldown = _cooldowns[hack.id]


var _cooldowns := {}


func _keep_cooldowns(game: Node) -> void:
	for hack: Resource in game.catalog.hacks:
		if hack != null:
			_cooldowns[hack.id] = hack.cooldown


func test_scores_follow_players_to_the_new_host() -> void:
	var game := _begin()
	_keep_cooldowns(game)
	var old_host: int = autoload("Net").OLD_HOST_ID
	game.phase = game.Phase.RESEARCH
	game.round_index = 1
	game.rounds_total = 4
	game.scores = {1: 500, 7: 300, 9: 100}
	game._game_parts = {1: {"votes": 500}, 7: {"votes": 300}}
	game._larper_history = [{"larper": 7, "subject": "x", "suspect_votes": {1: 7, 9: 1}}]
	game._host_mode = game.Mode.TEAMS
	var from: Dictionary = game._match_rules()
	from["timers"]["talk_time"] = 33.0
	from["disabled"] = ["theme/sujet"]
	game._host_rules = from
	var saved: Dictionary = game.match_snapshot()
	eq(int(saved["round"]), 1, "coupee en recherche : la manche repart")
	game.prepare_resume(saved, 7)
	eq(game.scores, {old_host: 500, 1: 300, 9: 100}, "points sous les nouveaux ids")
	eq(int(game._game_parts[1]["votes"]), 300, "detail des points")
	eq(int(game._larper_history[0]["larper"]), 1, "larpeur d'une manche passee")
	eq(game._larper_history[0]["suspect_votes"], {old_host: 1, 9: old_host}, "votes d'une manche passee")
	near(game.rules.talk_time, 33.0, 0.001, "duree de l'hote parti")
	ok(game.rules.team_mode and not game.rules.accomplice_mode, "mode de l'hote parti")
	ok(not game.is_topic_enabled("theme/sujet"), "sujet ecarte par l'hote parti")
	eq(game.rules.rounds, 4, "nombre de manches")
	game.phase = game.Phase.LOBBY
	ok(not game.accepts_new_players(), "partie a reprendre : pas de nouveau joueur")
	ok(game.can_resume(9), "ceux de la partie la reprennent")
	_end()


func test_snapshot_keeps_nothing_secret_and_counts_finished_rounds() -> void:
	var game := _begin()
	game.round_index = 0
	game.scores = {1: 900}
	game.phase = game.Phase.WRITE
	eq(game.match_snapshot()["scores"], {}, "premiere manche : les points d'avant ne comptent pas")
	game.phase = game.Phase.RESULTS
	var saved: Dictionary = game.match_snapshot()
	eq(int(saved["round"]), 1, "resultats affiches : la manche est finie")
	eq(saved["scores"], {1: 900}, "et ses points comptent")
	var text := str(game._match_rules()).to_lower()
	ok(not "larper_id" in text and not "assign" in text, "reglages envoyes aux invites : aucun role")
	_end()


## Les reglages empruntes ne vont jamais dans le fichier du joueur : _load_rules rend les siens.
func test_own_rules_come_back() -> void:
	var game := _begin()
	_keep_cooldowns(game)
	game._load_rules()
	var mine: float = game.rules.talk_time
	var rounds: int = game.rules.rounds
	game.rules.talk_time = mine + 50.0
	game.rules.rounds = rounds % 10 + 1
	game._load_rules()
	near(game.rules.talk_time, mine, 0.001, "duree")
	eq(game.rules.rounds, rounds, "manches")
	eq(game.rounds_total, rounds, "manches affichees")
	_end()


## server_disconnected arrive connexion deja fermee : l'invite doit encore savoir qui il est, sinon
## la partie s'arrete pour tous au lieu de continuer chez un autre joueur.
func test_guest_knows_its_id_once_the_connection_is_closed() -> void:
	var net := autoload("Net")
	var api: MultiplayerAPI = net.multiplayer
	var saved := [api.multiplayer_peer, net.transport, net.players, net._own_id]
	var peer := ENetMultiplayerPeer.new()
	if ok(peer.create_client("127.0.0.1", 1) == OK, "client de test"):
		api.multiplayer_peer = peer
		net.transport = net.Transport.ENET
		var id := peer.get_unique_id()
		eq(net.local_id(), id, "connexion ouverte")
		net._own_id = id
		peer.close()
		eq(net.local_id(), id, "connexion fermee")
	api.multiplayer_peer = saved[0]
	net.transport = saved[1]
	net.players = saved[2]
	net._own_id = saved[3]
