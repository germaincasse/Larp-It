@tool
class_name ColorSwatch
extends Button
## Une pastille de ColorGrid : disque de couleur, anneau blanc quand c'est la couleur du
## joueur, disque terni et croix noire quand un autre joueur la porte deja.

## Couleur du disque. Posee dans la scene de la grille pour qu'elle ressemble deja au jeu dans
## l'editeur ; en jeu, ColorGrid la reprend de Net.PLAYER_COLORS.
@export var swatch_color: Color = Color.WHITE:
	set(value):
		swatch_color = value
		if is_node_ready():
			_dot.color = value
## Opacite du disque d'une couleur deja prise.
@export_range(0.0, 1.0) var taken_alpha: float = 0.3

@onready var _dot: ColorRect = $Dot
@onready var _ring: Control = $Ring
@onready var _taken: Control = $Taken


func _ready() -> void:
	_dot.color = swatch_color


## `selected` : c'est la couleur du joueur. `taken` : un autre la porte, on ne peut pas la prendre.
func show_state(selected: bool, taken: bool) -> void:
	_ring.visible = selected
	_taken.visible = taken and not selected
	_dot.modulate.a = taken_alpha if taken and not selected else 1.0
	disabled = taken and not selected
