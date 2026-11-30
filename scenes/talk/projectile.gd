class_name Projectile
extends Node3D
## Un objet lance dans la salle de conference (tomate, rose...), decrit par un ThrowableDef.
##
## Chaque joueur le fait voler sur sa machine a partir du meme point et de la meme vitesse
## de depart : tout le monde voit la meme cloche. Il s'arrete sur le premier bonhomme ou le
## premier bout de decor touche, y laisse une tache (ou y reste pose), puis disparait.
## C'est une des rares scenes instanciees en cours de jeu : leur nombre depend des joueurs.

## L'objet vient de toucher quelque chose. `avatar` : le bonhomme touche, ou null pour le
## decor. `on_head` : touche en pleine tete.
signal landed(projectile: Projectile, avatar: Avatar, on_head: bool)

## Pesanteur, en m/s par seconde (multipliee par ThrowableDef.gravity_scale). La meme
## pour tous : les bots s'en servent pour calculer leurs tirs.
const GRAVITY: float = 14.0

## Demi-epaisseur de l'objet pose au sol, en metres.
@export var rest_height: float = 0.08
## Duree maximale d'un vol, en secondes : au-dela, l'objet est sorti du decor.
@export var max_flight_time: float = 6.0
## Duree de la disparition, en secondes.
@export var fade_time: float = 0.5
## Part de vitesse gardee apres un rebond (objets sans tache).
@export_range(0.0, 1.0) var bounce: float = 0.3
## Taille de la tache sur un bonhomme, par rapport a sa taille sur le decor.
@export_range(0.1, 1.0) var avatar_splat_scale: float = 0.55
## Le son d'un impact baisse de tant de decibels par metre de distance a la camera.
@export var sound_falloff_db: float = 0.9
## Objet qui roule (ThrowableDef.rolls) : ralentissement au sol (m/s par seconde), rayon,
## et hauteur au-dessus du centre a laquelle il cherche les jambes des bonshommes.
@export var roll_friction: float = 1.2
@export var roll_radius: float = 0.12
@export var roll_hit_height: float = 0.3

var definition: ThrowableDef
var thrower_id := 0
## Vrai : aucun son (lancer, impact). Pour le fond du menu principal ; a regler avant launch().
var muted := false

var _velocity := Vector3.ZERO
var _targets: Array[Avatar] = []
var _flying := false
var _age := 0.0
var _bounces := 0
var _spin_axis := Vector3.RIGHT
var _model: Node3D
var _rolling := false


## Lance l'objet. A appeler une fois le noeud dans l'arbre. `targets` : les bonshommes
## qu'il peut toucher (tout le monde sauf le lanceur).
func launch(def: ThrowableDef, origin: Vector3, velocity: Vector3, thrower: int, targets: Array[Avatar]) -> void:
	definition = def
	thrower_id = thrower
	_velocity = velocity
	_targets = targets
	global_position = origin
	if def.model != null:
		_model = def.model.instantiate() as Node3D
		add_child(_model)
	_spin_axis = Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 0.3), randf_range(-1.0, 1.0)).normalized()
	_flying = true
	_play(def.throw_sound, -8.0)


func _physics_process(delta: float) -> void:
	if not _flying:
		return
	_age += delta
	if _age > max_flight_time:
		queue_free()
		return
	if _rolling:
		_roll(delta)
		return
	var from := global_position
	_velocity.y -= GRAVITY * definition.gravity_scale * TalkEvents.gravity_scale() * delta
	var to := from + _velocity * delta
	for avatar in _targets:
		if not is_instance_valid(avatar):
			continue
		var touched := avatar.hit_by(from, to)
		if not touched.is_empty():
			_hit(touched["position"], touched["normal"], avatar, bool(touched["head"]))
			return
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1 | MovableProp.LAYER))
	if not hit.is_empty():
		_hit(hit["position"], hit["normal"], null, false)
		return
	global_position = to
	if _model != null:
		_model.rotate(_spin_axis, definition.spin * TAU * delta)


