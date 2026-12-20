@tool
class_name Avatar
extends Node3D
## Avatar d'un joueur : bonhomme baton (assets/models/stickman.fbx) a tete d'emoji.
##
## Origine = entre les pieds, au sol ; avant = -Z. Les chapeaux viennent de
## assets/models/avatar.glb (instance "Model"), dont le corps et la tete du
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

## Assis, les accessoires (telephone, volume de collision) descendent de la hauteur
## debout a celle d'une personne assise.
const SIT_DROP: float = -0.38
## Assis : le clip pose le bassin a 0.58 m du sol mais 0.29 m derriere l'origine. Le
## bonhomme (deja descendu de SIT_DROP avec Body) est recale sur l'assise.
const SIT_STICKMAN_OFFSET: Vector3 = Vector3(0.0, 0.38, -0.29)
## Bibliotheque d'animations (noms des clips apres import : suffixe _Loop retire).
const ANIMATIONS_SCENE: String = "res://assets/models/animations/ual1_standard.glb"
const ANIM_IDLE: StringName = &"Idle"
const ANIM_TALK: StringName = &"Idle_Talking"
const ANIM_WALK: StringName = &"Walk"
const ANIM_JOG: StringName = &"Jog_Fwd"
const ANIM_SIT: StringName = &"Sitting_Idle"
const ANIM_BLEND: float = 0.25
## Allure (0..1) a partir de laquelle il marche, puis trottine (Walker va a 5 m/s).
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
## Telephone tourne (set_phone_sideways) : lumiere de l'ecran en plus (1.5 : 2,5 fois plus forte).
const PHONE_SIDEWAYS_GLOW: float = 1.5
## Main levee (set_hand_raised) : duree de la montee, amplitude et vitesse du balancement.
const HAND_RAISE_TIME: float = 0.35
const HAND_WAVE: float = 0.25
const HAND_WAVE_SPEED: float = 7.0
## Le telephone sort de sous la poitrine : decalage vertical quand il est range.
const PHONE_STOW_DROP: float = 0.2
## Position de la lueur d'ecran (PhoneGlow) dans le repere du telephone : devant l'ecran (+Z).
const PHONE_GLOW_OFFSET: Vector3 = Vector3(0.0, 0.0, 0.08)
## Assis en train de taper : direction des bras vers le clavier, dans l'espace du squelette
## (avant = +Z, gauche du bonhomme = +X), par-dessus le clip assis. Parents avant enfants :
## chaque os est vise apres que son parent a bouge (voir _typing_aims). Le bonhomme reste pose
## sur l'assise (il n'est plus souleve pour atteindre le clavier, retour client). Retour client
## suivant : les bras traversaient le laptop et tapaient trop bas. Les coudes avancent donc assez
## pour que les avant-bras passent au-dessus du repose-poignets, et descendent vers les touches.
const TYPING_UPPER_FORWARD: float = 0.6
const TYPING_FOREARM_RISE: float = -0.12
## Les mains tapent a tour de role (variation de la montee des avant-bras) ; le corps, lui,
## ne bouge plus (retour client : pas de balancement gauche-droite devant l'ordi).
const TYPING_TAP: float = 0.12
## Micro : cote vers lequel part le coude du bras qui le tient, dans l'espace du squelette
## (vers le bas, la droite du bonhomme et un peu l'arriere).
const MIC_ELBOW_SIDE: Vector3 = Vector3(-0.6, -1.0, -0.2)
## Point du manche ou la main se referme, dans le repere du micro (origine au milieu du
## manche, +Y vers la boule) : un peu sous le milieu, la bague rouge du bas depasse du poing.
const MIC_GRIP: Vector3 = Vector3(0.0, -0.005, 0.0)
## Centre de la main (une moufle sans doigts de 10 x 16 x 12 cm) dans le repere de l'os
## RightHand, mesure sur le maillage du bonhomme. Le manche passe par ce point, en travers de
## la main : elle se lit comme un poing ferme autour, et non plus comme une palette posee a
## cote du micro, tenu au poignet (retour client).
const HAND_GRIP: Vector3 = Vector3(0.0, 0.075, 0.0)
## Part de l'inclinaison verticale de la tete que suit le micro (il suit tout le lacet). En
## entier, le regard vers le bas rabattait le micro sous le menton, dans la poitrine ; ainsi
## il reste devant le bas du visage, et en vue premiere personne il remonte dans le champ
## quand on baisse les yeux.
const MIC_PITCH_FOLLOW: float = 0.4
## Volume du bonhomme pour les objets qu'on lui lance : une boule pour la tete, et trois
## boules empilees pour le corps (hauteurs au-dessus des pieds, en metres).
const HEAD_RADIUS: float = 0.27
## Le cou et la tete du bonhomme (os Neck) sont ecrases en un point remonte de NECK_LIFT
## metres dans la boule emoji : le haut du buste file en cou jusque dans la boule au lieu
## de finir en couvercle plat sous le menton.
const NECK_LIFT: float = 0.1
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
## Os sur lequel le telephone (qui flotte devant le torse) reste pose pendant que le
## pantin tombe.
const RAGDOLL_CARRY_BONE: StringName = &"UpperChest"
## Os des pieds dont la semelle ne doit pas passer sous le sol (voir _floor_lift).
const FOOT_BONES: Array[StringName] = [&"LeftFoot", &"RightFoot"]
## Nombre de directions pour reduire chaque chaussure a ses points extremes.
const SOLE_DIRECTIONS: int = 64
## Le pantin ne touche que le decor fixe (calque 1) : ni les corps qui marchent, ni les
## meubles mobiles, ni lui-meme.
const RAGDOLL_LAYER: int = 8
## Garde-fous que seul le pantin touche (bord de l'avancee de scene : on ne tombe pas dans les sieges).
const RAGDOLL_FENCE_LAYER: int = 16
## Yeux (CameraPoint, la camera a la premiere personne) : ils ne gardent que cette part du
## balancement de la tete animee (pas, respiration). Retour client : suivi en entier, le
## balancement de la marche etait trop fort ; l'option qui le coupait est retiree.
const EYE_BOB_KEPT: float = 0.2
## Vitesse (1/s) a laquelle la position moyenne des yeux rejoint la tete animee : assez lente
## pour lisser le pas, assez vive pour suivre le passage de l'arret a la course.
const EYE_STEADY_RATE: float = 3.0
## Pastille de voix (SpeakingIcon, update_speaking) : vitesse d'apparition (1/s), part de
## grossissement au niveau de voix maximal, ecart avec le nom quand elle est a cote (m).
const SPEAKING_FADE: float = 8.0
const SPEAKING_PULSE: float = 0.3
const SPEAKING_GAP: float = 0.05
## Teinte de la pastille (le disque sombre le reste, le haut-parleur blanc la prend), au
## repos puis a pleine voix : le vert de l'indicateur de la liste des joueurs.
const SPEAKING_QUIET := Color(0.45, 1.0, 0.55)
const SPEAKING_LOUD := Color(0.85, 1.0, 0.88)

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

