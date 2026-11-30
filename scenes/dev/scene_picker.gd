extends CanvasLayer
## Outil de dev (autoload DevScenes) : F10, ou le bouton "Scenes" du menu, ouvre la liste
## de toutes les scenes de res://scenes/. Un clic charge la scene a la place du jeu ;
## F10 de nouveau depuis n'importe quelle scene pour en changer ou revenir au jeu.
## F9 : promenade a la premiere personne dans la scene 3D ouverte (le Walker de la salle de
## conference + une camera), depuis la camera active. V : vol libre sans collisions.
## En haut du panneau : partie de test (MockGame) arretee au moment voulu, chrono gelable.
## Uniquement dans les builds de debug (editeur, exports debug) : inactif en release.

const ROOT := "res://scenes/"
## Boutons "Mock game" : texte, phase visee, orateur (MockGame.Speaker).
const MOCK_TARGETS := [
	["Lobby", 0, 0], ["Intro", 1, 0], ["Research", 2, 0], ["Talk intro", 3, 0],
	["Talk: I speak", 4, 1], ["Talk: audience", 4, 2], ["Vote", 5, 0], ["Results", 6, 0], ["Final", 7, 0],
]
## Memes reglages que la salle de conference (stage_phase.gd).
const MOUSE_SENSITIVITY := 0.0025
const PITCH_LIMIT := deg_to_rad(75.0)
## Vitesse du vol libre, en m/s (x3 avec Maj).
const FLY_SPEED := 6.0

var _panel: PanelContainer
var _filter: LineEdit
var _list: ItemList
var _hint: Label
var _paths: PackedStringArray = []
var _mouse_before := Input.MOUSE_MODE_VISIBLE
var _walker: Walker
var _camera: Camera3D
var _pitch := 0.0
var _flying := false
var _bots: SpinBox
var _role: OptionButton
var _freeze: CheckBox
var _mock_status: Label
var _frozen_time := 0.0


func _ready() -> void:
	if not OS.is_debug_build():
		set_process_input(false)
		set_process(false)
		set_physics_process(false)
		return
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_panel.hide()
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _frozen_time = Game.time_left)


## Chrono gele : l'hote remet le temps restant a sa valeur a chaque frame (apres Game._process).
func _process(_delta: float) -> void:
	if _freeze.button_pressed and Net.is_host() and Game.phase != Game.Phase.LOBBY:
		Game.time_left = _frozen_time


