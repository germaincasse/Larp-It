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


## Mode sombre aller-retour : les noeuds deja poses, ceux qui arrivent apres et le groupe
## "keep_colors". Une valeur presente des deux cotes ferait perdre une couleur au retour.
func test_dark_mode_repaints_and_comes_back() -> void:
	var profile := autoload("Profile")
	var dark_mode := autoload("DarkMode")
	var light := {}
	var dark := {}
	for pair: Array in Office.PALETTE.values():
		light[pair[0]] = true
		dark[pair[1]] = true
	for extra: Dictionary in [dark_mode.TEXTS, dark_mode.FILLS]:
		for key: String in extra:
			light[key] = true
			dark[extra[key]] = true
	for value: String in dark:
		ok(not light.has(value), "%s sert dans les deux modes" % value)

	var make := func() -> Label:
		var label := Office.label("", 21, 400, Color("1B1E24"))
		label.add_theme_stylebox_override("normal", Office.box(Color(1, 1, 1, 0.96), 4, Color("BFC4CC"), 2))
		return label
	var before: Label = make.call()
	var kept: Label = make.call()
	kept.add_to_group(&"keep_colors")
	autoload("Game").add_child(before)
	autoload("Game").add_child(kept)
	profile.dark_mode = true
	profile.changed.emit()
	var after: Label = make.call()
	autoload("Game").add_child(after)
	for label: Label in [before, after]:
		eq(label.get_theme_color("font_color"), Office.INK, "texte clair")
		eq((label.get_theme_stylebox("normal") as StyleBoxFlat).bg_color, Color(Office.WHITE, 0.96), "fond sombre, meme alpha")
		eq((label.get_theme_stylebox("normal") as StyleBoxFlat).border_color, Office.BORDER, "bord")
	ok(Office.INK.get_luminance() > 0.5 and Office.WHITE.get_luminance() < 0.3, "palette sombre")
	eq(kept.get_theme_color("font_color"), Color("1B1E24"), "keep_colors : rien ne bouge")
	ok(Office.readable(Color("8438e0")).get_luminance() >= 0.35, "nom de joueur eclairci")
	profile.dark_mode = false
	profile.changed.emit()
	for label: Label in [before, after]:
		eq(label.get_theme_color("font_color"), Color("1B1E24"), "retour : texte")
		eq((label.get_theme_stylebox("normal") as StyleBoxFlat).bg_color, Color(1, 1, 1, 0.96), "retour : fond")
	eq(Office.INK, Color("1B1E24"), "retour : palette")
	for label: Label in [before, after, kept]:
		label.free()
