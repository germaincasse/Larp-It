extends Node
## Outils de developpement pilotes par la ligne de commande (voir autoloads/args.gd).
## Permet de tester une partie complete tout seul :
##
##   hote    : godot --path . -- --host --fast --autostart=3 --no-steam
##   bots    : godot --headless --path . -- --join=127.0.0.1 --bot --no-steam   (x2)
##
## --bot fait jouer l'instance toute seule : recherches, hacks, votes au hasard.
## --shots=DOSSIER enregistre une capture a chaque changement de phase, et quand on perd ou
## retrouve le Wi-Fi pendant la recherche (scenes/hacks/wifi_drop).

## Delai avant le premier hack d'un bot larpeur, en secondes (minimum, maximum).
@export var bot_first_hack_delay: Vector2 = Vector2(12.0, 22.0)
## Temps entre deux hacks d'un bot larpeur, en secondes (minimum, maximum).
@export var bot_hack_interval: Vector2 = Vector2(25.0, 45.0)

## Chance qu'un bot sorte ou range son telephone a chaque action pendant un expose.
@export_range(0.0, 1.0) var bot_phone_chance: float = 0.3
## Chance qu'un bot du public lance un objet sur l'orateur, a chacune de ses actions.
@export_range(0.0, 1.0) var bot_throw_chance: float = 0.6

## Chances qu'un bot larpeur censure l'orateur, ou use d'un pouvoir de son telephone, a chaque action.
@export_range(0.0, 1.0) var bot_bleep_chance: float = 0.5
@export_range(0.0, 1.0) var bot_power_chance: float = 0.15

var _shot_dir := ""
var _shot_index := 0
var _bot_rng := RandomNumberGenerator.new()
var _bot_timer := 0.0
var _bot_hack_timer := 0.0
var _bot_phone_up := false
var _bot_at_router := false  ## debout dans la salle des serveurs, a lire le code (_bot_fix_wifi)
var _bot_hacking := false  ## (bot larpeur) un hack en route : cle, routeur, retour (_bot_hack_run)
var _shot_wifi := true  ## (--shots) dernier etat du Wi-Fi capture
var _bots_seen := 0
var _fake_chat_timer := 0.0
## Sujets deja ecrits par ce bot (mode player_topics) : il n'ecrit jamais deux fois le meme.
var _bot_topics_used: Dictionary = {}
const FAKE_CHAT_INTERVAL := 3.0


func _ready() -> void:
	_bot_rng.randomize()
	if Args.has("bot") and DisplayServer.get_name() != "headless":
		# Fenetre cachee hors de l'ecran (BotLauncher) : elle ne doit jamais prendre le clavier.
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	if Args.has("shots"):
		_shot_dir = Args.get_str("shots")
		DirAccess.make_dir_recursive_absolute(_shot_dir)
		Game.wifi_changed.connect(func() -> void:
			if Game.phase == Game.Phase.RESEARCH and Game.wifi_connected != _shot_wifi:
				_shot_wifi = Game.wifi_connected
				_capture_later("wifi_back" if _shot_wifi else "wifi_lost"))
	if Args.has("ready"):  # invite humain d'un test : pret d'office, comme un bot
		Net.session_started.connect(func() -> void: Net.send_ready.call_deferred(true))
	if Args.has("quit-after"):
		get_tree().create_timer(float(Args.get_int("quit-after", 60))).timeout.connect(get_tree().quit)
	Game.phase_changed.connect(_on_phase_changed)
	Net.players_changed.connect(_on_players_changed)
	Net.session_ended.connect(_on_session_ended)
	_auto_connect.call_deferred()


func _auto_connect() -> void:
	var port := Args.get_int("port", Net.DEFAULT_PORT)
	if Args.has("host"):
		var err := Net.host_enet(port)
		if err != OK:
			push_error("Impossible d'heberger sur le port %d (erreur %d)." % [port, err])
	elif Args.has("join"):
		var address := Args.get_str("join")
		Net.join_enet(address if not address.is_empty() else "127.0.0.1", port)


func _on_session_ended(_reason: String) -> void:
	# Un bot n'a rien a faire dans le menu : il s'arrete quand la partie disparait.
	if Args.has("bot"):
		get_tree().quit()