## (debat du mode complice) Reponse que le joueur defend, au-dessus de son nom ("" : rien).
@export var answer: String = "":
	set(value):
		answer = value
		if is_node_ready():
			_apply_answer()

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
# Sommets des chaussures qui peuvent toucher le sol (_load_soles), partages par tous les
# avatars : _sole_stride entrees par sommet (os du squelette, sommet dans le repere de l'os,
# poids), os -1 pour une entree vide.
static var _soles_loaded: bool = false
static var _sole_stride: int = 4
static var _sole_bones: PackedInt32Array
static var _sole_local: PackedVector3Array
static var _sole_weights: PackedFloat32Array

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
@onready var _phone_pivot: Node3D = $Model/Avatar/Body/PhonePivot
@onready var _phone: Node3D = $Model/Avatar/Body/PhonePivot/Phone
@onready var _name_label: Label3D = $NameLabel
@onready var _answer_label: Label3D = $NameLabel/Answer
@onready var _camera_point: Marker3D = $CameraPoint
@onready var _phone_glow: OmniLight3D = $PhoneGlow
@onready var _speaking_icon: Sprite3D = $SpeakingIcon

var _pose: StringName = &"stand"
var _hat: StringName = &""
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _phone_on: bool = false
# 0 = telephone range, 1 = sorti : anime la sortie et le mouvement de tete.
var _phone_blend: float = 0.0
var _phone_tween: Tween
# 0 = telephone droit, 1 = tourne a l'horizontale (set_phone_sideways).
var _phone_side: float = 0.0
var _side_tween: Tween
var _phone_basis: Basis
var _phone_glow_energy: float
# 0 = main baissee, 1 = levee (set_hand_raised).
var _hand_blend: float = 0.0
var _hand_tween: Tween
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
# Position de l'os Neck dans son parent : au repos, et remontee de NECK_LIFT (pose ecrasee).
var _neck_rest_position: Vector3
var _neck_lifted_position: Vector3
var _ragdoll: PhysicalBoneSimulator3D
var _ragdoll_on: bool = false
# Pendant la chute : micro dans le repere de la main droite, pivot du telephone dans celui
# du torse (RAGDOLL_CARRY_BONE), figes au moment ou il tombe.
var _mic_in_hand: Transform3D
var _phone_on_chest: Transform3D
# Places des accessoires dans la scene, rendues quand il se releve.
var _mic_base: Transform3D
var _phone_pivot_base: Vector3
# Remontee du bonhomme pour que la semelle la plus basse ne passe pas sous le sol.
var _foot_lift: float = 0.0
# Positions de reference lues dans la scene (pose debout) : les reglages faits dans
# l'editeur restent la source de verite.
var _name_base: Vector3
# Yeux (CameraPoint) dans le repere de la tete : ils suivent la tete animee et son regard.
var _eye_local: Vector3
# Position lissee de la tete dans le repere de Body (voir EYE_BOB_KEPT), et l'instant (us) de
# sa derniere mise a jour. Remise a la tete exacte quand l'avatar change de place.
var _steady_head: Vector3
var _steady_usec: int = -1
var _phone_base: Vector3
## Hauteur du nom : celle de la pose (assis plus bas), plus le decalage que NameTags ajoute
## pour qu'il ne chevauche pas celui d'un voisin.
var _name_lift := 0.0
var _name_offset := 0.0
## Joueur represente (0 : personne), pour l'indicateur de voix (NameTags).
var player_id := 0
# Pastille de voix : apparition (0..1), niveau de voix lisse (0..1), et place (0 = centree
# au-dessus de la tete, 1 = a droite du nom). Taille de reference lue dans la scene.
var _speak_shown := 0.0
var _speak_level := 0.0
var _speak_beside := 0.0
var _speaking_pixel := 0.0


