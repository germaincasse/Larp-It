class_name MovableProp
extends RigidBody3D
## Meuble leger (carton, poubelle, plante) qu'on pousse en marchant dedans (Walker.push), ou
## petit objet (`pickable`) qu'on prend en main (clic gauche, action grab) et qu'on lance (clic
## droit, action throw) : voir cdi_phase.gd.
##
## Chacun le simule chez lui. Celui qui l'a pousse, pris ou lance en dernier en est le
## meneur : tant qu'il bouge, il envoie sa position aux autres (Game.send_prop), qui le
## suivent sans le simuler (gele, cinematique : on bute toujours dessus). Le toucher chez
## soi en reprend la main. La scene donne a chacun son numero (`index`, le meme chez tous)
## et lui passe ce qu'elle recoit (follow).
##
## Tenu en main, il reste simule (sans gravite) et rejoint la main par sa vitesse : il bute
## sur les murs et les meubles au lieu de passer au travers.

## Calque de collision des meubles mobiles : les corps qui marchent et les objets lances les
## voient (masque), les pantins (ragdolls) non, pour qu'un pantin ne les deplace pas chez
## un seul joueur.
const LAYER := 4
const SEND_INTERVAL := 0.1
## Sans nouvelle position du meneur depuis tant de ms, on le reprend en simulation locale.
const FOLLOW_TIMEOUT := 600
## Apres l'avoir pousse, on ignore les positions des autres pendant tant de ms.
const PUSH_HOLD := 300
## Tombe sous cette hauteur (sorti de la salle) : il revient a sa place de depart.
const FALL_LIMIT := -3.0
## Vitesse maximale (m/s) a laquelle un objet tenu rattrape la main.
const HOLD_MAX_SPEED := 12.0
## Position de repos envoyee tant de fois (messages non fiables : un seul pourrait se perdre,
## et les autres garderaient l'objet ailleurs).
const REST_SENDS := 3

var index := -1
## Petit objet qu'on peut prendre en main et lancer.
var pickable := false
## Fixe a sa place : solide, mais ni pousse, ni pris, ni deplace par le reseau (logo de la
## scene depuis le playtest 2026-12). Il reste gele (freeze) sans suivre de position.
var anchored := false
## Tenu en main par le joueur local : il rejoint `_target` par sa vitesse (voir _steer_to_target).
var held := false
## Vivacite avec laquelle il suit la main quand on le tient (bas = lourd, il traine).
var hold_follow := 30.0

var _leading := false
var _pushed_at := -100_000
var _heard_at := -100_000
var _target := Transform3D.IDENTITY
var _send_timer := 0.0
var _rest_sends_left := 0
var _start := Transform3D.IDENTITY


## Meuble mobile de `size` (boite de collision posee au sol, centre decale de `offset`),
## pose a `place`, avec `model` comme apparence (origine du meuble au sol).
static func make(model: Node3D, size: Vector3, place: Transform3D, weight: float, offset := Vector3.ZERO) -> MovableProp:
	var prop := MovableProp.new()
	prop.transform = place
	prop.mass = weight
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	shape.position = offset + Vector3(0.0, size.y / 2.0, 0.0)
	prop.add_child(shape)
	model.transform = Transform3D.IDENTITY
	prop.add_child(model)
	return prop


func _init() -> void:
	add_to_group(&"movable_props")
	collision_layer = LAYER
	collision_mask = 1 | LAYER
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	can_sleep = true
	# Un meuble que notre objet percute bouge chez nous : on le mene aussi, sinon chacun
	# le verrait ailleurs.
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(func(body: Node) -> void:
		var other := body as MovableProp
		# Gele (il suit un autre joueur) : il ne bouge pas chez nous, rien a faire.
		if _leading and other != null and not other._leading and not other.freeze:
			other._take_lead())


func _ready() -> void:
	_start = global_transform


## Le joueur local pousse le meuble (impulsion au point de contact) : il en devient le meneur.
func push(impulse: Vector3, at: Vector3) -> void:
	if held or anchored:
		return
	freeze = false
	_take_lead()
	apply_impulse(impulse, at - global_position)


