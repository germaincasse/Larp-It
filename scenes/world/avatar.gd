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

## Assis, le bassin descend de la hauteur debout (0.88 m) a l'assise des chaises (0.45 m).
const SIT_DROP: float = -0.38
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
## Direction de chaque os a reorienter, par pose, dans l'espace du squelette du .fbx
## (avant = +Z, gauche du bonhomme = +X). Les autres os gardent la pose de repos (en A).
## Parents avant enfants : chaque os est vise apres que son parent a bouge.
const BONE_AIMS: Dictionary = {
	&"stand": {
		&"LeftArm": Vector3(0.15, -1.0, 0.0), &"LeftForeArm": Vector3(0.08, -1.0, 0.1),
		&"RightArm": Vector3(-0.15, -1.0, 0.0), &"RightForeArm": Vector3(-0.08, -1.0, 0.1),
	},
	&"sit": {
		&"LeftUpLeg": Vector3(0.08, 0.0, 1.0), &"LeftLeg": Vector3(0.0, -1.0, 0.05),
		&"RightUpLeg": Vector3(-0.08, 0.0, 1.0), &"RightLeg": Vector3(0.0, -1.0, 0.05),
		&"LeftArm": Vector3(0.12, -1.0, 0.2), &"LeftForeArm": Vector3(-0.1, -0.25, 1.0),
		&"RightArm": Vector3(-0.12, -1.0, 0.2), &"RightForeArm": Vector3(0.1, -0.25, 1.0),
	},
}
## Marche : vitesse du cycle des jambes a pleine allure (radians par seconde), amplitude du
## balancement des cuisses et des bras, flexion du genou de la jambe qui revient vers
## l'avant, et hauteur du petit rebond a chaque pas (metres).
const WALK_RATE: float = 10.0
const WALK_SWING: float = 0.6
const WALK_KNEE: float = 0.55
const WALK_BOB: float = 0.035
## Micro : cote vers lequel part le coude du bras qui le tient, dans l'espace du squelette
## (vers le bas, la droite du bonhomme et un peu l'arriere).
const MIC_ELBOW_SIDE: Vector3 = Vector3(-0.6, -1.0, -0.2)
## Volume du bonhomme pour les objets qu'on lui lance : une boule pour la tete, et trois
## boules empilees pour le corps (hauteurs au-dessus des pieds, en metres).
const HEAD_RADIUS: float = 0.27
const BODY_RADIUS: float = 0.24
const BODY_HEIGHTS: PackedFloat32Array = [0.4, 0.85, 1.25]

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
		_apply_pose()
		_apply_rig()

## Le bonhomme tient un micro devant sa bouche (l'orateur sur scene).
@export var mic_shown: bool = false:
	set(value):
		mic_shown = value
		if is_node_ready():
			_apply_body_visibility()
			_apply_pose()
			_apply_rig()

@onready var _body: Node3D = $Model/Avatar/Body
@onready var _stickman: Node3D = $Model/Avatar/Body/Stickman
@onready var _skeleton: Skeleton3D = $Model/Avatar/Body/Stickman/Skeleton3D
@onready var _mesh: MeshInstance3D = $Model/Avatar/Body/Stickman/Skeleton3D/SM_Simple_StickMan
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
var _walk_phase: float = 0.0
var _propeller: Node3D
# Positions de reference lues dans la scene (pose debout) : les reglages faits dans
# l'editeur restent la source de verite.
var _name_base: Vector3
var _camera_base: Vector3
var _phone_base: Vector3
## Hauteur du nom : celle de la pose (assis plus bas), plus le decalage que NameTags ajoute
## pour qu'il ne chevauche pas celui d'un voisin.
var _name_lift := 0.0
var _name_offset := 0.0


func _ready() -> void:
	_name_base = _name_label.position
	add_to_group(&"avatars")
	_camera_base = _camera_point.position
	_phone_base = _phone.position
	_propeller = _hats.get_node_or_null(^"propeller/Blades") as Node3D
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
	_apply_pose()
	_apply_rig()


func _process(delta: float) -> void:
	# L'helice ne tourne qu'en jeu, et seulement quand ce chapeau est porte.
	if _propeller != null and _hat == &"propeller":
		_propeller.rotate_y(delta * 9.0)
	if _walk_amount > 0.01:
		_walk_phase = wrapf(_walk_phase + delta * WALK_RATE * lerpf(0.55, 1.0, _walk_amount), 0.0, TAU)
		_apply_rig()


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
	_apply_pose()
	_apply_rig()


func get_pose() -> StringName:
	return _pose


## Regard en radians, relatif a l'avant de l'avatar (yaw > 0 = vers la gauche, pitch > 0 = vers le haut).
func set_look(yaw: float, pitch: float) -> void:
	_look_yaw = yaw
	_look_pitch = pitch
	_apply_rig()


