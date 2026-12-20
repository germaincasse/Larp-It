class_name ItemEffects
extends Node
## Lancers et etats des joueurs pendant les exposes (salle de conference) : viser et lancer
## les objets du catalogue (ThrowableDef), les objets en vol, le menu radial (touche
## maintenue) et le classement (Tab).
## La scene qui l'accueille remplit les champs ci-dessous puis appelle setup().

## Un objet lance vient de toucher quelqu'un ou le decor.
signal projectile_landed(projectile: Projectile, avatar: Avatar, on_head: bool)

## Phases ou les lancers marchent dans cette scene.
var phases: Array[Game.Phase] = []
var camera: Camera3D
## Noeud ou poser les objets en vol.
var world: Node3D
var projectile_scene: PackedScene
## Public de la salle (stage_phase), renverse par les objets lances ; null ailleurs.
var crowd: ChatterCrowd
## Point de depart d'un lancer par rapport a la camera.
var throw_offset := Vector3(0.25, -0.2, -0.5)
## Ce que la scene passe a update() pour un objet du catalogue des exposes (tomate...).
const THROWABLE := &"throwable"
## En visant (action "aim", clic du milieu maintenu : le clic droit lance depuis le
## 2026-12-01) : champ de vision resserre, et les lancers partent du rayon de la camera
## (repere de la camera), sans loft.
const AIM_FOV_SCALE := 0.8
const AIM_THROW_OFFSET := Vector3(0.0, 0.0, -0.5)
## Portee du rayon du viseur (aim_point), et distance minimale du point vise, en metres.
const AIM_FAR := 30.0
const AIM_MIN_DISTANCE := 3.0
## (id du joueur) -> Avatar : l'avatar qui represente ce joueur en ce moment, ou null.
var avatar_of: Callable

var radial: RadialMenu
## Vrai tant que le joueur local vise (voir update).
var aiming := false

## Recharge du lancer local (Time.get_ticks_msec), affichee par la scene sur l'objet choisi.
var throw_ready_at := 0
var throw_cooldown_ms := 0

var _projectiles: Array[Projectile] = []
var _crosshair: Control


## Construit l'affichage (menu radial, viseur, classement) dans ce calque.
func setup(layer: Node, theme: Theme) -> void:
	radial = RadialMenu.new()
	radial.theme = theme
	layer.add_child(radial)
	# Viseur : un point cerne au centre de l'ecran.
	_crosshair = Control.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.draw.connect(func() -> void:
		_crosshair.draw_circle(Vector2.ZERO, 4.5, Color(0, 0, 0, 0.55))
		_crosshair.draw_circle(Vector2.ZERO, 2.5, Color.WHITE)
		_crosshair.draw_arc(Vector2.ZERO, 11.0, 0.0, TAU, 32, Color(1, 1, 1, 0.6), 1.5, true))
	_crosshair.hide()
	layer.add_child(_crosshair)
	# La recharge n'est plus dessinee ici : un anneau flottant en bas de l'ecran chevauchait la
	# barre des touches. Elle vit sur l'icone de l'objet choisi (StreamOverlay, CooldownRing).
	var board := Leaderboard.new()
	board.theme = theme
	layer.add_child(board)


## Debut de phase : rien ne vole, le menu est ferme.
func reset() -> void:
	for projectile in _projectiles.duplicate():
		if is_instance_valid(projectile):
			projectile.queue_free()
	_projectiles.clear()
	if radial != null:
		radial.close()
	aiming = false
	if _crosshair != null:
		_crosshair.hide()
		camera.fov = Profile.field_of_view


func _active() -> bool:
	return Game.phase in phases


## Point de depart d'un lancer : sur le rayon de la camera en visant.
func throw_origin() -> Vector3:
	return camera.global_transform * (AIM_THROW_OFFSET if aiming else throw_offset)


## Direction d'un lancer : vers ce que montre le viseur (aim_point), un peu relevee de `loft` sans
## viser. Le lancer part a droite de la camera (throw_offset) : parallele au regard, il passait a
## droite du viseur (retour du playtest du 2026-12-18).
func throw_direction(loft_degrees: float) -> Vector3:
	var aim := camera.global_basis
	var toward := (aim_point() - throw_origin()).normalized()
	return toward if aiming else toward.rotated(aim.x, deg_to_rad(loft_degrees))


