@tool
class_name Avatar
extends Node3D
## Avatar d'un joueur : bonhomme baton (assets/models/stickman.fbx) a tete d'emoji.
##
## Origine = entre les pieds, au sol ; avant = -Z. Les chapeaux et le pointeur laser
## viennent de assets/models/avatar.glb (instance "Model"), dont le corps et la tete du
## pion d'origine sont vides dans avatar.tscn ; le bonhomme ("Stickman") et la boule emoji
## ("EmojiHead") y sont greffes. Le corps, la boule et le fond du visage de l'emoji
## prennent la couleur du joueur. Ce script est @tool pour que la pose, les couleurs et le
## micro se voient dans l'editeur ; les transformations qu'il ecrit sont recalculees a
## chaque chargement.
##
## L'avatar ne se deplace pas tout seul : la scene qui l'utilise le pose ou elle veut
## (global_transform) et lui dit s'il marche (set_walking) pour qu'il bouge les jambes.
##
## Le squelette est anime par les clips de la Universal Animation Library de Quaternius
## (CC0, assets/models/animations), reciblee a l'import sur le profil humanoide de Godot :
## les deux .import (bibliotheque et stickman.fbx) ont un BoneMap, d'ou les noms d'os
## LeftUpperArm, RightLowerArm... Le micro et la frappe au clavier reorientent des bras
## par-dessus le clip.

## Assis, les accessoires (telephone, laser, volume de collision) descendent de la hauteur
## debout a celle d'une personne assise.
const SIT_DROP: float = -0.38
## Assis : le clip pose le bassin a 0.58 m du sol mais 0.29 m derriere l'origine. Le
## bonhomme (deja descendu de SIT_DROP avec Body) est recale sur l'assise.
const SIT_STICKMAN_OFFSET: Vector3 = Vector3(0.0, 0.38, -0.29)
## Assis en train de taper : le bonhomme monte un peu de plus, pour que ses mains arrivent
## sur le clavier et non sous le bord du bureau.
const TYPING_LIFT: Vector3 = Vector3(0.0, 0.1, 0.0)
## Bibliotheque d'animations (noms des clips apres import : suffixe _Loop retire).
const ANIMATIONS_SCENE: String = "res://assets/models/animations/ual1_standard.glb"
const ANIM_IDLE: StringName = &"Idle"
const ANIM_TALK: StringName = &"Idle_Talking"
const ANIM_WALK: StringName = &"Walk"
const ANIM_JOG: StringName = &"Jog_Fwd"
const ANIM_SIT: StringName = &"Sitting_Idle"
const ANIM_BLEND: float = 0.25
## Allure (0..1) a partir de laquelle il marche, puis trottine (Walker va a 4.2 m/s).
const WALK_FROM: float = 0.05
const JOG_FROM: float = 0.6
const PITCH_MAX: float = 1.1
## Le corps se penche un peu vers le regard (plus fort en regardant vers le bas) : la
## tete seule qui tourne se voit mal de loin.
const LEAN_BASE: float = 0.03
const LEAN_PER_PITCH: float = 0.1
const LEAN_MAX: float = 0.12
## Telephone sorti : la tete plonge vers lui et le bonhomme se voute dessus, quel que
## soit le regard vertical (c'est ce qui se lit de loin).
const PHONE_PITCH: float = -0.6
const PHONE_LEAN: float = 0.12
const PHONE_TIME: float = 0.25
## Le telephone sort de sous la poitrine : decalage vertical quand il est range.
const PHONE_STOW_DROP: float = 0.2
## Position de la lueur d'ecran (PhoneGlow) dans le repere du telephone : devant l'ecran (+Z).
const PHONE_GLOW_OFFSET: Vector3 = Vector3(0.0, 0.0, 0.08)
## Assis en train de taper : direction des bras vers le clavier, dans l'espace du squelette
## (avant = +Z, gauche du bonhomme = +X), par-dessus le clip assis. Parents avant enfants :
## chaque os est vise apres que son parent a bouge.
const TYPING_AIMS: Dictionary = {
	&"LeftUpperArm": Vector3(0.12, -1.0, 0.2), &"LeftLowerArm": Vector3(-0.1, -0.25, 1.0),
	&"RightUpperArm": Vector3(-0.12, -1.0, 0.2), &"RightLowerArm": Vector3(0.1, -0.25, 1.0),
}
## Micro : cote vers lequel part le coude du bras qui le tient, dans l'espace du squelette
## (vers le bas, la droite du bonhomme et un peu l'arriere).
const MIC_ELBOW_SIDE: Vector3 = Vector3(-0.6, -1.0, -0.2)
## Volume du bonhomme pour les objets qu'on lui lance : une boule pour la tete, et trois
## boules empilees pour le corps (hauteurs au-dessus des pieds, en metres).
const HEAD_RADIUS: float = 0.27
const BODY_RADIUS: float = 0.24
const BODY_HEIGHTS: PackedFloat32Array = [0.4, 0.85, 1.25]
## Pantin (ragdoll) quand il est renverse (set_ragdoll) : os simules -> os ou s'arrete leur
## capsule, et son rayon. Le cou n'est pas simule (il garde son echelle quasi nulle, qui
## cache la tete du bonhomme) : la boule emoji est une sphere du haut du torse.
const RAGDOLL_BONES: Dictionary = {
	&"Hips": [&"Spine", 0.13], &"Spine": [&"UpperChest", 0.13], &"UpperChest": [&"Neck", 0.12],
	&"LeftUpperArm": [&"LeftLowerArm", 0.05], &"LeftLowerArm": [&"LeftHand", 0.05],
	&"RightUpperArm": [&"RightLowerArm", 0.05], &"RightLowerArm": [&"RightHand", 0.05],
	&"LeftUpperLeg": [&"LeftLowerLeg", 0.06], &"LeftLowerLeg": [&"LeftFoot", 0.05],
	&"RightUpperLeg": [&"RightLowerLeg", 0.06], &"RightLowerLeg": [&"RightFoot", 0.05],
}
## Le pantin ne touche que le decor fixe (calque 1) : ni les corps qui marchent, ni les
## meubles mobiles, ni lui-meme.
const RAGDOLL_LAYER: int = 8
## Garde-fous que seul le pantin touche (bord de l'avancee de scene : on ne tombe pas dans les sieges).
const RAGDOLL_FENCE_LAYER: int = 16
## Icone a droite du nom tant que le joueur parle (set_speaking).
const SPEAKING_ICON := preload("res://assets/icons/lucide/volume-2.svg")

