extends SubViewportContainer
## Fond anime du menu principal : la salle de conference (ted_stage.tscn) dans son propre
## monde 3D. Le personnage du joueur (couleur, chapeau, emoji du Profile) est sur scene, face
## a la camera mais un peu de biais ; les avatars du public errent derriere lui (points au
## hasard, virages en courbe, petites pauses), devant le gros logo 3D LARP IT, et se lancent
## des objets. Un clic sur le fond (hors des boutons) lance un objet depuis la salle vers
## le point vise : qui est touche tombe en pantin un moment, le joueur compris. Le logo est
## un corps physique : les objets le poussent, il peut tomber, puis il se remet en place.

const STAGE_SCENE := preload("res://scenes/world/ted_stage.tscn")
## Zone ou errent les coureurs, sur le plancher de la scene (y = 1) : derriere le joueur
## (SpeakerSpot, z = 2.4), devant le logo (z = 6.4 a 6.8). Coins x/z, en metres.
const AREA_MIN := Vector2(-4.8, 3.7)
const AREA_MAX := Vector2(4.8, 5.9)
const FLOOR_Y := 1.0
## Vitesse vers chaque nouveau point, en m/s (tiree entre les deux : marche ou trot).
const MOVE_SPEED := Vector2(1.2, 4.4)
## Vitesse de marche de reference (Walker.walk_speed) : au-dela de JOG_FROM, l'avatar trottine.
const WALK_SPEED := 4.2
## Vitesse de virage, en radians par seconde : il tourne en courbe vers son point.
const TURN_SPEED := 3.0
## Arrive a son point : chance de s'arreter un moment, et duree de la pause (bornes).
const PAUSE_CHANCE := 0.35
const PAUSE_TIME := Vector2(0.5, 2.0)
## Le personnage du joueur : corps tourne de BODY_TURN, tete ramenee vers la camera de
## HEAD_TURN (pas tout a fait de face). En radians.
const BODY_TURN := 0.55
const HEAD_TURN := -0.2
## Les coureurs se lancent les objets des exposes (Game.throwables) : un lancer toutes les
## THROW_COOLDOWN secondes (bornes du tirage), bien plus souvent qu'en jeu (15 s).
const PROJECTILE_SCENE := preload("res://scenes/talk/projectile.tscn")
const THROW_COOLDOWN := Vector2(1.5, 4.0)
## Le lanceur vise ou sera sa cible apres ce temps de vol, a hauteur de poitrine.
const THROW_LEAD := 0.6
const CHEST_HEIGHT := 1.2
## Lancer du joueur (clic) : ecart minimal entre deux lancers (s), portee de la visee (m),
## point de depart par rapport a la camera (sous le cadre, un peu devant).
const CLICK_THROW_GAP := 0.12
const AIM_RANGE := 30.0
const CLICK_ORIGIN := Vector3(0.0, -0.75, -0.4)
const CLICK_ORIGIN_SPREAD := 0.5
## Touche par un lancer du joueur : elan de la chute (m/s, a l'horizontale plus un peu vers
## le haut), temps au sol avant de se relever, puis court repit sans nouvelle chute (s).
const KNOCK_SPEED := 4.5
const KNOCK_LIFT := 1.5
const KO_TIME := 1.8
const KO_IMMUNE := 0.4
## Logo 3D : masse (kg), impulsion d'un objet qui le touche (N.s, dans le sens du jet), temps
## couche (ou tombe de la scene) avant qu'il se remette en place, duree du retour (s).
const LOGO_MASS := 40.0
const LOGO_HIT_IMPULSE := 55.0
const LOGO_DOWN_DELAY := 3.5
const LOGO_RESET_TIME := 0.9

var _runners: Array[Dictionary] = []
var _hero: Avatar
var _stage: Node3D
var _camera: Camera3D
var _time := 0.0
var _next_click_throw := 0
## Avatar -> heure (ms) avant laquelle un lancer ne le renverse pas (il vient de se relever).
var _ko_immune_until: Dictionary = {}
var _logo: RigidBody3D
var _logo_start := Transform3D.IDENTITY
## Temps passe couche (le logo se remet en place au bout de LOGO_DOWN_DELAY).
var _logo_down := 0.0

