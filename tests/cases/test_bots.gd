extends "res://tests/test_case.gd"
## Bots (scripts/dev/dev_tools.gd) : sujets ecrits en mode player_topics.


## Un bot pioche parmi tous les sujets du jeu et n'ecrit jamais deux fois le meme.
func test_bot_topics_vary_and_never_repeat() -> void:
	var tools: Node = load("res://scripts/dev/dev_tools.gd").new()
	(tools.get(&"_bot_rng") as RandomNumberGenerator).randomize()
	var seen := {}
	for i in 30:
		var topic: String = tools.call(&"_bot_pick_topic")
		ok(not topic.is_empty(), "sujet vide")
		ok(not seen.has(topic), "sujet repete : %s" % topic)
		seen[topic] = true
	eq(seen.size(), 30, "30 tirages, autant de sujets differents")
	var known := {}
	for entry: Dictionary in autoload("Game").call(&"topic_entries"):
		for s: Dictionary in entry.get("subjects", []):
			known[str(s.get("name", ""))] = true
	ok(known.size() > 100, "sujets du jeu introuvables (%d)" % known.size())
	for topic: String in seen:
		ok(known.has(topic), "%s ne vient pas des sujets du jeu" % topic)
	tools.free()