@export var player_color: Color = Color(1.0, 0.55, 0.15):
	set(value):
		player_color = value
		if is_node_ready():
			_apply_color()

## Identifiant d'emoji (Emojis.FACES) : traits du visage.
@export var emoji: String = Emojis.DEFAULT:
	set(value):
		emoji = Emojis.valid(value)
		if is_node_ready():
			_apply_color()

@export var display_name: String = "Joueur":
	set(value):
		display_name = value
		if is_node_ready():
			_name_label.text = value

## Pose appliquee au chargement (&"stand" ou &"sit") : les avatars sont poses dans les
## scenes (postes, sieges, scene TED), pas instancies par code.
@export var initial_pose: StringName = &"stand":
	set(value):
		initial_pose = value
		# Ecrit aussi la pose courante : un set_pose() appele avant _ready n'est pas ecrase.
		_pose = value
		_apply_rig()
		_apply_animation()

## Nom flottant au-dessus de la tete (faux : apercus du menu, fond du menu, captures).
@export var name_shown: bool = true:
	set(value):
		name_shown = value
		if is_node_ready():
			_apply_body_visibility()

## Le bonhomme tient un micro devant sa bouche (l'orateur sur scene).
@export var mic_shown: bool = false:
	set(value):
		mic_shown = value
		if is_node_ready():
			_apply_body_visibility()
			_apply_rig()
			_apply_animation()

