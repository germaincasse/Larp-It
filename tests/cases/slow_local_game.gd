extends "res://tests/test_case.gd"
## Integration : une partie locale complete (1 manche, chronos "--fast", hote + 2 bots, tous
## sans fenetre) jusqu'a l'ecran de fin, sans erreur de script dans les journaux : une fois en
## mode classique (chaque hack y fait perdre le Wi-Fi), une fois en mode "Larper + Accomplice",
## une fois en mode "Teams".
## Dure environ 2 minutes par partie. Les bots lisent de vrais articles sur internet pendant la
## recherche : sans reseau la partie va quand meme au bout (pages vides), seul le temps change.
## Lance par `tests/run.sh --integration` (ce fichier est ignore sans cette option).
##
## Les trois processus sont ceux de ce test : ils sont arretes par leur PID a la fin, jamais
## par nom. Journaux gardes dans %TEMP%/larpit_test_logs (host.log, bot1.log, bot2.log, et
## accomplice_*.log).

const TIMEOUT_MS := 300_000
const POLL_MS := 1000
## Apres l'arrivee en FINAL, on laisse tourner un peu : l'ecran de fin se construit apres la phase.
const AFTER_FINAL_MS := 4000
## Bruit connu a la fermeture d'un Godot (fuites signalees a l'arret, preexistant) : pas une erreur de jeu.
const SHUTDOWN_NOISE: PackedStringArray = ["Unreferenced static string", "Pages in use exist at exit",
	"resources still in use at exit", "ObjectDB instances leaked", "RID allocations of type"]
const ERROR_MARKERS: PackedStringArray = ["SCRIPT ERROR", "Parse Error", "Invalid access", "Invalid call", "Assertion failed"]


func _args(role: String, log_path: String, port: int, extra: PackedStringArray) -> PackedStringArray:
	var args := PackedStringArray(["--headless", "--audio-driver", "Dummy", "--max-fps", "10",
		"--path", ProjectSettings.globalize_path("res://"), "--log-file", log_path, "--",
		"--port=%d" % port, "--lang=en", "--no-steam", "--no-music", "--bot", "--name=%s" % role,
		"--quit-after=%d" % (TIMEOUT_MS / 1000 + 60)])
	args.append_array(extra)
	return args


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _phases(log_text: String) -> PackedStringArray:
	var phases := PackedStringArray()
	for line in log_text.split("\n"):
		if line.begins_with("[phase] "):
			phases.append(line.trim_prefix("[phase] ").strip_edges())
	return phases


func test_full_game_with_bots_reaches_the_end_screen() -> void:
	var host_log := _play("", 300, ["--bot-hack=wizz", "--wifi-drops"],
		["INTRO", "RESEARCH", "TALK_INTRO", "TALK", "VOTE", "RESULTS", "FINAL"])
	eq(_phases(host_log).count("TALK"), 3, "un expose par joueur (3 joueurs)")
	ok("[wifi] perdu" in host_log, "un hack n'a pas fait perdre le Wi-Fi")
	ok("[wifi] retrouve" in host_log, "personne n'est revenu taper le code du routeur")


func test_accomplice_game_with_bots_reaches_the_end_screen() -> void:
	_play("accomplice_", 302, ["--accomplice"], ["WRITE", "ANSWERS", "INTRO", "DEBATE", "VOTE", "RESULTS", "FINAL"])


func test_team_game_with_bots_reaches_the_end_screen() -> void:
	var host_log := _play("teams_", 304, ["--teams"], ["INTRO", "RESEARCH", "TALK_INTRO", "TALK", "VOTE", "RESULTS", "FINAL"])
	eq(_phases(host_log).count("TALK"), 3, "chacun fait son expose, meme en equipe")
	# 3 joueurs : une seule equipe de trois, donc le meme sujet pour tous, larpeur compris.
	var subjects := {}
	for who in ["host", "bot1", "bot2"]:
		for line in _read(_log_dir().path_join("teams_%s.log" % who)).split("\n"):
			if line.begins_with("[brief] "):
				subjects[line.get_slice("sujet=", 1).strip_edges()] = true
	eq(subjects.size(), 1, "sujets differents dans l'equipe : %s" % str(subjects.keys()))


