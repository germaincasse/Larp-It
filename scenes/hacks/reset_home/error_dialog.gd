extends XpWindow
## Fausse boite d'erreur facon Windows XP. Le bouton OK et la croix font la meme chose :
## la fermer. Consigne de Germain : une seule phrase courte, l'icone rouge fait le reste.

signal acknowledged

@onready var _ok_button: Button = %OkButton


func _ready() -> void:
	super()
	_ok_button.pressed.connect(close)
	closed.connect(func() -> void: acknowledged.emit())