func _ready() -> void:
	_name_base = _name_label.position
	_speaking_pixel = _speaking_icon.pixel_size
	add_to_group(&"avatars")
	_eye_local = (_body.transform * _head.transform).affine_inverse() * _camera_point.position
	_phone_base = _phone.position
	_phone_basis = _phone.basis
	_phone_glow_energy = _phone_glow.light_energy
	_phone_pivot_base = _phone_pivot.position
	if _mic != null:
		_mic_base = _mic.transform
	_propeller = _hats.get_node_or_null(^"propeller/Blades") as Node3D
	_stickman_base = _stickman.position
	_neck_bone = _skeleton.find_bone(&"Neck")
	_head_offset = _head.position - _bone_in_body(_skeleton.get_bone_global_rest(_neck_bone).origin)
	_neck_rest_position = _skeleton.get_bone_rest(_neck_bone).origin
	var neck_length := (_bone_in_body(_skeleton.get_bone_global_rest(_neck_bone).origin)
			- _bone_in_body(_skeleton.get_bone_global_rest(_skeleton.get_bone_parent(_neck_bone)).origin)).length()
	_neck_lifted_position = _neck_rest_position * (1.0 + NECK_LIFT / neck_length)
	# L'import du .fbx (sans animations) laisse une bibliotheque vide a sa place.
	if _anim.has_animation_library(&""):
		_anim.remove_animation_library(&"")
	_anim.add_animation_library(&"", _animations())
	_anim.mixer_applied.connect(_after_animation)
	_skeleton.skeleton_updated.connect(_follow_ragdoll)
	# Les appels d'API faits avant _ready (scene pas encore dans l'arbre) ont seulement
	# memorise leur etat : on l'applique maintenant.
	_phone_blend = 1.0 if _phone_on else 0.0
	_name_label.text = display_name
	_apply_answer()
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


## Joue un clip de la bibliotheque (ex. &"Dance") jusqu'au prochain changement de pose ou d'allure.
func play_clip(clip: StringName) -> void:
	_anim.play(clip, ANIM_BLEND)


## Fige l'animation en cours (SpeakerDeath, ecran bleu).
func set_frozen(frozen: bool) -> void:
	_anim.speed_scale = 0.0 if frozen else 1.0


## Ne dessine rien du bonhomme au-dessus de `height` metres (repere global). Le chapeau reste.
func cut_above(height: float) -> void:
	_mesh.set_instance_shader_parameter(&"cut_above", height)
	_emoji_head.set_instance_shader_parameter(&"cut_above", height)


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


