extends "res://tests/test_case.gd"
## Morts de l'orateur, dessins gardes pour les resultats et l'ecran de fin, points des roses.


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
	eq(Whiteboard._length(Whiteboard.drawings.get(7, {}).get("strokes", [])), 3, "le dessin complet est perdu apres un effacement")
	game._rename_public(7, 9)
	ok(Whiteboard.album.back().has(9), "dessin perdu quand le joueur revient sous un autre id")
	game._rename_public(9, 7)
	ok(Whiteboard.thumbnail(8, 72.0) == null, "vignette pour un orateur qui n'a rien dessine")
	var copy := Whiteboard.thumbnail(7, 72.0)
	ok(copy != null, "pas de vignette")
	copy.free()
	board.free()
	Whiteboard.drawings = {}
	Whiteboard.album.clear()
	game.speaker_id = before


## Podium de 2 a 5 joueurs : le bon ordre a l'ecran, tout le monde revele, le gagnant en dernier.
func test_ending_screen() -> void:
	var game := autoload("Game")
	var net := autoload("Net")
	var players_before: Dictionary = net.players
	var scores_before: Dictionary = game.scores
	var highlights_before: Array = game.highlights
	for count: int in [2, 3, 5]:
		net.players = {}
		game.scores = {}
		for id in range(1, count + 1):
			net.players[id] = {"id": id, "name": "P%d" % id, "bot": true}
			game.scores[id] = id * 10
		var order: Array[int] = game.ranking()
		game.highlights = [{"id": "master_larper", "winners": [1, 2], "value": 2.0}]
		for id: String in ["picasso", "sherlock", "filibuster"].slice(0, count - 1):
			game.highlights.append({"id": id, "winners": [2], "value": 40.0})
		var strokes: Array[Dictionary] = [{"points": PackedVector2Array([Vector2.ZERO, Vector2.ONE]), "color": Color.RED, "width": 6.0}]
		Whiteboard.album.assign([{}, {1: {"strokes": strokes, "subject": "Cats"}, 99: {"strokes": strokes, "subject": "parti"}}])
		var ending := EndingScreen.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(ending)
		ending.setup(order, func(place: int) -> String: return str(place))
		var crowned := [0]
		ending.crowned.connect(func() -> void: crowned[0] += 1)
		ok(not ending.is_processing(), "les stats defilent avant le podium")
		ending.play()
		ending._tween.custom_step(1.0)
		eq(crowned[0], 0, "gagnant annonce des le debut")
		ok(ending._others.all(func(row: Control) -> bool: return row.modulate.a == 0.0), "fin du classement montree avant le podium")
		ending._tween.custom_step(60.0)
		eq(crowned[0], 1, "gagnant annonce une seule fois (%d joueurs)" % count)
		eq(ending._columns.size(), mini(count, 3), "marches (%d joueurs)" % count)
		for column: Dictionary in ending._columns:
			eq((column["who"] as Control).modulate.a, 1.0, "joueur reste cache sur le podium")
		eq(ending._columns[0]["block"].get_parent().get_index(), 1, "le premier n'est pas a droite du deuxieme")
		eq(ending._slides.size(), 1, "dessins montres (celui d'un joueur parti ne l'est pas)")
		eq(ending._frame.get_child_count(), 1, "dessin a l'ecran")
		eq(ending._others.size(), maxi(count - 3, 0), "joueurs sous le podium")
		# 2 et 3 stats tiennent a l'ecran : elles montent et s'arretent. 4 : elles tournent en boucle.
		eq(ending._stats.get_child_count(), 8 if count == 5 else count, "cartes de stats")
		for second in 60:
			ending._process(1.0)
		if count == 5:
			ok(ending._stats.position.y <= 0.0 and ending._stats.position.y > -ending._loop, "boucle des stats hors de l'ecran")
		else:
			eq(ending._stats.position.y, 0.0, "stats arretees en haut")
		ending.free()
	# Ni dessin ni stat (partie tres courte) : le podium seul.
	Whiteboard.album.clear()
	game.highlights = []
	var bare := EndingScreen.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(bare)
	bare.setup(game.ranking(), func(place: int) -> String: return str(place))
	bare.play()
	bare._tween.custom_step(60.0)
	ok(not bare._side.visible and not bare.is_processing(), "colonne vide a cote du podium")
	bare.free()
	net.players = players_before
	game.scores = scores_before
	game.highlights = highlights_before


func test_rose_is_a_gift() -> void:
	var catalog := load(autoload("Game").THROWABLES_PATH) as ThrowableCatalog
	for item in catalog.items:
		eq(item.gift, item.id == &"rose", "objet %s : cadeau ?" % item.id)
