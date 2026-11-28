extends Node
## Noms au-dessus des tetes (autoload NameTags) : a chaque image, les noms visibles sont
## places a l'ecran du plus proche au plus loin ; un nom qui chevaucherait un nom deja place
## est remonte juste au-dessus. Le decalage est applique en douceur (Avatar.set_name_offset),
## pour que les noms ne sautillent pas quand les gens bougent.

## Espace garde entre deux noms, en pixels.
const MARGIN := 4.0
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
		if not label.visible or label.text.is_empty() or distance < MIN_DISTANCE or camera.is_position_behind(anchor):
			_ease(avatar, 0.0, delta)
			continue
		# Pixels par metre a cette distance (camera en perspective).
		var ppm := view_height / (2.0 * distance * tan(deg_to_rad(camera.fov) / 2.0))
		var size := label.get_aabb().size * ppm
		var center := camera.unproject_position(anchor)
		tags.append({"avatar": avatar, "distance": distance, "ppm": ppm,
			"rect": Rect2(center - Vector2(size.x, size.y) / 2.0, Vector2(size.x, size.y))})
	tags.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["distance"] < b["distance"])
	var placed: Array[Rect2] = []
	for tag in tags:
		var rect: Rect2 = tag["rect"]
		var start_y := rect.position.y
		# Remonte tant qu'un nom deja place le recouvre (quelques passes suffisent).
		for pass_index in 12:
			var moved := false
			for other in placed:
				if rect.grow(MARGIN / 2.0).intersects(other.grow(MARGIN / 2.0)):
					rect.position.y = other.position.y - rect.size.y - MARGIN
					moved = true
			if not moved:
				break
		placed.append(rect)
		_ease(tag["avatar"], (start_y - rect.position.y) / float(tag["ppm"]), delta)


func _ease(avatar: Avatar, target: float, delta: float) -> void:
	var current := avatar.get_name_offset()
	if is_equal_approx(current, target):
		return
	avatar.set_name_offset(lerpf(current, target, 1.0 - exp(-SMOOTHING * delta)))