## Telephone tourne a l'horizontale, ecran plus lumineux : le larpeur cherche son sujet sur son PC
## (Phone). C'est fait pour se voir de loin.
func set_phone_sideways(on: bool) -> void:
	var target := 1.0 if on else 0.0
	if _side_tween != null:
		_side_tween.kill()
		_side_tween = null
	if not is_node_ready() or not is_inside_tree() or Engine.is_editor_hint():
		_phone_side = target
		_apply_rig()
		return
	if _phone_side == target:
		return
	_side_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_side_tween.tween_method(func(p: float) -> void:
		_phone_side = p
		_apply_rig(), _phone_side, target, PHONE_TIME)


## Main gauche levee (une question pour l'orateur) : le bras monte et la main s'agite un peu.
func set_hand_raised(raised: bool) -> void:
	if _hand_tween != null:
		_hand_tween.kill()
	var target := 1.0 if raised else 0.0
	if not is_node_ready() or not is_inside_tree() or Engine.is_editor_hint():
		_hand_blend = target
		return
	# Levee vive avec un leger depassement, descente plus douce.
	_hand_tween = create_tween().set_trans(Tween.TRANS_BACK if raised else Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hand_tween.tween_property(self, ^"_hand_blend", target, HAND_RAISE_TIME if raised else HAND_RAISE_TIME * 1.5)


## Bras gauche vers le haut, un peu vers l'avant ; l'avant-bras se balance (pour se faire voir).
func _hand_aims() -> Dictionary:
	var wave := HAND_WAVE * sin(Time.get_ticks_msec() * 0.001 * HAND_WAVE_SPEED)
	return {
		&"LeftUpperArm": Vector3(0.25, 1.0, 0.15),
		&"LeftLowerArm": Vector3(0.05 + wave, 1.0, 0.1),
		&"LeftHand": Vector3(0.05 + wave * 1.4, 1.0, 0.05),
	}


## Vue premiere personne (false) : cache la boule emoji, le chapeau, le nom et le
## telephone (l'interface 2D le montre), mais garde le bonhomme et le micro, que le joueur
## voit en baissant les yeux. La camera est dans la tete.
func set_body_visible(v: bool) -> void:
	_body_visible = v
	if is_node_ready():
		_apply_body_visibility()


## Position des yeux dans la salle (la ou se place la camera en vue premiere personne) :
## suit la tete du bonhomme anime (assis, debout, regard), avec un balancement attenue
## (EYE_BOB_KEPT).
func get_eye_position() -> Vector3:
	return _camera_point.global_position


## Vrai si `point` (repere global) est dans la boule emoji, ou a moins de `margin` metres de
## sa surface : la scene ne cache la tete de son propre avatar qu'une fois la camera dedans.
func head_contains(point: Vector3, margin: float = 0.0) -> bool:
	var box := _emoji_head.get_aabb()
	var center := _emoji_head.global_transform * box.get_center()
	var radius := (_emoji_head.global_basis * Vector3(box.size.x / 2.0, 0.0, 0.0)).length()
	return point.distance_to(center) < radius + margin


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
	if _mic != null:
		_mic.visible = mic_shown
	# Sa propre pastille disparait d'un coup quand la camera entre dans sa tete.
	if not _body_visible:
		_speak_shown = 0.0
		_speaking_icon.visible = false


## Bras vers le clavier, mains qui tapent a tour de role.
func _typing_aims() -> Dictionary:
	# Les doigts partent des touches et y reviennent : jamais plus bas que la pose de repos.
	var tap := TYPING_TAP * maxf(sin(_typing_phase * TAU), 0.0)
	var other := TYPING_TAP * maxf(-sin(_typing_phase * TAU), 0.0)
	return {
		&"LeftUpperArm": Vector3(0.12, -1.0, TYPING_UPPER_FORWARD),
		&"LeftLowerArm": Vector3(-0.1, TYPING_FOREARM_RISE + tap, 1.0),
		&"RightUpperArm": Vector3(-0.12, -1.0, TYPING_UPPER_FORWARD),
		&"RightLowerArm": Vector3(0.1, TYPING_FOREARM_RISE + other, 1.0),
	}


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
	head_material.set_shader_parameter(&"emoji", Emojis.face_texture(emoji))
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
	if swap_seat:
		_steady_usec = -1  # les yeux sautent avec lui, sans glisser depuis l'ancienne pose
	_anim.play(clip, 0.0 if swap_seat else ANIM_BLEND)
	# Pose appliquee tout de suite : la tete et les yeux sont justes des cet appel (camera).
	_anim.advance(0.0)
	# Dans l'editeur (@tool) : premiere image du clip, sans le faire tourner.
	if Engine.is_editor_hint():
		_anim.pause()


## Apres chaque application du clip : la boule emoji suit le cou, puis les bras du micro
## ou du clavier sont reorientes. Le cou et la tete du bonhomme (lies a l'os Neck) sont
## ecrases en un point dans la boule emoji (NECK_LIFT) : la boule les remplace.
func _after_animation() -> void:
	# Pantin : la hauteur est figee, les os simules sont places dans le repere du squelette.
	if not _ragdoll_on:
		_foot_lift = _floor_lift() if _pose == &"stand" else 0.0
	_stickman.position = _stickman_base + Vector3(0.0, _foot_lift, 0.0) + (SIT_STICKMAN_OFFSET if _pose == &"sit" else Vector3.ZERO)
	_skeleton.set_bone_pose_scale(_neck_bone, Vector3.ONE * 0.01)
	_skeleton.set_bone_pose_position(_neck_bone, _neck_lifted_position)
	_head.position = _bone_in_body(_neck_pose().origin) + _head_offset
	_update_eyes()
	var aims := _typing_aims() if _typing and _pose == &"sit" else {}
	# Pantin : le micro suit la main (_follow_ragdoll), pas l'inverse.
	if mic_shown and not _ragdoll_on:
		aims.merge(_mic_arm_aims(), true)
	var hand := _hand_aims() if _hand_blend > 0.0 and not _ragdoll_on else {}
	aims.merge(hand, true)
	# Une direction (Vector3) oriente l'axe de l'os au plus court ; une orientation complete
	# (Basis, espace du squelette) le tourne aussi sur lui-meme (main qui tient le micro).
	for bone_name: StringName in aims:
		var bone := _skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var parent_basis := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
		var target: Basis
		if aims[bone_name] is Basis:
			target = aims[bone_name]
		else:
			var current := _skeleton.get_bone_global_pose(bone).basis.orthonormalized()
			var aim := (aims[bone_name] as Vector3).normalized()
			if hand.has(bone_name):
				aim = current.y.slerp(aim, _hand_blend).normalized()  # le bras part du clip et monte
			target = Basis(Quaternion(current.y, aim)) * current
		_skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * target).get_rotation_quaternion())