func _on_players_changed() -> void:
	# Une fenetre de bot qui s'ouvre vole le premier plan : le joueur le reprend.
	var bots := Net.players.values().filter(func(info: Dictionary) -> bool: return bool(info.get("bot", false))).size()
	if bots > _bots_seen and not Args.has("bot"):
		DisplayServer.window_move_to_foreground()
	_bots_seen = bots
	var wanted := Args.get_int("autostart", 0)
	if wanted > 0 and Net.is_host() and Game.phase == Game.Phase.LOBBY and Net.players.size() >= wanted:
		# Laisse le temps au lobby de s'afficher (et a la capture d'etre prise).
		await get_tree().create_timer(2.0).timeout
		if Game.can_start():
			Game.start_game()


func _on_phase_changed(phase: Game.Phase) -> void:
	_bot_timer = _bot_rng.randf_range(2.0, 4.0)
	_bot_phone_up = false
	_bot_at_router = false
	# --bot-hack (tests) : des la premiere action, pour voir le hack en entier avant la fin.
	_bot_hack_timer = 0.0 if Args.has("bot-hack") else _bot_rng.randf_range(bot_first_hack_delay.x, bot_first_hack_delay.y)
	if Args.has("quit-after"):
		print("[phase] ", Game.Phase.keys()[phase])  # tests automatiques : on voit jusqu'ou la partie est allee
	if not _shot_dir.is_empty():
		_capture_later(Game.Phase.keys()[phase])
	if Args.has("autostart") and Net.is_host() and phase == Game.Phase.FINAL:
		await get_tree().create_timer(6.0).timeout
		Game.host_continue()


func _process(delta: float) -> void:
	_fake_chat(delta)
	if not Args.has("bot") or not Net.is_active():
		return
	_bot_hack_timer -= delta
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = _bot_rng.randf_range(3.0, 6.0)
	match Game.phase:
		Game.Phase.WRITE when Game.accomplice_round:
			if not Game.topic_sent:
				Game.submit_question(Game.fallback_question(Game.content_lang))
		Game.Phase.ANSWERS:
			# Une reponse de plus a chaque tour, puis valide a la troisieme.
			if not Game.is_larper and not Game.answers_sent:
				var answers := Game.my_answers.duplicate()
				answers.append(_bot_pick_topic())
				Game.submit_answers(answers, answers.size() >= 3)
		Game.Phase.WRITE:
			if not Game.topic_sent:
				var topic := Args.get_str("bot-topic")  # test du filtre de gros mots
				Game.submit_topic(topic if not topic.is_empty() else _bot_pick_topic())
		Game.Phase.RESEARCH:
			_bot_research()
		Game.Phase.TALK:
			_bot_talk()
		Game.Phase.JUDGE:
			if not Game.has_judged and not Game.is_local_speaker():
				Game.judge_challenge(_bot_rng.randf() < 0.6)
		Game.Phase.VOTE:
			_bot_vote()
		Game.Phase.DEBATE:
			if Net.local_id() not in Game.buzzed and _bot_rng.randf() < 0.3:
				Game.buzz()


## (mode player_topics) Un sujet au hasard parmi tous ceux du jeu, dans la langue du salon,
## jamais deja ecrit par ce bot. Repli sur une petite liste si les fichiers manquent.
func _bot_pick_topic() -> String:
	var pool: Array[String] = []
	for entry: Dictionary in Game.topic_entries():
		for s: Variant in entry.get("subjects", []):
			if s is Dictionary:
				var topic_name := str((s as Dictionary).get("name", "")).strip_edges()
				if not topic_name.is_empty() and not _bot_topics_used.has(topic_name):
					pool.append(topic_name)
	if pool.is_empty():
		pool.assign(["Theremin", "Emu War", "Blobfish", "Jackalope"])
	var topic := pool[_bot_rng.randi() % pool.size()]
	_bot_topics_used[topic] = true
	return topic


## --fake-chat=TEXTE : pendant les exposes, un faux spectateur Twitch (--fake-chat-author)
## ecrit TEXTE toutes les FAKE_CHAT_INTERVAL secondes, comme une vraie ligne du chat (filtre compris).
func _fake_chat(delta: float) -> void:
	if not Args.has("fake-chat") or Game.phase != Game.Phase.TALK:
		return
	_fake_chat_timer -= delta
	if _fake_chat_timer > 0.0:
		return
	_fake_chat_timer = FAKE_CHAT_INTERVAL
	var author := Args.get_str("fake-chat-author", "Viewer").replace(" ", "_")
	Twitch.call(&"_on_line", "@display-name=%s;emotes= :%s!%s@%s.tmi.twitch.tv PRIVMSG #larp_test :%s"
		% [author, author.to_lower(), author.to_lower(), author.to_lower(), Args.get_str("fake-chat")])