func _start_mock(target: int, speaker: int) -> void:
	_panel.hide()
	_mock_status.text = "Mock game: starting..."
	var error: String = await MockGame.start(target as Game.Phase, speaker as MockGame.Speaker,
			int(_bots.value), _role.selected as Game.TestRole)
	_mock_status.text = "Mock game: " + (error if not error.is_empty() else "at %s" % Game.Phase.keys()[Game.phase])
	print("DevScenes: ", _mock_status.text)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_F10:
			toggle()
		elif key == KEY_F9:
			_toggle_walk()
		elif key == KEY_V and _walking():
			_set_flying(not _flying)
		else:
			key = KEY_NONE
		if key != KEY_NONE:
			get_viewport().set_input_as_handled()
			return
	if not _walking() or _panel.visible:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		var turn: Vector2 = event.relative * MOUSE_SENSITIVITY * Profile.mouse_sensitivity
		_walker.yaw = wrapf(_walker.yaw - turn.x, -PI, PI)
		_pitch = clampf(_pitch - turn.y, -PITCH_LIMIT, PITCH_LIMIT)
		_camera.rotation = Vector3(_pitch, _walker.yaw, 0.0)
	elif event is InputEventMouseButton and event.pressed and not captured and event.button_index < MOUSE_BUTTON_WHEEL_UP:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if not _flying or not _walking():
		return
	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var direction := _camera.global_basis * Vector3(input.x, 0.0, input.y)
	if Input.is_action_pressed(&"jump"):
		direction += Vector3.UP
	var speed := FLY_SPEED * (3.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	_walker.global_position += direction * speed * delta


func _walking() -> bool:
	return is_instance_valid(_walker)


## Pose un Walker et sa camera a la place de la camera active, ou le retire.
func _toggle_walk() -> void:
	if _walking():
		_walker.queue_free()  # la camera precedente de la scene reprend la main
		_walker = null
		_hint.hide()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	var scene := get_tree().current_scene
	var view := get_viewport().get_camera_3d()
	if scene == null or (view == null and not scene is Node3D):
		push_warning("DevScenes: no 3D world in this scene, nothing to walk in.")
		return
	var from := view.global_transform if view != null else Transform3D.IDENTITY
	_walker = Walker.new()
	_walker.name = "DevWalker"
	_walker.collision_layer = 0
	_walker.floor_snap_length = 0.3
	var shape := CollisionShape3D.new()
	shape.name = "Shape"  # lu par Walker (@onready $Shape)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.25
	capsule.height = 1.9
	shape.shape = capsule
	shape.position.y = 0.95
	_walker.add_child(shape)
	_camera = Camera3D.new()
	_camera.position.y = _walker.eye_height
	_walker.add_child(_camera)
	scene.add_child(_walker)
	var euler := from.basis.get_euler(EULER_ORDER_YXZ)
	_walker.set_active(true, from.origin - Vector3.UP * _walker.eye_height, euler.y)
	_pitch = clampf(euler.x, -PITCH_LIMIT, PITCH_LIMIT)
	_camera.rotation = Vector3(_pitch, _walker.yaw, 0.0)
	_camera.make_current()
	_flying = false
	_hint.show()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Vol libre : le corps ne tombe plus et traverse tout ; sinon on remarche d'ici.
func _set_flying(on: bool) -> void:
	_flying = on
	if on:
		_walker.set_active(false)
	else:
		_walker.set_active(true, _walker.global_position, _walker.yaw)


func toggle() -> void:
	if _panel == null:
		return
	if _panel.visible:
		_panel.hide()
		Input.mouse_mode = _mouse_before
		return
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_paths = _find_scenes(ROOT)
	_paths.sort()
	_fill()
	_panel.show()
	_filter.grab_focus()
	_filter.select_all()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE, Control.PRESET_MODE_MINSIZE, 16)
	_panel.offset_right = 560.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.11, 0.96)
	bg.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", bg)
	add_child(_panel)

	var box := VBoxContainer.new()
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Dev: scenes (F10 to close, F9 to walk in the open scene)"
	box.add_child(title)

	var mock_title := Label.new()
	mock_title.text = "Mock game: local host + bots, fast-forwarded to:"
	box.add_child(mock_title)
	var settings := HBoxContainer.new()
	box.add_child(settings)
	var bots_label := Label.new()
	bots_label.text = "Bots"
	settings.add_child(bots_label)
	_bots = SpinBox.new()
	_bots.min_value = 1
	_bots.max_value = BotLauncher.BOT_NAMES.size()
	_bots.value = 3
	settings.add_child(_bots)
	_role = OptionButton.new()
	for role_name in ["Random role", "I'm the larper", "I'm an expert"]:  # ordre de Game.TestRole
		_role.add_item(role_name)
	settings.add_child(_role)
	_freeze = CheckBox.new()
	_freeze.text = "Freeze timer"
	_freeze.toggled.connect(func(_on: bool) -> void: _frozen_time = Game.time_left)
	settings.add_child(_freeze)
	var skip := Button.new()
	skip.text = "Skip phase"
	skip.pressed.connect(MockGame.skip_phase)
	settings.add_child(skip)
	var targets := HFlowContainer.new()
	box.add_child(targets)
	for entry: Array in MOCK_TARGETS:
		var button := Button.new()
		button.text = entry[0]
		button.pressed.connect(_start_mock.bind(entry[1], entry[2]))
		targets.add_child(button)
	_mock_status = Label.new()
	_mock_status.modulate = Color(1, 1, 1, 0.6)
	box.add_child(_mock_status)
	box.add_child(HSeparator.new())

	var row := HBoxContainer.new()
	box.add_child(row)
	_filter = LineEdit.new()
	_filter.placeholder_text = "Filter... (Enter opens the first one)"
	_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter.text_changed.connect(func(_t: String) -> void: _fill())
	_filter.text_submitted.connect(func(_t: String) -> void:
		if _list.item_count > 0:
			_open(0))
	row.add_child(_filter)
	var back := Button.new()
	back.text = "Back to game"
	back.pressed.connect(func() -> void: _open_path(ProjectSettings.get_setting("application/run/main_scene")))
	row.add_child(back)

	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_clicked.connect(func(index: int, _at: Vector2, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			_open(index))
	_list.item_activated.connect(_open)
	box.add_child(_list)

	_hint = Label.new()
	_hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_hint.text = "Dev walk: WASD move · Space jump · V fly (Space up, Shift fast) · Esc free mouse · F9 exit"
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_hint.hide()
	add_child(_hint)


func _fill() -> void:
	_list.clear()
	for path in _paths:
		var shown := path.trim_prefix(ROOT)
		if _filter.text.is_empty() or shown.containsn(_filter.text):
			_list.set_item_metadata(_list.add_item(shown), path)


func _open(index: int) -> void:
	_open_path(str(_list.get_item_metadata(index)))


func _open_path(path: String) -> void:
	_panel.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("DevScenes: cannot open %s (%s)" % [path, error_string(err)])


## Toutes les .tscn sous `dir`, recursivement (".remap" : nom des scenes dans un export).
static func _find_scenes(dir: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for file in DirAccess.get_files_at(dir):
		file = file.trim_suffix(".remap")
		if file.ends_with(".tscn"):
			found.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		found.append_array(_find_scenes(dir.path_join(sub)))
	return found
