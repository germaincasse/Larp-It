extends Button
## Une case de la grille du captcha : une image qu'on coche ou decoche d'un clic.

@onready var _image: TextureRect = %Image
@onready var _selection: Control = %Selection


func _ready() -> void:
	toggled.connect(func(_on: bool) -> void:
		_refresh()
		Sfx.play("ui_click", -6.0))
	_refresh()


func show_tile(texture: Texture2D) -> void:
	_image.texture = texture
	set_pressed_no_signal(false)
	_refresh()


func _refresh() -> void:
	_selection.visible = button_pressed
