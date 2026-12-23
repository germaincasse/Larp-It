extends "res://tests/test_case.gd"
## Integration : l'hote est tue pendant la recherche de la 2e manche (partie locale "--fast", hote +
## 3 bots, --keep-match). Un des bots doit heberger la suite, les autres le retrouver, la manche
## repartir au debut avec les points de la premiere, et la partie aller jusqu'a FINAL.
## Environ 4 minutes. Lance par `tests/run.sh --integration`. Processus arretes par leur PID ;
## journaux dans %TEMP%/larpit_test_logs (leaves_*.log).

const Tools := preload("res://tests/cases/slow_rejoin_game.gd")
const BOTS := 3
const TAKEOVER_MS := 90_000


func test_match_goes_on_after_the_host_is_killed() -> void:
	var tools: RefCounted = Tools.new()
	var temp := OS.get_environment("TEMP")
	var dir := (temp if not temp.is_empty() else OS.get_cache_dir()).path_join("larpit_test_logs")
	DirAccess.make_dir_recursive_absolute(dir)
	var exe := OS.get_executable_path()
	var port: int = autoload("Net").DEFAULT_PORT + 306
	var logs: Array[String] = []
	for i in BOTS + 1:
		logs.append(dir.path_join("leaves_%d.log" % i))
		DirAccess.remove_absolute(logs[i])
		var extra := PackedStringArray(["--keep-match"])
		extra.append_array(["--join=127.0.0.1"] if i > 0 else ["--host", "--fast", "--rounds=2", "--autostart=%d" % (BOTS + 1)])
		tools._pids.append(OS.create_process(exe, tools._args("Player%d" % i, logs[i], port, extra)))
		if i == 0:
			OS.delay_msec(5000)  # laisse l'hote ouvrir son port
	var in_second := func(text: String) -> bool: return tools._phases(text).count("RESEARCH") >= 2
	if not ok(tools._wait_for(logs[0], in_second, tools.TIMEOUT_MS / 2), "la 2e manche n'a pas commence"):
		tools._stop_all()
		return
	OS.delay_msec(3000)
	OS.kill(tools._pids[0])

	# Qui a pris la suite ?
	var heir := 0
	var started := Time.get_ticks_msec()
	while heir == 0 and Time.get_ticks_msec() - started < TAKEOVER_MS:
		for i in range(1, BOTS + 1):
			if "[game] partie reprise, manche 1" in tools._read(logs[i]):
				heir = i
		OS.delay_msec(tools.POLL_MS)
	if not ok(heir != 0, "aucun bot n'a repris la partie. Journaux : %s" % dir):
		tools._stop_all()
		return
	tools._pids[0] = tools._pids[heir]  # _wait_for surveille l'hote
	var final := func(text: String) -> bool: return "FINAL" in tools._phases(text)
	ok(tools._wait_for(logs[heir], final, tools.TIMEOUT_MS / 2), "la partie reprise n'a pas atteint FINAL")
	OS.delay_msec(tools.AFTER_FINAL_MS)
	tools._stop_all()

	var before := _round_scores(tools._read(logs[0]), 1)
	var after := _round_scores(tools._read(logs[heir]), 1)
	eq(after.size(), BOTS, "tous les autres sont revenus : %s" % after)
	for name: String in after:
		eq(after[name], before.get(name), "points de %s apres le changement d'hote" % name)
	ok(after.values().any(func(score: int) -> bool: return score != 0), "la 1re manche a donne des points")
	for i in range(1, BOTS + 1):
		var text: String = tools._read(logs[i])
		ok("[xp] Player%d" % i in text, "Player%d n'a pas recu l'ecran de fin" % i)
		var bad: PackedStringArray = tools._errors(logs[i])
		ok(bad.is_empty(), "Player%d : %d erreurs. Premieres : %s" % [i, bad.size(), " | ".join(bad.slice(0, 4))])


## "[round] 1 : Ann=300, Bob=0" -> { "Ann": 300, "Bob": 0 }
func _round_scores(text: String, index: int) -> Dictionary:
	var scores := {}
	for line in text.split("\n"):
		if line.begins_with("[round] %d : " % index):
			for part in line.get_slice(" : ", 1).split(", "):
				scores[part.get_slice("=", 0)] = int(part.get_slice("=", 1))
	return scores
