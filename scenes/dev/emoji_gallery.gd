@tool
extends Node3D
## Galerie des tetes emoji (lancer cette scene seule avec F6) : un avatar par emoji
## du catalogue (scripts/emojis.gd), en deux rangees. Visible aussi dans l'editeur.
##
## Clic gauche + glisser : tourner autour. Molette : zoom.
## S : assis / debout. L : tous regardent a gauche, a droite, en haut, en bas.

## Regards successifs de la touche L (yaw, pitch en radians).
const LOOKS: Array[Vector2] = [Vector2.ZERO, Vector2(0.8, 0.0), Vector2(-0.8, 0.0), Vector2(0.0, 0.5), Vector2(0.0, -0.5)]

## Avatars par rangee.
@export var per_row: int = 8
## Ecart entre deux avatars (metres).
@export var spacing: float = 1.1
@export var avatar_scene: PackedScene = preload("res://scenes/world/avatar.tscn")

@onready var _pivot: Node3D = $CameraPivot
@onready var _camera: Camera3D = $CameraPivot/Camera3D

var _avatars: Array[Avatar] = []
var _sitting := false
var _look_index := 0


func _ready() -> void:
	var ids := Emojis.FACES.keys()
	for i in ids.size():
		var avatar := avatar_scene.instantiate() as Avatar
		var row := i / per_row
		var count := mini(per_row, ids.size() - row * per_row)
		avatar.position = Vector3((i % per_row - (count - 1) * 0.5) * spacing, 0.0, row * 1.6)
		avatar.emoji = ids[i]
		avatar.display_name = tr(Emojis.emoji_name(ids[i]))
		avatar.player_color = Color.from_hsv(float(i) / ids.size(), 0.7, 0.9)
		# Sans proprietaire : rien n'est sauvegarde dans la scene depuis l'editeur.
		add_child(avatar)
		_avatars.append(avatar)


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_pivot.rotation.y -= event.relative.x * 0.008
		_pivot.rotation.x = clampf(_pivot.rotation.x - event.relative.y * 0.006, -1.2, 0.3)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera.position.z = maxf(_camera.position.z * 0.9, 1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera.position.z = minf(_camera.position.z * 1.1, 20.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_S:
			_sitting = not _sitting
			for avatar in _avatars:
				avatar.set_pose(&"sit" if _sitting else &"stand")
		elif event.keycode == KEY_L:
			_look_index = (_look_index + 1) % LOOKS.size()
			for avatar in _avatars:
				avatar.set_look(LOOKS[_look_index].x, LOOKS[_look_index].y)