func _bot_research() -> void:
	if Game.is_larper and not Game.larper_unlocked:
		# Un bot larpeur ne mitraille pas : un hack de temps en temps seulement.
		if _bot_hack_timer > 0.0 or _bot_hacking:
			return
		_bot_hack_timer = _bot_rng.randf_range(bot_hack_interval.x, bot_hack_interval.y)
		var targets := Net.player_ids().filter(func(id: int) -> bool:
			return id != Net.local_id() and id not in Game.hacked_players)
		var ready_hacks := Game.catalog.hacks.filter(func(hack: HackDef) -> bool:
			return hack != null and Game.hack_cooldown_left(hack.id) <= 0.0)
		if not targets.is_empty() and not ready_hacks.is_empty():
			var hack: HackDef = ready_hacks[_bot_rng.randi() % ready_hacks.size()]
			if Args.has("bot-hack"):  # tests : toujours le meme hack
				hack = Game.catalog.find(StringName(Args.get_str("bot-hack")))
			_bot_hack_run(hack, targets[_bot_rng.randi() % targets.size()])
		return
	_bot_browse()


## Un hack de bot larpeur fait comme un joueur : le hack sur sa cle a son bureau, la cle sur le
## routeur de sa cible, puis retour au bureau. Une seconde entre chaque : la cle (Game.usb_hack),
## puis sa place devant le routeur (Game.send_move) arrivent avant l'etape suivante.
func _bot_hack_run(hack: HackDef, target_id: int) -> void:
	_bot_hacking = true
	Game.load_usb(hack.id)
	await get_tree().create_timer(1.0).timeout
	var room := get_tree().root.find_child("CdiPhase", true, false)
	var router := int(room.call(&"go_to_router", target_id)) if room != null and Game.usb_hack == hack.id else -1
	if router >= 0:
		await get_tree().create_timer(1.0).timeout
		Game.request_hack(target_id, router)
		if is_instance_valid(room):
			room.call(&"go_back_to_seat")
	_bot_hacking = false


## Un bot expert se sert vraiment de son bureau, pour que le larpeur le voie faire :
## il cherche son sujet, ouvre des resultats, fait defiler, prend des notes.
func _bot_browse() -> void:
	if not Game.wifi_connected:
		_bot_fix_wifi()
		return
	var desktop := get_tree().root.find_child("Desktop", true, false) as Desktop
	if desktop == null or not desktop.is_visible_in_tree():
		return
	var browser := desktop.browser
	if browser.is_loading():
		return
	var page := browser.get_active_page()
	if page is PageResults:
		var urls: Array = []
		for row: Control in (page as PageResults).get_rows():
			if row.visible and not (row as SearchResultRow).url.is_empty():
				urls.append((row as SearchResultRow).url)
		if not urls.is_empty() and _bot_rng.randf() < 0.75:
			browser.navigate(urls[_bot_rng.randi() % urls.size()])
			return
	elif page is PageArticle:
		var roll := _bot_rng.randf()
		if roll < 0.5:
			var bar := browser.scroll.get_v_scroll_bar()
			browser.scroll.scroll_vertical += int(bar.page * _bot_rng.randf_range(0.5, 1.2))
		elif roll < 0.8:
			# Le bloc-notes passe devant le temps d'ecrire une ligne, puis le navigateur revient.
			var notes := desktop.find_child("Notes", true, false) as TextEdit
			(desktop.find_child("NotepadWindow", true, false) as OsWindow).open()
			notes.set_caret_line(notes.get_line_count() - 1)
			notes.set_caret_column(notes.get_line(notes.get_line_count() - 1).length())
			notes.insert_text_at_caret("- %s\n" % browser.current_title.left(50))
			get_tree().create_timer(2.0).timeout.connect((desktop.find_child("BrowserWindow", true, false) as OsWindow).open)
		else:
			browser.go_back()
		return
	if page is PageMessage and browser.current_url != browser.home_url():
		browser.go_home()  # page en erreur : on n'insiste pas
		return
	browser.search(Game.subject)


