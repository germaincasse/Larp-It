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
## Point de depart d'un lancer par rapport a la camera.
var throw_offset := Vector3(0.25, -0.2, -0.5)
## Ce que la scene passe a update() pour un objet du catalogue des exposes (tomate...).
const THROWABLE := &"throwable"
## En visant (action "aim", clic droit maintenu) : champ de vision resserre, et les lancers
## partent du rayon de la camera (repere de la camera), sans loft.
const AIM_FOV_SCALE := 0.8
const AIM_THROW_OFFSET := Vector3(0.0, 0.0, -0.5)
## (id du joueur) -> Avatar : l'avatar qui represente ce joueur en ce moment, ou null.
var avatar_of: Callable

var radial: RadialMenu
## Vrai tant que le joueur local vise (voir update).
var aiming := false

## Recharge du lancer local (Time.get_ticks_msec), affichee sur le viseur.
var throw_ready_at := 0
var throw_cooldown_ms := 0

## Hauteur (pixels) de l'anneau de recharge au-dessus du bas de l'ecran.
const COOLDOWN_MARGIN := 90.0

var _projectiles: Array[Projectile] = []
var _crosshair: Control
var _cooldown: Control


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
	# Recharge : un anneau se remplit en bas de l'ecran (pas sur le viseur, ou il genait),
	# les secondes restantes au milieu.
	_cooldown = Control.new()
	_cooldown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cooldown.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_cooldown.position.y -= COOLDOWN_MARGIN
	_cooldown.draw.connect(func() -> void:
		var left := throw_ready_at - Time.get_ticks_msec()
		var top := -PI / 2.0
		_cooldown.draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 64, Color(0, 0, 0, 0.45), 6.0, true)
		_cooldown.draw_arc(Vector2.ZERO, 22.0, top, top + TAU * (1.0 - float(left) / throw_cooldown_ms), 64, Color.WHITE, 3.5, true)
		var font := _cooldown.get_theme_default_font()
		var text := str(ceili(left / 1000.0))
		var at := Vector2(-20.0, (font.get_ascent(16) - font.get_descent(16)) / 2.0)
		_cooldown.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 40.0, 16, 4, Color.BLACK)
		_cooldown.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 40.0, 16, Color.WHITE))
	_cooldown.hide()
	layer.add_child(_cooldown)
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
		_cooldown.hide()
		camera.fov = Profile.field_of_view


func _active() -> bool:
	return Game.phase in phases


## Point de depart d'un lancer : sur le rayon de la camera en visant.
func throw_origin() -> Vector3:
	return camera.global_transform * (AIM_THROW_OFFSET if aiming else throw_offset)


## Direction d'un lancer : droit sur le viseur en visant, un peu relevee de `loft` sinon.
func throw_direction(loft_degrees: float) -> Vector3:
	var aim := camera.global_basis
	return -aim.z if aiming else (-aim.z).rotated(aim.x, deg_to_rad(loft_degrees))


## Ce qu'on tient (THROWABLE, ou &"") se vise : viseur, et clic droit pour viser.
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
	projectile.launch(definition, origin, velocity, thrower, targets)


## Vrai pendant la recharge d'un lancer, quand le viseur affiche l'anneau de recharge.
func is_cooling_down() -> bool:
	# Food Fight (rafale) : recharge trop courte, l'anneau clignoterait.
	return throw_ready_at > Time.get_ticks_msec() and throw_cooldown_ms >= 1000


func projectile_count() -> int:
	return _projectiles.size()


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
	_cooldown.visible = _crosshair.visible and is_cooling_down()
	if _cooldown.visible:
		_cooldown.queue_redraw()
	aiming = _crosshair.visible and Input.is_action_pressed(&"aim")
	var fov := Profile.field_of_view * TalkEvents.fov_scale() * (AIM_FOV_SCALE if aiming else 1.0)
	camera.fov = lerpf(camera.fov, fov, 1.0 - exp(-14.0 * get_process_delta_time()))
