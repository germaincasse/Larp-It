class_name Walker
extends CharacterBody3D
## Le corps du joueur local dans la salle de conference : il marche, saute, et bute sur les
## murs, la scene et les rangees de sieges (noeud Collision de ted_stage.tscn).
## Il est invisible : ce que les autres voient, c'est l'avatar du joueur, que la scene de
## conference deplace d'apres la position envoyee par ce corps.
##
## Il ne lit que les touches de deplacement. Le regard (souris) est gere par la scene de
## conference, qui lui donne `yaw`.

## Vitesse de marche, en metres par seconde.
@export var walk_speed: float = 5.0
## Rapidite a atteindre la vitesse de marche et a s'arreter, en m/s par seconde.
@export var acceleration: float = 45.0
## Vitesse verticale au depart d'un saut, en metres par seconde.
@export var jump_speed: float = 5.2
## Pesanteur, en m/s par seconde.
@export var gravity: float = 14.0
## Hauteur des yeux au-dessus des pieds, en metres (CameraPoint de l'avatar : 1.74 m).
@export var eye_height: float = 1.74
## En dessous de cette hauteur, le joueur est sorti du decor : on le remet a son depart.
@export var fall_limit: float = -15.0
## Force avec laquelle on pousse un meuble mobile (MovableProp) en marchant dedans, en newtons.
@export var push_force: float = 90.0
## Rayon (m) de la boule qui garde la camera hors des objets (clear_eyes) : plus grand que ce
## que couvre le plan proche de la camera.
@export var eye_clearance: float = 0.1
## Une poussee (objet recu, peau de banane, shove) s'use de tant de m/s par seconde : bien moins
## vite que la marche ne s'arrete, on glisse un peu.
@export var shove_friction: float = 6.0

## Vitesse de chute (m/s) a partir de laquelle un atterrissage fait du bruit.
const LAND_SOUND_SPEED := 2.0

## Orientation du regard autour de la verticale, en radians (0 = vers -Z).
var yaw := 0.0
## Faux : le joueur ne dirige plus son corps (telephone, souris liberee), mais la
## pesanteur continue de s'appliquer.
var controls_enabled := true

var _start := Vector3.ZERO
## Glissade en cours (horizontale), ajoutee a la marche : voir shove().
var _shove := Vector3.ZERO
var _eye_ball := SphereShape3D.new()

@onready var _shape: CollisionShape3D = $Shape


func _ready() -> void:
	collision_mask |= MovableProp.LAYER
	set_active(false)


## Met le corps en service a cet endroit (pieds au sol), ou le range.
func set_active(active: bool, feet_position: Vector3 = Vector3.ZERO, facing_yaw: float = 0.0) -> void:
	set_physics_process(active)
	_shape.disabled = not active
	velocity = Vector3.ZERO
	_shove = Vector3.ZERO
	if active:
		global_position = feet_position
		yaw = facing_yaw
		_start = feet_position


func is_active() -> bool:
	return is_physics_processing()


## Vrai si le joueur appuie sur une touche de deplacement ou de saut.
func wants_to_move() -> bool:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back").length() > 0.2 \
			or Input.is_action_pressed(&"jump")


func get_eye_position() -> Vector3:
	return global_position + Vector3.UP * eye_height


## Les yeux de l'avatar sortent du corps quand il se penche (en baissant la tete surtout) : la
## camera ne doit pas entrer dans un meuble pour autant. Rend `eyes` (repere global), ramenes vers
## l'axe du corps si un objet se trouve entre les deux.
func clear_eyes(eyes: Vector3) -> Vector3:
	var from := get_eye_position()
	var motion := eyes - from
	if not is_inside_tree() or motion.length_squared() < 0.000001:
		return eyes
	_eye_ball.radius = eye_clearance
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _eye_ball
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = motion
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var free := get_world_3d().direct_space_state.cast_motion(query)
	return from + motion * free[0]


## Pousse le corps (m/s) : il glisse dans ce sens, meme sans toucher aux touches, puis s'arrete
## peu a peu (shove_friction). La partie verticale le soulevera s'il est au sol.
func shove(push: Vector3) -> void:
	_shove += Vector3(push.x, 0.0, push.z)
	if push.y > 0.0 and is_on_floor():
		velocity.y = maxf(velocity.y, push.y)


## Vitesse au sol rapportee a la vitesse de marche (0 = immobile, 1 = pleine allure).
func get_walk_amount() -> float:
	return clampf(Vector2(velocity.x, velocity.z).length() / walk_speed, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if controls_enabled:
		input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var wanted := Basis(Vector3.UP, yaw) * Vector3(input.x, 0.0, input.y) * walk_speed
	# La marche seule (sans la glissade de l'image precedente) rejoint ce que demandent les touches.
	var ground := Vector3(velocity.x - _shove.x, 0.0, velocity.z - _shove.z).move_toward(wanted, acceleration * delta)
	_shove = _shove.move_toward(Vector3.ZERO, shove_friction * delta)
	velocity.x = ground.x + _shove.x
	velocity.z = ground.z + _shove.z
	var was_on_floor := is_on_floor()
	if was_on_floor:
		if controls_enabled and Input.is_action_just_pressed(&"jump"):
			velocity.y = jump_speed
			Sfx.play_random("footstep", 4, -8.0)
	else:
		velocity.y -= gravity * delta
	var fall_speed := -velocity.y
	move_and_slide()
	# Contre un mur, la glissade s'arrete dans ce sens.
	if is_on_wall() and _shove != Vector3.ZERO:
		_shove = _shove.slide(get_wall_normal())
	# Atterrissage : plus on tombe vite, plus ca cogne (les petites marches restent muettes).
	if not was_on_floor and is_on_floor() and fall_speed > LAND_SOUND_SPEED:
		Sfx.play("thud_soft", clampf(-22.0 + fall_speed * 2.0, -20.0, -4.0), randf_range(0.9, 1.1))
	# Meubles mobiles touches : pousses a l'horizontale, au point de contact (ils basculent).
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var prop := hit.get_collider() as MovableProp
		if prop != null:
			var away := Vector3(-hit.get_normal().x, 0.0, -hit.get_normal().z)
			prop.push(away * push_force * delta, hit.get_position())
	if global_position.y < fall_limit:
		global_position = _start
		velocity = Vector3.ZERO
		_shove = Vector3.ZERO
