extends Node
## Noms au-dessus des tetes (autoload NameTags) : a chaque image, les noms visibles sont
## places a l'ecran du plus proche au plus loin ; un nom qui chevaucherait un nom deja place
## monte d'un rang ou plus (MAX_ROWS au plus). Le decalage est applique en douceur (Avatar.set_name_offset),
## pour que les noms ne sautillent pas quand les gens bougent.

## Espace garde entre deux noms, en pixels.
const MARGIN := 4.0
## Nombre de rangs au plus dont un nom peut monter au-dessus de sa place.
const MAX_ROWS := 3
## Vivacite du glissement des noms vers leur place.
const SMOOTHING := 12.0
## En dessous de cette distance a la camera, le nom est cache (Avatar : visibility_range_begin).
const MIN_DISTANCE := 2.5


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var view_height := get_viewport().get_visible_rect().size.y
	var tags: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group(&"avatars"):
		var avatar := node as Avatar
		if avatar == null or not avatar.is_visible_in_tree():
			continue
		var label := avatar.name_tag()
		var anchor := avatar.name_tag_anchor()
		var distance := camera.global_position.distance_to(anchor)
		# Pastille de voix : a cote du nom s'il est affiche, seule au-dessus de la tete sinon.
		var name_drawn := label.visible and not label.text.is_empty() and distance >= MIN_DISTANCE
		var speaking := avatar.player_id != 0 and Voice.is_speaking(avatar.player_id)
		avatar.update_speaking(speaking, Voice.speaking_level(avatar.player_id) if speaking else 0.0, name_drawn, delta)
		if not name_drawn or camera.is_position_behind(anchor):
			_ease(avatar, 0.0, delta)
			continue
		# Pixels par metre a cette distance (camera en perspective).
		var ppm := view_height / (2.0 * distance * tan(deg_to_rad(camera.fov) / 2.0))
		# Un Label3D toujours face camera a une boite cubique : la hauteur vient de la police.
		var line := label.font.get_height(label.font_size) if label.font != null else label.font_size * 1.2
		var size := Vector2(label.get_aabb().size.x, line * label.pixel_size) * ppm
		var center := camera.unproject_position(anchor)
		tags.append({"avatar": avatar, "distance": distance, "ppm": ppm,
			"rect": Rect2(center - size / 2.0, size)})
	tags.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["distance"] < b["distance"])
	var placed: Array[Rect2] = []
	for tag in tags:
		var start: Rect2 = tag["rect"]
		# Sa place, puis jusqu'a MAX_ROWS rangs au-dessus : le premier rang libre, sinon celui
		# qui chevauche le moins (un nom ne monte jamais dans le plafond).
		var best := start
		var best_overlap := INF
		for row in MAX_ROWS + 1:
			var rect := start
			rect.position.y -= row * (start.size.y + MARGIN)
			var overlap := 0.0
			for other in placed:
				overlap += rect.grow(MARGIN / 2.0).intersection(other.grow(MARGIN / 2.0)).get_area()
			if overlap < best_overlap:
				best = rect
				best_overlap = overlap
			if overlap == 0.0:
				break
		placed.append(best)
		_ease(tag["avatar"], (start.position.y - best.position.y) / float(tag["ppm"]), delta)


func _ease(avatar: Avatar, target: float, delta: float) -> void:
	var current := avatar.get_name_offset()
	if is_equal_approx(current, target):
		return
	avatar.set_name_offset(lerpf(current, target, 1.0 - exp(-SMOOTHING * delta)))
