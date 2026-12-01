class_name GrabOutline
extends RefCounted
## Contour jaune de l'objet que le joueur vise, a portee, dans toutes les scenes : la scene
## appelle `set_aimed(objet, true)` quand il passe sous le viseur et a portee, puis `false`.
##
## Il n'y a plus de contour permanent (retour client : seulement ce qu'on vise et qu'on peut
## atteindre). `apply` et `clear` restent pour les scenes qui marquent leurs objets a prendre.
##
## Le contour est pose en material_overlay (grab_outline.tres) : une passe marque dans le
## stencil les pixels ou l'on voit l'objet, puis 12 passes le redessinent decale a l'ecran
## tout autour, hors de ces pixels. Voir grab_outline.gdshader pour le pourquoi.

const MATERIAL := preload("res://assets/shaders/grab_outline.tres")
## Overlay d'origine du maillage, rendu quand on ne le vise plus.
const _PREVIOUS := &"grab_outline_previous"


## Objet qu'on peut prendre : rien de visible tant qu'on ne le vise pas (set_aimed).
static func apply(_root: Node) -> void:
	pass


## Retire le contour (objet qui ne se prend plus).
static func clear(root: Node) -> void:
	set_aimed(root, false)


## Contour jaune sur tous les maillages sous `root` (root compris) tant que `aimed` est vrai.
static func set_aimed(root: Node, aimed: bool) -> void:
	for mesh in _meshes(root):
		if aimed and mesh.material_overlay != MATERIAL:
			mesh.set_meta(_PREVIOUS, mesh.material_overlay)
			mesh.material_overlay = MATERIAL
		elif not aimed and mesh.material_overlay == MATERIAL:
			mesh.material_overlay = mesh.get_meta(_PREVIOUS, null) as Material
			mesh.remove_meta(_PREVIOUS)


static func _meshes(root: Node) -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	if root is MeshInstance3D:
		found.append(root)
	for child in root.find_children("*", "MeshInstance3D", true, false):
		found.append(child as GeometryInstance3D)
	return found
