extends CanvasLayer
## Compteur d'images par seconde en haut a gauche (autoload FpsCounter). Affiche selon le
## reglage "Show FPS" (Profile.show_fps) ; F3 l'affiche ou le masque aussi.

var _label := Label.new()


func _ready() -> void:
	layer = 127  # juste sous DevScenes (128)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label.position = Vector2(8, 8)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)
	Profile.changed.connect(func() -> void: visible = Profile.show_fps)
	visible = Profile.show_fps


func _process(_delta: float) -> void:
	if visible:
		_label.text = "%d FPS" % Engine.get_frames_per_second()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F3:
		Profile.set_show_fps(not Profile.show_fps)
