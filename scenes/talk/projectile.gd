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
## Demi-hauteur d'une peau de banane posee a plat (ThrowableDef.slippery), en metres.
@export var peel_rest_height: float = 0.058
## Duree maximale d'un vol, en secondes : au-dela, l'objet est sorti du decor.
@export var max_flight_time: float = 6.0
## Duree de la disparition, en secondes.
@export var fade_time: float = 0.5
## Part de vitesse gardee apres un rebond (objets sans tache).
@export_range(0.0, 1.0) var bounce: float = 0.3
## Taille de la tache sur un bonhomme, par rapport a sa taille sur le decor.
@export_range(0.1, 1.0) var avatar_splat_scale: float = 0.5
## Vitesse d'impact (m/s) a laquelle la tache a la taille de sa scene. Plus lente, elle
## est plus petite, plus rapide plus grande, dans les bornes de splat_size_range.
@export var splat_ref_speed: float = 13.0
@export var splat_size_range: Vector2 = Vector2(0.6, 1.25)
## Variation au hasard de la taille de chaque tache (+-).
@export_range(0.0, 0.5) var splat_size_jitter: float = 0.15
## Etirement de la tache dans le sens du jet quand l'objet arrive en rasant la surface.
@export_range(0.0, 1.5) var splat_graze_stretch: float = 0.6
## Corps : la boite du decal va du point touche (sur le volume de collision, plus large que
## le bonhomme baton) jusqu'a tant de metres derriere l'os le plus proche, et fait au moins
## avatar_splat_depth : elle attrape la surface visible sans tacher ce qu'il y a derriere.
@export var avatar_splat_depth: float = 0.2
## Profondeur de la boite derriere l'os, en metres (traverse un membre du bonhomme baton).
@export var bone_splat_inset: float = 0.05
## Tete : rayon de la boule emoji et profondeur du decal. La boite ne depasse la boule que
## de quelques centimetres : renverse, le bonhomme ne tache pas le sol avec sa tete.
@export var head_splat_radius: float = 0.25
@export var head_splat_depth: float = 0.16
## Sur un bonhomme, la boite du decal deborde de la surface de tant de metres, pas plus.
@export var avatar_splat_margin: float = 0.02
## Le son d'un impact baisse de tant de decibels par metre de distance a la camera.
@export var sound_falloff_db: float = 0.9
## Objet qui roule (ThrowableDef.rolls) : ralentissement au sol (m/s par seconde), rayon,
## et hauteur au-dessus du centre a laquelle il cherche les jambes des bonshommes.
@export var roll_friction: float = 1.2
@export var roll_radius: float = 0.12
@export var roll_hit_height: float = 0.3

var definition: ThrowableDef
var thrower_id := 0
## Public de la salle : un objet qui touche un spectateur le renverse, puis retombe a ses
## pieds (retour du test du 2026-12-06). null : pas de public.
var crowd: ChatterCrowd
## Vrai : aucun son (lancer, impact). Pour le fond du menu principal ; a regler avant launch().
var muted := false
## Dernier impact, lisible pendant `landed` : ce qui a ete touche dans le decor (null sur un
## bonhomme), le point touche et la vitesse de l'objet juste avant.
var hit_collider: Object
var hit_point := Vector3.ZERO
var hit_velocity := Vector3.ZERO

var _velocity := Vector3.ZERO
var _targets: Array[Avatar] = []
var _flying := false
var _age := 0.0
var _bounces := 0
var _spin_axis := Vector3.RIGHT
var _model: Node3D
var _rolling := false
## Pose au sol, entier (pas une tache), jusqu'a sa disparition : voir is_resting().
var _resting := false
## Point d'attache cree pour suivre un os du bonhomme touche, libere avec la tache.
var _bone_anchor: BoneAttachment3D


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
	# Un spectateur touche bascule ; l'objet perd son elan et retombe devant lui. Pas tout de
	# suite apres le lancer : un spectateur Twitch lance depuis sa propre tete.
	if is_instance_valid(crowd) and _age > 0.12:
		var seat := crowd.hit_by(from, to)
		if seat >= 0:
			crowd.knock(seat, _velocity)
			_velocity = Vector3(-_velocity.x * 0.15, minf(_velocity.y, 0.0) * 0.3, -_velocity.z * 0.15)
			to = from + _velocity * delta
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1 | MovableProp.LAYER))
	if not hit.is_empty():
		_hit(hit["position"], hit["normal"], null, false, hit["collider"])
		return
	global_position = to
	if _model != null:
		_model.rotate(_spin_axis, definition.spin * TAU * delta)


func _hit(point: Vector3, normal: Vector3, avatar: Avatar, on_head: bool, collider: Object = null) -> void:
	hit_collider = collider
	hit_point = point
	hit_velocity = _velocity
	landed.emit(self, avatar, on_head)
	if not definition.hit_sounds.is_empty():
		_play(definition.hit_sounds[randi() % definition.hit_sounds.size()], -3.0)
	if definition.splat != null:
		_splat(point, normal, avatar, on_head, collider)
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
		if definition.slippery and _model != null:
			# A plat, lanieres etalees, tournee au hasard : elle attend un pied.
			_model.basis = Basis(Vector3.UP, randf() * TAU)
			global_position = point + normal * peel_rest_height
		_resting = true
		_fade_after(definition.stay_time)
		return
	_bounces += 1
	if avatar != null:
		_targets.erase(avatar)
	_velocity = _velocity.bounce(normal) * bounce
	global_position = point + normal * 0.03