func _hit(point: Vector3, normal: Vector3, avatar: Avatar, on_head: bool) -> void:
	landed.emit(self, avatar, on_head)
	if not definition.hit_sounds.is_empty():
		_play(definition.hit_sounds[randi() % definition.hit_sounds.size()], -3.0)
	if definition.splat != null:
		_splat(point, normal, avatar)
		return
	# Objet sans tache : il rebondit sur les gens et sur les murs, et reste pose par terre.
	var on_ground := avatar == null and normal.y > 0.6
	if on_ground and definition.rolls and Vector2(_velocity.x, _velocity.z).length() > 0.5:
		_rolling = true
		_velocity.y = 0.0
		global_position = point + Vector3.UP * roll_radius
		return
	if on_ground and (_bounces >= 2 or _velocity.length() < 3.0):
		_flying = false
		global_position = point + normal * rest_height
		_fade_after(definition.stay_time)
		return
	_bounces += 1
	if avatar != null:
		_targets.erase(avatar)
	_velocity = _velocity.bounce(normal) * bounce
	global_position = point + normal * 0.03


## Remplace l'objet par sa tache, a plat sur ce qu'il a touche. Sur un bonhomme, la tache
## le suit dans ses deplacements.
func _splat(point: Vector3, normal: Vector3, avatar: Avatar) -> void:
	_flying = false
	if _model != null:
		_model.queue_free()
		_model = null
	if avatar != null:
		reparent(avatar)
	var splat := definition.splat.instantiate() as Node3D
	add_child(splat)
	# La tache est modelisee a plat, normale vers +Y : on couche son +Y sur la surface.
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, randf() * TAU), point + up * 0.01)
	if avatar != null:
		scale = Vector3.ONE * avatar_splat_scale
	_fade_after(definition.stay_time)


func _fade_after(delay: float) -> void:
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.tween_property(self, "scale", Vector3.ONE * 0.01, fade_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


## Joue un son, moins fort quand l'objet est loin de la camera.
func _play(sound: String, volume_db: float) -> void:
	if sound.is_empty() or muted:
		return
	var camera := get_viewport().get_camera_3d()
	var distance := camera.global_position.distance_to(global_position) if camera != null else 0.0
	Sfx.play(sound, volume_db - distance * sound_falloff_db, randf_range(0.92, 1.08))


## Au sol : tout droit en ralentissant, en suivant le sol (pentes, marches), en rebondissant
## sur les murs et en fauchant les bonshommes. Du vide sous lui : il retombe.
func _roll(delta: float) -> void:
	var flat := Vector3(_velocity.x, 0.0, _velocity.z)
	var speed := move_toward(flat.length(), 0.0, roll_friction * delta)
	if speed < 0.3:
		_rolling = false
		_flying = false
		_fade_after(definition.stay_time)
		return
	_velocity = flat.normalized() * speed
	var from := global_position
	var to := from + _velocity * delta
	var lift := Vector3.UP * roll_hit_height
	for avatar in _targets:
		if not is_instance_valid(avatar):
			continue
		var touched := avatar.hit_by(from + lift, to + lift)
		if not touched.is_empty():
			_hit(touched["position"], touched["normal"], avatar, false)
			_velocity.y = 0.0
			return
	var space := get_world_3d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to + flat.normalized() * roll_radius, 1 | MovableProp.LAYER))
	if not wall.is_empty() and (wall["normal"] as Vector3).y < 0.6:
		_velocity = _velocity.bounce(wall["normal"]) * 0.5
		_velocity.y = 0.0
		return
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(to + Vector3.UP * 0.3, to + Vector3.DOWN * 0.5, 1 | MovableProp.LAYER))
	if ground.is_empty():
		_rolling = false  # bord de la scene : il tombe
		global_position = to
		return
	global_position = (ground["position"] as Vector3) + Vector3.UP * roll_radius
	if _model != null and speed > 0.0:
		_model.rotate(Vector3.UP.cross(_velocity.normalized()).normalized(), speed * delta / roll_radius)