# Bibliotheque partagee par tous les avatars, chargee une fois.
static var _library: AnimationLibrary

@onready var _body: Node3D = $Model/Avatar/Body
@onready var _stickman: Node3D = $Model/Avatar/Body/Stickman
@onready var _skeleton: Skeleton3D = $Model/Avatar/Body/Stickman/GeneralSkeleton
@onready var _mesh: MeshInstance3D = $Model/Avatar/Body/Stickman/GeneralSkeleton/SM_Simple_StickMan
# Lecteur vide fourni par stickman.fbx (root_node = Stickman) : on lui donne la bibliotheque.
@onready var _anim: AnimationPlayer = $Model/Avatar/Body/Stickman/AnimationPlayer
@onready var _head: Node3D = $Model/Avatar/Body/Head
@onready var _emoji_head: MeshInstance3D = $Model/Avatar/Body/Head/EmojiHead
@onready var _hats: Node3D = $Model/Avatar/Body/Head/Hats
@onready var _mic: Node3D = get_node_or_null(^"Model/Avatar/Body/Head/Mic")
@onready var _laser_pivot: Node3D = $Model/Avatar/Body/LaserPivot
@onready var _laser: Node3D = $Model/Avatar/Body/LaserPivot/LaserPointer
@onready var _phone_pivot: Node3D = $Model/Avatar/Body/PhonePivot
@onready var _phone: Node3D = $Model/Avatar/Body/PhonePivot/Phone
@onready var _name_label: Label3D = $NameLabel
@onready var _camera_point: Marker3D = $CameraPoint
@onready var _phone_glow: OmniLight3D = $PhoneGlow

var _pose: StringName = &"stand"
var _hat: StringName = &""
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _laser_on: bool = false
var _phone_on: bool = false
# 0 = telephone range, 1 = sorti : anime la sortie et le mouvement de tete.
var _phone_blend: float = 0.0
var _phone_tween: Tween
var _body_visible: bool = true
var _typing: bool = false
var _typing_phase: float = 0.0
var _typing_tween: Tween
# 0 = immobile, 1 = pleine allure.
var _walk_amount: float = 0.0
var _propeller: Node3D
var _stickman_base: Vector3
var _neck_bone: int = -1
# Ecart entre l'os du cou et la boule emoji (Head), lu dans la scene au repos.
var _head_offset: Vector3
var _ragdoll: PhysicalBoneSimulator3D
var _ragdoll_on: bool = false
# Positions de reference lues dans la scene (pose debout) : les reglages faits dans
# l'editeur restent la source de verite.
var _name_base: Vector3
# Yeux (CameraPoint) dans le repere de la tete : ils suivent la tete animee et son regard.
var _eye_local: Vector3
var _phone_base: Vector3
## Hauteur du nom : celle de la pose (assis plus bas), plus le decalage que NameTags ajoute
## pour qu'il ne chevauche pas celui d'un voisin.
var _name_lift := 0.0
var _name_offset := 0.0
## Joueur represente (0 : personne), pour l'indicateur de voix (NameTags).
var player_id := 0
var _speaking_icon: Sprite3D


func _ready() -> void:
	_name_base = _name_label.position
	add_to_group(&"avatars")
	if not Engine.is_editor_hint():
		Profile.changed.connect(_apply_body_visibility)
	_eye_local = (_body.transform * _head.transform).affine_inverse() * _camera_point.position
	_phone_base = _phone.position
	_propeller = _hats.get_node_or_null(^"propeller/Blades") as Node3D
	_stickman_base = _stickman.position
	_neck_bone = _skeleton.find_bone(&"Neck")
	_head_offset = _head.position - _bone_in_body(_skeleton.get_bone_global_rest(_neck_bone).origin)
	# L'import du .fbx (sans animations) laisse une bibliotheque vide a sa place.
	if _anim.has_animation_library(&""):
		_anim.remove_animation_library(&"")
	_anim.add_animation_library(&"", _animations())
	_anim.mixer_applied.connect(_after_animation)
	_skeleton.skeleton_updated.connect(_follow_ragdoll)
	# Les appels d'API faits avant _ready (scene pas encore dans l'arbre) ont seulement
	# memorise leur etat : on l'applique maintenant.
	_laser.visible = _laser_on
	_phone_blend = 1.0 if _phone_on else 0.0
	_name_label.text = display_name
	_apply_color()
	_apply_hat()
	_apply_body_visibility()
	if _typing:
		_start_typing_tween()
	_apply_rig()
	_apply_animation()


