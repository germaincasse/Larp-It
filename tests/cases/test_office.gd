extends "res://tests/test_case.gd"
## Outils de l'habillage "Office OS" (scripts/office).


## Les chronos reposent leur couleur a chaque image : la meme couleur ne doit rien refaire.
func test_tint_only_touches_the_label_when_the_color_changes() -> void:
	var label := Label.new()
	autoload("Game").add_child(label)
	var changes := [0]
	label.theme_changed.connect(func() -> void: changes[0] += 1)
	Office.tint(label, Color.RED)
	eq(label.get_theme_color("font_color"), Color.RED, "couleur posee")
	var after_first: int = changes[0]
	ok(after_first > 0, "la premiere couleur change le theme")
	for i in 10:
		Office.tint(label, Color.RED)
	eq(changes[0], after_first, "meme couleur : rien ne bouge")
	Office.tint(label, Color.GREEN)
	eq(label.get_theme_color("font_color"), Color.GREEN, "nouvelle couleur")
	label.free()
