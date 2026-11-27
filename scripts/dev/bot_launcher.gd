class_name BotLauncher
extends RefCounted
## Lance des joueurs automatiques pour tester une partie tout seul.
## Chaque bot est une copie du jeu qui rejoint la partie locale, joue au hasard, et se
## ferme toute seule quand la partie disparait. Il a une vraie fenetre (rangee hors de
## l'ecran, sans son) pour que son bureau soit dessine : le larpeur voit son ecran.

const BOT_NAMES: PackedStringArray = ["Kevin", "Jennifer", "Dylan", "Cindy", "Jordan", "Mélissa", "Bryan"]
const WINDOW_SIZE := Vector2i(1280, 720)


## Renvoie le nombre de bots effectivement lances.
static func spawn(count: int, port: int = Net.DEFAULT_PORT) -> int:
	# A gauche de tous les ecrans : la fenetre se dessine, mais personne ne la voit.
	var left := 0
	for screen in DisplayServer.get_screen_count():
		left = mini(left, DisplayServer.screen_get_position(screen).x)
	var launched := 0
	for i in mini(count, BOT_NAMES.size()):
		var args := PackedStringArray([
			"--audio-driver", "Dummy", "--max-fps", "10",
			"--resolution", "%dx%d" % [WINDOW_SIZE.x, WINDOW_SIZE.y],
			"--position", "%d,0" % (left - WINDOW_SIZE.x - 100),
		])
		# Depuis l'editeur, l'executable est Godot lui-meme : il faut lui redonner le projet.
		if OS.has_feature("editor"):
			args.append_array(["--path", ProjectSettings.globalize_path("res://")])
		args.append_array([
			"--", "--join=127.0.0.1", "--port=%d" % port, "--bot", "--no-steam",
			"--name=%s (bot)" % BOT_NAMES[i],
		])
		if OS.create_process(OS.get_executable_path(), args) > 0:
			launched += 1
	return launched
