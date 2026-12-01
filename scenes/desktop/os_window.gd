class_name OsWindow
extends PanelContainer
## Fenetre du systeme du laptop : barre de titre, deplacement a la souris, reduire,
## agrandir, fermer, et redimensionnement en tirant un bord ou un coin (noeud
## `ResizeHandles`). Le contenu se place sous le noeud `Content`.
## Pour creer une nouvelle fenetre : "Nouvelle scene heritee" depuis os_window.tscn.

signal opened
signal closed
signal minimized

## Bord saisi par chaque poignee (x : -1 gauche, 1 droite ; y : -1 haut, 1 bas).
const _HANDLE_EDGES := {
	"Left": Vector2i(-1, 0), "Right": Vector2i(1, 0), "Top": Vector2i(0, -1), "Bottom": Vector2i(0, 1),
	"TopLeft": Vector2i(-1, -1), "TopRight": Vector2i(1, -1),
	"BottomLeft": Vector2i(-1, 1), "BottomRight": Vector2i(1, 1),
}

@export var title: String = "Window":
	set(value):
		title = value
		if is_node_ready():
			_title_label.text = value
@export var icon: Texture2D:
	set(value):
		icon = value
		if is_node_ready():
			_icon_rect.texture = value
			_icon_rect.visible = value != null
## Affiche le bouton de fermeture.
@export var closable: bool = true
## Affiche les boutons reduire et agrandir, et permet de tirer les bords pour redimensionner.
@export var resizable: bool = true
## Plus petite taille qu'on peut donner a la fenetre en tirant ses bords, en pixels.
@export var min_window_size: Vector2 = Vector2(340, 240)
## La fenetre peut etre deplacee par sa barre de titre.
@export var draggable: bool = true
## Tiree, la fenetre reste entiere dans son parent (salle d'attente : rien ne doit finir hors
## de l'ecran). Sinon, comme un vrai bureau, seule la barre de titre reste attrapable.
@export var keep_inside: bool = false
## Ouvre la fenetre des le chargement de la scene.
@export var open_at_start: bool = false
## Se centre dans son parent a chaque ouverture (sinon garde sa place).
@export var center_on_open: bool = true

var _dragging := false
var _maximized := false
var _restore_rect := Rect2()
var _resize_from := Rect2()
var _resize_mouse := Vector2.ZERO
var _closing := false
var _close_tween: Tween

@onready var _title_label: Label = %Title
@onready var _icon_rect: TextureRect = %Icon
@onready var _title_bar: Control = %TitleBar
@onready var _minimize_button: Button = %MinimizeButton
@onready var _maximize_button: Button = %MaximizeButton
@onready var _close_button: Button = %CloseButton
@onready var _handles: Control = %ResizeHandles


func _ready() -> void:
	_title_label.text = title
	_icon_rect.texture = icon
	_icon_rect.visible = icon != null
	_close_button.visible = closable
	_minimize_button.visible = resizable
	_maximize_button.visible = resizable
	_handles.visible = resizable
	for handle: Control in _handles.get_children():
		handle.gui_input.connect(_on_handle_input.bind(_HANDLE_EDGES.get(String(handle.name), Vector2i.ZERO)))
	_title_bar.gui_input.connect(_on_title_bar_input)
	_close_button.pressed.connect(close)
	_minimize_button.pressed.connect(minimize)
	_maximize_button.pressed.connect(toggle_maximized)
	_update_title_cursor()
	visible = open_at_start


func _input(event: InputEvent) -> void:
	# Un clic n'importe ou dans la fenetre la fait passer devant les autres, sauf si une
	# fenetre soeur la recouvre a cet endroit (sinon celle du dessous remonterait aussi).
	if event is InputEventMouseButton and event.pressed and is_visible_in_tree() \
			and get_global_rect().has_point(event.global_position) \
			and not _covered_at(event.global_position):
		_raise.call_deferred()


## Vrai si une fenetre soeur dessinee au-dessus de celle-ci contient ce point.
func _covered_at(point: Vector2) -> bool:
	var parent := get_parent()
	if parent == null:
		return false
	for i in range(get_index() + 1, parent.get_child_count()):
		var other := parent.get_child(i) as OsWindow
		if other != null and other.is_visible_in_tree() and other.get_global_rect().has_point(point):
			return true
	return false


func open() -> void:
	if visible and not _closing:
		move_to_front()
		return
	if _close_tween != null:
		_close_tween.kill()
	_closing = false
	visible = true
	move_to_front()
	if center_on_open and not _maximized:
		position = ((get_parent_area_size() - size) / 2.0).max(Vector2.ZERO).round()
	pivot_offset = size / 2.0
	scale = Vector2(0.85, 0.85)
	modulate.a = 0.0
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector2.ONE, 0.15)
	tween.tween_property(self, "modulate:a", 1.0, 0.1)
	Sfx.play("window_open", -6.0)
	opened.emit()


