extends SceneTree
## Verifie la table des niveaux et des chapeaux (scripts/cosmetics.gd).
## Lancer : godot --headless --path . -s res://tools/check_levels.gd


func _initialize() -> void:
	assert(Cosmetics.level_for_xp(0) == 1)
	assert(Cosmetics.level_for_xp(Cosmetics.LEVEL_XP[1] - 1) == 1)
	assert(Cosmetics.level_for_xp(Cosmetics.LEVEL_XP[1]) == 2)
	assert(Cosmetics.level_for_xp(9999999) == Cosmetics.LEVEL_XP.size())
	assert(Cosmetics.next_level_xp(Cosmetics.LEVEL_XP.size()) == -1)
	assert(Cosmetics.hat_level("") == 1)
	assert(Cosmetics.hat_level("inconnu") > Cosmetics.LEVEL_XP.size())
	assert(Cosmetics.hats_between(1, 3) == (["party", "beanie"] as Array[String]))
	for i in range(1, Cosmetics.LEVEL_XP.size()):
		assert(Cosmetics.LEVEL_XP[i] > Cosmetics.LEVEL_XP[i - 1], "LEVEL_XP doit croitre")
	# Chaque chapeau de la table existe sous Hats dans avatar.glb, et inversement.
	var model: Node = (load("res://assets/models/avatar.glb") as PackedScene).instantiate()
	var hats := model.get_node(^"Avatar/Body/Head/Hats")
	var ids: Array = []
	for child in hats.get_children():
		ids.append(String(child.name))
	model.free()
	for hat_id: String in Cosmetics.HATS:
		assert(hat_id in ids, "chapeau absent du modele : " + hat_id)
		assert(Cosmetics.hat_level(hat_id) <= Cosmetics.LEVEL_XP.size(), "niveau hors table : " + hat_id)
	for hat_id: String in ids:
		assert(Cosmetics.HATS.has(hat_id), "chapeau sans niveau : " + hat_id)
	print("check_levels : OK (%d chapeaux, %d niveaux)" % [ids.size(), Cosmetics.LEVEL_XP.size()])
	quit()