@onready var _viewport: SubViewport = $SubViewport


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage = STAGE_SCENE.instantiate() as Node3D
	_viewport.add_child(_stage)
	_build_logo()
	_hero = _stage.get_node("SpeakerAvatar") as Avatar
	_hero.mic_shown = false
	_hero.name_shown = false
	_hero.rotation.y = BODY_TURN
	_dress_hero()
	Profile.changed.connect(_dress_hero)
	var colors := Net.PLAYER_COLORS.duplicate()
	colors.shuffle()
	var hats := _hero.get_hat_ids()
	for slot in Net.MAX_PLAYERS:
		var avatar := _stage.get_node_or_null("Audience/Seat%d/Avatar" % slot) as Avatar
		if avatar == null:
			continue
		avatar.name_shown = false
		avatar.set_pose(&"stand")
		avatar.player_color = colors[slot % colors.size()]
		avatar.emoji = Emojis.random()
		avatar.set_hat(StringName(hats[randi() % hats.size()]) if not hats.is_empty() and randf() < 0.7 else &"")
		var runner := {
			"avatar": avatar,
			"position": _random_point(),
			"yaw": randf() * TAU,
			"velocity": Vector3.ZERO,
			"pause": randf_range(0.0, PAUSE_TIME.y),
			"throw_in": randf_range(THROW_COOLDOWN.x, THROW_COOLDOWN.y),
		}
		_new_goal(runner)
		_runners.append(runner)
	_camera = Camera3D.new()
	_camera.fov = 44.0
	_stage.add_child(_camera)
	var hero_at := _hero.global_position
	_camera.global_position = hero_at + Vector3(0.35, 1.45, -3.6)
	_camera.look_at(hero_at + Vector3(0.0, 1.15, 0.0))
	_camera.make_current()
	# Le fond laisse passer la souris (MOUSE_FILTER_IGNORE) : les clics qui ne tombent sur
	# aucun bouton arrivent a la racine du menu.
	(get_parent() as Control).gui_input.connect(_on_menu_input)


## Le logo de la scene devient un corps physique (comme dans la phase de scene, mais pas un
## MovableProp, fait pour le reseau) : boite de collision a sa taille, posee sur le plancher.
func _build_logo() -> void:
	var mesh := _stage.get_node_or_null("LarpItLetters") as MeshInstance3D
	if mesh == null:
		return
	var box := mesh.get_aabb()
	_logo = RigidBody3D.new()
	_logo.name = "LarpItLogo"
	_logo.mass = LOGO_MASS
	_logo.collision_layer = MovableProp.LAYER  # les objets lances le voient, les pantins non
	_logo.collision_mask = 1
	_logo.continuous_cd = true
	_logo.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = box.size
	shape.position = box.get_center()
	_logo.add_child(shape)
	_logo.transform = mesh.transform
	mesh.get_parent().remove_child(mesh)
	mesh.transform = Transform3D.IDENTITY
	_logo.add_child(mesh)
	_stage.add_child(_logo)
	_logo_start = _logo.global_transform
	_logo.sleeping = true  # il attend a sa place qu'on y touche


func _dress_hero() -> void:
	_hero.player_color = Profile.look_color()
	_hero.emoji = Profile.emoji
	_hero.set_hat(StringName(Profile.hat))


func _process(delta: float) -> void:
	_time += delta
	# Le joueur regarde la camera de biais, avec un leger balancement de tete.
	if not _hero.is_ragdoll():
		_hero.set_look(HEAD_TURN + sin(_time * 0.7) * 0.06, -0.05 + sin(_time * 0.45) * 0.03)
	for runner: Dictionary in _runners:
		# Renverse : il reste ou il est tombe, sans lancer, jusqu'a ce qu'il se releve.
		if (runner["avatar"] as Avatar).is_ragdoll():
			continue
		_wander(runner, delta)
		runner["throw_in"] = float(runner["throw_in"]) - delta
		if float(runner["throw_in"]) <= 0.0:
			runner["throw_in"] = randf_range(THROW_COOLDOWN.x, THROW_COOLDOWN.y)
			_throw(runner)
	_check_logo(delta)


