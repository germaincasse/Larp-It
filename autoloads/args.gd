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
##   --ready           (invite) se dit pret des son arrivee, pour que --autostart lance la partie
##   --lang=fr         force la langue (en par defaut)
##   --quit-after=N    quitte apres N secondes (tests automatiques)
##   --no-music        l'enceinte ne lance pas de musique (tests automatiques)
##   --keep-match      partie locale : si l'hote s'en va, la partie continue chez l'invite au plus petit
##                     id, comme par Steam (tests)
##   --bot-hack=ID     avec --bot : le bot larpeur envoie toujours ce hack, des le debut
##   --wifi-drops      (hote) chaque hack fait perdre le Wi-Fi a sa cible (tests du routeur)
##   --bot-topic=TEXTE avec --bot : le sujet que le bot ecrit (test du filtre de gros mots)
##   --fake-chat=TEXTE pendant les exposes, un faux spectateur Twitch ecrit TEXTE (test du filtre)
##   --fake-chat-author=PSEUDO  son pseudo (Viewer par defaut)
##   --fake-voice      sur cette instance, chaque joueur (soi compris) semble parler a tour
##                     de role : teste l'indicateur de voix (liste, pastille au-dessus des
##                     tetes) sans micro ni son
##
## Version exportee (release, Steam) : seules les options des bots sont lues (RELEASE_KEYS),
## pour lancer des bots a la main ("Solo with bots" n'est que dans l'editeur). Les autres sont ignorees.

## Options gardees hors build de debug : ce que BotLauncher passe a ses bots.
const RELEASE_KEYS: PackedStringArray = ["join", "port", "bot", "no-steam", "name"]

var _args: Dictionary = {}


func _init() -> void:
	for raw: String in OS.get_cmdline_user_args():
		var arg := raw.trim_prefix("--")
		var eq := arg.find("=")
		var key := arg.substr(0, eq) if eq >= 0 else arg
		if not OS.is_debug_build() and not key in RELEASE_KEYS:
			continue
		_args[key] = arg.substr(eq + 1) if eq >= 0 else ""


func has(key: String) -> bool:
	return _args.has(key)


func get_str(key: String, default: String = "") -> String:
	return str(_args.get(key, default))


func get_int(key: String, default: int = 0) -> int:
	if not _args.has(key) or not str(_args[key]).is_valid_int():
		return default
	return int(_args[key])
