extends SubViewportContainer
## Fond anime du menu principal : la salle de conference (ted_stage.tscn) dans son propre
## monde 3D, sans le logo 3D LARP IT. Le personnage du joueur (couleur, chapeau, emoji du
## Profile) est sur scene, face a la camera mais un peu de biais ; les avatars du public
## errent derriere lui (points au hasard, virages en courbe, petites pauses) et se lancent
## des objets.

const STAGE_SCENE := preload("res://scenes/world/ted_stage.tscn")
## Zone ou errent les coureurs, sur le plancher de la scene (y = 1) : derriere le joueur
## (SpeakerSpot, z = 2.4), devant l'ecran geant. Coins x/z, en metres.
const AREA_MIN := Vector2(-4.8, 3.7)
const AREA_MAX := Vector2(4.8, 7.2)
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

var _runners: Array[Dictionary] = []
var _hero: Avatar
var _stage: Node3D
var _time := 0.0

@onready var _viewport: SubViewport = $SubViewport


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage = STAGE_SCENE.instantiate() as Node3D
	_viewport.add_child(_stage)
	# Le logo 3D cacherait les coureurs et doublerait celui du menu.
	_stage.get_node("LarpItLetters").queue_free()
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
	var camera := Camera3D.new()
	camera.fov = 44.0
	_stage.add_child(camera)
	var hero_at := _hero.global_position
	camera.global_position = hero_at + Vector3(0.35, 1.45, -3.6)
	camera.look_at(hero_at + Vector3(0.0, 1.15, 0.0))
	camera.make_current()


func _dress_hero() -> void:
	_hero.player_color = Net.PLAYER_COLORS[maxi(Profile.color_index, 0) % Net.PLAYER_COLORS.size()]
	_hero.emoji = Profile.emoji
	_hero.set_hat(StringName(Profile.hat))


func _process(delta: float) -> void:
	_time += delta
	# Le joueur regarde la camera de biais, avec un leger balancement de tete.
	_hero.set_look(HEAD_TURN + sin(_time * 0.7) * 0.06, -0.05 + sin(_time * 0.45) * 0.03)
	for runner: Dictionary in _runners:
		_wander(runner, delta)
		runner["throw_in"] = float(runner["throw_in"]) - delta
		if float(runner["throw_in"]) <= 0.0:
			runner["throw_in"] = randf_range(THROW_COOLDOWN.x, THROW_COOLDOWN.y)
			_throw(runner)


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
	projectile.launch(definition, origin, ItemEffects.lob(origin, aim, definition), 0, targets)