func _process(delta: float) -> void:
	# L'helice ne tourne qu'en jeu, et seulement quand ce chapeau est porte.
	if _propeller != null and _hat == &"propeller":
		_propeller.rotate_y(delta * 9.0)


## Affiche Hats/<hat_id> et cache les autres ; &"" = aucun chapeau.
func set_hat(hat_id: StringName) -> void:
	_hat = hat_id
	if is_node_ready():
		_apply_hat()


## Noms des chapeaux disponibles (enfants de Hats).
func get_hat_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	var hats: Node = _hats if is_node_ready() else get_node_or_null(^"Model/Avatar/Body/Head/Hats")
	if hats != null:
		for child: Node in hats.get_children():
			ids.append(String(child.name))
	return ids


## &"sit" : assis sur la chaise du SeatPoint (assise a 0.45 m) ; &"stand" : debout au sol.
func set_pose(pose: StringName) -> void:
	if pose != &"sit" and pose != &"stand":
		push_warning("Avatar.set_pose : pose inconnue '%s'" % pose)
		return
	_pose = pose
	_apply_rig()
	_apply_animation()


func get_pose() -> StringName:
	return _pose


## Regard en radians, relatif a l'avant de l'avatar (yaw > 0 = vers la gauche, pitch > 0 = vers le haut).
func set_look(yaw: float, pitch: float) -> void:
	_look_yaw = yaw
	_look_pitch = pitch
	_apply_rig()


