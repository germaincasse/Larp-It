extends Node
## Arguments de ligne de commande utilisateur (tout ce qui suit `--`).
## Exemple : `godot --path . -- --host --fast --name=Bob`
##
## Options reconnues par le jeu :
##   --host            heberge une partie locale (ENet) au lancement
##   --join=ADRESSE    rejoint une partie locale au lancement
##   --port=N          port ENet (defaut : Net.DEFAULT_PORT)
##   --name=PSEUDO     force le pseudo (pratique pour lancer plusieurs instances)
##   --bot             joue tout seul (recherches, hacks, votes au hasard)
##   --fast            chronos tres courts, pour tester une partie en une minute
##   --rounds=N        force le nombre de manches
##   --larper-host     l'hote est toujours le larpeur (pour tester la console de hack)
##   --larper-guest    le larpeur est toujours un invite (l'hote subit les hacks)
##   --autostart=N     l'hote lance la partie des que N joueurs sont la
##   --no-steam        n'initialise pas Steam
##   --no-grab         ne capture jamais la souris (fenetres de test en arriere-plan)
##   --shots=DOSSIER   enregistre une capture d'ecran a chaque changement de phase
##   --shots-late=N    avec --shots : une deuxieme capture N secondes apres chaque changement de phase
##   --lang=fr         force la langue (en par defaut)
##   --quit-after=N    quitte apres N secondes (tests automatiques)
##   --no-music        l'enceinte ne lance pas de musique (tests automatiques)
##   --bot-topic=TEXTE avec --bot : le sujet que le bot ecrit (test du filtre de gros mots)
##   --fake-chat=TEXTE pendant les exposes, un faux spectateur Twitch ecrit TEXTE (test du filtre)
##   --fake-chat-author=PSEUDO  son pseudo (Viewer par defaut)
##   --fake-voice      sur cette instance, chaque joueur (soi compris) semble parler a tour
##                     de role : teste l'indicateur de voix (liste, pastille au-dessus des
##                     tetes) sans micro ni son

var _args: Dictionary = {}


func _init() -> void:
	for raw: String in OS.get_cmdline_user_args():
		var arg := raw.trim_prefix("--")
		var eq := arg.find("=")
		if eq >= 0:
			_args[arg.substr(0, eq)] = arg.substr(eq + 1)
		else:
			_args[arg] = ""


func has(key: String) -> bool:
	return _args.has(key)


func get_str(key: String, default: String = "") -> String:
	return str(_args.get(key, default))


func get_int(key: String, default: int = 0) -> int:
	if not _args.has(key) or not str(_args[key]).is_valid_int():
		return default
	return int(_args[key])
