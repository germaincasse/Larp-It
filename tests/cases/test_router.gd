extends "res://tests/test_case.gd"
## Perte du Wi-Fi (scenes/hacks/wifi_drop) : plus un joueur se fait hacker, plus il risque de la
## subir, lui seul ; le larpeur n'y peut rien ; chaque joueur a son code, montre par des routeurs
## qui changent de joueur regulierement. Le larpeur lance ses hacks depuis sa console : les
## routeurs qui montrent le code de la cible font des etincelles.

const BROWSER_SCENE := "res://scenes/desktop/browser/browser.tscn"
const ROOM_SCENE := "res://scenes/world/server_room.tscn"
const STATE := ["phase", "_larper_id", "is_larper", "_srv_seated", "_srv_hacked", "_srv_hack_ready", "_srv_hack_global_ready",
	"time_left", "phase_duration", "wifi_codes", "wifi_routers", "wifi_connected", "_srv_hits", "_srv_drop_at", "_srv_offline", "_stats"]
const RULES := ["wifi_drop_chance_per_hack", "wifi_drop_chance_max"]

var _saved := {}
var _saved_rules := {}
var _saved_players := {}


func _begin(always_drop: bool = false) -> int:
	var game := autoload("Game")
	for name in STATE:
		_saved[name] = game.get(name)
		if _saved[name] is Dictionary or _saved[name] is Array:
			_saved[name] = _saved[name].duplicate(true)
	for name in RULES:
		_saved_rules[name] = game.rules.get(name)
	if always_drop:
		game.rules.wifi_drop_chance_per_hack = 1.0
		game.rules.wifi_drop_chance_max = 1.0
	_saved_players = autoload("Net").players
	var me: int = game.multiplayer.get_unique_id()
	autoload("Net").players = {me: {"id": me, "name": "Me", "bot": true, "color_index": 2},
		5: {"id": 5, "name": "Ann", "bot": true, "color_index": 4}}
	game.phase = game.Phase.RESEARCH
	game.is_larper = false
	game._larper_id = 99
	for table in ["_srv_seated", "_srv_hacked", "_srv_hack_ready", "_srv_hits", "_srv_drop_at", "_srv_offline"]:
		game.set(table, {})
	game._srv_hack_global_ready = 0
	game.wifi_codes = {me: "abcdef", 5: "ghijkl"}  # jamais tires (des chiffres) : un nouveau code se voit
	game.wifi_routers.assign([me, 5])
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


## Le hack part de la console du larpeur, ou qu'il soit ; les routeurs qui montrent le code de la
## cible font des etincelles. Puis la recharge globale bloque tous les hacks.
func test_hack_goes_from_the_console_and_zaps_the_targets_routers() -> void:
	var game := autoload("Game")
	var me := _begin()
	var room := _add_room()
	game._req_hack(5, "wizz")
	ok(not game._srv_hacked.has(5), "seul le larpeur hacke")
	game._larper_id = me
	game._req_hack(5, "nope")
	ok(not game._srv_hacked.has(5), "hack inconnu refuse")
	game._req_hack(me, "wizz")
	ok(not game._srv_hacked.has(me), "pas sur soi")
	var zapped: Array[int] = []
	var listen := func(router_index: int) -> void: zapped.append(router_index)
	game.router_hacked.connect(listen)
	game._req_hack(5, "wizz")
	game.router_hacked.disconnect(listen)
	ok(game._srv_hacked.has(5), "depuis la console : le hack part")
	eq(zapped, [1] as Array[int], "tous apprennent quel routeur montre la cible")
	ok(_sparks(room.routers[1]) > 0, "ce routeur fait des etincelles")
	eq(_sparks(room.routers[0]), 0, "pas les autres")
	ok(int(game._srv_hack_ready.get("wizz", 0)) > Time.get_ticks_msec(), "la recharge du hack court")
	game._srv_hacked.clear()
	game._req_hack(5, "wizz")
	ok(not game._srv_hacked.has(5), "pendant sa recharge : rien ne part")
	if game.rules.hack_global_cooldown > 0.0:
		ok(game._srv_hack_global_ready > Time.get_ticks_msec(), "la recharge globale court")
	room.free()
	_end()


func _sparks(router: Node) -> int:
	return router.find_children("*", "CPUParticles3D", false, false).size()


