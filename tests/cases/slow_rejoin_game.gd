extends "res://tests/test_case.gd"
## Integration : le larpeur coupe en pleine partie revient sans que rien ne le trahisse. Partie
## locale de 3 manches ("--fast"), hote + 2 bots, sans fenetre, larpeur toujours un bot. Pendant
## la recherche de la 2e manche, le bot larpeur est tue puis relance avec le meme pseudo. Il doit
## etre accepte, redevenir larpeur avec le meme sujet, faire son expose comme les autres (un
## expose par joueur a chaque manche), garder ses points, et la partie doit aller jusqu'a FINAL
## sans erreur de script.
## Environ 5 minutes. Lance par `tests/run.sh --integration`.
##
## Les processus sont ceux de ce test : arretes par leur PID, jamais par nom. Journaux gardes
## dans %TEMP%/larpit_test_logs (rejoin_host.log, rejoin_bot1.log, rejoin_bot2.log, rejoin_back.log).

const TIMEOUT_MS := 480_000
const POLL_MS := 1000
const REJOIN_WAIT_MS := 40_000
const AFTER_FINAL_MS := 4000
const SHUTDOWN_NOISE: PackedStringArray = ["Unreferenced static string", "Pages in use exist at exit",
	"resources still in use at exit", "ObjectDB instances leaked", "RID allocations of type"]
const ERROR_MARKERS: PackedStringArray = ["SCRIPT ERROR", "Parse Error", "Invalid access", "Invalid call", "Assertion failed"]

var _pids: Array[int] = []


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


## Attend que `done` (sur le journal de l'hote) soit vrai, au plus `wait_ms`. Faux si l'hote meurt.
func _wait_for(host_log: String, done: Callable, wait_ms: int) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < wait_ms:
		if done.call(_read(host_log)):
			return true
		if not OS.is_process_running(_pids[0]):
			return false
		OS.delay_msec(POLL_MS)
	return done.call(_read(host_log))


## Nombre d'exposes (TALK) de chaque manche, d'apres les phases vues par l'hote.
func _talks_per_round(phases: PackedStringArray) -> Array[int]:
	var counts: Array[int] = []
	for phase in phases:
		if phase == "INTRO":
			counts.append(0)
		elif phase == "TALK" and not counts.is_empty():
			counts[-1] += 1
	return counts


func _errors(path: String) -> PackedStringArray:
	var bad := PackedStringArray()
	var lines := _read(path).split("\n")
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
	return bad


## Derniere ligne "[brief]" du journal d'un bot (son role et son sujet), vide sans elle.
func _last_brief(path: String) -> String:
	var found := ""
	for line in _read(path).split("\n"):
		if line.begins_with("[brief] "):
			found = line.trim_prefix("[brief] ").strip_edges()
	return found


func test_larper_rejoins_mid_round_and_keeps_the_role() -> void:
	var temp := OS.get_environment("TEMP")
	var dir := (temp if not temp.is_empty() else OS.get_cache_dir()).path_join("larpit_test_logs")
	DirAccess.make_dir_recursive_absolute(dir)
	var logs := {}
	for who in ["host", "bot1", "bot2", "back"]:
		logs[who] = dir.path_join("rejoin_%s.log" % who)
		DirAccess.remove_absolute(logs[who])
	var port: int = autoload("Net").DEFAULT_PORT + 301  # ni une partie de dev, ni slow_local_game
	var exe := OS.get_executable_path()
	_pids.clear()
	_pids.append(OS.create_process(exe, _args("TestHost", logs["host"], port,
		PackedStringArray(["--host", "--fast", "--rounds=3", "--autostart=3", "--larper-guest"]))))
	OS.delay_msec(5000)  # laisse l'hote ouvrir son port
	for i in 2:
		_pids.append(OS.create_process(exe, _args("TestBot%d" % (i + 1), logs["bot%d" % (i + 1)], port,
			PackedStringArray(["--join=127.0.0.1"]))))
	if not ok(_pids.all(func(pid: int) -> bool: return pid > 0), "un des processus n'a pas pu etre lance : %s" % str(_pids)):
		_stop_all()
		return

	# Recherche de la 2e manche : le bot larpeur a deja des points, on le coupe.
	var second_research := func(text: String) -> bool: return _phases(text).count("RESEARCH") >= 2
	if not ok(_wait_for(logs["host"], second_research, TIMEOUT_MS / 2), "la 2e manche n'a pas commence. Phases : %s" % ", ".join(_phases(_read(logs["host"])))):
		_stop_all()
		return
	OS.delay_msec(3000)
	var index := 1 if _last_brief(logs["bot1"]).begins_with("larpeur=true") else 2
	var larper := "TestBot%d" % index
	var brief := _last_brief(logs["bot%d" % index])
	ok(brief.begins_with("larpeur=true"), "aucun des bots n'est larpeur a la 2e manche : %s" % brief)
	OS.kill(_pids[index])
	# Relance aussitot : l'hote le croit souvent encore la, et ferme lui-meme la connexion morte.
	_pids.append(OS.create_process(exe, _args(larper, logs["back"], port, PackedStringArray(["--join=127.0.0.1"]))))
	var back := func(text: String) -> bool: return "[net] joueur reconnecte" in text
	ok(_wait_for(logs["host"], back, REJOIN_WAIT_MS), "%s relance n'a pas ete accepte. Journal : %s" % [larper, logs["host"]])

	var final := func(text: String) -> bool: return "FINAL" in _phases(text)
	var reached := _wait_for(logs["host"], final, TIMEOUT_MS)
	if reached:
		OS.delay_msec(AFTER_FINAL_MS)
	_stop_all()

	var host_log := _read(logs["host"])
	var back_log := _read(logs["back"])
	var phases := _phases(host_log)
	ok(reached, "la partie n'a pas atteint FINAL. Phases : %s. Journaux : %s" % [", ".join(phases), dir])
	ok("reprend la manche, " + brief in back_log, "%s relance n'a pas retrouve son role et son sujet (%s)" % [larper, brief])
	# Il presente a la 2e manche, celle de la coupure, comme a la 3e : un expose par joueur.
	var rounds := PackedStringArray()
	for line in host_log.split("\n"):
		if line.begins_with("[round] "):
			rounds.append(line)
	ok(rounds.size() == 3 and larper in rounds[2], "%s absent de la 3e manche : %s" % [larper, " | ".join(rounds)])
	var talks := _talks_per_round(phases)
	eq(talks, [3, 3, 3] as Array[int], "exposes par manche")
	# Points : ceux du debut de la 2e manche sont toujours les siens au retour.
	var before := RegEx.create_from_string(larper + r"=(-?\d+)").search(rounds[1] if rounds.size() == 3 else "")
	var at_return := RegEx.create_from_string(r"\[net\] joueur reconnecte \(phase \w+\) : " + larper + r", ancien id \d+, score (-?\d+)").search(host_log)
	if ok(before != null and at_return != null, "score avant ou apres introuvable dans les journaux"):
		eq(int(at_return.get_string(1)), int(before.get_string(1)), "points de %s a son retour" % larper)
	ok("[xp] " + larper in back_log, "%s relance n'a pas recu l'ecran de fin (XP)" % larper)
	for who: String in ["host", "bot%d" % (3 - index), "back"]:
		var bad := _errors(logs[who])
		ok(bad.is_empty(), "%s : %d erreurs dans %s. Premieres : %s" % [who, bad.size(), logs[who], " | ".join(bad.slice(0, 4))])


func _stop_all() -> void:
	for pid in _pids:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
