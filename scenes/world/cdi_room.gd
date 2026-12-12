class_name CdiRoom
extends Node3D
## Open space (salle des PC) : rend mobiles ses meubles legers et ses petits objets.
##
## - Poubelle et plante : meubles qu'on pousse en marchant dedans (MovableProp).
## - Tout modele nomme "Grab_..." (classeurs, cartons, micro-ondes, tasses, raquettes,
##   l'enceinte...) devient un petit objet qu'on prend (E) et qu'on lance (clic), voir
##   cdi_phase.gd. Dans les .glb, ce sont des objets a part (tools/blender/build_cdi_props.py).
##   Tout ce qui se prend en main a un contour jaune quand on le vise a portee (GrabOutline).
## - Les modeles qui les portent (etageres, cuisine, table de ping-pong) ont une collision
##   taillee dans leur maillage : les objets tiennent dessus et on peut les y reposer.
## - L'enceinte (Grab_Speaker) joue, quand on clique dessus, un MP3 du joueur
##   (set_music_mp3), dans un salon prive seulement.
##   Elle se tait quand on quitte la salle.

## Masse des petits objets : kg par m3 de leur boite, bornee a MASS_MIN..MASS_MAX.
const DENSITY := 250.0
const MASS_MIN := 0.1
const MASS_MAX := 8.0

## L'enceinte posee sur la table de ping-pong (null si absente).
var speaker: MovableProp
## La salle des serveurs, a gauche : on vient y chercher son code quand on a perdu le Wi-Fi.
@onready var server_room: ServerRoom = $ServerRoom

var _mp3_player: AudioStreamPlayer3D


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


func is_music_on() -> bool:
	return _mp3_player != null and _mp3_player.playing


## Coupe l'enceinte.
func stop_music() -> void:
	if _mp3_player != null:
		_mp3_player.stop()


## Joue un MP3 (salon prive, voir Game.send_speaker_mp3) depuis l'enceinte : le son vient d'elle.
func set_music_mp3(stream: AudioStreamMP3) -> void:
	stop_music()
	if speaker == null or Args.has("no-music"):
		return
	if _mp3_player == null:
		_mp3_player = AudioStreamPlayer3D.new()
		_mp3_player.bus = Sfx.MUSIC_BUS
		_mp3_player.unit_size = 8.0
		speaker.add_child(_mp3_player)
	_mp3_player.stream = stream
	_mp3_player.play()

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
## retient alors sa place de depart). Ce qu'on peut prendre en main est marque pour le contour.
func _add(prop: MovableProp, place: Transform3D) -> void:
	prop.transform = global_transform.affine_inverse() * place
	add_child(prop)
	if prop.pickable:
		GrabOutline.apply(prop)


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
