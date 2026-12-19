extends Node3D
## Gros plan d'une tete d'avatar pour regler les chapeaux et les emojis (lancer la scene
## seule avec F6). Fleches gauche / droite : chapeau precedent / suivant. Haut / bas :
## emoji. Espace : face, profil, trois quarts.
##
## Avec `-- --capture=DOSSIER` : enregistre des planches contact puis quitte, une case par
## chapeau ou par emoji, le nom en haut de chaque case :
##   hats_front.png, hats_side.png  tous les chapeaux, de face et de profil
##   emojis_front.png, emojis_three_quarter.png  tous les emojis sans chapeau
## Option `--emoji=ID` : tete portee pour les planches de chapeaux (grin par defaut).
## Option `--closeup=ID` : seulement closeup.png, gros plan de ce chapeau ("-" = aucun).

## Cotes de la camera autour du centre de la tete : (azimut en degres, 0 = face).
const VIEWS: Array[float] = [0.0, 90.0, 35.0]
const DISTANCE: float = 2.3
## Point vise au-dessus du centre de la tete : les grands chapeaux restent dans le cadre.
const AIM_LIFT: float = 0.14
const TILE: int = 300
const COLUMNS: int = 7
const WINDOW_SIZE := Vector2i(640, 640)

@onready var _avatar: Avatar = $Avatar
@onready var _head: Node3D = $Avatar/Model/Avatar/Body/Head
@onready var _camera: Camera3D = $Camera3D
@onready var _label: Label = %Caption

var _hats: PackedStringArray
var _hat_index := 0
var _emoji_index := 0
var _view_index := 0


func _ready() -> void:
	_hats = _avatar.get_hat_ids()
	if Args.has("capture"):
		_capture.call_deferred(Args.get_str("capture"))
		return
	_show()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_RIGHT:
			_hat_index = (_hat_index + 1) % (_hats.size() + 1)
		KEY_LEFT:
			_hat_index = (_hat_index + _hats.size()) % (_hats.size() + 1)
		KEY_UP:
			_emoji_index = (_emoji_index + 1) % Emojis.FACES.size()
		KEY_DOWN:
			_emoji_index = (_emoji_index + Emojis.FACES.size() - 1) % Emojis.FACES.size()
		KEY_SPACE:
			_view_index = (_view_index + 1) % VIEWS.size()
		_:
			return
	_show()


## Chapeau _hat_index (0 = aucun), emoji _emoji_index, vue _view_index.
func _show() -> void:
	var hat := &"" if _hat_index == 0 else StringName(_hats[_hat_index - 1])
	var emoji: String = Emojis.FACES.keys()[_emoji_index]
	_avatar.set_hat(hat)
	_avatar.emoji = emoji
	_label.text = "%s / %s" % [hat if hat != &"" else &"-", emoji]
	_aim(VIEWS[_view_index])


## Camera a hauteur de la tete, a `azimuth` degres de l'avant de l'avatar (-Z).
func _aim(azimuth: float) -> void:
	var target := _head.global_position + Vector3(0.0, AIM_LIFT, 0.0)
	var direction := Vector3(-sin(deg_to_rad(azimuth)), 0.0, -cos(deg_to_rad(azimuth)))
	_camera.look_at_from_position(target + direction * DISTANCE, target)


func _capture(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = WINDOW_SIZE
	# L'avatar fige sur la premiere image de son clip : toutes les cases sont comparables.
	(_avatar.get_node(^"Model/Avatar/Body/Stickman/AnimationPlayer") as AnimationPlayer).pause()
	var emoji := Args.get_str("emoji", Emojis.DEFAULT)
	if Args.has("closeup"):
		await _closeup(folder, StringName(Args.get_str("closeup")), emoji)
		get_tree().quit()
		return
	var hat_names: Array[String] = []
	for hat in _hats:
		hat_names.append(hat)
	await _sheet(folder.path_join("hats_front.png"), hat_names, func(hat: String) -> void:
		_avatar.emoji = emoji
		_avatar.set_hat(StringName(hat))
		_aim(0.0))
	await _sheet(folder.path_join("hats_side.png"), hat_names, func(hat: String) -> void:
		_avatar.emoji = emoji
		_avatar.set_hat(StringName(hat))
		_aim(90.0))
	var emojis: Array[String] = []
	for id: String in Emojis.FACES:
		emojis.append(id)
	await _sheet(folder.path_join("emojis_front.png"), emojis, func(id: String) -> void:
		_avatar.set_hat(&"")
		_avatar.emoji = id
		_aim(0.0))
	await _sheet(folder.path_join("emojis_three_quarter.png"), emojis, func(id: String) -> void:
		_avatar.set_hat(&"")
		_avatar.emoji = id
		_aim(50.0))
	get_tree().quit()


## Gros plan d'un chapeau ("-" = aucun) : closeup.png, la tete puis le cou sous quatre angles.
func _closeup(folder: String, hat: StringName, emoji: String) -> void:
	var views: Array[String] = []
	for target in ["head", "neck"]:
		for azimuth in [0, 60, 120, 180]:
			views.append("%s %d" % [target, azimuth])
	await _sheet(folder.path_join("closeup.png"), views, func(view: String) -> void:
		_avatar.emoji = emoji
		_avatar.set_hat(&"" if hat == &"-" else hat)
		var parts := view.split(" ")
		var azimuth := deg_to_rad(float(parts[1]))
		var neck := parts[0] == "neck"
		var target := _head.global_position + Vector3(0.0, -0.2 if neck else AIM_LIFT * 0.5, 0.0)
		var direction := Vector3(-sin(azimuth), 0.15 if neck else 0.25, -cos(azimuth)).normalized()
		_camera.look_at_from_position(target + direction * (1.3 if neck else 1.8), target))


## Une case par element : `setup` prepare la vue, la case est recadree au centre.
func _sheet(path: String, items: Array[String], setup: Callable) -> void:
	var columns := mini(COLUMNS, items.size())
	var rows := ceili(float(items.size()) / columns)
	var sheet := Image.create_empty(columns * TILE, rows * TILE, false, Image.FORMAT_RGB8)
	for i in items.size():
		setup.call(items[i])
		_label.text = items[i]
		# Quelques images : le materiau et la pose sont appliques avant la lecture.
		for _frame in 4:
			await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		var side := mini(shot.get_width(), shot.get_height())
		@warning_ignore("integer_division")
		shot = shot.get_region(Rect2i((shot.get_width() - side) / 2, (shot.get_height() - side) / 2, side, side))
		shot.resize(TILE, TILE, Image.INTERPOLATE_LANCZOS)
		@warning_ignore("integer_division")
		sheet.blit_rect(shot, Rect2i(0, 0, TILE, TILE), Vector2i(i % columns * TILE, i / columns * TILE))
	sheet.save_png(path)
	print("hat_gallery : ", path)
