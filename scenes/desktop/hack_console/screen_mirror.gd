class_name ScreenMirror
extends Control
## L'ecran d'un autre joueur, reconstruit dans la console du larpeur avec les vraies
## fenetres du jeu. Aucune image ne voyage (sauf le hack en cours, vu en grand : show_frame) : la console lui donne la place des fenetres
## (apply_layout) et le contenu de l'ecran (apply_page), recus du reseau (Game.screen_layouts,
## Game.screen_pages) ou inventes sur place pour un bot (BotScreenSim).
##
## Le miroir est inerte : ni souris ni clavier dans tout son sous-arbre (mouse_behavior_recursive
## et focus_behavior_recursive dans la scene), pas de son, aucune requete reseau, et il
## n'ecrit jamais dans Game (navigateur, notes et consigne sont en mode `remote_view`).
##
## Il garde la taille de l'ecran du joueur regarde, et se reduit pour tenir dans son parent
## (tuile de la console ou vue en grand), centre.

@onready var _windows: Control = %Windows
@onready var _browser_window: OsWindow = %BrowserWindow
@onready var _notepad_window: OsWindow = %NotepadWindow
@onready var _brief_window: OsWindow = %BriefWindow
@onready var _hack_overlay: Control = %HackOverlay
@onready var _hack_icon: TextureRect = %HackIcon
@onready var _hack_name: Label = %HackName
@onready var _hack_frame: TextureRect = %HackFrame
@onready var _hack_cursor: TextureRect = %HackCursor

## Images du hack en direct (vue en grand) : cachees si plus rien n'arrive depuis ce delai.
const FRAME_TIMEOUT_MS := 1000
## Taille maximale d'une image recue, en pixels (Desktop.hack_frame_width en envoie 480).
const MAX_FRAME_SIDE := 1024
## Pointe de la fleche dans res://assets/ui/cursors/arrow.svg (voir cursor_theme.tres).
const CURSOR_HOTSPOT := Vector2(6, 3)
var _frame_at := 0

var _browser: Browser
var _notes: TextEdit
var _holder: Control
## Numero de la page affichee, et page a laquelle se rapporte le defilement recu.
var _page_id := -1
var _scroll_page := -2
var _scroll_ratio := 0.0
## Ce que montre deja le navigateur : on ne le redessine pas quand seules les notes changent.
var _browser_key: Array = []
var _hack: HackDef


func _ready() -> void:
	_browser = _browser_window.get_node(^"%Browser") as Browser
	_notes = _notepad_window.get_node(^"%Notes") as TextEdit
	# Une OsWindow passe devant au moindre clic sur son rectangle : jamais dans un miroir.
	for window in window_list():
		window.set_process_input(false)
	_fit()


func _enter_tree() -> void:
	_holder = get_parent() as Control
	if _holder != null:
		_holder.resized.connect(_fit)
	_fit()


func _exit_tree() -> void:
	if _holder != null and _holder.resized.is_connected(_fit):
		_holder.resized.disconnect(_fit)
	_holder = null


func _process(_delta: float) -> void:
	if _hack_frame.visible and Time.get_ticks_msec() - _frame_at > FRAME_TIMEOUT_MS:
		_hack_frame.visible = false
	# Le contenu d'une page met quelques images a prendre sa hauteur : on recale le
	# defilement tant qu'il n'est pas a la bonne place.
	if _scroll_page != _page_id:
		return
	var bar := _browser.scroll.get_v_scroll_bar()
	var target := roundi(_scroll_ratio * maxf(bar.max_value - bar.page, 0.0))
	if _browser.scroll.scroll_vertical != target:
		_browser.scroll.scroll_vertical = target


## Les trois fenetres, dans l'ordre des messages d'ecran (voir ScreenState) : navigateur,
## bloc-notes, consigne.
func window_list() -> Array[OsWindow]:
	return [_browser_window, _notepad_window, _brief_window]


## Place actuelle des fenetres au format de ScreenState.pack_layout (sert de point de
## depart a BotScreenSim : la disposition posee dans la scene).
func current_windows() -> Array[Dictionary]:
	var states: Array[Dictionary] = []
	for window in window_list():
		states.append({"visible": window.visible, "rank": window.get_index(), "rect": Rect2(window.position, window.size)})
	return states


## Zone des fenetres, en pixels (l'ecran moins la barre des taches).
func window_area() -> Vector2:
	return _windows.size