func test_zap_is_heard_only_in_the_server_room() -> void:
	var room := _add_room()
	var sfx := autoload("Sfx")
	var heard := func() -> int: return sfx.find_children("*", "AudioStreamPlayer3D", false, false).size()
	var camera := Camera3D.new()
	room.add_child(camera)
	camera.make_current()
	camera.global_position = room.to_global(Vector3(room.half_size + 3.0, 1.6, 0.0))
	var before: int = heard.call()
	room.routers[0].zap()
	eq(heard.call(), before, "de la salle des PC : on ne l'entend pas")
	camera.global_position = room.routers[0].global_position + Vector3.UP
	room.routers[0].zap()
	eq(heard.call(), before + 1, "dans la salle des serveurs : le gresillement")
	room.free()


func _add_room() -> ServerRoom:
	var room := (load(ROOM_SCENE) as PackedScene).instantiate() as ServerRoom
	(Engine.get_main_loop() as SceneTree).root.add_child(room)
	return room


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
	var code: String = game.wifi_codes[me]
	ok(code.length() == game.WIFI_PASSWORD_LENGTH and code.is_valid_int(), "nouveau code en chiffres : %s" % code)
	ok(not game.join_wifi("x" + code), "mauvais code")
	ok(not game.join_wifi("ghijkl"), "le code d'un autre joueur ne marche pas")
	ok(game.join_wifi(code.left(3) + " " + code.substr(3)), "tape comme affiche, avec l'espace")
	ok(game.wifi_connected and not game._srv_offline.has(me), "le Wi-Fi revient, l'hote ne l'attend plus")
	game.hack_received.disconnect(listen)
	_end()


## Quelqu'un est deja parti chercher son code : rien ne change pour lui quand un autre est coupe.
func test_a_drop_only_changes_its_own_code() -> void:
	var game := autoload("Game")
	var me := _begin(true)
	game._srv_offline[5] = true
	game._drop_wifi(me)
	eq(game.wifi_codes[5], "ghijkl", "le code de l'autre reste")
	eq(game.wifi_routers, [me, 5] as Array[int], "les routeurs aussi")
	_end()


func test_shuffle_covers_everyone_and_keeps_codes() -> void:
	var game := autoload("Game")
	var me := _begin()
	autoload("Net").players[7] = {"id": 7, "name": "New", "bot": true}
	autoload("Net").players[8] = {"id": 8, "name": "Out", "bot": true, "spectator": true}
	game._shuffle_wifi()
	eq(game.wifi_routers.size(), game.WIFI_ROUTERS, "tous les routeurs servent")
	for id: int in [me, 5, 7]:
		ok(id in game.wifi_routers, "au moins un routeur pour %d" % id)
	ok(not 8 in game.wifi_routers, "rien pour un spectateur")
	eq([game.wifi_codes[me], game.wifi_codes[5]], ["abcdef", "ghijkl"], "un code deja lu reste bon")
	eq(str(game.wifi_codes[7]).length(), game.WIFI_PASSWORD_LENGTH, "un code pour l'arrivant")
	_end()


func test_shuffle_countdown_restarts() -> void:
	var game := autoload("Game")
	_begin()
	var step: float = game.rules.wifi_shuffle_time
	game.phase_duration = step * 3.0
	game.time_left = game.phase_duration
	near(game.wifi_shuffle_left(), step, 0.001, "debut de la recherche")
	game.time_left -= step - 1.0
	near(game.wifi_shuffle_left(), 1.0, 0.001, "une seconde avant le melange")
	game.time_left -= 2.0
	near(game.wifi_shuffle_left(), step - 1.0, 0.001, "reparti")
	_end()


## Le code n'apparait qu'apres un appui, a la couleur de son joueur, et se cache au melange.
func test_router_shows_a_code_only_when_pressed() -> void:
	var game := autoload("Game")
	var me := _begin()
	var room := (load(ROOM_SCENE) as PackedScene).instantiate() as ServerRoom
	(Engine.get_main_loop() as SceneTree).root.add_child(room)
	eq(room.routers.size(), game.WIFI_ROUTERS, "autant de routeurs que Game en distribue")
	var router := room.routers[0]
	var label := router.get_node("Code") as Label3D
	ok(not "abc" in label.text, "rien avant l'appui")
	router.press()
	eq(label.text, "abc def", "le code apres l'appui")
	eq(router._name.text, "Me", "le nom de son joueur au-dessus")
	eq(label.modulate, autoload("Net").player_color(me), "la couleur du joueur")
	game._rpc_wifi(game.wifi_codes, [5, me])
	ok(not router.is_revealed() and label.text == "- - -", "cache au melange")
	router.press()
	eq(label.text, "ghi jkl", "l'autre joueur maintenant")
	router._process(router.reveal_time + 0.1)
	eq(label.text, "- - -", "cache apres quelques secondes")
	room.queue_free()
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
