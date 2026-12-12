class_name Desktop
extends Control
## Le bureau du laptop du joueur pendant la phase de recherche.
##
## Experts : un bureau avec le navigateur, le bloc-notes et la consigne.
## Larpeur : la console de hack en plein ecran, sauf pendant la fenetre (a un moment au
## hasard) ou l'hote lui rend son PC (Game.larper_unlocked) : le meme bureau que les
## autres avec Wikipedia debloque, puis retour a la console.
##
## Les hacks recus arrivent ici (Game.hack_received) : les effets "OVERLAY" sont
## ajoutes dans `hack_layer`, les effets "PAGE" sont confies au navigateur.

## Secondes restantes a partir desquelles l'horloge passe au rouge et bipe.
@export var panic_seconds: int = 10

@export_group("Ecran vu par le larpeur")
## Secondes au moins entre deux envois de la place des fenetres (seulement si elle a change).
@export var layout_interval: float = 0.5
## Pareil quand le larpeur regarde cet ecran en grand.
@export var watched_layout_interval: float = 0.15
## La place des fenetres voyage sans garantie d'arrivee : elle repart apres ce delai en
## secondes, meme sans changement, pour qu'un paquet perdu ne fige pas l'ecran du larpeur.
@export var layout_refresh: float = 3.0
## Secondes entre deux verifications du contenu (page, notes, consigne). Envoye seulement
## s'il a change, donc au plus deux fois par seconde avec 0.5.
@export var page_interval: float = 0.5
## Regarde en grand pendant un hack : secondes entre deux images de l'ecran, leur largeur en
## pixels et leur qualite JPEG (0..1). Une image doit tenir dans Game.MAX_HACK_FRAME_BYTES.
@export var hack_frame_interval: float = 0.2
@export var hack_frame_width: int = 480
@export var hack_frame_quality: float = 0.5

var browser: Browser

var _last_beep_second := -1
var _layout_timer := 0.0
var _layout_age := 0.0
var _page_timer := 0.0
var _frame_timer := 0.0
var _sent_layout := PackedInt32Array()
var _sent_page_key: Array = []
## Numero de la page affichee : change a chaque navigation (voir ScreenState).
var _page_id := 0
var _page_url := ""

@onready var hack_layer: Control = %HackLayer
@onready var windows: Control = %Windows

@onready var _browser_window: OsWindow = %BrowserWindow
@onready var _notepad_window: OsWindow = %NotepadWindow
@onready var _brief_window: OsWindow = %BriefWindow
@onready var _console: HackConsole = %HackConsole
@onready var _unlock_banner: Control = %UnlockBanner
@onready var _clock: Label = %Clock
@onready var _icon_browser: Button = %IconBrowser
@onready var _icon_notepad: Button = %IconNotepad
@onready var _icon_brief: Button = %IconBrief
## Larpeur pendant sa fenetre : va et vient entre son bureau et la console de hack.
@onready var _icon_hacks: Button = %IconHacks
@onready var _console_desktop: Button = _console.get_node(^"%DesktopButton")
@onready var _screen: Control = %Screen
@onready var _start_button: Button = %StartButton
@onready var _start_menu: Control = %StartMenu
@onready var _start_menu_name: Label = %StartMenuName
@onready var _start_leave: Button = %StartLeaveButton
@onready var _start_close: Button = %StartCloseButton


func _ready() -> void:
	browser = _browser_window.get_node("%Browser") as Browser
	browser.desktop = self
	# Une fenetre reduite ou fermee se rouvre par son icone de bureau.
	_icon_browser.pressed.connect(_browser_window.open)
	_icon_notepad.pressed.connect(_notepad_window.open)
	_icon_brief.pressed.connect(_brief_window.open)
	_icon_hacks.pressed.connect(_show_console.bind(true))
	_console_desktop.pressed.connect(_show_console.bind(false))
	Game.hack_received.connect(_on_hack_received)
	Game.brief_changed.connect(_on_brief_changed)
	# Peut-etre le larpeur, qui a tout oublie en revenant : tout le monde renvoie son ecran.
	Game.player_returned.connect(func(_old_id: int, _new_id: int) -> void: _forget_sent_screen())
	_unlock_banner.visible = false
	_start_menu_name.text = Profile.player_name
	_start_button.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		PlayerPicture.put(%UserIcon, Net.local_id())
		_start_menu.visible = not _start_menu.visible)
	_start_close.pressed.connect(_start_menu.hide)
	_start_leave.pressed.connect(func() -> void:
		_start_menu.hide()
		ConfirmDialog.ask(self, tr("Leave the game?"), tr("Leave"), Net.leave))