## `layout` : ScreenState.read_layout.
func apply_layout(layout: Dictionary) -> void:
	if layout.is_empty():
		return
	var area: Vector2 = Vector2(layout["area"])
	var screen_size := area + Vector2(0.0, -_windows.offset_bottom)
	if not size.is_equal_approx(screen_size):
		size = screen_size
		_fit()
	var states: Array = layout["windows"]
	var windows := window_list()
	for i in mini(states.size(), windows.size()):
		var state: Dictionary = states[i]
		var rect: Rect2 = state["rect"]
		windows[i].visible = bool(state["visible"])
		windows[i].position = rect.position
		windows[i].size = rect.size
	_restack(windows, states)
	_scroll_page = int(layout["page"])
	_scroll_ratio = float(layout["scroll"])


## `page` : ScreenState.clean_page.
func apply_page(page: Dictionary) -> void:
	if page.is_empty():
		return
	_page_id = int(page["id"])
	var browser_key: Array = [_page_id, page["kind"], page["address"], page["query"],
		page.get("results"), page.get("title"), page.get("body"), page.get("blocks")]
	if browser_key != _browser_key:
		_browser_key = browser_key
		_browser.show_remote_page(page)
	var notes := str(page.get("notes", ""))
	if _notes.text != notes:
		_notes.text = notes
		# Comme chez le joueur qui ecrit : on voit la fin de ses notes.
		_notes.set_caret_line(_notes.get_line_count() - 1)
		_notes.scroll_vertical = _notes.get_line_count()
	_brief_window.call(&"show_brief", str(page.get("theme", "")), str(page.get("subject", "")))


## Ce joueur subit un hack envoye par le larpeur : son icone et son nom par-dessus l'ecran.
func show_hack(definition: HackDef) -> void:
	if definition == null or (definition == _hack and _hack_overlay.visible):
		return
	_hack = definition
	_hack_icon.texture = definition.icon
	_hack_icon.visible = definition.icon != null
	_hack_name.text = tr(definition.display_name)
	_hack_overlay.visible = true


func clear_hack() -> void:
	_hack = null
	_hack_overlay.visible = false
	_hack_frame.visible = false


## Sa souris porte sa couleur, comme chez lui.
func set_cursor_color(color: Color) -> void:
	_hack_cursor.texture = CursorTheme.tinted(_hack_cursor.texture as DPITexture, color)


## Image du hack en direct, recue du joueur regarde en grand (Game.hack_frame_received), et sa
## souris (0..1) : elle recouvre tout l'ecran reconstruit tant qu'il en arrive.
func show_frame(jpg: PackedByteArray, cursor: Vector2) -> void:
	var image := Image.new()
	if image.load_jpg_from_buffer(jpg) != OK or image.get_width() > MAX_FRAME_SIDE or image.get_height() > MAX_FRAME_SIDE:
		return
	var texture := _hack_frame.texture as ImageTexture
	if texture != null and Vector2i(texture.get_size()) == image.get_size():
		texture.update(image)
	else:
		_hack_frame.texture = ImageTexture.create_from_image(image)
	_hack_cursor.position = cursor * size - CURSOR_HOTSPOT
	_hack_frame.visible = true
	_frame_at = Time.get_ticks_msec()


## Remet les fenetres dans l'ordre d'empilement recu (rang le plus haut devant).
func _restack(windows: Array[OsWindow], states: Array) -> void:
	var order: Array[int] = []
	for i in mini(states.size(), windows.size()):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return int(states[a]["rank"]) < int(states[b]["rank"]))
	var current := order.duplicate()
	current.sort_custom(func(a: int, b: int) -> bool: return windows[a].get_index() < windows[b].get_index())
	if current == order:
		return
	for i in order:
		windows[i].move_to_front()


## Reduit le miroir pour qu'il tienne dans son parent, centre, sans le deformer.
func _fit() -> void:
	# Une echelle nulle rendrait la transformation du miroir non inversible.
	if _holder == null or size.x <= 0.0 or size.y <= 0.0 or _holder.size.x < 1.0 or _holder.size.y < 1.0:
		return
	var ratio := minf(_holder.size.x / size.x, _holder.size.y / size.y)
	scale = Vector2(ratio, ratio)
	position = ((_holder.size - size * ratio) / 2.0).round()
