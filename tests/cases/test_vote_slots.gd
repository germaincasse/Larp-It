extends "res://tests/test_case.gd"
## Places du vote (vote_ui._assign) : 1er, 2e, 3e puis le larpeur, hors de la file.


func test_ranking_never_touches_the_accusation() -> void:
	var ui: Control = (load("res://scenes/vote/vote_ui.gd") as GDScript).new()  # hors de l'arbre : pas de _ready
	var slots: Array[int] = [1, 2, 3, 0]
	ui._slots = slots
	ui._assign(4, 0)
	eq(ui._slots, [4, 1, 2, 0], "le 3e sort du classement sans etre accuse")
	ui._assign(5, 3)
	ui._assign(3, 0)
	eq(ui._slots, [3, 4, 1, 5], "l'accuse reste le meme quand le classement bouge")
	ui._assign(4, 3)
	eq(ui._slots, [3, 0, 1, 4], "changer d'accuse ne reclasse personne")
	ui._assign(3, 2)
	eq(ui._slots, [0, 1, 3, 4], "descendre d'une place fait monter les autres")
	ui.free()