func _process(delta: float) -> void:
	if _shares_screen():
		_share_screen(delta)
	var larper_pc := Game.is_larper and Game.larper_unlocked
	_icon_hacks.visible = larper_pc
	_console_desktop.visible = larper_pc
	if larper_pc and is_visible_in_tree():
		Game.larper_sat_down()
	# Larpeur sur son PC : l'horloge montre le temps qu'il lui reste avant de le rendre.
	var left := Game.time_left - Game.larper_pc_end if Game.is_larper and Game.larper_has_pc() else Game.time_left
	var seconds := ceili(left)
	_clock.text = "%d:%02d" % [seconds / 60, seconds % 60]
	var panic := Game.phase == Game.Phase.RESEARCH and seconds <= panic_seconds
	_clock.add_theme_color_override("font_color", Office.RED_TEXT if panic else Office.INK)
	if panic and seconds != _last_beep_second and seconds > 0:
		_last_beep_second = seconds
		Sfx.play("countdown_final", -8.0)


## L'ecran se reconstruit chez le larpeur (ScreenMirror) a partir de petits messages : seuls
## les experts humains en envoient, pendant la recherche, tant que le bureau est sous leurs
## yeux (le larpeur peut revenir a la console meme pendant sa fenetre). Le larpeur invente lui-meme
## l'ecran des bots (BotScreenSim) : rien ne part d'un bot.
func _shares_screen() -> bool:
	return Game.phase == Game.Phase.RESEARCH and not Game.is_larper and not Args.has("bot") \
		and is_visible_in_tree()


func _share_screen(delta: float) -> void:
	_layout_timer -= delta
	_layout_age += delta
	_page_timer -= delta
	# Regarde en grand : on n'attend pas la fin de l'intervalle en cours pour accelerer.
	if _layout_timer <= 0.0 or (Game.watched and _layout_timer > watched_layout_interval):
		_layout_timer = watched_layout_interval if Game.watched else layout_interval
		_send_layout_if_changed()
	if _page_timer <= 0.0:
		_page_timer = page_interval
		_send_page_if_changed()
	_frame_timer -= delta
	if Game.watched and _frame_timer <= 0.0 and get_tree().get_first_node_in_group(&"active_hacks") != null:
		_frame_timer = hack_frame_interval
		_send_hack_frame()


## Le hack ne se reconstruit pas chez le larpeur : on lui envoie l'ecran en petite image,
## avec la souris (le curseur materiel n'apparait pas dans la capture).
func _send_hack_frame() -> void:
	var shot := capture_screen()
	if shot == null:
		return
	shot.resize(hack_frame_width, maxi(roundi(shot.get_height() * float(hack_frame_width) / shot.get_width()), 1), Image.INTERPOLATE_BILINEAR)
	var jpg := shot.save_jpg_to_buffer(hack_frame_quality)
	if jpg.size() <= Game.MAX_HACK_FRAME_BYTES:
		Game.send_hack_frame(jpg, _screen.get_local_mouse_position() / _screen.size)


func _send_layout_if_changed() -> void:
	var bar := browser.scroll.get_v_scroll_bar()
	var scrollable := bar.max_value - bar.page
	var ratio := browser.scroll.scroll_vertical / scrollable if scrollable > 0.0 else 0.0
	var screen_windows: Array[Control] = [_browser_window, _notepad_window, _brief_window]
	var layout := ScreenState.make_layout(windows.size, screen_windows, ratio, _page_id)
	if layout == _sent_layout and _layout_age < layout_refresh:
		return
	_sent_layout = layout
	_layout_age = 0.0
	Game.send_screen_layout(layout)


