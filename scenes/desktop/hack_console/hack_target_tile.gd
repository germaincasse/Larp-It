class_name HackTargetTile
extends Button
## L'ecran d'un joueur, vu en direct par le larpeur.
## Cliquer sur l'ecran choisit ce joueur comme cible du prochain hack.
## Double-cliquer l'ouvre en grand.

signal chosen(player_id: int)
signal opened(player_id: int)

## Image affichee tant qu'aucune image de l'ecran n'est arrivee.
@export var idle_texture: Texture2D

var player_id := 0

var _texture: ImageTexture

@onready var _screen: TextureRect = %Screen
@onready var _name: Label = %Name


func _ready() -> void:
	toggled.connect(func(pressed: bool) -> void:
		if pressed:
			chosen.emit(player_id))


func _gui_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.double_click and mouse.button_index == MOUSE_BUTTON_LEFT:
		opened.emit(player_id)


func get_screen_texture() -> Texture2D:
	return _screen.texture


func set_player(id: int) -> void:
	if id != player_id:
		_texture = null
		_screen.texture = idle_texture
	player_id = id
	_name.text = Net.player_name(id)
	_name.add_theme_color_override("font_color", Net.player_color(id))
	visible = true


## Affiche la derniere image recue de l'ecran du joueur.
func show_frame(frame: Image) -> void:
	# Une image de taille differente (ecran regarde en grand ou non) : nouvelle texture.
	if _texture == null or Vector2i(_texture.get_size()) != frame.get_size():
		_texture = ImageTexture.create_from_image(frame)
		_screen.texture = _texture
	else:
		_texture.update(frame)
