class_name BotLauncher
extends RefCounted
## Lance des joueurs automatiques pour tester une partie tout seul.
## Chaque bot est une copie du jeu qui rejoint la partie locale, joue au hasard, et se
## ferme toute seule quand la partie disparait. Sans fenetre (--headless) pour demarrer
## vite : son bureau n'est pas dessine, donc le larpeur ne voit pas son ecran.

const BOT_NAMES: PackedStringArray = ["Kevin", "Jennifer", "Dylan", "Cindy", "Jordan", "Mélissa", "Bryan"]


## Renvoie le nombre de bots effectivement lances.
static func spawn(count: int, port: int = Net.DEFAULT_PORT) -> int:
	var launched := 0
	for i in mini(count, BOT_NAMES.size()):
		var args := PackedStringArray(["--headless", "--max-fps", "10"])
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