## Marche ou trottine (debout). `amount` : 0 = immobile, 1 = pleine allure.
func set_walking(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if is_equal_approx(amount, _walk_amount):
		return
	_walk_amount = amount
	_apply_animation()


## Petit balancement regulier (frappe au clavier) tant que actif.
func set_typing(active: bool) -> void:
	if active == _typing:
		return
	_typing = active
	if _typing_tween != null:
		_typing_tween.kill()
		_typing_tween = null
	_typing_phase = 0.0
	if active and is_node_ready():
		_start_typing_tween()
	_apply_rig()


## Pointeur laser qui flotte a droite du pion, a hauteur d'epaule, et suit le regard.
func set_laser_visible(v: bool) -> void:
	_laser_on = v
	if is_node_ready():
		_laser.visible = v
	_apply_rig()


## Telephone qui flotte devant la poitrine du bonhomme, ecran vers sa tete, dans la
## direction du regard : il baisse la tete et se voute dessus. Cache avec le corps (en vue
## premiere personne, c'est l'interface 2D qui montre le telephone).
func set_phone_visible(shown: bool) -> void:
	if shown == _phone_on:
		return
	_phone_on = shown
	if _phone_tween != null:
		_phone_tween.kill()
		_phone_tween = null
	var target := 1.0 if shown else 0.0
	# Avant _ready, hors de l'arbre ou dans l'editeur (@tool) : pas d'animation, l'etat
	# est memorise et applique d'un coup.
	if not is_node_ready() or not is_inside_tree() or Engine.is_editor_hint():
		_phone_blend = target
		_apply_rig()
		return
	_phone_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_phone_tween.tween_method(_set_phone_blend, _phone_blend, target, PHONE_TIME)


## Vue premiere personne (false) : cache la boule emoji, le chapeau, le nom et le
## telephone (l'interface 2D le montre), mais garde le bonhomme et le micro, que le joueur
## voit en baissant les yeux. La camera est dans la tete. Le laser reste gere a part.
func set_body_visible(v: bool) -> void:
	_body_visible = v
	if is_node_ready():
		_apply_body_visibility()


## Position des yeux dans la salle (la ou se place la camera en vue premiere personne) :
## suit la tete du bonhomme anime (assis, respiration, pas).
func get_eye_position() -> Vector3:
	return _camera_point.global_position


## Un objet qui vole de `from` a `to` (repere global) touche-t-il ce bonhomme ? Renvoie {}
## sinon, ou { "position": Vector3, "normal": Vector3, "head": bool } pour le point d'impact.
func hit_by(from: Vector3, to: Vector3) -> Dictionary:
	# Pas is_visible_in_tree : assis a son PC, la salle est cachee chez soi mais on y est bien.
	if not visible:
		return {}
	var hit := Geometry3D.segment_intersects_sphere(from, to, _head.global_position, HEAD_RADIUS)
	if not hit.is_empty():
		return {"position": hit[0], "normal": hit[1], "head": true}
	for height in BODY_HEIGHTS:
		var center := _body.global_transform * Vector3(0.0, height, 0.0)
		hit = Geometry3D.segment_intersects_sphere(from, to, center, BODY_RADIUS)
		if not hit.is_empty():
			return {"position": hit[0], "normal": hit[1], "head": false}
	return {}


func _apply_body_visibility() -> void:
	# Head reste visible : il porte le micro, et hit_by vise sa position.
	_emoji_head.visible = _body_visible
	_hats.visible = _body_visible
	_name_label.visible = _body_visible and name_shown
	_phone.visible = _body_visible and _phone_blend > 0.0
	_phone_glow.visible = _phone.visible
	# Mouvements reduits : en vue a la premiere personne, on ne voit plus du tout son corps.
	var hide_all := not _body_visible and not Engine.is_editor_hint() and Profile.reduced_bobbing
	_mesh.visible = not hide_all
	if _mic != null:
		_mic.visible = mic_shown and not hide_all


func _start_typing_tween() -> void:
	# Pas d'animation dans l'editeur (@tool) : elle tournerait pendant l'edition de la scene.
	if Engine.is_editor_hint():
		return
	_typing_tween = create_tween().set_loops()
	_typing_tween.tween_method(_set_typing_phase, 0.0, 1.0, 0.45)


func _set_typing_phase(p: float) -> void:
	_typing_phase = p
	_apply_rig()


func _set_phone_blend(p: float) -> void:
	_phone_blend = p
	_apply_rig()


func _apply_color() -> void:
	_mesh.set_instance_shader_parameter(&"tint", player_color)
	_emoji_head.set_instance_shader_parameter(&"tint", player_color)
	# Materiau "local to scene" dans avatar.tscn : chaque avatar a le sien.
	var head_material := _emoji_head.material_override as ShaderMaterial
	head_material.set_shader_parameter(&"emoji", Emojis.texture(emoji))
	head_material.set_shader_parameter(&"skin", Emojis.skin(emoji))
	_name_label.outline_modulate = player_color.darkened(0.55)


## Bibliotheque d'animations, chargee une fois pour tous les avatars.
static func _animations() -> AnimationLibrary:
	if _library == null:
		var source := (load(ANIMATIONS_SCENE) as PackedScene).instantiate()
		_library = (source.get_node(^"AnimationPlayer") as AnimationPlayer).get_animation_library(&"")
		source.free()
	return _library


## Clip selon l'etat : assis, debout immobile (l'orateur parle avec les mains), marche ou
## trotte selon l'allure. Fondu entre deux clips.
func _apply_animation() -> void:
	if not is_node_ready():
		return
	var clip := ANIM_SIT
	if _pose == &"stand":
		if _walk_amount > JOG_FROM:
			clip = ANIM_JOG
		elif _walk_amount > WALK_FROM:
			clip = ANIM_WALK
		else:
			clip = ANIM_TALK if mic_shown else ANIM_IDLE
	if _anim.assigned_animation == clip:
		return
	# S'asseoir ou se lever est une teleportation (le bonhomme change de place) : pas de fondu.
	var swap_seat := (clip == ANIM_SIT) != (_anim.assigned_animation == ANIM_SIT)
	_anim.play(clip, 0.0 if swap_seat else ANIM_BLEND)
	# Pose appliquee tout de suite : la tete et les yeux sont justes des cet appel (camera).
	_anim.advance(0.0)
	# Dans l'editeur (@tool) : premiere image du clip, sans le faire tourner.
	if Engine.is_editor_hint():
		_anim.pause()


## Apres chaque application du clip : la boule emoji suit le cou, puis les bras du micro
## ou du clavier sont reorientes. Le cou et la tete du bonhomme (lies a l'os Neck) sont
## ecrases : la boule emoji les remplace.
func _after_animation() -> void:
	_stickman.position = _stickman_base + (SIT_STICKMAN_OFFSET + (TYPING_LIFT if _typing else Vector3.ZERO) if _pose == &"sit" else Vector3.ZERO)
	_skeleton.set_bone_pose_scale(_neck_bone, Vector3.ONE * 0.01)
	_head.position = _bone_in_body(_skeleton.get_bone_global_pose(_neck_bone).origin) + _head_offset
	_camera_point.position = _body.transform * (_head.transform * _eye_local)
	var aims := TYPING_AIMS.duplicate() if _typing and _pose == &"sit" else {}
	if mic_shown:
		aims.merge(_mic_arm_aims(), true)
	for bone_name: StringName in aims:
		var bone := _skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var parent_basis := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
		var current := _skeleton.get_bone_global_pose(bone).basis.orthonormalized()
		var turn := Basis(Quaternion(current.y, (aims[bone_name] as Vector3).normalized()))
		_skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * turn * current).get_rotation_quaternion())


