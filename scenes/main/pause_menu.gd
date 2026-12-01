extends CanvasLayer
## Menu Echap pendant une session : reprendre, parametres, quitter le salon, quitter le jeu.
## Place avant Screen dans main.tscn : il recoit Echap apres les ecrans (console de hack,
## liberation de la souris), qui passent donc en premier.

const QUIT_ICON := preload("res://assets/icons/lucide/power.svg")

@onready var _settings_window: SettingsWindow = %SettingsWindow


func _ready() -> void:
	visible = false
	%ResumeButton.pressed.connect(_close)
	%SettingsButton.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_settings_window.open())
	# Quitter la partie ou le jeu se confirme (ConfirmDialog) : un clic de trop coupe la partie.
	%LeaveButton.pressed.connect(func() -> void:
		ConfirmDialog.ask(self, tr("Leave the game?"), tr("Leave"), func() -> void:
			_close()
			Net.leave()))
	%QuitButton.pressed.connect(func() -> void:
		ConfirmDialog.ask(self, tr("Quit the game?"), tr("Quit"), func() -> void:
			Net.leave()
			get_tree().quit(), QUIT_ICON))
	Net.session_ended.connect(func(_reason: String) -> void: _close())


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"toggle_mouse") or not (visible or Net.is_active()):
		return
	if visible:
		_close()
	else:
		visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Sfx.play("ui_click")
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	# Le jeu a repris la souris (le joueur s'est remis a marcher) : le menu s'efface.
	if visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_close()


func _close() -> void:
	_settings_window.close()
	visible = false