## Ce que montre le centre de l'ecran : le bonhomme ou le decor touche par le rayon du viseur, a
## AIM_MIN_DISTANCE au moins (tout pres, l'objet part de toute facon dessus), AIM_FAR sinon.
func aim_point() -> Vector3:
	var from := camera.global_position
	var forward := -camera.global_basis.z
	var to := from + forward * AIM_FAR
	var distance := AIM_FAR
	if camera.is_inside_tree():
		var hit := camera.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(from, to, 1 | MovableProp.LAYER))
		if not hit.is_empty():
			distance = from.distance_to(hit["position"])
		if avatar_of.is_valid():
			for id in Net.player_ids():
				var avatar := avatar_of.call(id) as Avatar
				if id == Net.local_id() or avatar == null or not avatar.visible:
					continue
				var touched := avatar.hit_by(from, to)
				if not touched.is_empty():
					distance = minf(distance, from.distance_to(touched["position"]))
	return from + forward * maxf(distance, AIM_MIN_DISTANCE)


## Ce qu'on tient (THROWABLE, ou &"") se vise : viseur, et action "aim" pour viser.
static func can_aim(hand: StringName) -> bool:
	return hand == THROWABLE


# --- Objets en vol -----------------------------------------------------------------

func spawn_projectile(thrower: int, definition: ThrowableDef, origin: Vector3, velocity: Vector3) -> void:
	if projectile_scene == null:
		return
	var targets: Array[Avatar] = []
	for id in Net.player_ids():
		var avatar := avatar_of.call(id) as Avatar
		if id != thrower and avatar != null and avatar.visible:
			targets.append(avatar)
	var projectile := projectile_scene.instantiate() as Projectile
	world.add_child(projectile)
	_projectiles.append(projectile)
	projectile.landed.connect(func(p: Projectile, avatar: Avatar, on_head: bool) -> void:
		projectile_landed.emit(p, avatar, on_head))
	projectile.tree_exited.connect(func() -> void: _projectiles.erase(projectile))
	projectile.crowd = crowd
	projectile.launch(definition, origin, velocity, thrower, targets)


## Vrai pendant la recharge d'un lancer, quand la barre des touches affiche l'anneau de recharge.
func is_cooling_down() -> bool:
	# Food Fight (rafale) : recharge trop courte, l'anneau clignoterait.
	return throw_ready_at > Time.get_ticks_msec() and throw_cooldown_ms >= 1000


func projectile_count() -> int:
	return _projectiles.size()


## Objets poses au sol, entiers (Projectile.is_resting) : les peaux de banane qui attendent un pied.
func resting_projectiles() -> Array[Projectile]:
	return _projectiles.filter(func(p: Projectile) -> bool: return is_instance_valid(p) and p.is_resting())


## Vitesse de depart qui fait retomber l'objet sur `target` (cloche basse). Si la cible est
## hors de portee, part a 40 degres.
static func lob(from: Vector3, target: Vector3, definition: ThrowableDef) -> Vector3:
	var flat := Vector3(target.x - from.x, 0.0, target.z - from.z)
	var reach := maxf(flat.length(), 0.01)
	var rise := target.y - from.y
	var pull: float = Projectile.GRAVITY * definition.gravity_scale * TalkEvents.gravity_scale()
	var speed: float = definition.speed
	var under_root: float = pow(speed, 4.0) - pull * (pull * reach * reach + 2.0 * rise * speed * speed)
	var angle := atan2(speed * speed - sqrt(under_root), pull * reach) if under_root >= 0.0 else deg_to_rad(40.0)
	return flat.normalized() * cos(angle) * speed + Vector3.UP * sin(angle) * speed


## A chaque image, apres que la scene a pose la camera. `hand` : ce que le joueur local a
## en main (THROWABLE ou &"") ; s'il se vise, il a le viseur, et vise tant que l'action
## "aim" est maintenue.
func update(hand: StringName = &"") -> void:
	_crosshair.visible = not radial.is_open() and can_aim(hand)
	aiming = _crosshair.visible and Input.is_action_pressed(&"aim")
	var fov := Profile.field_of_view * TalkEvents.fov_scale() * (AIM_FOV_SCALE if aiming else 1.0)
	camera.fov = lerpf(camera.fov, fov, 1.0 - exp(-14.0 * get_process_delta_time()))