## Renverse (true) : le bonhomme s'effondre en pantin, lance a la vitesse `push` (globale,
## en m/s). false : il reprend son clip a la place de l'avatar. En jeu seulement.
func set_ragdoll(on: bool, push: Vector3 = Vector3.ZERO) -> void:
	if on == _ragdoll_on or Engine.is_editor_hint() or not is_node_ready() or not is_inside_tree():
		return
	_ragdoll_on = on
	if _ragdoll == null:
		_build_ragdoll()
	if not on:
		_ragdoll.physical_bones_stop_simulation()
		_ragdoll.active = false
		_apply_rig()  # la tete reprend sa place et son regard
		return
	_ragdoll.active = true
	_ragdoll.physical_bones_start_simulation()
	for bone: PhysicalBone3D in _ragdoll.get_children():
		bone.apply_central_impulse(push * bone.mass)


func is_ragdoll() -> bool:
	return _ragdoll_on


func _build_ragdoll() -> void:
	_ragdoll = PhysicalBoneSimulator3D.new()
	_ragdoll.active = false
	_skeleton.add_child(_ragdoll)
	var to_body := _stickman.transform * _skeleton.transform
	for bone_name: StringName in RAGDOLL_BONES:
		var bone := _skeleton.find_bone(bone_name)
		var end := _skeleton.find_bone(RAGDOLL_BONES[bone_name][0])
		if bone < 0 or end < 0:
			continue
		var radius: float = RAGDOLL_BONES[bone_name][1]
		var rest := _skeleton.get_bone_global_rest(bone)
		var along := rest.basis.inverse() * (_skeleton.get_bone_global_rest(end).origin - rest.origin)
		var body := PhysicalBone3D.new()
		body.name = String(bone_name)
		body.bone_name = bone_name
		body.joint_type = PhysicalBone3D.JOINT_TYPE_NONE if bone_name == &"Hips" else PhysicalBone3D.JOINT_TYPE_CONE
		body.collision_layer = RAGDOLL_LAYER
		body.collision_mask = 1 | RAGDOLL_FENCE_LAYER
		body.mass = 6.0 if radius > 0.1 else 2.0
		body.linear_damp = 0.3
		body.angular_damp = 1.5
		var capsule := CapsuleShape3D.new()
		capsule.radius = radius
		capsule.height = maxf(along.length() + radius, radius * 2.0 + 0.01)
		var shape := CollisionShape3D.new()
		shape.shape = capsule
		shape.transform = Transform3D(Basis(Quaternion(Vector3.UP, along.normalized())), along / 2.0)
		body.add_child(shape)
		if bone_name == &"UpperChest":
			# La boule emoji, au-dessus du cou.
			var head := SphereShape3D.new()
			head.radius = HEAD_RADIUS * 0.85
			var ball := CollisionShape3D.new()
			ball.shape = head
			var center := _skeleton.get_bone_global_rest(_neck_bone).origin + to_body.basis.inverse() * _head_offset
			ball.position = rest.affine_inverse() * center
			body.add_child(ball)
		_ragdoll.add_child(body)


