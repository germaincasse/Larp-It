extends Node
## Verifie la roue des evenements (TalkEvents) : ids uniques, Larper's Choice en dernier,
## textes traduits, notes transformees. Lancer :
##   godot --headless --path . res://tools/check_talk_events.tscn


func _ready() -> void:
	var fails := 0
	var ids := {}
	for event in TalkEvents.DEFS:
		fails += _check(not ids.has(event["id"]), "id en double : %s" % event["id"])
		ids[event["id"]] = true
	fails += _check(TalkEvents.id_at(TalkEvents.DEFS.size() - 1) == TalkEvents.LARPER_CHOICE, "Larper's Choice doit etre le dernier")
	fails += _check(TalkEvents.DEFS.size() == 49, "49 evenements attendus, %d trouves" % TalkEvents.DEFS.size())
	# Chaque texte visible a une traduction francaise.
	TranslationServer.set_locale("fr")
	var keys: Array[String] = []
	for event in TalkEvents.DEFS:
		keys.append_array([event["name"], event["text"]])
	for id: StringName in TalkEvents.PROMPTS:
		var prompt: Dictionary = TalkEvents.PROMPTS[id]
		keys.append_array([prompt["title"], prompt["hint"], prompt["author"], prompt["ask"]])
		keys.append_array(Array(prompt["lines"]))
	for key in keys:
		fails += _check(TranslationServer.translate(key) != key or key in ["Disco", "Clones", "Monochrome", "Accent", "important", "VPN ON", "Hear no Larp", "Speed Run", "Sponsor"],
			"pas de traduction fr : %s" % key)
	var wheel: Array[int] = [0, 3, TalkEvents.DEFS.size() - 1]
	fails += _check(TalkEvents.pickable(wheel) == [0, 3], "pickable doit retirer Larper's Choice")
	for t in [0.0, 0.15, 0.5, 3.0, 6.9, 7.1]:
		var a := TalkEvents.sleepy_alpha(t)
		fails += _check(a >= 0.0 and a <= 1.0, "sleepy_alpha hors de 0..1 a %s" % t)
	fails += _check(TalkEvents.sleepy_alpha(0.6) == 1.0 and TalkEvents.sleepy_alpha(3.0) == 0.0, "sleepy_alpha : clignement attendu")
	print("check_talk_events : %s" % ("OK" if fails == 0 else "%d echec(s)" % fails))
	get_tree().quit(1 if fails > 0 else 0)


func _check(ok: bool, message: String) -> int:
	if not ok:
		printerr(message)
	return 0 if ok else 1
