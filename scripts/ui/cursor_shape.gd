class_name CursorShape
extends Resource
## Une forme de curseur du theme : quelle forme Godot elle remplace, son image et son point de clic.


## Forme de curseur Godot remplacee (celle que demandent les Control via mouse_default_cursor_shape).
@export var shape: Input.CursorShape = Input.CURSOR_ARROW
## Dessin du curseur : un SVG importe en DPITexture, pour que CursorTheme puisse le recolorer. 256 px de cote au plus.
@export var texture: DPITexture
## Pixel de la texture qui sert de point de clic (pointe de la fleche, bout de l'index, centre des formes symetriques).
@export var hotspot: Vector2i = Vector2i.ZERO