## Le joueur local le tient devant lui, dans la direction de son regard (lacet `yaw`, tangage
## `pitch`, en radians) : il monte et descend avec la vue (retour du 2026-12-01, il restait a
## hauteur fixe). Son centre se place a `distance` des yeux `eye`, `drop` metres sous le
## centre de la vue (vers le bas de l'ecran, pas vers le sol : il reste au meme endroit de
## l'ecran quand on leve la tete), et il garde l'orientation `upright` (il ne bascule pas avec
## la tete). En regardant a ses pieds, il reste au-dessus du sol (`floor_y`) et devant le corps
## (`body_radius` autour des yeux) : le corps du joueur ne le bloque pas (exception de
## collision), il passerait sinon dedans.
func hold_in_view(eye: Vector3, yaw: float, pitch: float, distance: float, drop: float,
		upright: Basis, floor_y: float, body_radius: float) -> void:
	var ahead := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var view := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var center := eye + view * Vector3(0.0, -drop, -distance)
	var min_ahead := body_radius + extent_along(ahead, upright) + 0.05
	var along := (center - eye).dot(ahead)
	# Seulement a hauteur du corps : au-dessus de la tete (en regardant en haut), rien a
	# eviter, et l'ecarter le ferait glisser vers le bas de l'ecran.
	var below_eyes := center.y - extent_along(Vector3.UP, upright) < eye.y
	if along < min_ahead and below_eyes:
		center += ahead * (min_ahead - along)
	center.y = maxf(center.y, floor_y + extent_along(Vector3.UP, upright) + 0.02)
	hold(Transform3D(upright, center - upright * box_center()))


## Centre de sa boite de collision, dans son repere (l'origine du meuble est au sol).
func box_center() -> Vector3:
	var shape := _box_shape()
	return shape.position if shape != null else Vector3.ZERO


## Demi-epaisseur de sa boite de collision, orientee par `orientation`, le long de `direction`
## (unitaire) : de son centre a sa face la plus avancee dans cette direction.
func extent_along(direction: Vector3, orientation: Basis) -> float:
	var shape := _box_shape()
	if shape == null:
		return 0.2
	var half := (shape.shape as BoxShape3D).size / 2.0
	var axes := orientation.orthonormalized()
	return absf(axes.x.dot(direction)) * half.x + absf(axes.y.dot(direction)) * half.y \
			+ absf(axes.z.dot(direction)) * half.z


func _box_shape() -> CollisionShape3D:
	for child in get_children():
		var shape := child as CollisionShape3D
		if shape != null and shape.shape is BoxShape3D:
			return shape
	return null


## Le joueur local le tient en main : il rejoint `place` (devant sa camera) a chaque image.
func hold(place: Transform3D) -> void:
	if not held:
		held = true
		freeze = false
		gravity_scale = 0.0
	_take_lead()
	_target = place


## Le joueur local le lache (ou le lance) a la vitesse `velocity`.
func release(velocity: Vector3) -> void:
	held = false
	freeze = false
	gravity_scale = 1.0
	_take_lead()
	linear_velocity = velocity
	angular_velocity = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * velocity.length() * 0.4


## Position recue du meneur (un autre joueur).
func follow(place: Transform3D) -> void:
	if held or anchored or Time.get_ticks_msec() - _pushed_at < PUSH_HOLD:
		return
	_leading = false
	_heard_at = Time.get_ticks_msec()
	_target = place
	freeze = true


func _take_lead() -> void:
	_leading = true
	_rest_sends_left = REST_SENDS
	_pushed_at = Time.get_ticks_msec()


func _physics_process(delta: float) -> void:
	if anchored:
		return
	if held:
		_steer_to_target()
	elif freeze:
		global_transform = global_transform.interpolate_with(_target, 1.0 - exp(-15.0 * delta))
		if Time.get_ticks_msec() - _heard_at > FOLLOW_TIMEOUT:
			global_transform = _target
			freeze = false
		return
	elif global_position.y < FALL_LIMIT:
		global_transform = _start
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
	if not _leading or index < 0:
		return
	_send_timer -= delta
	if _send_timer > 0.0:
		return
	_send_timer = SEND_INTERVAL
	Game.send_prop(index, global_transform)
	# Immobile : sa position de repos est partie (REST_SENDS fois), on arrete de mener.
	if sleeping and not held:
		_rest_sends_left -= 1
		if _rest_sends_left <= 0:
			_leading = false


## Objet tenu : vitesses qui l'amenent vers `_target` (meme vivacite que l'ancien suivi
## direct), le moteur physique l'arrete contre ce qu'il touche.
func _steer_to_target() -> void:
	linear_velocity = ((_target.origin - global_position) * hold_follow).limit_length(HOLD_MAX_SPEED)
	var turn := (_target.basis.orthonormalized() * global_basis.orthonormalized().inverse()).get_rotation_quaternion()
	if turn.w < 0.0:
		turn = -turn  # le plus court chemin
	angular_velocity = turn.get_axis() * turn.get_angle() * minf(hold_follow, 20.0)
