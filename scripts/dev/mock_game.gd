class_name MockGame
extends RefCounted
## Partie de test lancee depuis l'outil de dev (F10, autoload DevScenes) : heberge en local,
## lance des bots (BotLauncher), demarre, puis avance le chrono de l'hote phase par phase
## jusqu'au moment voulu. Tout le reste tourne pour de vrai (reseau, bots, scenes).

enum Speaker { ANY, ME, OTHER }


## Termine la phase en cours (hote seulement) : la suivante arrive a la prochaine frame.
static func skip_phase() -> void:
	if Net.is_host() and Game.phase != Game.Phase.LOBBY:
		Game.time_left = 0.001  # 0 tout court bloque le chrono (Game._process l'ignore)


## Renvoie "" quand la partie est arrivee a `target`, sinon pourquoi elle n'y est pas.
## `speaker` ne compte que pour TALK_INTRO et TALK. `port` : un autre que celui du jeu si une
## partie tourne deja sur ce PC.
static func start(target: Game.Phase, speaker: Speaker, bots: int, role: Game.TestRole, port := Net.DEFAULT_PORT) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if Net.is_active():
		Net.leave()  # les bots de la partie precedente se ferment seuls
		await tree.process_frame
	var main_scene: String = ProjectSettings.get_setting("application/run/main_scene")
	if tree.current_scene == null or tree.current_scene.scene_file_path != main_scene:
		tree.change_scene_to_file(main_scene)
		await tree.process_frame
		await tree.process_frame
	if Net.host_enet(port) != OK:
		return "port %d already in use" % port
	bots = maxi(bots, Game.rules.min_players - 1)
	BotLauncher.spawn(bots, port)
	var deadline := Time.get_ticks_msec() + 60_000
	while Net.players.size() < bots + 1:
		if Time.get_ticks_msec() > deadline or not Net.is_active():
			return "the bots did not join within 60 s"
		await tree.process_frame
	if target == Game.Phase.LOBBY:
		return ""
	Game.set_test_role(role)
	if target == Game.Phase.FINAL:
		Game.set_rounds(1, false)  # une seule manche a traverser
	Game.start_game()
	while not _reached(target, speaker):
		# L'ordre des phases depend du mode (WRITE, JUDGE, ANSWERS, DEBATE) : on avance jusqu'a la
		# cible, au pire jusqu'a la fin de partie.
		var over := Game.phase == Game.Phase.FINAL and target != Game.Phase.FINAL
		if Game.phase == Game.Phase.LOBBY or over or not Net.is_active():
			return "the game went past %s without matching" % Game.Phase.keys()[target]
		skip_phase()
		await Game.phase_changed
	return ""


## Comme start(), sans attendre : pour un appelant qui disparait au changement de scene (la
## galerie d'interface). Le resultat part dans la console.
static func run(target: Game.Phase, speaker: Speaker, bots: int, role: Game.TestRole) -> void:
	var error: String = await start(target, speaker, bots, role)
	if error.is_empty():
		print("MockGame: at ", Game.Phase.keys()[Game.phase])
	else:
		push_warning("MockGame: " + error)


static func _reached(target: Game.Phase, speaker: Speaker) -> bool:
	if Game.phase != target:
		return false
	if target != Game.Phase.TALK and target != Game.Phase.TALK_INTRO:
		return true
	match speaker:
		Speaker.ME:
			return Game.is_local_speaker()
		Speaker.OTHER:
			return not Game.is_local_speaker()
	return true