## Place les yeux (CameraPoint) : la position de la tete est lissee dans le repere de Body,
## puis on y rajoute EYE_BOB_KEPT de son ecart a la tete animee. Seule la position est lissee :
## le regard (rotation de la tete) et l'inclinaison du corps restent immediats, sinon la
## camera flotterait derriere la souris.
func _update_eyes() -> void:
	var now := Time.get_ticks_usec()
	if _steady_usec < 0 or Engine.is_editor_hint():
		_steady_head = _head.position
	else:
		# Plusieurs applications du clip dans la meme image : le temps ecoule compte une fois.
		var elapsed := (now - _steady_usec) / 1_000_000.0
		_steady_head = _steady_head.lerp(_head.position, 1.0 - exp(-EYE_STEADY_RATE * elapsed))
	_steady_usec = now
	var head := _steady_head + (_head.position - _steady_head) * EYE_BOB_KEPT
	_camera_point.position = _body.transform * (head + _head.basis * _eye_local)


## Renverse (true) : le bonhomme s'effondre en pantin, lance a la vitesse `push` (globale,
## en m/s). false : il reprend son clip a la place de l'avatar. En jeu seulement.
func set_ragdoll(on: bool, push: Vector3 = Vector3.ZERO) -> void:
	if on == _ragdoll_on or Engine.is_editor_hint() or not is_node_ready() or not is_inside_tree():
		return
	if _ragdoll == null:
		_build_ragdoll()
	if not on:
		_ragdoll_on = false
		_ragdoll.physical_bones_stop_simulation()
		_ragdoll.active = false
		# Le micro, le telephone et la tete reprennent leur place et leur regard.
		if _mic != null:
			_mic.transform = _mic_base
		_apply_rig()
		return
	# Les accessoires suivent le corps qui tombe : on note ou ils sont par rapport a la main
	# et au torse au moment de la chute (pose animee, bras du micro compris). Sans cela le
	# telephone restait en l'air a hauteur d'epaule et le micro suivait la boule emoji, loin
	# de la main (retour client).
	var hand_world := _bone_world(_skeleton.find_bone(&"RightHand"))
	var chest_world := _bone_world(_skeleton.find_bone(RAGDOLL_CARRY_BONE))
	if _mic != null:
		_mic_in_hand = hand_world.affine_inverse() * _mic.global_transform
	_phone_on_chest = chest_world.affine_inverse() * _phone_pivot.global_transform
	_ragdoll_on = true
	_ragdoll.active = true
	_ragdoll.physical_bones_start_simulation()
	for bone: PhysicalBone3D in _ragdoll.get_children():
		bone.apply_central_impulse(push * bone.mass)