## Balance les jambes et les bras. `amount` : 0 = immobile, 1 = pleine allure.
func set_walking(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if is_equal_approx(amount, _walk_amount):
		return
	_walk_amount = amount
	_update_processing()
	if amount <= 0.01:
		# Arret : les jambes reviennent droites.
		_walk_phase = 0.0
		_apply_pose()
		_apply_rig()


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


## Cache le bonhomme, son nom, son micro et son telephone (vue premiere personne). Le
## laser reste gere a part.
func set_body_visible(v: bool) -> void:
	_body_visible = v
	if is_node_ready():
		_apply_body_visibility()


## Position des yeux dans la salle (la ou se place la camera en vue premiere personne).
func get_eye_position() -> Vector3:
	return _camera_point.global_position


## Un objet qui vole de `from` a `to` (repere global) touche-t-il ce bonhomme ? Renvoie {}
## sinon, ou { "position": Vector3, "normal": Vector3, "head": bool } pour le point d'impact.
func hit_by(from: Vector3, to: Vector3) -> Dictionary:
	if not is_visible_in_tree():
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
	# Le laser est enfant de Body : on cache le bonhomme et la tete, pas Body.
	_stickman.visible = _body_visible
	_head.visible = _body_visible
	_name_label.visible = _body_visible
	_phone.visible = _body_visible and _phone_blend > 0.0
	_phone_glow.visible = _phone.visible
	if _mic != null:
		_mic.visible = mic_shown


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


## Pose du squelette : bras le long du corps debout, jambes pliees assis, jambes et bras
## qui se balancent en marchant, bras droit plie vers la bouche avec le micro. Le cou et la
## tete du bonhomme (tous deux lies a l'os Neck) sont ecrases : la boule emoji les remplace.
func _apply_pose() -> void:
	if not is_node_ready():
		return
	_skeleton.reset_bone_poses()
	_skeleton.set_bone_pose_scale(_skeleton.find_bone(&"Neck"), Vector3.ONE * 0.01)
	var aims: Dictionary = (BONE_AIMS[_pose] as Dictionary).duplicate()
	if _pose == &"stand" and _walk_amount > 0.01:
		_add_walk_aims(aims)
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


## Marche : chaque cuisse part vers l'avant puis vers l'arriere, le genou plie quand la
## jambe revient, et les bras se balancent a l'oppose des jambes.
func _add_walk_aims(aims: Dictionary) -> void:
	var swing := sin(_walk_phase) * WALK_SWING * _walk_amount
	var left_knee := WALK_KNEE * maxf(cos(_walk_phase), 0.0) * _walk_amount
	var right_knee := WALK_KNEE * maxf(-cos(_walk_phase), 0.0) * _walk_amount
	aims[&"LeftUpLeg"] = Vector3(0.06, -1.0, swing)
	aims[&"LeftLeg"] = Vector3(0.0, -1.0, swing - left_knee)
	aims[&"RightUpLeg"] = Vector3(-0.06, -1.0, -swing)
	aims[&"RightLeg"] = Vector3(0.0, -1.0, -swing - right_knee)
	aims[&"LeftArm"] = Vector3(0.15, -1.0, -swing * 0.7)
	aims[&"LeftForeArm"] = Vector3(0.08, -1.0, -swing * 0.7 + 0.2)
	aims[&"RightArm"] = Vector3(-0.15, -1.0, swing * 0.7)
	aims[&"RightForeArm"] = Vector3(-0.08, -1.0, swing * 0.7 + 0.2)


## Directions du bras droit pour que la main arrive sur le manche du micro (noeud Mic) :
## l'epaule, le coude et le poignet forment un triangle dont on connait les trois cotes.
## Renvoie {} si le micro ou les os du bras manquent.
func _mic_arm_aims() -> Dictionary:
	if _mic == null or not is_inside_tree():
		return {}
	var arm := _skeleton.find_bone(&"RightArm")
	var fore := _skeleton.find_bone(&"RightForeArm")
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
	return {&"RightArm": elbow - shoulder, &"RightForeArm": shoulder + direction * reach - elbow}


func _apply_hat() -> void:
	var found := _hat == &""
	for child: Node in _hats.get_children():
		var hat := child as Node3D
		hat.visible = hat.name == _hat
		found = found or hat.visible
	if not found:
		push_warning("Avatar.set_hat : chapeau inconnu '%s'" % _hat)
	_update_processing()


## _process ne tourne qu'en jeu, pour l'helice du chapeau et pour la marche.
func _update_processing() -> void:
	set_process(not Engine.is_editor_hint() and (_hat == &"propeller" or _walk_amount > 0.01))


## Recalcule toute la pose a partir de l'etat (pose, regard, frappe, marche, laser,
## telephone, micro) : un seul endroit ecrit les transformations, les animations ne se
## marchent pas dessus.
func _apply_rig() -> void:
	if not is_node_ready():
		return
	var lift := SIT_DROP if _pose == &"sit" else 0.0

	var bob := 0.0
	var rock := 0.0
	if _typing:
		bob = 0.025 * absf(sin(_typing_phase * TAU))
		rock = 0.05 * sin(_typing_phase * TAU)
	if _walk_amount > 0.01:
		bob += WALK_BOB * absf(sin(_walk_phase)) * _walk_amount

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
	_camera_point.position = _camera_base + Vector3(0.0, lift, 0.0)
	# La marche et le micro dependent de ce qui vient d'etre pose (phase du pas, tete) :
	# le squelette se recale apres.
	if _walk_amount > 0.01 or mic_shown:
		_apply_pose()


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
