extends "res://tests/test_case.gd"
## Hack "Casse-briques" : quelques briques seulement, a des places au hasard mais toujours les
## memes pour une meme graine (la victime quitte la page et y revient).

const SCENE := "res://scenes/hacks/breakout/breakout.tscn"
const AREA := Rect2(0, 0, 1080, 620)


func _places(hack_seed: int) -> Array:
	var hack: Control = (load(SCENE) as PackedScene).instantiate()
	hack.call(&"setup", null, null, null, hack_seed)
	hack.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hack.size = AREA.size
	(Engine.get_main_loop() as SceneTree).root.add_child(hack)
	var places: Array = (hack.get(&"_bricks") as Array).map(func(brick: Control) -> Rect2: return Rect2(brick.position, brick.size))
	hack.free()
	return places


func test_a_few_bricks_at_random_places() -> void:
	var counts := {}
	for hack_seed in 60:
		var places := _places(hack_seed)
		counts[places.size()] = true
		for i in places.size():
			if not AREA.encloses(places[i]):
				fail("brique hors de la page (graine %d)" % hack_seed)
			for j in i:
				if places[i].intersects(places[j]):
					fail("deux briques l'une sur l'autre (graine %d)" % hack_seed)
	eq([counts.keys().min(), counts.keys().max()], [6, 12], "de 6 a 12 briques")
	eq(_places(3), _places(3), "meme graine, memes places")
	ok(_places(3) != _places(4), "autre graine, autres places")