## Debout, et les os simules liberes (refaits a la prochaine chute) : le moteur physique refuse
## qu'on les etire, et SpeakerDeath deforme l'avatar.
func drop_ragdoll() -> void:
	set_ragdoll(false)
	if _ragdoll != null:
		_ragdoll.queue_free()
		_ragdoll = null


func is_ragdoll() -> bool:
	return _ragdoll_on


## Pantin : les yeux dans la tete qui tombe (position et orientation de la boule emoji). La
## camera du joueur renverse la suit, il voit sa chute a la premiere personne.
func ragdoll_view() -> Transform3D:
	return Transform3D(_head.global_basis.orthonormalized(), _head.global_transform * _eye_local)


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
	var neck := _neck_pose()
	var rest := _skeleton.get_bone_global_rest(_neck_bone)
	var turn := (to_body.basis * neck.basis.orthonormalized() * rest.basis.orthonormalized().inverse() * to_body.basis.inverse()).orthonormalized()
	_head.transform = Transform3D(turn, to_body * neck.origin + turn * _head_offset)
	# Le micro reste dans la main droite, le telephone reste sur le torse.
	var chest_world := _bone_world(_skeleton.find_bone(RAGDOLL_CARRY_BONE))
	_phone_pivot.global_transform = chest_world * _phone_on_chest
	_phone_glow.global_position = _phone.global_transform * PHONE_GLOW_OFFSET
	if _mic != null:
		_mic.global_transform = _bone_world(_skeleton.find_bone(&"RightHand")) * _mic_in_hand


## Os Neck (espace du squelette) a sa place de repos dans son parent, sans NECK_LIFT :
## c'est sur lui que la boule emoji se cale.
func _neck_pose() -> Transform3D:
	var neck := _skeleton.get_bone_global_pose(_neck_bone)
	neck.origin = _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_neck_bone)) * _neck_rest_position
	return neck


## Point de l'espace du squelette ramene dans le repere de Body (parent de Head).
func _bone_in_body(point: Vector3) -> Vector3:
	return _stickman.transform * (_skeleton.transform * point)


## Pose courante d'un os dans le repere global (celle du pantin pendant la simulation).
func _bone_world(bone: int) -> Transform3D:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone)


## De combien remonter le bonhomme (debout) pour que la semelle la plus basse touche le sol
## sans s'y enfoncer. Les clips de la Universal Animation Library, recibles, posent le
## bassin et les chevilles comme sur le mannequin source, mais les longues chaussures du
## bonhomme, tournees comme ses pieds, plongent sous la cheville : semelle 13 cm sous le sol
## immobile, jusqu'a 15 cm en marchant et 21 cm en trottinant (mesure sur le maillage). En
## l'air (trot), on ne le redescend pas.
func _floor_lift() -> float:
	_load_soles()
	if _sole_bones.is_empty():
		return 0.0
	# Os du pied (et voisins) dans le repere de l'avatar (sol a y = 0), sans la remontee en
	# cours mais avec l'inclinaison du corps vers le regard (un pied devant monte ou descend).
	var to_body := _body.transform * Transform3D(_stickman.basis, _stickman_base) * _skeleton.transform
	var poses := {}
	for bone in _sole_bones:
		if bone >= 0 and not poses.has(bone):
			poses[bone] = to_body * _skeleton.get_bone_global_pose(bone)
	var lowest := INF
	var height := 0.0
	for i in _sole_bones.size():
		var bone := _sole_bones[i]
		if bone >= 0:
			height += _sole_weights[i] * ((poses[bone] as Transform3D) * _sole_local[i]).y
		if i % _sole_stride == _sole_stride - 1:
			lowest = minf(lowest, height)
			height = 0.0
	return maxf(-lowest, 0.0) if lowest != INF else 0.0


