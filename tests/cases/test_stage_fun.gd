extends "res://tests/test_case.gd"
## Morts de l'orateur, dessins gardes pour le vote, points des roses.


func test_speaker_deaths() -> void:
	for def: Dictionary in SpeakerDeath.DEFS:
		ok(SpeakerDeath.new().has_method("_" + String(def["id"])), "mort %s sans methode" % def["id"])
	for round_index in 5:
		var wheel: Array[int] = [3, round_index, 12]
		var seen := {}
		for talk in SpeakerDeath.DEFS.size():
			var picked := SpeakerDeath.pick(wheel, round_index, talk)
			eq(picked, SpeakerDeath.pick(wheel.duplicate(), round_index, talk), "tirage different d'une machine a l'autre")
			seen[picked] = true
		eq(seen.size(), SpeakerDeath.DEFS.size(), "une mort revient dans la manche")


## Sfx ignore un son absent sans rien dire : une faute de frappe rendrait une mort muette.
func test_death_sounds_exist() -> void:
	var names := RegEx.create_from_string("Sfx\\.play(?:\\.bind)?\\(\"([a-z0-9_]+)\"")
	for found in names.search_all(FileAccess.get_file_as_string("res://scripts/world/speaker_death.gd")):
		ok(ResourceLoader.exists("res://assets/audio/sfx/%s.wav" % found.get_string(1)), "son absent : " + found.get_string(1))


func test_drawing_survives_wipe() -> void:
	var game := autoload("Game")
	var before: int = game.speaker_id
	var board := Whiteboard.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(board)
	game.speaker_id = 7
	board.add_points(PackedVector2Array([Vector2.ZERO, Vector2.ONE, Vector2.RIGHT]), 0, 6.0, true)
	board.clear()
	board.add_points(PackedVector2Array([Vector2.ZERO]), 0, 6.0, true)
	eq(Whiteboard._length(Whiteboard.drawings.get(7, [])), 3, "le dessin complet est perdu apres un effacement")
	ok(Whiteboard.thumbnail(8, 72.0) == null, "vignette pour un orateur qui n'a rien dessine")
	var copy := Whiteboard.thumbnail(7, 72.0)
	ok(copy != null, "pas de vignette")
	copy.free()
	board.free()
	Whiteboard.drawings = {}
	game.speaker_id = before


func test_rose_is_a_gift() -> void:
	var catalog := load(autoload("Game").THROWABLES_PATH) as ThrowableCatalog
	for item in catalog.items:
		eq(item.gift, item.id == &"rose", "objet %s : cadeau ?" % item.id)
