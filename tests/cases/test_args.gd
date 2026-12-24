extends "res://tests/test_case.gd"
## autoloads/args.gd : lecture des arguments utilisateur (apres `--`).

const ArgsScript := preload("res://autoloads/args.gd")


func _args_with(values: Dictionary) -> Node:
	var args: Node = ArgsScript.new()
	args._args = values
	return args


func test_accessors() -> void:
	var args := _args_with({"bot": "", "rounds": "3", "name": "Bob", "port": "abc", "neg": "-5"})
	ok(args.has("bot"), "has() sur une option sans valeur")
	ok(not args.has("host"), "has() sur une option absente")
	eq(args.get_str("name"), "Bob", "get_str")
	eq(args.get_str("absent", "defaut"), "defaut", "get_str par defaut")
	eq(args.get_str("bot"), "", "option sans valeur : chaine vide")
	eq(args.get_int("rounds", 9), 3, "get_int")
	eq(args.get_int("port", 7), 7, "get_int sur du texte : valeur par defaut")
	eq(args.get_int("absent", 5), 5, "get_int absent")
	eq(args.get_int("neg", 0), -5, "get_int negatif")
	eq(args.get_int("bot", 2), 2, "get_int sur option sans valeur")
	args.free()


## La construction lit OS.get_cmdline_user_args() : le runner n'en passe aucun de ce genre.
func test_parsing_of_real_command_line() -> void:
	var args: Node = ArgsScript.new()
	var user_args := OS.get_cmdline_user_args()
	if user_args.is_empty():
		ok(true, "aucun argument utilisateur a verifier dans ce lancement")
	for raw in user_args:
		var key: String = raw.trim_prefix("--").split("=")[0]
		ok(args.has(key), "l'argument %s devrait etre lu (build de debug)" % raw)
	args.free()


## Version exportee : seules ces options sont lues. BotLauncher les passe aux bots ; si une
## manque, un bot lance a la main ne marche plus en release.
func test_bot_launcher_options_survive_release_filter() -> void:
	var source := FileAccess.get_file_as_string("res://scripts/dev/bot_launcher.gd")
	var start := source.find('"--",')
	if not ok(start >= 0, "separateur \"--\" introuvable dans bot_launcher.gd (le test doit etre mis a jour)"):
		return
	var user_part := source.substr(start)
	var regex := RegEx.create_from_string(r'"--([a-z][a-z-]*)')
	var keys := ArgsScript.RELEASE_KEYS
	var seen := 0
	for m in regex.search_all(user_part):
		seen += 1
		var key := m.get_string(1)
		ok(key in keys, "BotLauncher passe --%s mais Args.RELEASE_KEYS l'ignore en release" % key)
	ok(seen >= 3, "options des bots non reperees dans bot_launcher.gd")
