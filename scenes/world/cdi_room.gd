class_name CdiRoom
extends Node3D
## Open space (salle des PC) : rend mobiles ses meubles legers et ses petits objets.
##
## - Poubelle et plante : meubles qu'on pousse en marchant dedans (MovableProp).
## - Tout modele nomme "Grab_..." (classeurs, cartons, micro-ondes, tasses, raquettes,
##   l'enceinte...) devient un petit objet qu'on prend (E) et qu'on lance (clic), voir
##   cdi_phase.gd. Dans les .glb, ce sont des objets a part (tools/blender/build_cdi_props.py).
## - Les modeles qui les portent (etageres, cuisine, table de ping-pong) ont une collision
##   taillee dans leur maillage : les objets tiennent dessus et on peut les y reposer.
## - L'enceinte (Grab_Speaker) joue une video YouTube choisie en cliquant dessus
##   (set_music, YoutubePlayer). Elle se tait quand on quitte la salle.

## Masse des petits objets : kg par m3 de leur boite, bornee a MASS_MIN..MASS_MAX.
const DENSITY := 250.0
const MASS_MIN := 0.1
const MASS_MAX := 8.0

## L'enceinte posee sur la table de ping-pong (null si absente).
var speaker: MovableProp
## Video YouTube que joue l'enceinte ("" : aucune).
var video := ""


func _ready() -> void:
	for entry: Array in [["TrashBin", 3.0, true], ["Plant", 9.0, false]]:
		_make_furniture_movable(entry[0], entry[1], entry[2])
	for node: Node3D in find_children("Grab_*", "Node3D", true, false):
		var prop := _make_grabbable(node)
		if node.name == &"Grab_Speaker":
			speaker = prop
	var holders: Array[Node] = [$Props/Kitchenette, $Props/PingPongTable]
	holders.append_array($Shelves.get_children())
	for holder in holders:
		for mesh: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
			mesh.create_trimesh_collision()


func _exit_tree() -> void:
	set_music("")


func is_music_on() -> bool:
	return not video.is_empty()


## Joue la video YouTube `video_id` sur l'enceinte, ou la coupe ("").
func set_music(video_id: String) -> void:
	if video_id == video:
		return
	video = video_id
	if video.is_empty():
		YoutubePlayer.stop()
	else:
		YoutubePlayer.play(video)

## Meuble de l'open space qui devient mobile : sa boite quitte le decor fixe (Collision).
func _make_furniture_movable(node_name: String, weight: float, pickable: bool) -> void:
	var model := get_node_or_null("Props/" + node_name) as Node3D
	var shape := get_node_or_null("Collision/" + node_name) as CollisionShape3D
	if model == null or shape == null or not shape.shape is BoxShape3D:
		return
	var size := (shape.shape as BoxShape3D).size
	var place := model.global_transform
	var offset := place.affine_inverse() * shape.global_position - Vector3(0.0, size.y / 2.0, 0.0)
	shape.queue_free()
	var prop := _wrap(model, size, offset, weight)
	prop.pickable = pickable
	_add(prop, place)


## Petit objet "Grab_..." : une boite de collision a la taille de ses maillages.
func _make_grabbable(node: Node3D) -> MovableProp:
	var box := _local_aabb(node)
	var place := node.global_transform
	var weight := clampf(box.size.x * box.size.y * box.size.z * DENSITY, MASS_MIN, MASS_MAX)
	var prop := _wrap(node, box.size, box.get_center() - Vector3(0.0, box.size.y / 2.0, 0.0), weight)
	prop.name = node.name
	prop.pickable = true
	prop.continuous_cd = true  # lance fort, un classeur ne doit pas traverser un mur
	prop.sleeping = true  # range a sa place : il ne bouge pas tant qu'on n'y touche pas
	_add(prop, place)
	return prop


func _wrap(model: Node3D, size: Vector3, offset: Vector3, weight: float) -> MovableProp:
	model.get_parent().remove_child(model)
	return MovableProp.make(model, size, Transform3D.IDENTITY, weight, offset)


## Pose le meuble dans la salle, deja a sa place quand il entre dans l'arbre (MovableProp
## retient alors sa place de depart).
func _add(prop: MovableProp, place: Transform3D) -> void:
	prop.transform = global_transform.affine_inverse() * place
	add_child(prop)


## Boite englobant les maillages de `node`, dans son repere.
static func _local_aabb(node: Node3D) -> AABB:
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.push_front(node)
	var inverse := node.global_transform.affine_inverse()
	var box := AABB()
	for i in meshes.size():
		var mesh := meshes[i] as MeshInstance3D
		var part := (inverse * mesh.global_transform) * mesh.get_aabb()
		box = part if i == 0 else box.merge(part)
	return box