## Avance vers son point en tournant peu a peu (trajet en courbe) ; arrive, il en tire un
## autre, parfois apres une pause sur place.
func _wander(runner: Dictionary, delta: float) -> void:
	var avatar: Avatar = runner["avatar"]
	var at: Vector3 = runner["position"]
	var yaw: float = runner["yaw"]
	var speed := 0.0
	if float(runner["pause"]) > 0.0:
		runner["pause"] = float(runner["pause"]) - delta
	else:
		var to: Vector3 = runner["goal"] - at
		if Vector2(to.x, to.z).length() < 0.4:
			if randf() < PAUSE_CHANCE:
				runner["pause"] = randf_range(PAUSE_TIME.x, PAUSE_TIME.y)
			_new_goal(runner)
		else:
			# Avant de l'avatar = -Z a yaw 0 (comme Walker.yaw).
			var wanted := atan2(-to.x, -to.z)
			yaw = rotate_toward(yaw, wanted, TURN_SPEED * delta)
			# Virage serre : il ralentit, sinon il tournerait autour de son point sans l'atteindre.
			speed = float(runner["speed"]) * clampf(1.0 - absf(angle_difference(yaw, wanted)) / PI * 1.6, 0.2, 1.0)
	var velocity := Vector3(-sin(yaw), 0.0, -cos(yaw)) * speed
	at += velocity * delta
	at.x = clampf(at.x, AREA_MIN.x, AREA_MAX.x)
	at.z = clampf(at.z, AREA_MIN.y, AREA_MAX.y)
	runner["position"] = at
	runner["yaw"] = yaw
	runner["velocity"] = velocity
	avatar.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	avatar.set_walking(speed / WALK_SPEED)


func _new_goal(runner: Dictionary) -> void:
	runner["goal"] = _random_point()
	runner["speed"] = randf_range(MOVE_SPEED.x, MOVE_SPEED.y)


func _random_point() -> Vector3:
	return Vector3(randf_range(AREA_MIN.x, AREA_MAX.x), FLOOR_Y, randf_range(AREA_MIN.y, AREA_MAX.y))


## Un objet du catalogue au hasard, en cloche vers un autre coureur (il peut rater).
func _throw(runner: Dictionary) -> void:
	if Game.throwables == null or Game.throwables.items.is_empty() or _runners.size() < 2:
		return
	var target: Dictionary = runner
	while target == runner:
		target = _runners.pick_random()
	var definition: ThrowableDef = Game.throwables.items.pick_random()
	var thrower: Avatar = runner["avatar"]
	var origin := thrower.global_position + Vector3.UP * 1.5 - thrower.global_basis.z * 0.3
	var aim: Vector3 = target["position"] + target["velocity"] * THROW_LEAD + Vector3.UP * CHEST_HEIGHT
	var targets: Array[Avatar] = [_hero]
	for other: Dictionary in _runners:
		if other != runner:
			targets.append(other["avatar"])
	var projectile := PROJECTILE_SCENE.instantiate() as Projectile
	projectile.muted = true  # le menu a sa musique : pas de lancers ni d'impacts en fond
	_stage.add_child(projectile)
	projectile.landed.connect(_on_landed)
	projectile.launch(definition, origin, ItemEffects.lob(origin, aim, definition), 0, targets)


## Clic gauche sur le fond du menu, pas sur un bouton ni sur une fenetre.
func _on_menu_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered != get_parent() and hovered != self:
		return
	throw_at((make_input_local(click) as InputEventMouseButton).position)


## Le joueur lance un objet depuis la salle vers ce point du fond (repere du conteneur) :
## vers le bonhomme vise s'il y en a un, sinon vers le decor sous la souris.
func throw_at(point: Vector2) -> void:
	var items := _click_items()
	var now := Time.get_ticks_msec()
	if items.is_empty() or now < _next_click_throw:
		return
	_next_click_throw = now + int(CLICK_THROW_GAP * 1000.0)
	var in_viewport := point / float(maxi(stretch_shrink, 1))
	var from := _camera.project_ray_origin(in_viewport)
	var to := from + _camera.project_ray_normal(in_viewport) * AIM_RANGE
	var targets := _avatars()
	var aim := to
	var nearest := INF
	for avatar in targets:
		var hit := avatar.hit_by(from, to)
		if not hit.is_empty() and from.distance_to(hit["position"]) < nearest:
			nearest = from.distance_to(hit["position"])
			aim = hit["position"]
	if is_inf(nearest):
		var ground := _stage.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
		if not ground.is_empty():
			aim = ground["position"]
	var definition: ThrowableDef = items.pick_random()
	var spread := Vector3(randf_range(-CLICK_ORIGIN_SPREAD, CLICK_ORIGIN_SPREAD), 0.0, 0.0)
	var origin := _camera.global_transform * (CLICK_ORIGIN + spread)
	var projectile := PROJECTILE_SCENE.instantiate() as Projectile
	_stage.add_child(projectile)
	projectile.landed.connect(_on_landed)
	projectile.landed.connect(_on_click_landed)
	projectile.launch(definition, origin, ItemEffects.lob(origin, aim, definition), 0, targets)


