extends SceneTree
## Verifie le choix des gagnants des etoiles bonus (scripts/world/bonus_stars.gd).
## Lancer : godot --headless --path . -s res://tools/check_bonus_stars.gd


func _initialize() -> void:
	var ids: Array[int] = [1, 2, 3]
	var most := BonusStars.find("crowd_favorite")
	var least := BonusStars.find("speedrunner")
	# Le plus grand gagne ; les ex aequo gagnent tous.
	assert(BonusStars.winners(most, {1: {"first_votes": 2}, 2: {"first_votes": 5}}, ids) == ([2] as Array[int]))
	assert(BonusStars.winners(most, {1: {"first_votes": 5}, 2: {"first_votes": 5}}, ids) == ([1, 2] as Array[int]))
	# Personne n'a rien fait, ou tout le monde est a egalite : pas d'etoile.
	assert(BonusStars.winners(most, {}, ids).is_empty())
	assert(BonusStars.winners(most, {1: {"first_votes": 1}, 2: {"first_votes": 1}, 3: {"first_votes": 1}}, ids).is_empty())
	# Le plus petit gagne pour Speedrunner (expose le plus court).
	var talks := {1: {"talk_time": 90.0}, 2: {"talk_time": 41.5}, 3: {"talk_time": 90.0}}
	assert(BonusStars.winners(least, talks, ids) == ([2] as Array[int]))
	# Tirage : au plus PER_GAME etoiles, seulement celles qui ont un gagnant.
	var stats := {1: {"first_votes": 3, "roses": 1, "ink": 40, "voice": 10}, 2: {"hacks_sent": 4, "talk_time": 30.0}}
	var drawn := BonusStars.draw(stats, ids)
	assert(drawn.size() == BonusStars.PER_GAME)
	for bonus: Dictionary in drawn:
		assert(not (bonus["winners"] as Array).is_empty())
	assert(BonusStars.draw({}, ids).is_empty())
	for def in BonusStars.DEFS:
		assert(BonusStars.find(def["id"]) == def)
	print("check_bonus_stars: OK")
	quit()
