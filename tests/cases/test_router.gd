extends "res://tests/test_case.gd"
## Perte du Wi-Fi (scenes/hacks/wifi_drop) : plus un joueur se fait hacker, plus il risque de la
## subir, lui seul ; le larpeur n'y peut rien ; le code du routeur ne change pas tant que
## quelqu'un le cherche.

const BROWSER_SCENE := "res://scenes/desktop/browser/browser.tscn"
const STATE := ["phase", "_larper_id", "is_larper", "_srv_seated", "_srv_hacked", "_srv_hack_ready", "_srv_hack_global_ready",
	"wifi_password", "wifi_connected", "_srv_hits", "_srv_drop_at", "_srv_offline", "_stats"]
const RULES := ["wifi_drop_chance_per_hack", "wifi_drop_chance_max"]

var _saved := {}
var _saved_rules := {}
var _saved_players := {}


func _begin(always_drop: bool = false) -> int:
	var game := autoload("Game")
	for name in STATE:
		_saved[name] = game.get(name)
		if _saved[name] is Dictionary:
			_saved[name] = (_saved[name] as Dictionary).duplicate(true)
	for name in RULES:
		_saved_rules[name] = game.rules.get(name)
	if always_drop:
		game.rules.wifi_drop_chance_per_hack = 1.0
		game.rules.wifi_drop_chance_max = 1.0
	_saved_players = autoload("Net").players
	var me: int = game.multiplayer.get_unique_id()
	autoload("Net").players = {me: {"id": me, "name": "Me", "bot": true}, 5: {"id": 5, "name": "Ann", "bot": true}}
	game.phase = game.Phase.RESEARCH
	game.is_larper = false
	game._larper_id = 99
	for table in ["_srv_seated", "_srv_hacked", "_srv_hack_ready", "_srv_hits", "_srv_drop_at", "_srv_offline"]:
		game.set(table, {})
	game._srv_hack_global_ready = 0
	game.wifi_password = "abcdef"  # jamais tire (des chiffres) : un nouveau code se voit
	game.wifi_connected = true
	return me


func _end() -> void:
	var game := autoload("Game")
	for name in STATE:
		game.set(name, _saved[name])
	for name in RULES:
		game.rules.set(name, _saved_rules[name])
	autoload("Net").players = _saved_players


func test_chance_grows_with_each_hack() -> void:
	var game := autoload("Game")
	var rules: Resource = game.rules
	ok(is_equal_approx(game.wifi_drop_chance(1), rules.wifi_drop_chance_per_hack), "premier hack : la chance de base")
	ok(game.wifi_drop_chance(2) > game.wifi_drop_chance(1), "plus de hacks, plus de risque")
	ok(is_equal_approx(game.wifi_drop_chance(50), rules.wifi_drop_chance_max), "plafonnee")
	eq(game.wifi_drop_chance(0), 0.0, "jamais hacke : jamais coupe")


func test_each_hack_rolls_for_its_target_only() -> void:
	var game := autoload("Game")
	var me := _begin(true)
	game._larper_id = me
	game._req_hack(5, "wizz")
	eq(int(game._srv_hits.get(5, 0)), 1, "le hack compte pour sa cible")
	ok(game._srv_drop_at.has(5), "perte du Wi-Fi programmee pour la cible")
	ok(not game._srv_drop_at.has(me), "pas pour le larpeur")
	_end()


func test_lose_and_find_the_wifi() -> void:
	var game := autoload("Game")
	var me := _begin(true)
	var received: Array = []
	var listen := func(id: StringName, _hack_seed: int) -> void: received.append(id)
	game.hack_received.connect(listen)
	game._roll_wifi_drop(me)
	game._roll_wifi_drop(me)
	eq(int(game._srv_hits[me]), 2, "deux hacks comptes")
	eq(game._srv_drop_at.size(), 1, "une seule perte programmee a la fois")
	game._srv_drop_at.clear()
	game._drop_wifi(me)
	ok(not game.wifi_connected, "plus de Wi-Fi")
	eq(received, [game.WIFI_DROP], "le panneau s'ouvre sur son PC")
	var code: String = game.wifi_password
	ok(code.length() == game.WIFI_PASSWORD_LENGTH and code.is_valid_int(), "nouveau code en chiffres : %s" % code)
	ok(not game.join_wifi("x" + code), "mauvais code")
	ok(game.join_wifi(code.left(3) + " " + code.substr(3)), "tape comme affiche, avec l'espace")
	ok(game.wifi_connected and not game._srv_offline.has(me), "le Wi-Fi revient, l'hote ne l'attend plus")
	game.hack_received.disconnect(listen)
	_end()


## Quelqu'un est deja parti lire le code : il ne change pas sous ses yeux.
func test_code_stays_while_someone_looks_for_it() -> void:
	var game := autoload("Game")
	var me := _begin(true)
	game._srv_offline[5] = true
	game._drop_wifi(me)
	eq(game.wifi_password, "abcdef", "meme code pour les deux")
	_end()


func test_larper_and_other_phases_keep_the_wifi() -> void:
	var game := autoload("Game")
	var me := _begin(true)
	game._larper_id = me
	game.is_larper = true
	game._drop_wifi(me)
	ok(game.wifi_connected, "le larpeur ne perd jamais le Wi-Fi")
	game._larper_id = 99
	game.is_larper = false
	game.phase = game.Phase.TALK
	game._drop_wifi(me)
	ok(game.wifi_connected, "seulement pendant la recherche")
	_end()


## Deux raisons de couper la connexion (Unplugged, Wi-Fi) : elle ne revient qu'a la fin de la derniere.
func test_offline_reasons_add_up() -> void:
	var browser := (load(BROWSER_SCENE) as PackedScene).instantiate() as Browser
	(Engine.get_main_loop() as SceneTree).root.add_child(browser)
	browser.set_offline(true)
	browser.set_offline(true, &"wifi")
	browser.set_offline(false)
	ok(browser.offline, "le Wi-Fi manque encore")
	browser.set_offline(false, &"wifi")
	ok(not browser.offline, "tout est revenu")
	browser.queue_free()
