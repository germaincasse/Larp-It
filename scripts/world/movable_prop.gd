class_name MovableProp
extends RigidBody3D
## Meuble leger (carton, poubelle, plante) qu'on pousse en marchant dedans (Walker.push), ou
## petit objet (`pickable`) qu'on prend en main (E) et qu'on lance (clic) : voir cdi_phase.gd.
##
## Chacun le simule chez lui. Celui qui l'a pousse, pris ou lance en dernier en est le
## meneur : tant qu'il bouge, il envoie sa position aux autres (Game.send_prop), qui le
## suivent sans le simuler (gele, cinematique : on bute toujours dessus). Le toucher chez
## soi en reprend la main. La scene donne a chacun son numero (`index`, le meme chez tous)
## et lui passe ce qu'elle recoit (follow).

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

var index := -1
## Petit objet qu'on peut prendre en main et lancer.
var pickable := false
## Tenu en main par le joueur local : il suit `_target` sans etre simule.
var held := false
## Vivacite avec laquelle il suit la main quand on le tient (bas = lourd, il traine).
var hold_follow := 30.0

var _leading := false
var _pushed_at := -100_000
var _heard_at := -100_000
var _target := Transform3D.IDENTITY
var _send_timer := 0.0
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


func _ready() -> void:
	_start = global_transform


## Le joueur local pousse le meuble (impulsion au point de contact) : il en devient le meneur.
func push(impulse: Vector3, at: Vector3) -> void:
	if held:
		return
	freeze = false
	_take_lead()
	apply_impulse(impulse, at - global_position)


## Le joueur local le tient en main : il rejoint `place` (devant sa camera) a chaque image.
func hold(place: Transform3D) -> void:
	if not held:
		held = true
		freeze = true
	_take_lead()
	_target = place


## Le joueur local le lache (ou le lance) a la vitesse `velocity`.
func release(velocity: Vector3) -> void:
	held = false
	freeze = false
	_take_lead()
	linear_velocity = velocity
	angular_velocity = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * velocity.length() * 0.4


## Position recue du meneur (un autre joueur).
func follow(place: Transform3D) -> void:
	if held or Time.get_ticks_msec() - _pushed_at < PUSH_HOLD:
		return
	_leading = false
	_heard_at = Time.get_ticks_msec()
	_target = place
	freeze = true


func _take_lead() -> void:
	_leading = true
	_pushed_at = Time.get_ticks_msec()


func _physics_process(delta: float) -> void:
	if freeze:
		global_transform = global_transform.interpolate_with(_target, 1.0 - exp(-(hold_follow if held else 15.0) * delta))
		if not held and Time.get_ticks_msec() - _heard_at > FOLLOW_TIMEOUT:
			global_transform = _target
			freeze = false
		if not held:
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
	# Immobile : sa derniere position est partie, on arrete de mener.
	if sleeping and not held:
		_leading = false