## Pantin : la boule emoji suit le cou simule (position et rotation depuis le repos).
func _follow_ragdoll() -> void:
	if not _ragdoll_on:
		return
	var to_body := _stickman.transform * _skeleton.transform
	var neck := _skeleton.get_bone_global_pose(_neck_bone)
	var rest := _skeleton.get_bone_global_rest(_neck_bone)
	var turn := (to_body.basis * neck.basis.orthonormalized() * rest.basis.orthonormalized().inverse() * to_body.basis.inverse()).orthonormalized()
	_head.transform = Transform3D(turn, to_body * neck.origin + turn * _head_offset)


## Point de l'espace du squelette ramene dans le repere de Body (parent de Head).
func _bone_in_body(point: Vector3) -> Vector3:
	return _stickman.transform * (_skeleton.transform * point)


## Directions du bras droit pour que la main arrive sur le manche du micro (noeud Mic) :
## l'epaule, le coude et le poignet forment un triangle dont on connait les trois cotes.
## Renvoie {} si le micro ou les os du bras manquent.
func _mic_arm_aims() -> Dictionary:
	if _mic == null or not is_inside_tree():
		return {}
	var arm := _skeleton.find_bone(&"RightUpperArm")
	var fore := _skeleton.find_bone(&"RightLowerArm")
	var hand := _skeleton.find_bone(&"RightHand")
	if arm < 0 or fore < 0 or hand < 0:
		return {}
	var shoulder := _skeleton.get_bone_global_pose(arm).origin
	var upper := _skeleton.get_bone_global_rest(arm).origin.distance_to(_skeleton.get_bone_global_rest(fore).origin)
	var lower := _skeleton.get_bone_global_rest(fore).origin.distance_to(_skeleton.get_bone_global_rest(hand).origin)
	var to_grip := _skeleton.global_transform.affine_inverse() * _mic.global_position - shoulder
	if to_grip.length() < 0.0001:
		return {}
	# Le micro est toujours a portee de bras : sinon on tend le bras au maximum vers lui.
	var reach := clampf(to_grip.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	var direction := to_grip.normalized()
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var out := sqrt(maxf(upper * upper - along * along, 0.0))
	var side := MIC_ELBOW_SIDE - direction * MIC_ELBOW_SIDE.dot(direction)
	var elbow := shoulder + direction * along + side.normalized() * out
	return {&"RightUpperArm": elbow - shoulder, &"RightLowerArm": shoulder + direction * reach - elbow}


func _apply_hat() -> void:
	var found := _hat == &""
	for child: Node in _hats.get_children():
		var hat := child as Node3D
		hat.visible = hat.name == _hat
		found = found or hat.visible
	if not found:
		push_warning("Avatar.set_hat : chapeau inconnu '%s'" % _hat)
	_update_processing()


## _process ne tourne qu'en jeu, pour l'helice du chapeau.
func _update_processing() -> void:
	set_process(not Engine.is_editor_hint() and _hat == &"propeller")


## Recalcule les transformations a partir de l'etat (pose, regard, frappe, laser,
## telephone) : un seul endroit les ecrit, les animations ne se marchent pas dessus. Le
## squelette, lui, est pose par le clip (_apply_animation, _after_animation).
func _apply_rig() -> void:
	if not is_node_ready():
		return
	var lift := SIT_DROP if _pose == &"sit" else 0.0

	var bob := 0.0
	var rock := 0.0
	if _typing:
		bob = 0.025 * absf(sin(_typing_phase * TAU))
		rock = 0.05 * sin(_typing_phase * TAU)

	var yaw := wrapf(_look_yaw, -PI, PI)
	var pitch := clampf(_look_pitch, -PITCH_MAX, PITCH_MAX)
	# Penche vers la direction horizontale du regard (plus fort en regardant vers le bas).
	# Telephone sorti : la tete regarde le telephone, pas la scene.
	var head_pitch := lerpf(pitch, PHONE_PITCH, _phone_blend)
	var look_dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var lean_amount := clampf(LEAN_BASE - pitch * LEAN_PER_PITCH, -LEAN_MAX, LEAN_MAX)
	var lean := look_dir * lerpf(lean_amount, PHONE_LEAN, _phone_blend)
	var lean_basis := Basis.IDENTITY
	if lean.length() > 0.0001:
		lean_basis = Basis(Vector3.UP.cross(lean).normalized(), lean.length())
	var body_basis := lean_basis * Basis(Vector3.BACK, rock)

	_body.transform = Transform3D(body_basis, Vector3(0.0, lift + bob, 0.0))
	_head.rotation = Vector3(head_pitch, yaw, 0.0)
	_laser_pivot.rotation = Vector3(pitch, yaw, 0.0)
	# Le telephone reste droit devant le regard pendant que le bonhomme se voute dessus :
	# son pivot annule l'inclinaison du corps.
	_phone_pivot.basis = body_basis.inverse() * Basis(Vector3.UP, yaw)
	_phone.position = _phone_base + Vector3(0.0, -PHONE_STOW_DROP * (1.0 - _phone_blend), 0.0)
	_phone.visible = _body_visible and _phone_blend > 0.0
	# La lueur de l'ecran suit le telephone et eclaire la tete par en dessous.
	_phone_glow.position = _body.transform * (_phone_pivot.transform * (_phone.transform * PHONE_GLOW_OFFSET))
	_phone_glow.visible = _phone.visible
	_name_lift = lift
	_name_label.position = _name_base + Vector3(0.0, lift + _name_offset, 0.0)


## Etiquette du nom (pour NameTags, qui evite que deux noms se chevauchent a l'ecran).
func name_tag() -> Label3D:
	return _name_label


## Point du monde ou le nom se tient sans decalage (au-dessus de la tete, selon la pose).
func name_tag_anchor() -> Vector3:
	return global_transform * (_name_base + Vector3(0.0, _name_lift, 0.0))


## Remonte le nom de `meters` au-dessus de sa place normale.
func set_name_offset(meters: float) -> void:
	_name_offset = meters
	if is_node_ready():
		_name_label.position = _name_base + Vector3(0.0, _name_lift + meters, 0.0)


func get_name_offset() -> float:
	return _name_offset


## Haut-parleur a droite du nom pendant que ce joueur parle (appele par NameTags).
func set_speaking(on: bool) -> void:
	if _speaking_icon == null:
		if not on:
			return
		_speaking_icon = Sprite3D.new()
		_speaking_icon.texture = SPEAKING_ICON
		_speaking_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_speaking_icon.pixel_size = 0.0016
		_speaking_icon.modulate = Color(0.45, 1.0, 0.55)
		_speaking_icon.visibility_range_begin = _name_label.visibility_range_begin
		_name_label.add_child(_speaking_icon)
	# Le decalage d'un Sprite3D (pixels de texture) tourne avec le billboard : toujours a droite.
	_speaking_icon.offset.x = (_name_label.get_aabb().size.x / 2.0 + 0.05) / _speaking_icon.pixel_size + SPEAKING_ICON.get_width() / 2.0
	_speaking_icon.visible = on