## Lit une fois dans le maillage du bonhomme les sommets des chaussures qui peuvent toucher
## le sol : pour chaque os de pied, ses sommets extremes dans SOLE_DIRECTIONS directions (le
## point le plus bas, quelle que soit la pose, en fait partie), gardes avec leur peau
## complete (os, poids) pour que leur hauteur soit exactement celle du rendu.
func _load_soles() -> void:
	if _soles_loaded:
		return
	_soles_loaded = true
	var mesh := _mesh.mesh
	var skin := _mesh.skin
	if mesh == null or skin == null or mesh.get_surface_count() == 0:
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if vertices.is_empty() or bones.is_empty() or weights.size() != bones.size():
		return
	@warning_ignore("integer_division")
	var stride := bones.size() / vertices.size()
	# Liaison de la peau -> os du squelette (les noms sont ceux du profil humanoide).
	var bind_bone := PackedInt32Array()
	for bind in skin.get_bind_count():
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = _skeleton.find_bone(skin.get_bind_name(bind))
		bind_bone.append(bone)
	# Sommets de chaque chaussure (os dominant = un os de pied), dans le repere de cet os.
	var per_foot := {}
	for v in vertices.size():
		var best := 0
		for k in range(1, stride):
			if weights[v * stride + k] > weights[v * stride + best]:
				best = k
		var bind := bones[v * stride + best]
		var bone := bind_bone[bind] if bind < bind_bone.size() else -1
		if bone < 0 or not _skeleton.get_bone_name(bone) in FOOT_BONES:
			continue
		var group: Array = per_foot.get(bind, [])
		group.append(v)
		per_foot[bind] = group
	var kept := {}
	for bind: int in per_foot:
		var group: Array = per_foot[bind]
		var bind_pose := skin.get_bind_pose(bind)
		for i in SOLE_DIRECTIONS:
			# Directions reparties sur la sphere (spirale de Fibonacci).
			var y := 1.0 - 2.0 * (i + 0.5) / SOLE_DIRECTIONS
			var ring := sqrt(1.0 - y * y)
			var angle := i * PI * (3.0 - sqrt(5.0))
			var direction := Vector3(cos(angle) * ring, y, sin(angle) * ring)
			var best_vertex: int = group[0]
			for v: int in group:
				if (bind_pose * vertices[v]).dot(direction) > (bind_pose * vertices[best_vertex]).dot(direction):
					best_vertex = v
			kept[best_vertex] = true
	_sole_stride = stride
	for v: int in kept:
		for k in stride:
			var bind := bones[v * stride + k]
			var weight := weights[v * stride + k]
			var usable := weight > 0.0 and bind < bind_bone.size() and bind_bone[bind] >= 0
			_sole_bones.append(bind_bone[bind] if usable else -1)
			_sole_local.append(skin.get_bind_pose(bind) * vertices[v] if usable else Vector3.ZERO)
			_sole_weights.append(weight if usable else 0.0)