func _log_dir() -> String:
	var temp := OS.get_environment("TEMP")
	return (temp if not temp.is_empty() else OS.get_cache_dir()).path_join("larpit_test_logs")


## Joue une partie avec les arguments `extra` en plus pour tous, verifie qu'elle passe par les
## phases `wanted` dans cet ordre et sans erreur. Rend le journal de l'hote.
func _play(prefix: String, port_offset: int, extra: PackedStringArray, wanted: PackedStringArray) -> String:
	var dir := _log_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var logs := {}
	for who: String in ["host", "bot1", "bot2"]:
		logs[who] = dir.path_join("%s%s.log" % [prefix, who])
	for path: String in logs.values():
		DirAccess.remove_absolute(path)
	var port: int = autoload("Net").DEFAULT_PORT + port_offset  # pas celui d'une partie de developpement en cours
	var exe := OS.get_executable_path()
	var pids: Array[int] = []
	pids.append(OS.create_process(exe, _args("TestHost", logs["host"], port,
		PackedStringArray(["--host", "--fast", "--rounds=1", "--autostart=3", "--larper-guest"]) + extra)))
	OS.delay_msec(5000)  # laisse l'hote ouvrir son port
	for i in 2:
		pids.append(OS.create_process(exe, _args("TestBot%d" % (i + 1), logs["bot%d" % (i + 1)], port,
			PackedStringArray(["--join=127.0.0.1"]) + extra)))
	var started_ok := pids.all(func(pid: int) -> bool: return pid > 0)
	ok(started_ok, "un des processus n'a pas pu etre lance : %s" % str(pids))

	var reached := false
	var started := Time.get_ticks_msec()
	while started_ok and Time.get_ticks_msec() - started < TIMEOUT_MS:
		OS.delay_msec(POLL_MS)
		if "FINAL" in _phases(_read(logs["host"])):
			reached = true
			OS.delay_msec(AFTER_FINAL_MS)
			break
		if not OS.is_process_running(pids[0]):
			break  # l'hote est mort : inutile d'attendre
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	var host_alive := OS.is_process_running(pids[0])
	for pid in pids:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)

	var host_log := _read(logs["host"])
	ok(reached, "la partie n'a pas atteint FINAL en %.0f s (hote %s). Derniere phase : %s. Journaux : %s" % [
		seconds, "encore en vie" if host_alive else "mort", ", ".join(_phases(host_log).slice(-1)), dir])
	var seen := _phases(host_log)
	var cursor := 0
	for phase in wanted:
		var found := seen.find(phase, cursor)
		ok(found >= 0, "phase %s absente ou dans le desordre (vues : %s)" % [phase, ", ".join(seen)])
		if found >= 0:
			cursor = found
	ok("[xp] TestHost" in host_log, "l'hote n'a pas recu son XP de fin de partie")

	# Erreurs de script dans les trois journaux.
	for who: String in logs:
		var bad := PackedStringArray()
		var lines := _read(logs[who]).split("\n")
		for i in lines.size():
			var line := lines[i]
			var noisy := false
			for noise in SHUTDOWN_NOISE:
				noisy = noisy or noise in line
			var marked := false
			for marker in ERROR_MARKERS:
				marked = marked or marker in line
			if (marked or line.begins_with("ERROR:")) and not noisy:
				bad.append("%s %s" % [line.strip_edges(), lines[i + 1].strip_edges() if i + 1 < lines.size() else ""])
		ok(bad.is_empty(), "%s : %d erreurs dans %s. Premieres : %s" % [who, bad.size(), logs[who], " | ".join(bad.slice(0, 4))])
	return host_log