func close() -> void:
	if not visible or _closing:
		return
	Sfx.play("window_close", -6.0)
	_shrink_then(closed.emit)


func minimize() -> void:
	if not visible or _closing:
		return
	Sfx.play("window_close", -10.0)
	_shrink_then(minimized.emit)


## Rapetisse vers le centre puis se cache ; le signal part une fois cachee, comme avant.
func _shrink_then(done: Callable) -> void:
	_closing = true
	pivot_offset = size / 2.0
	_close_tween = create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_close_tween.tween_property(self, "scale", Vector2(0.8, 0.8), 0.1)
	_close_tween.tween_property(self, "modulate:a", 0.0, 0.1)
	_close_tween.chain().tween_callback(func() -> void:
		_closing = false
		visible = false
		scale = Vector2.ONE
		modulate.a = 1.0
		done.call())


func toggle_maximized() -> void:
	var parent_control := get_parent() as Control
	if parent_control == null:
		return
	if _maximized:
		position = _restore_rect.position
		size = _restore_rect.size
	else:
		_restore_rect = Rect2(position, size)
		position = Vector2.ZERO
		size = parent_control.size
	_maximized = not _maximized
	_handles.visible = resizable and not _maximized
	_update_title_cursor()


## La croix de deplacement de la barre de titre promet qu'on peut la tirer : retour de
## Germain, elle trompait sur les fenetres fixes (et une fenetre agrandie ne bouge pas).
func _update_title_cursor() -> void:
	_title_bar.mouse_default_cursor_shape = CURSOR_MOVE if draggable and not _maximized else CURSOR_ARROW


## Place la fenetre a une position au hasard qui tient dans le bureau.
func move_to_random_spot(rng: RandomNumberGenerator = null) -> void:
	var parent_control := get_parent() as Control
	if parent_control == null:
		return
	var free_space := (parent_control.size - size).max(Vector2.ZERO)
	var rx := rng.randf() if rng != null else randf()
	var ry := rng.randf() if rng != null else randf()
	position = Vector2(free_space.x * rx, free_space.y * ry)


func _raise() -> void:
	if get_parent() != null and get_index() != get_parent().get_child_count() - 1:
		move_to_front()


func _on_title_bar_input(event: InputEvent) -> void:
	if not draggable or _maximized:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		position += event.relative
		_keep_reachable()


## Empeche de perdre la fenetre hors du bureau : la barre de titre reste attrapable.
func _keep_reachable() -> void:
	var parent_control := get_parent() as Control
	if parent_control == null:
		return
	if keep_inside:
		position = position.clamp(Vector2.ZERO, (parent_control.size - size).max(Vector2.ZERO))
		return
	position.x = clampf(position.x, 120.0 - size.x, parent_control.size.x - 120.0)
	position.y = clampf(position.y, 0.0, parent_control.size.y - 45.0)


func _on_handle_input(event: InputEvent, edges: Vector2i) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_resize_from = Rect2(position, size)
		_resize_mouse = get_global_mouse_position()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_resize_to(edges, get_global_mouse_position() - _resize_mouse)


## Redimensionne a partir du rectangle de depart : le bord saisi suit la souris, le bord
## oppose ne bouge pas. La fenetre ne descend pas sous sa taille minimale.
func _resize_to(edges: Vector2i, moved: Vector2) -> void:
	var smallest := get_combined_minimum_size().max(min_window_size)
	var parent_control := get_parent() as Control
	# La fenetre ne deborde pas du bureau par la droite ni par le bas.
	var room: Vector2 = parent_control.size - _resize_from.position if parent_control != null else Vector2.INF
	var rect := _resize_from
	if edges.x > 0:
		rect.size.x = clampf(_resize_from.size.x + moved.x, smallest.x, maxf(room.x, smallest.x))
	elif edges.x < 0:
		rect.size.x = maxf(_resize_from.size.x - moved.x, smallest.x)
		rect.position.x = _resize_from.end.x - rect.size.x
	if edges.y > 0:
		rect.size.y = clampf(_resize_from.size.y + moved.y, smallest.y, maxf(room.y, smallest.y))
	elif edges.y < 0:
		# Le haut ne sort pas du bureau : la barre de titre doit rester attrapable.
		var top := clampf(_resize_from.position.y + moved.y, 0.0, _resize_from.end.y - smallest.y)
		rect.position.y = top
		rect.size.y = _resize_from.end.y - top
	position = rect.position
	size = rect.size
