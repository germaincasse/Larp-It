extends SceneTree
## Runner autonome de la suite de tests (pas d'addon). Lancer via tests/run.sh, ou :
##   godot --headless --audio-driver Dummy --path . -s res://tests/run_tests.gd -- [--integration] [--only=nom]
##
## Chaque fichier tests/cases/*.gd herite de tests/test_case.gd ; chaque methode `test_*` est
## un test. Les fichiers `slow_*.gd` (partie complete avec bots) ne tournent qu'avec
## --integration. Sortie : lignes prefixees [TESTS], resume final "TESTS: N ok, M echecs".
## Code de sortie : 0 si tout passe, 1 sinon.

const CASES_DIR := "res://tests/cases"
const PREFIX := "[TESTS]"


func _initialize() -> void:
	# Les autoloads ne sont dans l'arbre qu'apres la premiere image (les RPC en ont besoin).
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var started := Time.get_ticks_msec()
	var user_args := OS.get_cmdline_user_args()
	var with_slow := "--integration" in user_args
	var only := ""
	for arg in user_args:
		if arg.begins_with("--only="):
			only = arg.substr(7)
	var passed := 0
	var failed := 0
	var report: PackedStringArray = []
	var files := DirAccess.get_files_at(CASES_DIR)
	files.sort()
	for file in files:
		if not file.ends_with(".gd") or not file.begins_with("test_") and not file.begins_with("slow_"):
			continue
		if file.begins_with("slow_") and not with_slow:
			continue
		if not only.is_empty() and not only in file:
			continue
		var script := load("%s/%s" % [CASES_DIR, file]) as GDScript
		if script == null or not script.can_instantiate():
			failed += 1
			report.append("%s ECHEC %s : le fichier de test ne se charge pas" % [PREFIX, file])
			continue
		var case: RefCounted = script.new()
		var methods: Array[String] = []
		for info in case.get_method_list():
			if str(info["name"]).begins_with("test_"):
				methods.append(str(info["name"]))
		methods.sort()
		for method in methods:
			case.begin_test()
			await case.call(method)
			var problems: PackedStringArray = case.failures
			# Une erreur de script interrompt la methode sans rien signaler ici : sans assertion,
			# on ne sait pas si le test a tourne.
			if case.assertions == 0:
				problems.append("aucune assertion executee (erreur de script avant la premiere verification ?)")
			if problems.is_empty():
				passed += 1
			else:
				failed += 1
				for problem in problems:
					report.append("%s ECHEC %s::%s : %s" % [PREFIX, file.get_basename(), method, problem])
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	for line in report:
		print(line)
	print("%s TESTS: %d ok, %d echecs (%.1f s%s)" % [PREFIX, passed, failed, seconds, ", integration" if with_slow else ""])
	quit(0 if failed == 0 else 1)