## Le contenu ne repart que s'il a change. La cle compare peu de choses (adresse, type de
## page, notes...) : construire le message complet a chaque verification couterait plus cher.
func _send_page_if_changed() -> void:
	var view := browser.get_screen_view()
	var url_key := "%s|%s" % [view["kind"], browser.current_url]
	if url_key != _page_url:
		_page_url = url_key
		_page_id = posmod(_page_id + 1, ScreenState.PAGE_ID_MODULO)
	var results: Array = view.get("results", [])
	var key: Array = [_page_id, view["address"], view.get("query", ""), results.size(),
		Game.notes.hash(), Game.theme, Game.subject]
	if key == _sent_page_key:
		return
	_sent_page_key = key
	Game.send_screen_page(ScreenState.make_page(_page_id, view, Game.notes, Game.theme, Game.subject))


## Image de la zone d'ecran du moniteur telle qu'affichee a la derniere image, ou null
## (bureau cache, sans fenetre). Ne part nulle part : c'est l'appelant qui decide.
## Sert a l'image fixe laissee sur le laptop quand le joueur se leve (CdiPhase) et aux
## images du hack envoyees au larpeur qui regarde en grand (_send_hack_frame).
func capture_screen() -> Image:
	if DisplayServer.get_name() == "headless" or not is_visible_in_tree():
		return null
	var frame := get_viewport().get_texture().get_image()
	if frame == null or frame.is_empty():
		return null
	var area := Rect2i(get_viewport_transform() * _screen.get_global_rect()).intersection(
		Rect2i(Vector2i.ZERO, frame.get_size()))
	if area.size.x < 16 or area.size.y < 16:
		return null
	return frame.get_region(area)


## Met le bureau dans l'etat de depart selon le role du joueur local.
## A appeler quand la phase de recherche commence (c'est la scene du CDI qui le fait).
func start_session() -> void:
	_forget_sent_screen()  # nouvelle manche : le larpeur a tout oublie
	# Le navigateur cache met une seconde ou deux a demarrer : on le lance des maintenant.
	if DisplayServer.get_name() != "headless" and not Args.has("bot"):
		HiddenBrowser.start()
	var waiting_larper := Game.is_larper and not Game.larper_unlocked
	_console.visible = waiting_larper
	browser.wikipedia_unlocked = Game.is_larper
	if waiting_larper:
		return
	_brief_window.open()
	_browser_window.open()
	browser.go_home()


## L'ecran repart en entier vers le larpeur, meme s'il n'a pas change.
func _forget_sent_screen() -> void:
	_sent_layout = PackedInt32Array()
	_sent_page_key = []
	_layout_timer = 0.0
	_page_timer = 0.0


func _on_brief_changed() -> void:
	if Game.is_larper and Game.larper_unlocked and _console.visible:
		_unlock_larper()
	elif Game.is_larper and not Game.larper_unlocked and not _console.visible \
			and Game.phase == Game.Phase.RESEARCH:
		# Fenetre finie : retour a la console de hack jusqu'a la fin de la recherche.
		_console.visible = true
		Sfx.play("hack_recv", -4.0)


func _show_console(on: bool) -> void:
	Sfx.play("ui_click")
	_console.visible = on


## Le larpeur recupere son PC : il decouvre son sujet et Wikipedia s'ouvre.
func _unlock_larper() -> void:
	_console.visible = false
	Sfx.play("ui_startup")
	browser.wikipedia_unlocked = true
	_brief_window.open()
	_browser_window.open()
	browser.reset()
	_unlock_banner.visible = true
	_unlock_banner.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(_unlock_banner, "modulate:a", 0.0, 0.6)
	tween.tween_callback(_unlock_banner.hide)


func _on_hack_received(hack_id: StringName, hack_seed: int) -> void:
	var definition := Game.hack_def(hack_id)
	if definition == null or definition.scene == null or not Game.has_computer():
		return
	Sfx.play("hack_recv", -4.0)
	if definition.kind == HackDef.Kind.PAGE:
		_browser_window.open()
		browser.add_page_hack(definition, hack_seed)
		return
	var effect := definition.scene.instantiate() as HackEffect
	if effect == null:
		return
	effect.setup(self, browser, definition, hack_seed)
	hack_layer.add_child(effect)