## Les objets que le joueur peut lancer du menu (pas les cadeaux, faits pour l'orateur).
func _click_items() -> Array[ThrowableDef]:
	var items: Array[ThrowableDef] = []
	if Game.throwables != null:
		for definition: ThrowableDef in Game.throwables.items:
			if not definition.gift:
				items.append(definition)
	return items


## Tous les bonshommes de la scene : le personnage du joueur et les coureurs.
func _avatars() -> Array[Avatar]:
	var avatars: Array[Avatar] = [_hero]
	for runner: Dictionary in _runners:
		avatars.append(runner["avatar"])
	return avatars


## Un objet (du joueur ou d'un coureur) touche le logo : il le pousse au point touche.
func _on_landed(projectile: Projectile, avatar: Avatar, _on_head: bool) -> void:
	if avatar != null or _logo == null or projectile.hit_collider != _logo or _logo.freeze:
		return
	_logo_down = 0.0
	_logo.apply_impulse(projectile.hit_velocity.normalized() * LOGO_HIT_IMPULSE, projectile.hit_point - _logo.global_position)


## Couche (ou tombe de la scene) depuis LOGO_DOWN_DELAY s : il revient a sa place, gele le
## temps du retour.
func _check_logo(delta: float) -> void:
	if _logo == null or _logo.freeze:
		return
	var fallen := _logo.global_basis.y.dot(Vector3.UP) < 0.8 or _logo.global_position.y < FLOOR_Y - 1.0
	_logo_down = _logo_down + delta if fallen else 0.0
	if _logo_down < LOGO_DOWN_DELAY:
		return
	_logo_down = 0.0
	_logo.freeze = true
	var back := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	back.tween_property(_logo, "global_transform", _logo_start, LOGO_RESET_TIME)
	back.tween_callback(func() -> void:
		_logo.freeze = false
		_logo.linear_velocity = Vector3.ZERO
		_logo.angular_velocity = Vector3.ZERO
		_logo.sleeping = true)


## Un objet lance par le joueur touche quelqu'un : il tombe en pantin dans le sens du coup.
func _on_click_landed(projectile: Projectile, avatar: Avatar, _on_head: bool) -> void:
	if avatar == null or avatar.is_ragdoll() or Time.get_ticks_msec() < int(_ko_immune_until.get(avatar, 0)):
		return
	var push := avatar.global_position - projectile.global_position
	push.y = 0.0
	avatar.set_ragdoll(true, push.normalized() * KNOCK_SPEED + Vector3.UP * KNOCK_LIFT)
	get_tree().create_timer(KO_TIME).timeout.connect(_get_up.bind(avatar))


## Se releve : un coureur repart de la ou il est tombe, le personnage du joueur reprend sa place.
func _get_up(avatar: Avatar) -> void:
	if not is_instance_valid(avatar) or not avatar.is_ragdoll():
		return
	var fallen := avatar.ragdoll_view().origin
	avatar.set_ragdoll(false)
	_ko_immune_until[avatar] = Time.get_ticks_msec() + int(KO_IMMUNE * 1000.0)
	for runner: Dictionary in _runners:
		if runner["avatar"] == avatar:
			var at := Vector3(clampf(fallen.x, AREA_MIN.x, AREA_MAX.x), FLOOR_Y, clampf(fallen.z, AREA_MIN.y, AREA_MAX.y))
			runner["position"] = at
			runner["velocity"] = Vector3.ZERO
			runner["pause"] = randf_range(PAUSE_TIME.x, PAUSE_TIME.y)
			avatar.global_transform = Transform3D(Basis(Vector3.UP, float(runner["yaw"])), at)