## Remplace l'objet par sa tache sur ce qu'il a touche. La tache est un Decal (voir
## scenes/talk/tomato_splat.tscn) : projetee sur la surface reelle, elle epouse la tete
## ronde, les membres fins du bonhomme et l'ecran, sans flotter, sans z-fighting et sans
## rentrer dans le decor, meme quand le volume de collision ne colle pas au visuel.
## Elle suit ce qu'elle a touche : tete, os du bonhomme (pantin compris), meuble mobile.
func _splat(point: Vector3, normal: Vector3, avatar: Avatar, on_head: bool, collider: Object) -> void:
	_flying = false
	if _model != null:
		_model.queue_free()
		_model = null
	var up := normal.normalized()
	var center := point
	var body_depth := avatar_splat_depth
	var anchor: Node3D = null
	if avatar != null:
		if on_head:
			# Chemin de la tete dans avatar.tscn (la boule emoji est centree sur ce noeud).
			anchor = avatar.get_node_or_null(^"Model/Avatar/Body/Head") as Node3D
			if anchor != null:
				up = (point - anchor.global_position).normalized()
				center = anchor.global_position + up * (head_splat_radius + avatar_splat_margin - head_splat_depth / 2.0)
		else:
			var bone_point := _anchor_to_bone(avatar, point)
			anchor = _bone_anchor
			body_depth = maxf((point - bone_point).dot(up) + bone_splat_inset + avatar_splat_margin, avatar_splat_depth)
			center = point + up * (avatar_splat_margin - body_depth / 2.0)
		if anchor == null:
			anchor = avatar
	elif collider is Node3D and not collider is StaticBody3D:
		anchor = collider as Node3D
	if anchor != null:
		reparent(anchor)
	var splat := definition.splat.instantiate() as Node3D
	add_child(splat)
	var direction := _velocity.normalized()
	var along := direction - up * direction.dot(up)
	# De face, orientation au hasard ; en rasant, la tache s'allonge dans le sens du jet.
	var graze := clampf(along.length(), 0.0, 1.0) if along.length() > 0.2 else 0.0
	var side := along.normalized()
	if graze > 0.0:
		side = side.rotated(up, randf_range(-0.35, 0.35))
	else:
		var helper := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		side = up.cross(helper).normalized().rotated(up, randf() * TAU)
	global_transform = Transform3D(Basis(side, up, side.cross(up)), center)
	var decal := splat as Decal
	if decal == null:
		splat.position = Vector3.UP * 0.01
		_fade_after(definition.stay_time)
		return
	var size := clampf(_velocity.length() / splat_ref_speed, splat_size_range.x, splat_size_range.y)
	size *= randf_range(1.0 - splat_size_jitter, 1.0 + splat_size_jitter)
	if avatar != null:
		size *= avatar_splat_scale
	var stretch := 1.0 + splat_graze_stretch * graze * graze
	var depth := decal.size.y
	if avatar != null:
		depth = head_splat_depth if on_head else body_depth
		# Boite serree sur le bonhomme : pas de fondu en profondeur, la tache resterait rose.
		decal.upper_fade = 0.0
		decal.lower_fade = 0.0
		# Corps : le volume de collision est rond, le bonhomme non ; on tolere plus d'angle.
		if not on_head:
			decal.normal_fade = minf(decal.normal_fade, 0.25)
	decal.size = Vector3(decal.size.x * size * stretch, depth, decal.size.z * size)
	# Le jus file dans le sens du jet : le centre de la tache glisse un peu en avant.
	decal.position = Vector3.RIGHT * decal.size.x * 0.12 * graze
	_fade_decal(decal)


## Corps touche : la tache se colle a l'os le plus proche du point d'impact (le pantin la
## garde ainsi au bon endroit). Renvoie le point de cet os le plus proche de l'impact.
func _anchor_to_bone(avatar: Avatar, point: Vector3) -> Vector3:
	var skeletons := avatar.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return point
	var skeleton := skeletons[0] as Skeleton3D
	var best := -1
	var best_dist := INF
	var best_point := point
	for bone in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(bone)
		if parent < 0:
			continue
		var a := skeleton.global_transform * skeleton.get_bone_global_pose(parent).origin
		var b := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
		var on_bone := Geometry3D.get_closest_point_to_segment(point, a, b)
		var dist := on_bone.distance_to(point)
		if dist < best_dist:
			best_dist = dist
			best = parent
			best_point = on_bone
	if best < 0:
		return point
	_bone_anchor = BoneAttachment3D.new()
	_bone_anchor.bone_idx = best
	skeleton.add_child(_bone_anchor)
	# Pose tout de suite : l'attache ne se recale qu'a la prochaine mise a jour du squelette.
	_bone_anchor.global_transform = skeleton.global_transform * skeleton.get_bone_global_pose(best)
	return best_point


## La tache palit puis disparait (un decal ne se met pas a l'echelle : on joue sur l'alpha).
func _fade_decal(decal: Decal) -> void:
	var tween := create_tween()
	tween.tween_interval(definition.stay_time)
	tween.tween_property(decal, "modulate:a", 0.0, fade_time * 3.0).set_ease(Tween.EASE_IN)
	tween.tween_callback(_free_with_anchor)


func _free_with_anchor() -> void:
	if is_instance_valid(_bone_anchor):
		_bone_anchor.queue_free()
	queue_free()


## Vrai tant que l'objet est pose au sol, entier (une peau de banane qui attend un pied).
func is_resting() -> bool:
	return _resting


## Un pied l'envoie glisser (peau de banane) : il file un peu au ras du sol, puis disparait.
func kick(push: Vector3) -> void:
	if not _resting:
		return
	_resting = false
	var tween := create_tween()
	tween.tween_property(self, "global_position", global_position + Vector3(push.x, 0.0, push.z) * 0.4, 0.4) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "rotation:y", rotation.y + TAU, 0.4)
	tween.tween_property(self, "scale", Vector3.ONE * 0.01, fade_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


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
