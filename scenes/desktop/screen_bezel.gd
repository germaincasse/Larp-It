@tool
extends ColorRect
## Cadre du laptop autour du faux bureau.
## Regle d'un seul endroit l'epaisseur du cadre : ce script la transmet au shader
## (res://assets/shaders/laptop_bezel.gdshader) et recale la zone d'ecran (`screen`)
## pour qu'elle tombe exactement dans l'ouverture. Fonctionne aussi dans l'editeur.

## La zone d'ecran a recaler : le Control qui contient tout le bureau.
@export var screen: Control:
	set(value):
		screen = value
		_apply()
## Epaisseur du cadre de chaque cote, en pixels (base 1920x1080).
@export_group("Epaisseur du cadre")
@export var border_left: float = 26.0:
	set(value):
		border_left = value
		_apply()
@export var border_top: float = 34.0:
	set(value):
		border_top = value
		_apply()
@export var border_right: float = 26.0:
	set(value):
		border_right = value
		_apply()
## Bord noir sous la dalle + bande de chassis en aluminium (`base_height`).
@export var border_bottom: float = 96.0:
	set(value):
		border_bottom = value
		_apply()
## Hauteur de la bande de chassis en aluminium visible tout en bas, en pixels.
@export var base_height: float = 66.0:
	set(value):
		base_height = value
		_apply()
## Rayon des coins arrondis de la dalle, en pixels.
@export var corner_radius: float = 12.0:
	set(value):
		corner_radius = value
		_apply()


func _ready() -> void:
	resized.connect(_apply)
	_apply()


func _apply() -> void:
	if not is_inside_tree():
		return
	var shader_material := material as ShaderMaterial
	if shader_material != null:
		shader_material.set_shader_parameter("rect_size", size)
		shader_material.set_shader_parameter("margins", Vector4(border_left, border_top, border_right, border_bottom))
		shader_material.set_shader_parameter("corner_radius", corner_radius)
		shader_material.set_shader_parameter("base_height", base_height)
	if screen != null:
		screen.offset_left = border_left
		screen.offset_top = border_top
		screen.offset_right = -border_right
		screen.offset_bottom = -border_bottom
