class_name PageMessage
extends VBoxContainer
## Page d'information du navigateur : chargement, erreur, site bloque par le CDI.

enum Kind { LOADING, ERROR, BLOCKED }

@export var loading_icon: Texture2D
@export var error_icon: Texture2D
@export var blocked_icon: Texture2D

@onready var _icon: TextureRect = %Icon
@onready var _title: Label = %Title
@onready var _body: Label = %Body


func show_message(kind: Kind, title: String, body: String) -> void:
	match kind:
		Kind.LOADING:
			_icon.texture = loading_icon
		Kind.ERROR:
			_icon.texture = error_icon
		Kind.BLOCKED:
			_icon.texture = blocked_icon
	_title.text = title
	_body.text = body