## Wi-Fi perdu : un bot se leve, va lire son code dans la salle des serveurs, revient le taper.
func _bot_fix_wifi() -> void:
	var room := get_tree().root.find_child("CdiPhase", true, false)
	if room == null:
		return
	if not _bot_at_router:
		_bot_at_router = true
		room.call(&"go_to_router")
	else:
		_bot_at_router = false
		room.call(&"go_back_to_seat")
		var panel := get_tree().root.find_child("WifiDrop", true, false)
		if panel != null:
			(panel.get_node(^"%Password") as LineEdit).text = str(Game.wifi_codes.get(Net.local_id(), ""))
			(panel.get_node(^"%ConnectButton") as Button).pressed.emit()


func _bot_talk() -> void:
	# De temps en temps, un bot sort son telephone ou le range.
	if _bot_rng.randf() < bot_phone_chance:
		_bot_phone_up = not _bot_phone_up
		Game.send_phone(_bot_phone_up)
	if Game.has_phone_powers():
		_bot_sabotage()
	if Game.is_local_speaker():
		# Un bot gribouille un trait puis rend l'antenne.
		var points := PackedVector2Array()
		var origin := Vector2(_bot_rng.randf_range(0.2, 0.6), _bot_rng.randf_range(0.3, 0.7))
		for i in 12:
			points.append(origin + Vector2(i * 0.02, sin(i * 0.9) * 0.05))
		var marker := _bot_rng.randi() % Whiteboard.MARKER_COLORS.size()
		Game.whiteboard_stroke.emit(points, marker, 6.0, true)
		Game.send_stroke(points, marker, 6.0, true)
		if Game.time_left < Game.rules.talk_time - 6.0:
			Game.end_talk()
	elif _bot_rng.randf() < bot_throw_chance:
		# Un bot du public lance un objet sur l'orateur (la scene de conference vise pour lui).
		var stage := get_tree().root.find_child("StagePhase", true, false)
		if stage != null and stage.has_method(&"throw_at_speaker"):
			stage.call(&"throw_at_speaker")


## Un bot larpeur se sert de son telephone (PhoneApps) : un petit bip, et de temps en temps un
## buzz pour un autre ou un echange de sujets (l'hote les limite a un par manche).
func _bot_sabotage() -> void:
	if _bot_rng.randf() < bot_bleep_chance:
		Game.set_bleep(true)
		get_tree().create_timer(_bot_rng.randf_range(0.4, 1.2)).timeout.connect(Game.set_bleep.bind(false))
	if _bot_rng.randf() > bot_power_chance:
		return
	var waiting := Game.swappable_ids()
	if waiting.size() >= 2 and Game.POWER_SWAP not in Game.powers_used:
		waiting.shuffle()
		Game.swap_subjects(waiting[0], waiting[1])
		return
	var others := Game.unbuzzed().filter(func(id: int) -> bool: return id != Net.local_id())
	if not others.is_empty() and Game.POWER_BUZZ not in Game.powers_used:
		Game.buzz_for(others[_bot_rng.randi() % others.size()])


func _bot_vote() -> void:
	if Game.has_voted:
		return
	var candidates: Array = []
	for talk: Dictionary in Game.talks:
		if int(talk["id"]) != Net.local_id():
			candidates.append(int(talk["id"]))
	candidates.shuffle()
	var others := Net.player_ids().filter(func(id: int) -> bool: return id != Net.local_id())
	var suspect: int = others[_bot_rng.randi() % others.size()] if not others.is_empty() else 0
	# Le suspect a deja sa place (la derniere) : il n'est pas classe en plus.
	candidates.erase(suspect)
	Game.submit_vote(candidates.slice(0, Game.vote_picks), suspect)


func _capture_later(label: String) -> void:
	var index := _shot_index
	_shot_index += 1
	await get_tree().create_timer(1.6).timeout
	var image := get_viewport().get_texture().get_image()
	image.save_png("%s/%02d_%s.png" % [_shot_dir, index, label.to_lower()])
	# --shots-late=N : une deuxieme capture N secondes plus tard, si la phase n'a pas change.
	var late := Args.get_int("shots-late", 0)
	if late > 0:
		var phase_then := Game.phase
		await get_tree().create_timer(float(late)).timeout
		if Game.phase == phase_then:
			get_viewport().get_texture().get_image().save_png("%s/%02d_%s_plus%ds.png" % [_shot_dir, index, label.to_lower(), late])
