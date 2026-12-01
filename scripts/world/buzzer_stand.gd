class_name BuzzerStand
extends StaticBody3D
## Pupitre d'un spectateur devant la scene : un gros buzzer rouge sur le dessus, qui
## s'allume quand le joueur a buzze, avec un grand X en haut de la face avant.
## Construit en code par la salle de conference (stage_phase), un par place de joueur.

const SIZE := Vector3(0.6, 1.0, 0.4)
const BUZZER_RADIUS := 0.12
const BUZZER_HEIGHT := 0.08
## Degrade vertical de la direction artistique (gradient.gdshader), comme les sieges et la
## scene : en aplat, les pupitres ressortaient comme des blocs sans relief. Un seul
## materiau de corps pour tous, teinte par pupitre (parametre d'instance "tint").
const BODY_MATERIAL := preload("res://assets/materials/buzzer_stand_body.tres")
## Teinte du corps : la couleur du joueur assombrie (le haut du degrade vaut cette teinte).
const BODY_DARKEN := 0.35
## Buzzer et X partagent l'etat eteint/allume : on echange le materiau plutot que de
## modifier une copie par pupitre.
const BUZZER_IDLE := preload("res://assets/materials/buzzer_idle.tres")
const BUZZER_LIT := preload("res://assets/materials/buzzer_lit.tres")

var _body: MeshInstance3D
var _buzzer: MeshInstance3D
var _bars: Array[MeshInstance3D] = []


func _init() -> void:
	var box := BoxShape3D.new()
	box.size = SIZE
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = SIZE.y / 2.0
	add_child(shape)
	var body_mesh := BoxMesh.new()
	body_mesh.size = SIZE
	_body = MeshInstance3D.new()
	_body.mesh = body_mesh
	_body.material_override = BODY_MATERIAL
	_body.position.y = SIZE.y / 2.0
	add_child(_body)
	# Les plages du degrade de buzzer_idle/lit.tres (-0.04 a 0.04) suivent BUZZER_HEIGHT.
	var buzzer_mesh := CylinderMesh.new()
	buzzer_mesh.top_radius = BUZZER_RADIUS
	buzzer_mesh.bottom_radius = BUZZER_RADIUS * 1.15
	buzzer_mesh.height = BUZZER_HEIGHT
	_buzzer = MeshInstance3D.new()
	_buzzer.mesh = buzzer_mesh
	add_child(_buzzer)
	# Grand X en relief en haut de la face avant (+Z local, vers la scene) : meme
	# materiau que le buzzer, il s'allume avec lui.
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.5, 0.08, 0.05)
	for angle in [45.0, -45.0]:
		var bar := MeshInstance3D.new()
		bar.mesh = bar_mesh
		bar.position = Vector3(0.0, SIZE.y * 0.72, SIZE.z / 2.0 + 0.025)
		bar.rotation_degrees.z = angle
		add_child(bar)
		_bars.append(bar)
	set_buzzed(false)


## Le gros bouton rouge (pour le contour quand on le vise).
func buzzer() -> MeshInstance3D:
	return _buzzer


## Centre du dessus du bouton, en coordonnees globales.
func buzzer_top() -> Vector3:
	return global_transform * Vector3(0.0, SIZE.y + BUZZER_HEIGHT, 0.0)


## Le pupitre sert (aux couleurs du joueur) ou disparait, collisions comprises.
func set_player(color: Color, used: bool) -> void:
	visible = used
	collision_layer = 1 if used else 0
	_body.set_instance_shader_parameter(&"tint", color.darkened(BODY_DARKEN))


func set_buzzed(on: bool) -> void:
	var material: Material = BUZZER_LIT if on else BUZZER_IDLE
	_buzzer.material_override = material
	for bar in _bars:
		bar.material_override = material
	# Enfonce une fois buzze.
	_buzzer.position.y = SIZE.y + BUZZER_HEIGHT * (0.15 if on else 0.5)