## Bras droit et main pour que le poing se ferme sur le manche du micro (noeud Mic) : la
## main est d'abord orientee en travers du manche, son centre (HAND_GRIP) sur MIC_GRIP, ce
## qui donne la place du poignet ; l'epaule, le coude et le poignet forment ensuite un
## triangle dont on connait les trois cotes. Renvoie {} si le micro ou les os du bras manquent.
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
	var to_skeleton := _skeleton.global_transform.affine_inverse()
	var grip := to_skeleton * (_mic.global_transform * MIC_GRIP)
	var handle := (to_skeleton.basis * _mic.global_basis.y).normalized()
	# La main prolonge le bras vers le manche, perpendiculaire a lui ; sa largeur (X) suit le
	# manche, qui la traverse de part en part.
	var reach_dir := grip - shoulder
	var hand_y := reach_dir - handle * reach_dir.dot(handle)
	if hand_y.length() < 0.0001:
		return {}
	hand_y = hand_y.normalized()
	var hand_basis := Basis(handle, hand_y, handle.cross(hand_y))
	var to_grip := grip - hand_basis * HAND_GRIP - shoulder
	if to_grip.length() < 0.0001:
		return {}
	# Le micro est toujours a portee de bras : sinon on tend le bras au maximum vers lui.
	var reach := clampf(to_grip.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	var direction := to_grip.normalized()
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var out := sqrt(maxf(upper * upper - along * along, 0.0))
	var side := MIC_ELBOW_SIDE - direction * MIC_ELBOW_SIDE.dot(direction)
	var elbow := shoulder + direction * along + side.normalized() * out
	return {&"RightUpperArm": elbow - shoulder, &"RightLowerArm": shoulder + direction * reach - elbow,
		&"RightHand": hand_basis}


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


## Recalcule les transformations a partir de l'etat (pose, regard, frappe,
## telephone) : un seul endroit les ecrit, les animations ne se marchent pas dessus. Le
## squelette, lui, est pose par le clip (_apply_animation, _after_animation).
func _apply_rig() -> void:
	if not is_node_ready():
		return
	var lift := SIT_DROP if _pose == &"sit" else 0.0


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
	var body_basis := lean_basis

	_body.transform = Transform3D(body_basis, Vector3(0.0, lift, 0.0))
	_phone.position = _phone_base + Vector3(0.0, -PHONE_STOW_DROP * (1.0 - _phone_blend), 0.0)
	# Tourne autour de la normale de son ecran (+Z, voir PHONE_GLOW_OFFSET).
	_phone.basis = _phone_basis * Basis(Vector3.BACK, PI / 2.0 * _phone_side)
	_phone_glow.light_energy = _phone_glow_energy * (1.0 + PHONE_SIDEWAYS_GLOW * _phone_side)
	_phone.visible = _body_visible and _phone_blend > 0.0
	_phone_glow.visible = _phone.visible
	# Pantin : la tete et le telephone suivent le corps simule (_follow_ragdoll).
	# Transformations completes (pas seulement la rotation) : la chute les a deplaces.
	if not _ragdoll_on:
		_head.rotation = Vector3(head_pitch, yaw, 0.0)
		# Pas dans l'editeur (@tool) : le micro y reste deplacable a la main.
		if _mic != null and not Engine.is_editor_hint():
			_mic.transform = Transform3D(Basis(Vector3.RIGHT, -head_pitch * (1.0 - MIC_PITCH_FOLLOW))) * _mic_base
		# Le telephone reste droit devant le regard pendant que le bonhomme se voute dessus :
		# son pivot annule l'inclinaison du corps.
		_phone_pivot.transform = Transform3D(body_basis.inverse() * Basis(Vector3.UP, yaw), _phone_pivot_base)
		# La lueur de l'ecran suit le telephone et eclaire la tete par en dessous.
		_phone_glow.position = _body.transform * (_phone_pivot.transform * (_phone.transform * PHONE_GLOW_OFFSET))
	_name_lift = lift
	_name_label.position = _name_base + Vector3(0.0, lift + _name_offset, 0.0)


func _apply_answer() -> void:
	_answer_label.text = answer
	_answer_label.visible = not answer.is_empty()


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


## Pastille haut-parleur pendant que ce joueur parle (NameTags, a chaque image). `level` :
## volume de sa voix (0..1), la pastille grossit et s'eclaircit avec lui. `beside_name` : le
## nom est affiche, la pastille se met a sa droite ; sinon (nom cache par le VPN, trop pres,
## lobby) elle reste seule au-dessus de la tete. Jamais sur son propre avatar en vue premiere
## personne (corps cache, set_body_visible).
func update_speaking(on: bool, level: float, beside_name: bool, delta: float) -> void:
	on = on and _body_visible
	_speak_shown = move_toward(_speak_shown, 1.0 if on else 0.0, SPEAKING_FADE * delta)
	_speaking_icon.visible = _speak_shown > 0.0
	if not _speaking_icon.visible:
		_speak_level = 0.0
		_speak_beside = 1.0 if beside_name else 0.0
		return
	# Comme un vumetre : monte vite, retombe plus doucement.
	var rate := 30.0 if level > _speak_level else 8.0
	_speak_level = lerpf(_speak_level, clampf(level, 0.0, 1.0), 1.0 - exp(-rate * delta))
	_speak_beside = lerpf(_speak_beside, 1.0 if beside_name else 0.0, 1.0 - exp(-12.0 * delta))
	# Apparition : elle grossit depuis la moitie de sa taille en meme temps qu'elle se montre.
	var size := (0.5 + 0.5 * _speak_shown) * (1.0 + SPEAKING_PULSE * _speak_level)
	_speaking_icon.pixel_size = _speaking_pixel * size
	_speaking_icon.modulate = Color(SPEAKING_QUIET.lerp(SPEAKING_LOUD, _speak_level), _speak_shown)
	# Suit le nom (hauteur de la pose, decalage anti-chevauchement de NameTags). Le decalage
	# d'un Sprite3D (en pixels de sa texture) tourne avec le billboard : toujours a droite.
	_speaking_icon.position = _name_label.position
	var radius := _speaking_icon.texture.get_width() * _speaking_icon.pixel_size / 2.0
	var beside := (_name_label.get_aabb().size.x / 2.0 + SPEAKING_GAP + radius) * _speak_beside
	_speaking_icon.offset.x = beside / _speaking_icon.pixel_size
