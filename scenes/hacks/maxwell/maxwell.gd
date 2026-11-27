extends HackEffect
## Hack "Chat qui tourne" : un chat qui tourne sur lui-meme rebondit sur les bords de
## l'ecran facon logo de lecteur DVD, en musique, pendant `duration` secondes. Il cache
## ce qu'il y a derriere lui mais laisse passer les clics. A certains rebonds, il se
## dedouble (jusqu'a `max_cats` chats) et change de couleur.

## Scene d'un chat, instanciee a chaque dedoublement.
@export var cat_scene: PackedScene
## Duree totale (secondes) du hack.
@export var duration: float = 20.0
## Vitesse (pixels par seconde) des chats.
@export var speed: float = 390.0
## Vitesse de rotation (tours par seconde).
@export var spin_speed: float = 0.8
## Probabilite qu'un rebond fasse apparaitre un nouveau chat.
@export_range(0.0, 1.0) var split_chance: float = 0.35
## Nombre maximal de chats a l'ecran.
@export var max_cats: int = 6
## Duree (secondes) du fondu de sortie.
@export var fade_duration: float = 0.6

var _cats: Array[Control] = []
var _velocities: Array[Vector2] = []
var _ending := false

@onready var _first_cat: Control = %Cat


func _start() -> void:
	# Zone du bureau (le parent), jamais la taille de la fenetre : le bureau est dans un cadre.
	var area := size if size.x > 0.0 else get_parent_area_size()
	_first_cat.position = Vector2(rng.randf_range(0.0, area.x - _first_cat.size.x), rng.randf_range(0.0, area.y - _first_cat.size.y))
	_add_cat(_first_cat, _random_direction())
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_callback(_end)


func _process(delta: float) -> void:
	# Le hack peut avoir ete termine plus tot dans cette meme image : on ne touche plus a rien.
	if is_queued_for_deletion():
		return
	var area := size
	for i in _cats.size():
		var cat := _cats[i]
		cat.position += _velocities[i] * delta
		cat.rotation += spin_speed * TAU * delta
		var bounced := false
		if cat.position.x < 0.0 or cat.position.x + cat.size.x > area.x:
			_velocities[i].x = -_velocities[i].x
			cat.position.x = clampf(cat.position.x, 0.0, maxf(area.x - cat.size.x, 0.0))
			bounced = true
		if cat.position.y < 0.0 or cat.position.y + cat.size.y > area.y:
			_velocities[i].y = -_velocities[i].y
			cat.position.y = clampf(cat.position.y, 0.0, maxf(area.y - cat.size.y, 0.0))
			bounced = true
		if bounced:
			_on_bounce(i)


func _on_bounce(index: int) -> void:
	var cat := _cats[index]
	# Comme le logo DVD : le cadre change de couleur a chaque rebond.
	cat.self_modulate = Color.from_hsv(rng.randf(), 0.6, 1.0)
	if _ending or _cats.size() >= max_cats or rng.randf() > split_chance or cat_scene == null:
		return
	var twin := cat_scene.instantiate() as Control
	add_child(twin)
	twin.position = cat.position
	twin.rotation = cat.rotation + PI
	# Le jumeau part dans une direction un peu differente pour ne pas suivre l'original.
	var velocity := _velocities[index].rotated(rng.randf_range(0.6, 1.2) * (1.0 if rng.randf() < 0.5 else -1.0))
	_add_cat(twin, velocity.normalized())


func _add_cat(cat: Control, direction: Vector2) -> void:
	cat.pivot_offset = cat.size / 2.0
	_cats.append(cat)
	_velocities.append(direction * speed)


func _random_direction() -> Vector2:
	return Vector2.RIGHT.rotated(rng.randf_range(0.3, 1.2) + PI / 2.0 * rng.randi_range(0, 3))


func _end() -> void:
	_ending = true
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, fade_duration)
	tween.tween_callback(finish)


func _cleanup() -> void:
	pass
