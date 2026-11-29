class_name BuzzerStand
extends StaticBody3D
## Pupitre d'un spectateur devant la scene : un gros buzzer rouge sur le dessus, qui
## s'allume quand le joueur a buzze, avec un grand X en haut de la face avant.
## Construit en code par la salle de conference (stage_phase), un par place de joueur.

const SIZE := Vector3(0.6, 1.0, 0.4)
const BUZZER_RADIUS := 0.12
const BUZZER_HEIGHT := 0.08
const IDLE_COLOR := Color("#8f1d17")
const LIT_COLOR := Color("#ff3b30")

var _body_material := StandardMaterial3D.new()
var _buzzer_material := StandardMaterial3D.new()
var _buzzer: MeshInstance3D


func _init() -> void:
	var box := BoxShape3D.new()
	box.size = SIZE
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = SIZE.y / 2.0
	add_child(shape)
	var body_mesh := BoxMesh.new()
	body_mesh.size = SIZE
	body_mesh.material = _body_material
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.position.y = SIZE.y / 2.0
	add_child(body)
	var buzzer_mesh := CylinderMesh.new()
	buzzer_mesh.top_radius = BUZZER_RADIUS
	buzzer_mesh.bottom_radius = BUZZER_RADIUS * 1.15
	buzzer_mesh.height = BUZZER_HEIGHT
	buzzer_mesh.material = _buzzer_material
	_buzzer = MeshInstance3D.new()
	_buzzer.mesh = buzzer_mesh
	add_child(_buzzer)
	# Grand X en relief en haut de la face avant (+Z local, vers la scene) : meme
	# materiau que le buzzer, il s'allume avec lui.
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.5, 0.08, 0.05)
	bar_mesh.material = _buzzer_material
	for angle in [45.0, -45.0]:
		var bar := MeshInstance3D.new()
		bar.mesh = bar_mesh
		bar.position = Vector3(0.0, SIZE.y * 0.72, SIZE.z / 2.0 + 0.025)
		bar.rotation_degrees.z = angle
		add_child(bar)
	set_buzzed(false)


## Le pupitre sert (aux couleurs du joueur) ou disparait, collisions comprises.
func set_player(color: Color, used: bool) -> void:
	visible = used
	collision_layer = 1 if used else 0
	_body_material.albedo_color = color.darkened(0.6)


func set_buzzed(on: bool) -> void:
	_buzzer_material.albedo_color = LIT_COLOR if on else IDLE_COLOR
	_buzzer_material.emission_enabled = on
	_buzzer_material.emission = LIT_COLOR
	_buzzer_material.emission_energy_multiplier = 3.0
	# Enfonce une fois buzze.
	_buzzer.position.y = SIZE.y + BUZZER_HEIGHT * (0.15 if on else 0.5)
