extends "res://tests/test_case.gd"
## Hack "Unplugged" : seulement sur un joueur debout (refus de l'hote), et navigateur hors
## ligne (la page affichee reste, tout le reste tombe sur la page "pas de connexion", qui
## part aussi vers l'ecran reconstruit chez le larpeur).

const BROWSER_SCENE := "res://scenes/desktop/browser/browser.tscn"
const ARTICLE_URL := "http://www.example.com/article"
const OTHER_URL := "http://www.example.com/autre"
const ROOM_SCENE := "res://scenes/world/server_room.tscn"
const STATE := ["phase", "_larper_id", "_srv_seated", "_srv_hacked", "_srv_hack_ready", "_srv_hack_global_ready",
	"_srv_positions", "_srv_usb", "wifi_routers"]


func test_unplugged_in_catalog() -> void:
	var def := (autoload("Game").catalog as HackCatalog).find(&"unplugged")
	if not ok(def != null, "hack unplugged absent du catalogue"):
		return
	ok(def.requires_standing, "unplugged doit exiger une victime debout")
	eq(def.kind, HackDef.Kind.OVERLAY, "unplugged survit aux navigations (OVERLAY)")
	var effect := def.scene.instantiate()
	ok(effect is HackEffect, "la scene d'unplugged herite de HackEffect")
	effect.free()


## L'hote refuse le hack tant que la cible est assise (ou qu'il ne sait rien d'elle), et
## retient l'etat assis/debout envoye par _req_move.
func test_host_refuses_seated_target() -> void:
	var game := autoload("Game")
	var net := autoload("Net")
	var saved := {}
	for name in STATE:
		saved[name] = game.get(name)
		if saved[name] is Dictionary or saved[name] is Array:
			saved[name] = saved[name].duplicate(true)
	var saved_players: Dictionary = net.players
	var me: int = game.multiplayer.get_unique_id()
	var room := (load(ROOM_SCENE) as PackedScene).instantiate() as ServerRoom
	(Engine.get_main_loop() as SceneTree).root.add_child(room)
	game.phase = game.Phase.RESEARCH
	game._larper_id = me
	game._srv_hacked = {}
	game._srv_hack_ready = {}
	game._srv_hack_global_ready = 0
	# Le larpeur, debout devant le routeur de la cible, la cle chargee d'Unplugged.
	game.wifi_routers.assign([2])
	game._srv_usb = "unplugged"
	game._srv_seated = {me: false}
	game._srv_positions = {me: room.routers[0].global_position}
	net.players = {me: {"id": me, "name": "Larper", "bot": true}, 2: {"id": 2, "name": "Expert", "bot": true}}
	game._req_hack(2, 0)
	ok(not game._srv_hacked.has(2), "cible jamais vue bouger : consideree assise, hack refuse")
	game._srv_seated[2] = true
	game._req_hack(2, 0)
	ok(not game._srv_hacked.has(2), "cible assise : hack refuse")
	ok(not game._srv_hack_ready.has("unplugged"), "un refus ne consomme pas la recharge")
	eq(game._srv_usb, "unplugged", "un refus garde le hack sur la cle")
	room.free()
	# Seul dans la partie : le relais du mouvement ne part vers personne.
	net.players = {me: {"id": me, "name": "Larper", "bot": true}}
	game._req_move(Vector3(1.0, 0.0, 1.0), 0.0, 0.0, false)
	eq(game._srv_seated.get(me), false, "debout retenu par l'hote")
	eq(game._srv_positions.get(me), Vector3(1.0, 0.0, 1.0), "sa place aussi (routeur a portee ?)")
	game._req_move(Vector3.ZERO, 0.0, 0.0, true)
	eq(game._srv_seated.get(me), true, "assis retenu par l'hote")
	for name in STATE:
		game.set(name, saved[name])
	net.players = saved_players


func test_browser_offline() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var browser := (load(BROWSER_SCENE) as PackedScene).instantiate() as Browser
	tree.root.add_child(browser)
	browser._cache[ARTICLE_URL] = {
		"kind": "article", "title": "Article", "host": "www.example.com",
		"blocks": [{"type": "p", "text": "Texte de la page."}], "image": "", "footer": "",
	}
	browser._cache[OTHER_URL] = browser._cache[ARTICLE_URL].duplicate()
	browser.navigate(ARTICLE_URL)
	var article := browser.get_active_page()
	browser.set_offline(true)
	ok(browser.get_active_page() == article, "la page deja affichee reste a l'ecran")
	browser.navigate(OTHER_URL)
	ok(browser.get_active_page() != article, "une nouvelle page echoue")
	var view := browser.get_screen_view()
	eq(view.get("kind"), "offline", "page vue par le larpeur")
	var page := ScreenState.clean_page(ScreenState.make_page(3, view, "", "", ""))
	eq(page.get("kind"), ScreenState.PageKind.OFFLINE, "la page hors ligne passe ScreenState")
	browser.go_back()
	eq(browser.get_screen_view().get("kind"), "offline", "precedent echoue aussi, meme en cache")
	eq(browser.current_url, ARTICLE_URL, "l'adresse visee reste celle de la page demandee")
	# Ecran reconstruit chez le larpeur.
	var mirror := (load(BROWSER_SCENE) as PackedScene).instantiate() as Browser
	mirror.remote_view = true
	tree.root.add_child(mirror)
	mirror.show_remote_page(page)
	eq(mirror.get_screen_view().get("kind"), "offline", "le miroir affiche la page hors ligne")
	mirror.queue_free()
	# Connexion rendue : la page hors ligne se recharge seule.
	browser.set_offline(false)
	await tree.process_frame
	ok(browser.get_active_page() == article, "la page revient avec la connexion")
	browser.queue_free()
	await tree.process_frame
